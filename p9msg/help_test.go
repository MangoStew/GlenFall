package main

import (
	"strings"
	"testing"
)

func TestTopics(t *testing.T) {
	for _, a := range []string{"-mh", "-rh", "-fh", "-wh", "-r -h", "-w --help", "run -h", "wait -h", "shot --help", "script -h"} {
		if topic(strings.Fields(a)) == "" {
			t.Errorf("%s: no help", a)
		}
	}
	for _, a := range []string{"-h", "-r status", "do view 3", "lock", "-w notify/send -h"} {
		if s := topic(strings.Fields(a)); s != "" {
			t.Errorf("%s is no question, got %q", a, s)
		}
	}
}
