package main

// The background: what the user wants done there opens on a workspace that
// nobody uses, so that they can go and look at it like at any other.

import (
	"slices"
	"strconv"
	"time"
)

type asides struct { // under hypr.mu
	last string               // the workspace it was last
	at   map[string]time.Time // workspace -> when something was last sent there
	seen map[string]bool      // a window's key -> is it of the background?
}

const asideSoon = 30 * time.Second // so long a program may take to show its window

// mark says which windows are of the background: those that come to a workspace
// soon after something was started there, and later ones of the same programs,
// but none that the user opens while they look at it.
func (a *asides) mark(l []Win, now time.Time) {
	pids := map[int]string{}
	for _, w := range l {
		if a.seen[w.Key] {
			pids[w.Pid] = w.Workspace
		}
	}
	for i, w := range l {
		if _, ok := a.seen[w.Key]; !ok {
			at, ok := a.at[w.Workspace]
			a.seen[w.Key] = ok && (now.Sub(at) < asideSoon || !w.Visible && pids[w.Pid] == w.Workspace)
		}
		l[i].Background = a.seen[w.Key]
	}
}

// free is the workspace for the next: that of the last while its windows are
// there and the user isn't, else the highest from 9 down without windows.
func (a *asides) free(wins []Win, spaces []Workspace, now time.Time) string {
	shown := func(n string) bool {
		return slices.ContainsFunc(spaces, func(s Workspace) bool { return s.Name == n && s.Shown })
	}
	if a.last != "" && !shown(a.last) && (now.Sub(a.at[a.last]) < asideSoon ||
		slices.ContainsFunc(wins, func(w Win) bool { return w.Workspace == a.last && w.Background })) {
		return a.last
	}
	used := func(n string) bool {
		return shown(n) || slices.ContainsFunc(wins, func(w Win) bool { return w.Workspace == n })
	}
	for i := 9; i > 0; i-- {
		if n := strconv.Itoa(i); !used(n) {
			return n
		}
	}
	for i := 10; ; i++ {
		if n := strconv.Itoa(i); !used(n) {
			return n
		}
	}
}

func (h *hypr) unused() (string, error) {
	wins, err := h.Windows() // also: what is there already isn't of the background
	if err != nil {
		return "", err
	}
	spaces, err := h.Workspaces()
	if err != nil {
		return "", err
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	now := time.Now()
	h.aside.last = h.aside.free(wins, spaces, now)
	h.aside.at[h.aside.last] = now
	return h.aside.last, nil
}
