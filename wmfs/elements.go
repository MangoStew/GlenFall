package main

import (
	"cmp"
	"errors"
	"fmt"
	"log"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/MangoStew/GlenFall/internal/dbus"
)

// win/N/elements: the buttons, fields, links and so on of a window, as the
// program tells screen readers (AT-SPI, which is D-Bus on a bus of its own),
// and pressing them by name. The program does it itself: no pointer moves, and
// the window needs neither focus nor to be on the screen. What can't be
// pressed so gets a tap, a click after which the pointer is put back.

const (
	atspi  = "org.a11y.atspi."
	a11y   = "org.a11y.Bus"
	atRoot = "/org/a11y/atspi/accessible/root"
	props  = "org.freedesktop.DBus.Properties"

	maxElements = 4000
	maxReading  = 4 * time.Second
)

// Bits of AT-SPI's states.
const (
	stChecked   = 4
	stEditable  = 7
	stExpanded  = 10
	stFocusable = 11
	stFocused   = 12
	stPressed   = 20
	stSelected  = 23
	stSensitive = 24
	stShowing   = 25
	stVisible   = 30
)

type element struct {
	n              int
	owner, path    string // on the bus
	role, name     string
	state          uint64
	x, y, w, h     int // from the window's top left corner
	action         int // which of its actions is a press, or -1
	kids           []*element
	lost, ignorant bool // it didn't answer; it has no place
}

func (e *element) is(bit int) bool { return e.state>>bit&1 != 0 }

// Roles of what one presses or types into; the programs' words differ.
var control = regexp.MustCompile(`button|check ?box|switch|link|menu ?item|^menu$|entry|text ?box|^text$|password|search|spin|combo|slider|page tab|^tab$|list item|tree item|option|table cell|icon|^cell$`)

func (e *element) editable() bool { return e.is(stEditable) }

// how it would be pressed: what a reader can expect of it.
func (e *element) how() string {
	switch {
	case !e.is(stSensitive):
		return "off"
	case e.editable():
		return "focus"
	case e.action >= 0:
		return "press"
	case e.is(stShowing) && e.w > 0 && e.h > 0:
		return "tap"
	}
	return "none"
}

func (e *element) line() string {
	s := fmt.Sprintf("%d %s %q x=%d y=%d w=%d h=%d how=%s", e.n, strings.ReplaceAll(e.role, " ", "-"), e.name, e.x, e.y, e.w, e.h, e.how())
	for _, f := range []struct {
		bit  int
		word string
	}{{stFocused, "focused"}, {stChecked, "checked"}, {stPressed, "pressed"}, {stSelected, "selected"}, {stExpanded, "expanded"}} {
		if e.is(f.bit) {
			s += " " + f.word
		}
	}
	if !e.is(stShowing) {
		s += " unseen"
	}
	return s + "\n"
}

// pressAction is which of a program's actions is what a click does. Chromium
// has them without names, the click first; others have some for the clipboard.
func pressAction(names []string) int {
	for _, want := range []string{"click", "press", "activate", "toggle", "jump", "select", "open"} {
		for i, n := range names {
			if strings.EqualFold(n, want) {
				return i
			}
		}
	}
	if len(names) > 0 && names[0] == "" {
		return 0
	}
	return -1
}

func plain(s string) string {
	return strings.ToLower(strings.TrimRight(strings.Join(strings.Fields(s), " "), " .…:"))
}

// find is the one element that is meant: by its number, or by its name, whole
// or, if none is called that, a part of it. Two that fit are an error.
func find(l []*element, what string) (*element, error) {
	what = strings.TrimSpace(what)
	if n, err := strconv.Atoi(what); err == nil {
		for _, e := range l {
			if e.n == n {
				return e, nil
			}
		}
		if !slices.ContainsFunc(l, func(e *element) bool { return plain(e.name) == what }) { // a calculator's 7
			return nil, fmt.Errorf("no element has the number %d now: read elements again", n)
		}
	}
	if s, err := strconv.Unquote(what); err == nil {
		what = s
	}
	want := plain(what)
	if want == "" {
		return nil, errors.New("press which? A name or a number of those in elements")
	}
	pick := func(fits func(string) bool) (f []*element) {
		for _, e := range l {
			if fits(plain(e.name)) {
				f = append(f, e)
			}
		}
		return f
	}
	f := pick(func(s string) bool { return s == want })
	if len(f) == 0 {
		f = pick(func(s string) bool { return strings.Contains(s, want) })
	}
	if len(f) > 1 { // those that show, and work, before others
		for _, better := range []func(*element) bool{
			func(e *element) bool { return e.is(stShowing) },
			func(e *element) bool { return e.is(stSensitive) },
			func(e *element) bool { return strings.TrimSpace(e.name) == strings.TrimSpace(what) },
		} {
			if g := slices.DeleteFunc(slices.Clone(f), func(e *element) bool { return !better(e) }); len(g) > 0 {
				f = g
			}
		}
	}
	switch len(f) {
	case 1:
		return f[0], nil
	case 0:
		return nil, fmt.Errorf("nothing here is called %q: see elements", what)
	}
	// what shows first: "that one" is one that the user sees
	slices.SortStableFunc(f, func(a, b *element) int { return btoi(b.is(stShowing)) - btoi(a.is(stShowing)) })
	s := ""
	for i, e := range f {
		if i == 8 {
			s += fmt.Sprintf("and %d more\n", len(f)-i)
			break
		}
		s += e.line()
	}
	return nil, fmt.Errorf("%d are called %q: press one by its number\n%s", len(f), what, strings.TrimSpace(s))
}

// ---- the bus ----

type elements struct {
	mu   sync.Mutex
	c    *dbus.Conn
	ids  map[string]int // an element of a program keeps its number
	last int
}

// wake tells programs that somebody reads them. Chromium only looks when it
// starts, so this comes before.
func (a *elements) wake() {
	c, err := session()
	if err != nil {
		log.Printf("no elements: %v", err)
		return
	}
	defer c.Close()
	if _, err := c.Call(a11y, "/org/a11y/bus", props, "Set", "ssv", "org.a11y.Status", "IsEnabled", dbus.Variant{Sig: "b", V: true}); err != nil {
		log.Printf("no elements: at-spi2-core is missing? %v", err)
	}
}

func dialled(addr string) (*dbus.Conn, error) {
	c, err := dbus.DialConn(addr, func(*dbus.Msg) {})
	if err == nil {
		go c.Run()
	}
	return c, err
}

func session() (*dbus.Conn, error) {
	addr := dbus.Session()
	if addr == "" {
		return nil, errors.New("there is no D-Bus session")
	}
	return dialled(addr)
}

func str(v []any, err error) (string, error) {
	if err != nil {
		return "", err
	}
	if len(v) > 0 {
		if x, ok := v[0].(dbus.Variant); ok {
			v = []any{x.V}
		}
		if s, ok := v[0].(string); ok {
			return s, nil
		}
	}
	return "", errors.New("AT-SPI: no text where one should be")
}

// bus is that of AT-SPI, whose address the session's has.
func (a *elements) bus() (*dbus.Conn, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.c != nil {
		if _, err := a.c.Call(dbus.Name, dbus.Path, dbus.Name, "GetId", ""); err == nil {
			return a.c, nil
		}
		a.c.Close()
		a.c = nil
	}
	s, err := session()
	if err != nil {
		return nil, err
	}
	defer s.Close()
	addr, err := str(s.Call(a11y, "/org/a11y/bus", a11y, "GetAddress", ""))
	if err != nil {
		return nil, fmt.Errorf("no program tells its elements here (at-spi2-core): %w", err)
	}
	a.c, err = dialled(dbus.Socket(addr))
	return a.c, err
}

type ref struct{ owner, path string }

func refs(v []any, err error) (l []ref) {
	if err != nil || len(v) == 0 {
		return nil
	}
	all, _ := v[0].([]any)
	for _, r := range all {
		if p, _ := r.([]any); len(p) == 2 {
			o, _ := p[0].(string)
			s, _ := p[1].(string)
			if o != "" && s != "" && !strings.HasSuffix(s, "/null") {
				l = append(l, ref{o, s})
			}
		}
	}
	return l
}

// A reading goes through a program's elements, many at once.
type reading struct {
	c    *dbus.Conn
	slot chan bool
	end  time.Time

	most  int  // elements
	words bool // only what is written there: no places, no actions

	mu    sync.Mutex
	count int
	more  bool // there was no time or room for all
}

func (r *reading) call(e *element, iface, method, sig string, args ...any) ([]any, error) {
	r.slot <- true
	defer func() { <-r.slot }()
	return r.c.Call(e.owner, e.path, iface, method, sig, args...)
}

func (r *reading) room() bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.count++
	if r.count > r.most || time.Now().After(r.end) {
		r.more = true
	}
	return !r.more
}

// look reads what an element is, and if deep all that is in it.
func (r *reading) look(at ref, deep int) *element {
	e := &element{owner: at.owner, path: at.path, action: -1}
	if !r.room() {
		e.lost = true
		return e
	}
	var kids []ref
	var wg sync.WaitGroup
	wg.Go(func() {
		v, err := r.call(e, atspi+"Accessible", "GetState", "")
		if err != nil {
			e.lost = true
			return
		}
		if l, _ := v[0].([]any); len(l) == 2 {
			lo, _ := l[0].(uint32)
			hi, _ := l[1].(uint32)
			e.state = uint64(hi)<<32 | uint64(lo)
		}
	})
	wg.Go(func() { e.role, _ = str(r.call(e, atspi+"Accessible", "GetRoleName", "")) })
	wg.Go(func() { e.name, _ = str(r.call(e, props, "Get", "ss", atspi+"Accessible", "Name")) })
	wg.Go(func() { kids = refs(r.call(e, atspi+"Accessible", "GetChildren", "")) })
	wg.Go(func() {
		if r.words {
			return
		}
		v, err := r.call(e, atspi+"Component", "GetExtents", "u", uint32(1)) // from the window's corner
		if p, _ := first(v).([]any); err == nil && len(p) == 4 {
			for i, to := range []*int{&e.x, &e.y, &e.w, &e.h} {
				n, _ := p[i].(int32)
				*to = int(n)
			}
		} else {
			e.ignorant = true
		}
	})
	wg.Wait()
	if deep <= 0 || e.lost || !e.is(stVisible) {
		return e
	}
	if control.MatchString(e.role) && !r.words {
		wg.Go(func() {
			v, err := r.call(e, atspi+"Action", "GetActions", "")
			l, _ := first(v).([]any)
			if err != nil {
				return
			}
			names := []string{}
			for _, a := range l {
				p, _ := a.([]any)
				s, _ := first(p).(string)
				names = append(names, s)
			}
			e.action = pressAction(names)
		})
		if e.name == "" {
			wg.Go(func() { e.name = r.otherName(e) })
		}
	}
	e.kids = make([]*element, len(kids))
	for i, k := range kids {
		wg.Go(func() { e.kids[i] = r.look(k, deep-1) })
	}
	wg.Wait()
	return e
}

func first(v []any) any {
	if len(v) == 0 {
		return nil
	}
	return v[0]
}

// otherName is for a field without a name: what it is described as, or shows
// while it is empty.
func (r *reading) otherName(e *element) string {
	if s, _ := str(r.call(e, props, "Get", "ss", atspi+"Accessible", "Description")); s != "" {
		return s
	}
	v, err := r.call(e, atspi+"Accessible", "GetAttributes", "")
	if err != nil {
		return ""
	}
	l, _ := first(v).([]any)
	for _, a := range l {
		if p, _ := a.([]any); len(p) == 2 && (p[0] == "placeholder-text" || p[0] == "placeholder") {
			s, _ := p[1].(string)
			return s
		}
	}
	return ""
}

var errNoElements = errors.New("this program doesn't tell its elements: use pictures and ctl's tap X Y, or type. (Terminals: text. Chromium and Brave: started with --force-renderer-accessibility, after wmfs)")

// of is what is in a window: its controls, from top to bottom as the program
// has them, and if those are all.
func (a *elements) of(w Win) (l []*element, more bool, err error) {
	r := &reading{most: maxElements, end: time.Now().Add(maxReading)}
	top, err := a.tree(w, r)
	if err != nil {
		return nil, false, err
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.ids == nil {
		a.ids = map[string]int{}
	}
	any := false
	var walk func(e *element, in *element)
	walk = func(e *element, in *element) {
		if e.lost || !e.is(stVisible) {
			return
		}
		any = any || e != top && e.role != ""
		// a button's own label isn't another thing to press
		if e != top && control.MatchString(e.role) && (e.action >= 0 || e.editable() || e.is(stFocusable) || e.name != "") && (in == nil || in.name != e.name || e.is(stFocusable)) {
			id := w.Key + " " + e.owner + e.path
			if a.ids[id] == 0 {
				a.last++
				a.ids[id] = a.last
			}
			e.n = a.ids[id]
			l = append(l, e)
			in = e
		}
		for _, k := range e.kids {
			walk(k, in)
		}
	}
	walk(top, nil)
	if !any {
		return nil, false, errNoElements
	}
	return l, r.more, nil
}

// tree is all that is in a window, as r wants it.
func (a *elements) tree(w Win, r *reading) (*element, error) {
	c, err := a.bus()
	if err != nil {
		return nil, err
	}
	r.c, r.slot = c, make(chan bool, 64)
	var mu sync.Mutex
	var wg sync.WaitGroup
	var frames []*element
	_, run := box(w.Pid)
	for _, app := range refs(c.Call(atspi+"Registry", atRoot, atspi+"Accessible", "GetChildren", "")) {
		wg.Go(func() {
			v, err := c.Call(dbus.Name, dbus.Path, dbus.Name, "GetConnectionUnixProcessID", "s", app.owner)
			pid, _ := first(v).(uint32)
			if err != nil {
				return
			}
			if int(pid) != w.Pid { // a Flatpak is on this bus by a helper
				if run == "" {
					return
				}
				if _, r := box(int(pid)); r != run {
					return
				}
			}
			for _, k := range refs(c.Call(app.owner, app.path, atspi+"Accessible", "GetChildren", "")) {
				f := (&reading{c: r.c, slot: r.slot, most: 1, end: r.end}).look(k, 0)
				mu.Lock()
				frames = append(frames, f)
				mu.Unlock()
			}
		})
	}
	wg.Wait()
	f, err := frameOf(frames, w)
	if err != nil {
		return nil, err
	}
	return r.look(ref{f.owner, f.path}, 60), nil
}

// frameOf is which of a program's windows is this one, if that is certain.
func frameOf(frames []*element, w Win) (*element, error) {
	frames = slices.DeleteFunc(frames, func(f *element) bool { return f.lost || !f.is(stVisible) && !f.is(stShowing) })
	if len(frames) == 0 {
		return nil, errNoElements
	}
	for _, same := range []func(*element) bool{
		func(f *element) bool { return f.name == w.Title },
		func(f *element) bool { return f.w == w.W && f.h == w.H },
	} {
		if len(frames) == 1 {
			break
		}
		if g := slices.DeleteFunc(slices.Clone(frames), func(f *element) bool { return !same(f) }); len(g) > 0 {
			frames = g
		}
	}
	if len(frames) > 1 {
		return nil, errors.New("this program has windows that can't be told apart, of the same title and size: use a picture and tap")
	}
	return frames[0], nil
}

func (d *desk) listElements(w Win) (string, error) {
	l, more, err := d.elem.of(w)
	if err != nil {
		return "", err
	}
	var b strings.Builder
	for _, e := range l {
		b.WriteString(e.line())
	}
	if more {
		b.WriteString("... there are more: too many, or the program is slow\n")
	}
	return b.String(), nil
}

// press does one line: press NAME, or press NUMBER.
func (d *desk) press(w Win, m string) error {
	verb, what, _ := strings.Cut(strings.TrimSpace(m), " ")
	if verb != "press" {
		return fmt.Errorf("%q: only press NAME, or press NUMBER", cmp.Or(verb, m))
	}
	if err := d.free(); err != nil {
		return err
	}
	l, _, err := d.elem.of(w)
	if err != nil {
		return err
	}
	e, err := find(l, what)
	if err != nil {
		return err
	}
	c, err := d.elem.bus()
	if err != nil {
		return err
	}
	// A click goes to whatever is at that place by then: only if the program
	// didn't take the press, and what is meant is still there.
	tap := func(why error) error {
		if !refused(why) {
			return fmt.Errorf("%q: %v. It changed or went away meanwhile, perhaps as it was pressed: not clicked. Read elements again", e.name, why)
		}
		if w.Background && !w.Visible {
			return fmt.Errorf("%q can't be pressed by the program (%v), and a click would show the background to the user: not clicked", e.name, why)
		}
		if ws, err := d.host.Windows(); err != nil {
			return err
		} else if i := slices.IndexFunc(ws, func(o Win) bool { return o.Key == w.Key }); i < 0 {
			return errors.New("the window is gone")
		} else {
			w = ws[i]
		}
		now, _, err := d.elem.of(w)
		if err != nil {
			return err
		}
		i := slices.IndexFunc(now, func(o *element) bool { return o.owner == e.owner && o.path == e.path && o.name == e.name })
		if i < 0 {
			return fmt.Errorf("%q isn't there any more: not clicked. Read elements again", e.name)
		}
		e = now[i]
		x, y := e.x+e.w/2, e.y+e.h/2
		if !e.is(stShowing) || e.ignorant || e.w <= 0 || e.h <= 0 || x < 0 || y < 0 || x >= w.W || y >= w.H {
			return fmt.Errorf("%q can't be pressed by the program (%v), nor clicked, as it doesn't show: scroll there first", e.name, why)
		}
		d.clicks.add(w, fmt.Sprintf("tap %d %d", x, y), fmt.Sprintf("press %q: %v", e.name, why))
		return d.host.Do(w, "tap", []int{x, y}, "")
	}
	// yes asks for it. An answer that takes long is a dialog that the program
	// waits for: the press came through, and again would be twice.
	yes := func(iface, method, sig string, args ...any) error {
		done := make(chan error, 1)
		go func() {
			v, err := c.Call(e.owner, e.path, atspi+iface, method, sig, args...)
			if ok, _ := first(v).(bool); err == nil && !ok {
				err = errSaidNo
			}
			done <- err
		}()
		select {
		case err := <-done:
			return err
		case <-time.After(time.Second):
			return nil
		}
	}
	switch e.how() {
	case "off":
		return fmt.Errorf("%q is off: the program doesn't take a press on it now", e.name)
	case "focus": // to press Return in a field would send the form
		if err := yes("Component", "GrabFocus", ""); err != nil {
			return tap(err)
		}
		return nil
	case "press":
		if err := yes("Action", "DoAction", "i", int32(e.action)); err != nil {
			return tap(err)
		}
		return nil
	}
	return tap(errNoAction)
}

var errSaidNo, errNoAction = errors.New("it said no"), errors.New("it has no such action")

// refused is whether a program surely did nothing: it said so, or doesn't know
// the question. After any other error the press may have come through.
func refused(err error) bool {
	if errors.Is(err, errSaidNo) || errors.Is(err, errNoAction) {
		return true
	}
	for _, s := range []string{"UnknownMethod", "UnknownInterface", "NotSupported"} {
		if strings.HasSuffix(err.Error(), "."+s) {
			return true
		}
	}
	return false
}
