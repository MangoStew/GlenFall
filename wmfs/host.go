package main

import "context"

// A Host is a running compositor. What isn't here (names, words, errors for
// the reader) is main.go's, and the same for each of them.
type Host interface {
	About() string // its name and version
	Windows() ([]Win, error)
	Screens() ([]Screen, error)
	Workspaces() ([]Workspace, error)
	Locked() bool // by a screen lock: it has the keyboard and the mouse

	// Do does verb, one of main.go's verbs, to a window. Its numbers are checked.
	Do(w Win, verb string, n []int, word string) error
	// Keys presses keys: in a window, whichever has the focus, or with nil as
	// if at the keyboard. The user's own keys don't come between them.
	Keys(w *Win, keys []Key) error
	// Input is one move of a hand at the mouse or keyboard: input.go's verbs.
	Input(m handMove) error
	Pointer() (x, y int, err error)
	Run(command string) error
	RunAside(command string) error // its windows open on a workspace that nobody uses, unseen
	GoTo(workspace string) error
	Picture(ctx context.Context, w *Win, format string) ([]byte, error) // nil: the screen; a pixel is a unit of place

	Events(func(Event)) error // until the host is gone
}

// Win is a window as it is now. Its place is that of its content.
type Win struct {
	Key                 string // the host's name for it, never used again
	Title, App          string
	X, Y, W, H          int
	Frame               [4]int // what border and title bar add outside: left, top, right, bottom
	Workspace           string
	Focused, Visible    bool
	Hidden              bool // by our hide
	Floating, Full, X11 bool
	Background          bool // it was opened for what is done in the background
	Pid                 int
}

type Screen struct {
	Name                   string
	X, Y, W, H             int
	UseX, UseY, UseW, UseH int // what bars leave
	Scale                  float64
	Workspace              string
	Focused, Off           bool // Off: to save power
}

type Workspace struct {
	Name, Screen string
	Windows      int
	Shown        bool
}

// An Event is what happened: new, close, focus, title, or anything else that
// the host says. Key is a window's, or empty.
type Event struct{ What, Key, Text string }
