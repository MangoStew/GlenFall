package main

import "testing"

func TestTelling(t *testing.T) {
	const f = " --force-renderer-accessibility"
	for in, want := range map[string]string{
		"brave":                             "brave" + f,
		"brave-origin https://a.b":          "brave-origin" + f + " https://a.b",
		"/usr/bin/chromium --new-window x":  "/usr/bin/chromium" + f + " --new-window x",
		"exec setsid google-chrome-stable":  "exec setsid google-chrome-stable" + f,
		"flatpak run com.brave.Browser a.b": "flatpak run com.brave.Browser" + f + " a.b",
		"/usr/bin/flatpak run --branch=stable --user com.google.Chrome": "/usr/bin/flatpak run --branch=stable --user com.google.Chrome" + f,
		"flatpak run org.mozilla.firefox":                               "flatpak run org.mozilla.firefox",
		"firefox a.b":                                                   "firefox a.b",
		"echo brave":                                                    "echo brave",
		"braveheart.sh":                                                 "braveheart.sh",
		"chromium --force-renderer-accessibility":                       "chromium --force-renderer-accessibility",
		"omarchy-launch-webapp https://a.b":                             "omarchy-launch-webapp https://a.b",
	} {
		if got := telling(in); got != want {
			t.Errorf("%q: %q, not %q", in, got, want)
		}
	}
	if got := telling("omarchy-launch-browser --new-window \"a\""); got == "omarchy-launch-browser --new-window \"a\"" {
		t.Error("omarchy-launch-browser is as it was")
	}
}

func TestUntold(t *testing.T) {
	for in, want := range map[string]bool{
		"/usr/lib/chromium/chromium\x00--a\x00":                         true,
		"/opt/brave-bin/brave\x00--force-renderer-accessibility\x00":    false,
		"/opt/brave-bin/brave --foo --force-renderer-accessibility\x00": false,
		"/usr/bin/foot\x00-a\x00chromium\x00":                           false,
		"/usr/lib/firefox/firefox\x00":                                  false,
	} {
		if got := untold([]byte(in)); got != want {
			t.Errorf("%q: %v", in, got)
		}
	}
	got := again([]string{"/o/brave"}, []byte("/o/brave\x00--x=a b\x00--new-window\x00https://a.b\x00"))
	if want := "'/o/brave' '--x=a b' --force-renderer-accessibility --restore-last-session"; got != want {
		t.Errorf("%q, not %q", got, want)
	}
	got = again([]string{"/o/chromium"}, []byte("/o/chromium --no-first-run --user-data-dir=/a b --x https://a.b file:///c --y=z\x00"))
	if want := "'/o/chromium' '--no-first-run' '--user-data-dir=/a b' '--x' '--y=z' --force-renderer-accessibility --restore-last-session"; got != want {
		t.Errorf("%q, not %q", got, want)
	}
}

func TestBox(t *testing.T) {
	app, run := boxOf("[Application]\nname=com.brave.Browser\nruntime=r\n\n[Instance]\ninstance-id=31\n[X]\nname=other\n")
	if app != "com.brave.Browser" || run != "31" {
		t.Error(app, run)
	}
}
