package main

import (
	"testing"
	"time"
)

func TestAside(t *testing.T) {
	a := asides{at: map[string]time.Time{}, seen: map[string]bool{}}
	now := time.Now()
	wins := []Win{{Key: "u", Workspace: "9", Pid: 1}, {Key: "v", Workspace: "1", Pid: 1, Visible: true}}
	spaces := []Workspace{{Name: "1", Shown: true}, {Name: "9"}}
	is := func(want string) {
		t.Helper()
		a.mark(wins, now)
		if got := a.free(wins, spaces, now); got != want {
			t.Errorf("%s, not %s", got, want)
		}
		a.last, a.at[want] = want, now
	}
	is("8") // the user has 9
	wins = append(wins, Win{Key: "b", Workspace: "8", Pid: 2})
	is("8")
	now = now.Add(time.Hour)
	is("8") // still ours
	now = now.Add(time.Hour)
	wins = append(wins, Win{Key: "c", Workspace: "8", Pid: 2}, Win{Key: "x", Workspace: "8", Pid: 3, Visible: true}, Win{Key: "y", Workspace: "8", Pid: 2, Visible: true})
	a.mark(wins, now)
	for i, want := range []bool{false, false, true, true, false, false} {
		if wins[i].Background != want {
			t.Errorf("%s: %v", wins[i].Key, !want)
		}
	}
	spaces[0].Shown, spaces = false, append(spaces, Workspace{Name: "8", Shown: true})
	is("7") // they look at it
	wins = nil
	for i := range 9 {
		wins = append(wins, Win{Key: "k" + string(rune('1'+i)), Workspace: string(rune('1' + i))})
	}
	now, a.last = now.Add(time.Hour), ""
	is("10")
}
