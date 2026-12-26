package main

import (
	"slices"
	"testing"
)

func TestOpener(t *testing.T) {
	got := opener("/opt/b/brave (deleted)", []byte("/opt/b/brave\x00--user-data-dir=/a b\x00--foo\x00https://old.example\x00"), "https://new.example")
	if want := []string{"/opt/b/brave", "--user-data-dir=/a b", "https://new.example"}; !slices.Equal(got, want) {
		t.Errorf("%q, not %q", got, want)
	}
}

func TestChosen(t *testing.T) {
	l := []playing{{name: "mpv", status: "Paused"}, {name: "brave.instance1", status: "Playing"}, {name: "vlc", status: "Playing"}}
	for _, c := range []struct {
		verb, name string
		want       []string
	}{
		{"pause", "", []string{"brave.instance1", "vlc"}}, {"next", "", []string{"brave.instance1"}},
		{"play", "mpv", []string{"mpv"}}, {"pause", "brave", []string{"brave.instance1"}}, {"pause", "bra", nil},
	} {
		var got []string
		for _, p := range chosen(l, c.verb, c.name) {
			got = append(got, p.name)
		}
		if !slices.Equal(got, c.want) {
			t.Errorf("%s %s: %q, not %q", c.verb, c.name, got, c.want)
		}
	}
	if chosen(l[:1], "pause", "") != nil || len(chosen(l[:1], "play", "")) != 1 {
		t.Error("nothing plays: pause has none, play the first")
	}
}
