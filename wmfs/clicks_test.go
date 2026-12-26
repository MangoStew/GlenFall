package main

import (
	"errors"
	"fmt"
	"strings"
	"testing"
)

func TestRefused(t *testing.T) {
	for s, want := range map[string]bool{
		"DoAction: org.freedesktop.DBus.Error.UnknownMethod":  true,
		"DoAction: org.freedesktop.DBus.Error.NotSupported":   true,
		"DoAction: org.freedesktop.DBus.Error.UnknownObject":  false,
		"DoAction: org.freedesktop.DBus.Error.ServiceUnknown": false,
		"DoAction: org.freedesktop.DBus.Error.Failed":         false,
		"the bus is gone": false,
	} {
		if refused(errors.New(s)) != want {
			t.Errorf("%s: want %v", s, want)
		}
	}
	if !refused(errSaidNo) || !refused(errNoAction) {
		t.Error("it said no: that is a refusal")
	}
}

func TestClicks(t *testing.T) {
	var c clicks
	for i := range 300 {
		c.add(Win{App: "a", Title: "b"}, fmt.Sprint("tap ", i), "test")
	}
	s, _ := c.read()
	if strings.Count(s, "\n") != 200 || !strings.Contains(s, "tap 299 in a") || strings.Contains(s, "tap 99 in") {
		t.Errorf("%.300s", s)
	}
}
