package main

// Chromium and its kin tell what is in their pages only if they were started
// with this. Without it an agent has nothing but pictures, and gets lost.

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"syscall"
	"time"
)

const tellPages = "--force-renderer-accessibility"

const kin = `(?:brave|google-chrome|chrome|chromium|microsoft-edge|msedge|vivaldi|helium|opera)`

// the same as Flatpaks
const boxed = `(?:com\.brave\.\w+|com\.google\.Chrome\w*|org\.chromium\.Chromium|io\.github\.ungoogled_software\.ungoogled_chromium|com\.microsoft\.Edge\w*|com\.vivaldi\.Vivaldi|net\.imput\.helium|com\.opera\.Opera)`

var (
	startsKin = regexp.MustCompile(`^\s*(?:(?:exec|setsid|uwsm-app|--)\s+)*(?:\S*/)?` + kin + `[\w-]*(\s|$)`)
	startsBox = regexp.MustCompile(`^\s*(?:(?:exec|setsid|uwsm-app|--)\s+)*(?:\S*/)?flatpak\s+run\s+(?:-\S+\s+)*` + boxed + `(\s|$)`)
	startsAny = regexp.MustCompile(`^\s*(?:\S*/)?omarchy-launch-(?:browser|webapp)(\s|$)`)
	isKin     = regexp.MustCompile(`^` + kin + `[\w-]*$`)
)

// telling is command so that the browser it starts, if it is one, tells its
// pages. omarchy-launch-browser starts the user's, which may not know the flag.
func telling(command string) string {
	if strings.Contains(command, tellPages) {
		return command
	}
	flag := tellPages
	m := startsKin.FindStringSubmatchIndex(command)
	if m == nil {
		m = startsBox.FindStringSubmatchIndex(command)
	}
	if m == nil {
		if m = startsAny.FindStringSubmatchIndex(command); m == nil || strings.Contains(command[:m[2]], "webapp") {
			return command // a webapp's address must come first; its browser has the flag from its own file
		}
		flag = "$(xdg-settings get default-web-browser | grep -qiE 'brave|chrom|edge|vivaldi|helium|opera' && echo " + tellPages + ")"
	}
	return command[:m[2]] + " " + flag + command[m[2]:]
}

var (
	nextFlag = regexp.MustCompile(` --[a-z]`)
	nextWord = regexp.MustCompile(` (?:[a-z][a-z0-9+.-]*:|/|-- )`)
)

// words is a process's command line. Chromium writes its own anew, as one
// string with blanks: a flag's value goes on to the next flag or address then.
func words(cmdline []byte) []string {
	l := strings.Split(strings.TrimRight(string(cmdline), "\x00"), "\x00")
	if len(l) > 1 || !strings.Contains(l[0], " ") {
		return l
	}
	s := l[0]
	l = nil
	for s != "" {
		end := len(s)
		for _, r := range []*regexp.Regexp{nextFlag, nextWord} {
			if m := r.FindStringIndex(s); m != nil {
				end = min(end, m[0])
			}
		}
		l = append(l, s[:end])
		s = strings.TrimPrefix(s[end:], " ")
	}
	return l
}

// untold: the process is such a browser, and was started without the flag.
func untold(cmdline []byte) bool {
	return isKin.MatchString(filepath.Base(words(cmdline)[0])) && !bytes.Contains(cmdline, []byte(tellPages))
}

func (w Win) untold() bool {
	b, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", w.Pid))
	return err == nil && untold(b)
}

// box is the Flatpak that a process belongs to, and which run of it; or neither.
// The helper by which it reaches the bus has the same.
func box(pid int) (app, run string) {
	b, err := os.ReadFile(fmt.Sprintf("/proc/%d/root/.flatpak-info", pid))
	if err != nil {
		return "", ""
	}
	return boxOf(string(b))
}

func boxOf(info string) (app, run string) {
	for _, l := range strings.Split(info, "\n") {
		if v, ok := strings.CutPrefix(l, "name="); ok && app == "" {
			app = v
		}
		if v, ok := strings.CutPrefix(l, "instance-id="); ok {
			run = v
		}
	}
	return app, run
}

// program is what starts the program that runs as pid once more. Its own file
// isn't there outside of a Flatpak.
func program(pid int) ([]string, error) {
	if app, _ := box(pid); app != "" {
		return []string{"flatpak", "run", app}, nil
	}
	exe, err := os.Readlink(fmt.Sprintf("/proc/%d/exe", pid))
	return []string{strings.TrimSuffix(exe, " (deleted)")}, err // it was updated since
}

// again is the command that starts a browser as it was, with the flag and with
// the tabs it had.
func again(prog []string, cmdline []byte) string {
	var l []string
	for _, p := range prog {
		l = append(l, inQuotes(p))
	}
	for _, a := range words(cmdline)[1:] {
		once := slices.ContainsFunc([]string{"--app=", "--app-id=", "--new-window", "--incognito", "--restore-last-session", tellPages}, func(p string) bool { return strings.HasPrefix(a, p) })
		if strings.HasPrefix(a, "--") && !once {
			l = append(l, inQuotes(a))
		}
	}
	return strings.Join(append(l, tellPages, "--restore-last-session"), " ")
}

func inQuotes(s string) string { return "'" + strings.ReplaceAll(s, "'", `'\''`) + "'" }

// reopen ends the browser of w, as a logout does, so that it keeps its tabs, and
// starts it again with the flag.
func (d *desk) reopen(w Win) error {
	proc := fmt.Sprintf("/proc/%d", w.Pid)
	line, err := os.ReadFile(proc + "/cmdline")
	if err != nil {
		return err
	}
	exe, err := os.Readlink(proc + "/exe")
	if err != nil {
		return err
	}
	if !isKin.MatchString(filepath.Base(strings.TrimSuffix(exe, " (deleted)"))) {
		return errors.New("only for Chromium, Brave, Chrome and their like")
	}
	prog, err := program(w.Pid)
	if err != nil {
		return err
	}
	time.Sleep(3500 * time.Millisecond) // it writes down its tabs up to 2.5 s after they change
	if err := syscall.Kill(w.Pid, syscall.SIGTERM); err != nil {
		return err
	}
	for end := time.Now().Add(10 * time.Second); ; time.Sleep(50 * time.Millisecond) {
		if _, err := os.Stat(proc); err != nil {
			break
		}
		if time.Now().After(end) {
			return errors.New("the browser didn't end in 10 s; it may ask something")
		}
	}
	return d.host.Run(again(prog, line))
}
