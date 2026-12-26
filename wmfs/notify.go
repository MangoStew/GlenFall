package main

// Messages to the user as the desktop's notifications. A click on one that is
// about a window shows that window: so what waits in the background can ask.

import (
	"errors"
	"strings"
	"sync"

	"github.com/MangoStew/GlenFall/internal/dbus"
)

const (
	notes     = "org.freedesktop.Notifications"
	notesPath = "/org/freedesktop/Notifications"
)

type notices struct {
	mu    sync.Mutex
	c     *dbus.Conn
	about map[uint32]string // a notice -> the key of the window it shows
	of    map[string]uint32 // and back
}

func (n *notices) bus(clicked func(key string)) (*dbus.Conn, error) { // with mu held
	if n.c != nil {
		if _, err := n.c.Call(dbus.Name, dbus.Path, dbus.Name, "GetId", ""); err == nil {
			return n.c, nil
		}
		n.c.Close()
	}
	n.c, n.about, n.of = nil, map[uint32]string{}, map[string]uint32{}
	addr := dbus.Session()
	if addr == "" {
		return nil, errors.New("there is no D-Bus session")
	}
	c, err := dbus.DialConn(addr, func(m *dbus.Msg) {
		if m.Iface != notes || m.Name != "ActionInvoked" && m.Name != "NotificationClosed" {
			return
		}
		v, err := m.Values()
		id, ok := first(v).(uint32)
		if err != nil || !ok {
			return
		}
		go func() { // not here: it may wait for this bus
			n.mu.Lock()
			key, ours := n.about[id]
			if m.Name == "NotificationClosed" && ours {
				delete(n.about, id)
				if n.of[key] == id {
					delete(n.of, key)
				}
			}
			n.mu.Unlock()
			if ours && m.Name == "ActionInvoked" {
				clicked(key)
			}
		}()
	})
	if err != nil {
		return nil, err
	}
	go c.Run()
	if _, err := c.Call(dbus.Name, dbus.Path, dbus.Name, "AddMatch", "s", "type='signal',interface='"+notes+"'"); err != nil {
		c.Close()
		return nil, err
	}
	n.c = c
	return c, nil
}

var marks = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;")

// notify shows text, its first line as the title if there are more. About a
// window it stays till it is clicked, or taken back.
func (d *desk) notify(text string, w *Win, stays bool) error {
	text = strings.TrimSpace(text)
	if text == "" {
		return errors.New("no text")
	}
	title, body, more := strings.Cut(text, "\n")
	if !more {
		title, body = "Claude", text
	}
	n := &d.notes
	n.mu.Lock()
	defer n.mu.Unlock()
	c, err := n.bus(d.clicked)
	if err != nil {
		return err
	}
	actions, urgency, old := []any{}, byte(1), uint32(0)
	if w != nil {
		actions, old = []any{"default", "Show it"}, n.of[w.Key]
	}
	if stays {
		urgency = 2
	}
	hints := []any{[]any{"urgency", dbus.Variant{Sig: "y", V: urgency}}}
	v, err := c.Call(notes, notesPath, notes, "Notify", "susssasa{sv}i", "Claude", old, "", title, marks.Replace(body), actions, hints, int32(-1))
	if err != nil {
		return err
	}
	if id, ok := first(v).(uint32); ok && w != nil {
		n.about[id], n.of[w.Key] = w.Key, id
	}
	return nil
}

func (d *desk) unnotify(w Win) error {
	n := &d.notes
	n.mu.Lock()
	defer n.mu.Unlock()
	id, ok := n.of[w.Key]
	if !ok || n.c == nil {
		return nil
	}
	_, err := n.c.Call(notes, notesPath, notes, "CloseNotification", "u", id)
	return err
}

func (d *desk) clicked(key string) {
	l, err := d.host.Windows()
	for _, w := range l {
		if w.Key == key {
			err = d.host.Do(w, "focus", nil, "")
		}
	}
	d.did("notify", err)
}
