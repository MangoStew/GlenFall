package main

import (
	"strings"
	"testing"
)

func TestFind(t *testing.T) {
	on := uint64(1<<stSensitive | 1<<stShowing | 1<<stVisible)
	l := []*element{
		{n: 1, role: "button", name: "Save", state: on},
		{n: 2, role: "button", name: "Save as…", state: on},
		{n: 3, role: "button", name: "Delete", state: on},
		{n: 4, role: "button", name: "Delete", state: on},
		{n: 5, role: "button", name: "Print", state: on &^ (1 << stShowing)},
		{n: 6, role: "button", name: "Print", state: on},
		{n: 7, role: "button", name: "9", state: on},
		{n: 8, role: "button", name: "Cancel order", state: on},
	}
	for what, n := range map[string]int{"Save": 1, "save": 1, `"Save as..."`: 2, "save as": 2, "4": 4, "print": 6, "9": 7, "cancel": 8, " Save ": 1} {
		if e, err := find(l, what); err != nil || e.n != n {
			t.Errorf("%q: %v %v", what, e, err)
		}
	}
	for what, say := range map[string]string{"delete": "2 are called", "sav": "2 are called", "quit": "nothing here", "77": "no element", "": "which", "e": "called"} {
		if e, err := find(l, what); err == nil || !strings.Contains(err.Error(), say) {
			t.Errorf("%q: %v %v", what, e, err)
		}
	}
}

func TestPressAction(t *testing.T) {
	for _, c := range []struct {
		names string
		want  int
	}{{"Click", 0}, {"clipboard.copy,link.open", -1}, {"Set Focus,Toggle,Press", 2}, {",", 0}, {"Set Focus", -1}} {
		if got := pressAction(strings.Split(c.names, ",")); got != c.want {
			t.Errorf("%q: %d", c.names, got)
		}
	}
	if pressAction(nil) != -1 {
		t.Error("of none")
	}
}

func TestFrameOf(t *testing.T) {
	f := func(name string, w int) *element { return &element{name: name, w: w, h: 5, state: 1 << stVisible} }
	w := Win{Title: "a", W: 9, H: 5}
	if g, err := frameOf([]*element{f("b", 9), f("a", 3)}, w); err != nil || g.name != "a" {
		t.Error(g, err)
	}
	if g, err := frameOf([]*element{f("a", 3), f("a", 9)}, w); err != nil || g.w != 9 {
		t.Error(g, err)
	}
	if _, err := frameOf([]*element{f("a", 9), f("a", 9)}, w); err == nil {
		t.Error("one of two alike")
	}
}
