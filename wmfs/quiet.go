package main

// What needs neither the focus nor the screen: an address opened in a browser
// in the background, and players by MPRIS. And the focus lent, to be given back.

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"slices"
	"strings"
	"time"

	"github.com/MangoStew/GlenFall/internal/dbus"
)

// opener is the command that hands an address to the browser that runs as pid:
// the same program, with the same profile.
func opener(exe string, cmdline []byte, address string) []string {
	l := []string{strings.TrimSuffix(exe, " (deleted)")} // it was updated since
	for i, a := range bytes.Split(cmdline, []byte{0}) {
		s := string(a)
		if i > 0 && (strings.HasPrefix(s, "--user-data-dir=") || strings.HasPrefix(s, "--profile-directory=") || s == "--no-sandbox") {
			l = append(l, s)
		}
	}
	return append(l, address)
}

const quietly = `if wmfs_loud == nil then wmfs_loud = hl.get_config("misc.focus_on_activate") end hl.config({misc={focus_on_activate=false}})`
const loudly = `if wmfs_loud ~= nil then hl.config({misc={focus_on_activate=wmfs_loud}}) wmfs_loud = nil end`

// aside is the workspace for what the user wants done in the background.
const aside = "background"

// sendAside has the windows of a class that open now go there, without the
// focus. A browser that runs opens its new window itself, so that a rule for the
// command wouldn't do.
func sendAside(class string) string {
	return ` if wmfs_aside then wmfs_aside:set_enabled(false) end wmfs_aside = hl.window_rule({name="wmfs-background", match={class=` + quote(class) + `}, workspace="name:` + aside + ` silent", no_initial_focus=true}) wmfs_aside:set_enabled(true)`
}

// opened ends what openIn and RunAside began, with the last of them.
func (h *hypr) opened() {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.opening--; h.opening == 0 {
		h.lua("if wmfs_aside then wmfs_aside:set_enabled(false) end " + loudly)
	}
}

// came waits till a window that isn't among old is aside, for at most so long.
func (h *hypr) came(old []Win, long time.Duration) {
	for end := time.Now().Add(long); time.Now().Before(end); time.Sleep(50 * time.Millisecond) {
		l, err := h.Windows()
		if err == nil && slices.ContainsFunc(l, func(w Win) bool {
			return w.Workspace == aside && !slices.ContainsFunc(old, func(o Win) bool { return o.Key == w.Key })
		}) {
			return
		}
	}
}

var browsers = regexp.MustCompile(`(?i)brave|chrom|firefox|librewolf|zen|edge|vivaldi|ladybird|helium|browser`)

func (h *hypr) RunAside(command string) error {
	run := "d(p.exec_cmd(" + quote(command) + `, {workspace="name:` + aside + ` silent", no_initial_focus=true}))`
	if !browsers.MatchString(command) {
		return h.lua(run)
	}
	// it may be started by something else than this command
	h.mu.Lock()
	h.opening++
	h.mu.Unlock()
	old, _ := h.Windows()
	go func() {
		h.came(old, 15*time.Second)
		h.opened()
	}()
	return h.lua(sendAside("(?i).*("+browsers.String()[4:]+").*") + " " + run)
}

// openIn opens an address in a new tab of the browser w. The browser asks for
// the focus then; Hyprland is told not to give it, for so long.
func (h *hypr) openIn(w Win, address string, aside_ bool) error {
	if strings.HasPrefix(address, "-") || !strings.Contains(address, ":") {
		return fmt.Errorf("%q is no whole address: https://...", address)
	}
	exe, err := os.Readlink(fmt.Sprintf("/proc/%d/exe", w.Pid))
	if err != nil {
		return err
	}
	line, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", w.Pid))
	if err != nil {
		return err
	}
	l := opener(exe, line, address)
	if aside_ {
		l = slices.Insert(l, len(l)-1, "--new-window")
	}
	c := exec.Command(l[0], l[1:]...)
	c.Env = slices.DeleteFunc(os.Environ(), func(s string) bool {
		return strings.HasPrefix(s, "XDG_ACTIVATION_TOKEN=") || strings.HasPrefix(s, "DESKTOP_STARTUP_ID=")
	})
	h.mu.Lock()
	h.opening++
	h.mu.Unlock()
	old, _ := h.Windows()
	how := quietly
	if aside_ {
		how += sendAside("^" + regexp.QuoteMeta(w.App) + "$")
	}
	if err := h.lua(how); err != nil {
		h.opened()
		return err
	}
	if err := c.Start(); err != nil {
		h.opened()
		return err
	}
	done := make(chan error, 1)
	go func() { done <- c.Wait() }()
	go func() {
		if aside_ {
			h.came(old, 8*time.Second)
		} else {
			time.Sleep(3 * time.Second)
		}
		h.opened()
	}()
	select {
	case err = <-done:
	case <-time.After(5 * time.Second):
		err = errors.New("the browser didn't take the address in 5 s")
	}
	return err
}

// back is the Lua that gives focus, workspace and pointer back as they are now.
// The pointer first, as the focus may follow it; and to give the focus back
// mustn't take the pointer to the middle of that window.
func (h *hypr) back(w Win) (string, error) {
	x, y, err := h.Pointer()
	if err != nil {
		return "", err
	}
	wins, err := h.Windows()
	if err != nil {
		return "", err
	}
	back := fmt.Sprintf(`local was = hl.get_config("cursor.no_warps") hl.config({cursor={no_warps=true}}) d(p.cursor.move{x=%d, y=%d}) `, x, y)
	none := true
	for _, f := range wins {
		if f.Focused {
			none = false
			if s, err := h.selector(f); err == nil && f.Key != w.Key {
				back += "d(p.focus{window=" + s + "}) "
			}
		}
	}
	if none && !w.Visible {
		mon, err := h.monitors()
		if err != nil {
			return "", err
		}
		for _, m := range mon {
			if m.Focused {
				back += "d(p.focus{workspace=" + quote(space(m.ActiveWorkspace.Name)) + "}) "
			}
		}
	}
	return back + "hl.config({cursor={no_warps=was}})", nil
}

// giveBack ends borrow, unless the user has gone to another window meanwhile.
func (h *hypr) giveBack() error {
	h.mu.Lock()
	back, to := h.lent, h.lentTo
	h.lent, h.lentTo = "", nil
	h.mu.Unlock()
	if back == "" {
		return nil
	}
	wins, err := h.Windows()
	if err != nil {
		return err
	}
	for _, w := range wins {
		if w.Focused && !slices.Contains(to, w.Key) {
			return nil
		}
	}
	return h.lua(back)
}

const (
	mpris  = "org.mpris.MediaPlayer2."
	player = mpris + "Player"
	mpath  = "/org/mpris/MediaPlayer2"
)

type playing struct{ name, status, title, artist string }

func players(c *dbus.Conn) (l []playing, err error) {
	v, err := c.Call(dbus.Name, dbus.Path, dbus.Name, "ListNames", "")
	if err != nil {
		return nil, err
	}
	names, _ := first(v).([]any)
	for _, n := range names {
		s, _ := n.(string)
		if !strings.HasPrefix(s, mpris) {
			continue
		}
		v, err := c.Call(s, mpath, props, "GetAll", "s", player)
		if err != nil || len(v) == 0 {
			continue // it ended
		}
		d := dbus.Dict(v[0])
		m := dbus.Dict(d["Metadata"])
		p := playing{name: strings.TrimPrefix(s, mpris)}
		p.status, _ = d["PlaybackStatus"].(string)
		p.title, _ = m["xesam:title"].(string)
		if a, _ := m["xesam:artist"].([]any); len(a) > 0 {
			p.artist, _ = a[0].(string)
		}
		l = append(l, p)
	}
	return l, nil
}

func (d *desk) media() (string, error) {
	c, err := session()
	if err != nil {
		return "", err
	}
	defer c.Close()
	l, err := players(c)
	var b strings.Builder
	for _, p := range l {
		fmt.Fprintf(&b, "%s status=%s title=%q artist=%q\n", p.name, strings.ToLower(p.status), p.title, p.artist)
	}
	return b.String(), err
}

var mediaVerbs = map[string]string{"pause": "Pause", "play": "Play", "toggle": "PlayPause", "next": "Next", "previous": "Previous", "stop": "Stop"}

// chosen are the players that a message is for: those that play, else, but not
// to silence it, the first that could.
func chosen(l []playing, verb, name string) (to []playing) {
	for _, p := range l {
		if name != "" && p.name != name && !strings.HasPrefix(p.name, name+".") {
			continue
		}
		if name != "" || p.status == "Playing" {
			to = append(to, p)
		}
	}
	quiet := verb == "pause" || verb == "stop"
	if len(to) == 0 && name == "" && !quiet && len(l) > 0 {
		to = l[:1]
	}
	if !quiet && len(to) > 1 {
		to = to[:1]
	}
	return to
}

func (d *desk) mediaDo(m string) error {
	verb, name, _ := strings.Cut(strings.TrimSpace(m), " ")
	method := mediaVerbs[verb]
	if method == "" {
		return fmt.Errorf("%q: one of pause play toggle next previous stop, and perhaps a player's name", verb)
	}
	c, err := session()
	if err != nil {
		return err
	}
	defer c.Close()
	l, err := players(c)
	if err != nil {
		return err
	}
	to := chosen(l, verb, strings.TrimSpace(name))
	if len(to) == 0 {
		return errors.New("no such player, or nothing plays: read media")
	}
	for _, p := range to {
		if _, err := c.Call(mpris+p.name, mpath, player, method, ""); err != nil {
			return fmt.Errorf("%s: %w", p.name, err)
		}
		want := map[string]string{"pause": "Paused", "play": "Playing"}[verb]
		for i := 0; want != ""; i++ {
			v, err := c.Call(mpris+p.name, mpath, props, "Get", "ss", player, "PlaybackStatus")
			if s, _ := str(v, err); s == want || err != nil && want == "Paused" {
				break
			}
			if i == 20 {
				return fmt.Errorf("%s took it, but isn't %s", p.name, strings.ToLower(want))
			}
			time.Sleep(50 * time.Millisecond)
		}
	}
	return nil
}
