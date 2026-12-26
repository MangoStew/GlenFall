package main

import (
	"fmt"
	"strings"
	"testing"
	"time"
)

type handHost struct {
	Host
	did    []string
	locked bool
}

func (h *handHost) Locked() bool { return h.locked }
func (h *handHost) Input(m handMove) error {
	h.did = append(h.did, strings.TrimSpace(fmt.Sprint(m.verb, " ", m.name)))
	return nil
}

func TestHand(t *testing.T) {
	for _, bad := range []string{"", "move 1", "move a b", "down up", "hold ctrl-c", "hold nokey", "scroll 9999", "click 1 2"} {
		if _, err := parseHand(bad); err == nil {
			t.Errorf("%q was taken", bad)
		}
	}
	host := &handHost{}
	d, h := &desk{host: host}, &hand{wait: 20 * time.Millisecond}
	do := func(l string) {
		t.Helper()
		m, err := parseHand(l)
		if err == nil {
			h.mu.Lock()
			err = d.hand(h, m)
			h.mu.Unlock()
		}
		if err != nil {
			t.Fatal(l, err)
		}
	}
	do("hold ctrl")
	do("hold control") // the same key
	do("down")
	do("up right") // isn't held
	time.Sleep(100 * time.Millisecond)
	h.mu.Lock()
	defer h.mu.Unlock()
	if s := strings.Join(host.did, ","); s != "hold ctrl,down left,up left,release ctrl" || len(h.held) != 0 {
		t.Error(s, h.held)
	}
	host.locked = true
	if m, _ := parseHand("down"); d.hand(h, m) == nil {
		t.Error("a click on the lock screen")
	}
}
