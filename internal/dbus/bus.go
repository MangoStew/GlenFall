// Package dbus is as much of D-Bus as our programs need: calls, answers and
// signals, with values of any type, on this machine.
package dbus

import (
	"bytes"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"
	"syscall"
	"time"
)

// The bus's own name and object.
const (
	Name = "org.freedesktop.DBus"
	Path = "/org/freedesktop/DBus"
)

const maxMsg = 1 << 24 // a tray icon in its sizes is a megabyte

// A Bus is a connection to a D-Bus daemon.
type Bus struct {
	C      *net.UnixConn
	in     []byte // read, not yet used
	fds    []int
	Serial uint32

	// Call keeps the last message for which Keep is true in Early, if one
	// comes while it waits.
	Keep  func(*Msg) bool
	Early *Msg
}

// Kinds of message.
const (
	Call   = 1
	Return = 2
	Error  = 3
	Signal = 4
)

type Msg struct {
	Kind, Flags  byte
	Serial, Re   uint32
	Iface, Name  string
	Path, Sender string
	ErrName, Sig string
	nfd          uint32
	Body         []byte
	FD           int // the first that came with it, or -1
}

func (m *Msg) CloseFD() {
	if m.FD >= 0 {
		syscall.Close(m.FD)
	}
	m.FD = -1
}

// Dial connects to the bus whose socket path is; @ begins an abstract one.
func Dial(path string) (*Bus, error) {
	c, err := net.DialUnix("unix", nil, &net.UnixAddr{Name: path, Net: "unix"})
	if err != nil {
		return nil, err
	}
	b := &Bus{C: c}
	if err := b.hello(); err != nil {
		c.Close()
		return nil, err
	}
	return b, nil
}

func (b *Bus) hello() error {
	b.C.SetDeadline(time.Now().Add(10 * time.Second))
	defer b.C.SetDeadline(time.Time{})
	uid := hex.EncodeToString([]byte(strconv.Itoa(os.Getuid())))
	for _, s := range []struct{ say, want string }{
		{"\x00AUTH EXTERNAL " + uid, "OK "},
		{"NEGOTIATE_UNIX_FD", "AGREE_UNIX_FD"},
	} {
		if _, err := io.WriteString(b.C, s.say+"\r\n"); err != nil {
			return err
		}
		l, err := b.line()
		if err != nil {
			return err
		}
		if !strings.HasPrefix(l, s.want) {
			return fmt.Errorf("D-Bus: %q", l)
		}
	}
	if _, err := io.WriteString(b.C, "BEGIN\r\n"); err != nil {
		return err
	}
	_, err := b.Call(Name, Path, Name, "Hello")
	return err
}

func (b *Bus) line() (string, error) {
	for {
		if l, rest, ok := bytes.Cut(b.in, []byte("\r\n")); ok {
			b.in = bytes.Clone(rest)
			return string(l), nil
		}
		if len(b.in) > 1000 {
			return "", errors.New("D-Bus: a line without an end")
		}
		if err := b.fill(); err != nil {
			return "", err
		}
	}
}

func (b *Bus) fill() error {
	p, oob := make([]byte, 4096), make([]byte, 256)
	n, on, _, _, err := b.C.ReadMsgUnix(p, oob) // it makes the fds close-on-exec
	if on > 0 {
		cs, _ := syscall.ParseSocketControlMessage(oob[:on])
		for _, c := range cs {
			f, _ := syscall.ParseUnixRights(&c)
			b.fds = append(b.fds, f...)
		}
	}
	if n > 0 { // -1 if we closed it meanwhile
		b.in = append(b.in, p[:n]...)
		return nil
	}
	if err == nil {
		err = io.EOF
	}
	return err
}

// Call calls a method whose arguments are strings, and waits for the answer.
func (b *Bus) Call(dest, path, iface, method string, args ...string) (*Msg, error) {
	b.C.SetDeadline(time.Now().Add(30 * time.Second))
	defer b.C.SetDeadline(time.Time{})
	var body []byte
	for _, a := range args {
		body = putString(body, a)
	}
	n, err := b.Send(Call, body, map[byte]Field{
		1: {'o', path}, 2: {'s', iface}, 3: {'s', method}, 6: {'s', dest},
		8: {'g', strings.Repeat("s", len(args))}})
	if err != nil {
		return nil, err
	}
	for {
		m, err := b.Read()
		if err != nil {
			return nil, err
		}
		switch {
		case m.Kind == Return && m.Re == n:
			return m, nil
		case m.Kind == Error && m.Re == n:
			m.CloseFD()
			return nil, fmt.Errorf("%s: %s", method, m.ErrName)
		case b.Keep != nil && b.Keep(m):
			b.Early = m
		default:
			m.CloseFD()
		}
	}
}

// A Field is one of a message's header.
type Field struct {
	Sig byte // o, s, g or u
	V   any
}

// Send sends a message, little-endian.
func (b *Bus) Send(kind byte, body []byte, fields map[byte]Field) (uint32, error) {
	b.Serial++
	le := binary.LittleEndian
	h := []byte{'l', kind, 0, 1}
	h = le.AppendUint32(h, uint32(len(body)))
	h = le.AppendUint32(h, b.Serial)
	h = le.AppendUint32(h, 0) // the fields' length, below
	for code := byte(1); code < 10; code++ {
		f, ok := fields[code]
		if !ok || f.V == "" {
			continue
		}
		h = append(pad(h, 8), code, 1, f.Sig, 0)
		switch v := f.V.(type) {
		case uint32:
			h = le.AppendUint32(pad(h, 4), v)
		case string:
			if f.Sig == 'g' {
				h = append(append(append(h, byte(len(v))), v...), 0)
			} else {
				h = putString(h, v)
			}
		}
	}
	le.PutUint32(h[12:], uint32(len(h)-16))
	_, err := b.C.Write(append(pad(h, 8), body...))
	return b.Serial, err
}

func pad(b []byte, n int) []byte {
	for len(b)%n != 0 {
		b = append(b, 0)
	}
	return b
}

func putString(b []byte, s string) []byte {
	b = binary.LittleEndian.AppendUint32(pad(b, 4), uint32(len(s)))
	return append(append(b, s...), 0)
}

var errBad = errors.New("D-Bus: bad message")

// Read waits for the next message.
func (b *Bus) Read() (*Msg, error) {
	le := binary.LittleEndian
	need := func(n int) error {
		for len(b.in) < n {
			if err := b.fill(); err != nil {
				return err
			}
		}
		return nil
	}
	if err := need(16); err != nil {
		return nil, err
	}
	// the daemon passes messages on in the sender's byte order, and this
	// machine's programs all have the same
	if b.in[0] != 'l' {
		return nil, errors.New("D-Bus: a big-endian message")
	}
	nb, nf := int64(le.Uint32(b.in[4:])), int64(le.Uint32(b.in[12:]))
	if nb > maxMsg || nf > maxMsg {
		return nil, errBad
	}
	start := int(16+nf+7) &^ 7
	if err := need(start + int(nb)); err != nil {
		return nil, err
	}
	m := &Msg{Kind: b.in[1], Flags: b.in[2], Serial: le.Uint32(b.in[8:]), FD: -1, Body: bytes.Clone(b.in[start : start+int(nb)])}
	h := bytes.Clone(b.in[:16+nf])
	b.in = bytes.Clone(b.in[start+int(nb):])
	if err := m.fields(h); err != nil {
		return nil, err
	}
	n := min(int(m.nfd), len(b.fds))
	for i, fd := range b.fds[:n] {
		if i == 0 {
			m.FD = fd
		} else {
			syscall.Close(fd)
		}
	}
	b.fds = b.fds[n:]
	return m, nil
}

// fields reads the header fields in h, which begin at 16.
func (m *Msg) fields(h []byte) error {
	le := binary.LittleEndian
	for i := 16; ; {
		if i = (i + 7) &^ 7; i >= len(h) {
			return nil
		}
		if i+4 > len(h) || h[i+1] != 1 {
			return errBad
		}
		code, sig := h[i], h[i+2]
		i += 4
		switch sig {
		case 'u':
			if i+4 > len(h) {
				return errBad
			}
			switch v := le.Uint32(h[i:]); code {
			case 5:
				m.Re = v
			case 9:
				m.nfd = v
			}
			i += 4
		case 's', 'o', 'g':
			n := 0
			if sig == 'g' {
				if i >= len(h) {
					return errBad
				}
				n = int(h[i])
				i++
			} else {
				if i+4 > len(h) || le.Uint32(h[i:]) > maxMsg {
					return errBad
				}
				n = int(le.Uint32(h[i:]))
				i += 4
			}
			if i+n+1 > len(h) {
				return errBad
			}
			v := string(h[i : i+n])
			i += n + 1
			switch code {
			case 1:
				m.Path = v
			case 2:
				m.Iface = v
			case 3:
				m.Name = v
			case 4:
				m.ErrName = v
			case 7:
				m.Sender = v
			case 8:
				m.Sig = v
			}
		default:
			return errBad
		}
	}
}
