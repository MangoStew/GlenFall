package main

import (
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/MangoStew/GlenFall/internal/srv9p"
)

// A handMove is one line of the file input.
type handMove struct {
	verb   string
	x, y   int // move: a place; scroll: lines, to the right and down
	button uint32
	key    Key
	name   string // of what down and hold hold
}

var buttons = map[string]uint32{"left": 272, "right": 273, "middle": 274}

func parseHand(l string) (m handMove, err error) {
	f := strings.Fields(l)
	if len(f) == 0 {
		return m, errors.New("empty line: move X Y, down, up, scroll LINES, hold KEY, release KEY")
	}
	m.verb = f[0]
	num := func(i, most int) int {
		n, e := strconv.Atoi(f[i])
		if err == nil && (e != nil || n < -most || n > most) {
			err = fmt.Errorf("%s: %q is no whole number that fits", m.verb, f[i])
		}
		return n
	}
	switch n := len(f) - 1; {
	case m.verb == "move" && n == 2:
		m.x, m.y = num(1, 100000), num(2, 100000)
	case m.verb == "scroll" && (n == 1 || n == 2):
		m.y = num(1, 300)
		if n == 2 {
			m.x = num(2, 300)
		}
	case (m.verb == "down" || m.verb == "up") && n <= 1:
		if m.name = "left"; n == 1 {
			m.name = f[1]
		}
		if m.button = buttons[m.name]; m.button == 0 {
			err = fmt.Errorf("%s takes left, right or middle, not %q", m.verb, m.name)
		}
	case m.verb == "release" && n == 1 && f[1] == "all":
		m.name = "all"
	case (m.verb == "hold" || m.verb == "release") && n == 1:
		m.name = strings.ToLower(f[1])
		for code, mod := range modCodes {
			if modNames[m.name] == mod {
				m.key, m.name = Key{Code: code}, map[uint32]string{50: "shift", 37: "ctrl", 64: "alt", 133: "super"}[code]
				return m, nil
			}
		}
		var k []Key
		if k, err = parseKeys(m.name); err == nil {
			m.key = k[0]
			if m.key.Mods != 0 {
				err = fmt.Errorf("%s one key at a time: %s ctrl, then %s c", m.verb, m.verb, m.verb)
			}
		}
	default:
		err = fmt.Errorf("%q: move X Y, down [BUTTON], up [BUTTON], scroll LINES [SIDEWAYS], hold KEY, release KEY or all", l)
	}
	return m, err
}

// A hand is what the file input holds down.
type hand struct {
	mu    sync.Mutex
	held  []handMove
	timer *time.Timer
	wait  time.Duration
}

func (d *desk) inputFile() srv9p.Node {
	h := &hand{wait: 30 * time.Second}
	return d.written("input", func() (string, error) {
		x, y, err := d.host.Pointer()
		if err != nil {
			return "", err
		}
		h.mu.Lock()
		defer h.mu.Unlock()
		s := fmt.Sprintf("pointer=%d,%d held=", x, y)
		for i, m := range h.held {
			if i > 0 {
				s += ","
			}
			s += m.name
		}
		return s + "\n", nil
	}, func(s string) error {
		var l []handMove // all of it is right, or nothing is done
		for _, line := range strings.Split(strings.TrimSpace(s), "\n") {
			m, err := parseHand(line)
			if err != nil {
				return err
			}
			l = append(l, m)
		}
		h.mu.Lock()
		defer h.mu.Unlock()
		for _, m := range l {
			if err := d.hand(h, m); err != nil {
				h.letGo(d)
				return err
			}
		}
		return nil
	})
}

func (d *desk) hand(h *hand, m handMove) error {
	if h.timer != nil {
		h.timer.Stop()
	}
	defer func() {
		if len(h.held) > 0 {
			h.timer = time.AfterFunc(h.wait, func() {
				h.mu.Lock()
				defer h.mu.Unlock()
				h.letGo(d)
			})
		}
	}()
	if m.name == "all" {
		return h.letGo(d)
	}
	i := slices.IndexFunc(h.held, func(o handMove) bool { return o.name == m.name })
	switch m.verb {
	case "up", "release": // also when the screen is locked
		if i < 0 {
			return nil
		}
		h.held = slices.Delete(h.held, i, i+1)
	default:
		if err := d.free(); err != nil {
			return err
		}
		if m.verb == "down" || m.verb == "hold" {
			if i >= 0 {
				return nil
			}
			h.held = append(h.held, m)
		}
	}
	if m.verb == "down" {
		d.clicks.add(Win{Title: "?"}, "down, where the pointer was", "input")
	}
	return d.host.Input(m)
}

// letGo releases all, the last first.
func (h *hand) letGo(d *desk) error {
	var bad error
	for i := len(h.held) - 1; i >= 0; i-- {
		m := h.held[i]
		m.verb = map[string]string{"down": "up", "hold": "release"}[m.verb]
		bad = errors.Join(bad, d.host.Input(m))
	}
	h.held = nil
	return bad
}
