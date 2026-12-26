package dbus

import (
	"reflect"
	"strings"
	"testing"
)

func TestValues(t *testing.T) {
	vals := []any{byte(7), true, int32(-3), "a", []any{"x", "yz"}, []any{[]any{"k", Variant{"(is)", []any{int32(1), "b"}}}}, []any{}, "g"}
	sig := "ybisasa{sv}a(ii)s"
	b, err := Put(nil, sig, vals...)
	if err != nil {
		t.Fatal(err)
	}
	got, err := (&reader{b: b}).get(sig)
	if err != nil || !reflect.DeepEqual(got, vals) {
		t.Errorf("%v %v", got, err)
	}
	for n := range b { // cut short, or wrong anywhere: an error or a value, no panic
		if _, err := (&reader{b: b[:n]}).get(sig); err == nil {
			t.Error("taken, cut at", n)
		}
		for _, x := range []byte{0, 1, 0x7F, 0xFF} {
			w := append([]byte(nil), b...)
			w[n] = x
			(&reader{b: w}).get(sig)
		}
	}
	for _, s := range []string{"a", "(", "a{", "z", ")", strings.Repeat("a", 200) + "y"} {
		if _, err := (&reader{b: make([]byte, 64)}).get(s); err == nil && s[0] != 'a' {
			t.Error("taken:", s)
		}
	}
	if _, err := (&reader{b: make([]byte, 1<<16)}).get("aaaaay"); err != nil {
		t.Error(err)
	}
}
