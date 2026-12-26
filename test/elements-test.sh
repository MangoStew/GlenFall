#!/bin/bash
# win/N/elements and tap, on a desktop without a screen, with programs of GTK 3
# and 4, Qt 6 and Chromium: those that are here (python-gobject, qml6, brave).
#	test/elements-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); export HD=${HD:-/tmp/hdel}
bash "$here/headless.sh" >/tmp/hdel.log 2>&1 & hd=$!
trap 'kill $hd 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" /tmp/hdel.log' EXIT
export P9SRV=$HD/srv
until_() { local i; for i in $(seq 80); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $what"; else echo "FAIL $what"; [ -z "${out-}" ] || echo "$out" | head -n 12 | cut -c1-200; fi; }
not() { ! "$@"; }
id() { p9msg -r windows | sed -n "s/^id=\([0-9]*\) .*title=\"$1.*/\1/p" | tail -n 1; }
el() { p9msg -r win/$1/elements; }
# where the pointer is, and which window has the focus
rest() { p9msg -r input; p9msg -r windows | sed -n 's/^\(id=[0-9]*\) .*focused=yes.*/\1/p'; }
got() { until_ grep -qx -- "$2" "$HD/home/$1"; }
press() { p9msg -w win/$1/elements "press $2"; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat /tmp/hdel.log; exit 1; }
cp "$here"/testdata/* "$HD/home/"
have=
python3 -c 'import gi; gi.require_version("Gtk", "3.0")' 2>/dev/null && { have="$have 3 4"; for v in 3 4; do p9msg -w new "python3 $HD/home/gtk.py $v.0 $HD/home/gtk$v"; done; }
command -v qml6 >/dev/null && { have="$have Qt"; p9msg -w new "sh -c 'QT_FORCE_STDERR_LOGGING=1 exec qml6 $HD/home/qt.qml 2>$HD/home/qt'"; }
command -v brave >/dev/null && { have="$have brave"; p9msg -w new "brave --no-sandbox --no-first-run --password-store=basic --force-renderer-accessibility file://$HD/home/page.html"; }
echo "with:$have"
for v in 3 4; do case $have in *" $v"*) ;; *) continue;; esac
	until_ grep -q "GTK $v" <(sleep 1; p9msg -r windows); w=$(id "Test GTK $v"); until_ sh -c "p9msg -r win/$w/elements | grep -q Wrap"
done
case $have in *brave*) until_ sh -c 'p9msg -r windows | grep -q "Test page"';; esac
p9msg run true >/dev/null; p9msg -w input 'move 1200 700'; term=$(id omarchy); term=${term:-$(p9msg -r windows | sed -n 's/^id=\([0-9]*\) .*app="foot".*/\1/p')}
p9msg -w win/$term/ctl focus; sleep 0.2; at=$(rest)
still() { [ "$(rest)" = "$at" ]; }
for v in 3 4; do case $have in *" $v"*) ;; *) continue;; esac
	w=$(id "Test GTK $v") f=gtk$v out=$(el "$(id "Test GTK $v")")
	ok "GTK $v: lists its buttons" grep -q ' "Save as…" .*how=press' <<<"$out"
	ok "GTK $v: and which is off" grep -q ' "Off" .*how=off' <<<"$out"
	press $w save; ok "GTK $v: pressed" got $f save
	ok "GTK $v: pointer and focus as they were" still
	p9msg -w win/$w/ctl hide; press $w 'Save as'; ok "GTK $v: pressed in a hidden window" got $f saveas; p9msg -w win/$w/ctl show; p9msg -w win/$term/ctl focus; sleep 0.2
	out=$(press $w Delete 2>&1); ok "GTK $v: two of a name: not pressed" grep -q '2 are called' <<<"$out"
	n=$(el $w | sed -n 's/^\([0-9]*\) .*"Delete".*/\1/p' | tail -n 1); press $w "$n"; ok "GTK $v: the second by its number" got $f 'delete 1'
	out=$(press $w off 2>&1); ok "GTK $v: one that is off: an error" grep -q 'is off' <<<"$out"
	at=$(rest); press $w wrap; ok "GTK $v: a check box" got $f 'wrap True'; sleep 0.2; ok "GTK $v: pointer and focus as they were" still
	out=$(el $w); ok "GTK $v: it is checked now" grep -q ' "Wrap lines" .* checked' <<<"$out"
	out=$(press $w 'your name' 2>&1); ok "GTK $v: a field" test -z "$out"; p9msg -w win/$w/type 'Ada'; ok "GTK $v: what is typed then goes into it" got $f 'name Ada'
done
case $have in *" 4"*)
	w=$(id 'Test GTK 4'); p9msg -w win/$w/ctl 'place 700 300 300 330'; p9msg -w win/$term/ctl focus; p9msg -w input 'move 40 640'; sleep 0.3; at=$(rest); p9msg -w win/$w/ctl 'tap 60 260'
	ok "tap: a click where nothing has a name" until_ grep -q '^canvas ' $HD/home/gtk4; sleep 0.2; ok "tap: pointer and focus as they were" still;; esac
case $have in *Qt*)
	w=$(id 'Test Qt') out=$(el "$(id 'Test Qt')"); ok "Qt: lists its buttons" grep -q '"Save"' <<<"$out"; at=$(rest)
	press $w save; ok "Qt: pressed" until_ grep -q save $HD/home/qt; press $w wrap; ok "Qt: a check box" until_ grep -q 'wrap true' $HD/home/qt; ok "Qt: pointer and focus as they were" still;; esac
case $have in *brave*)
	w=$(id 'Test page'); until_ sh -c "p9msg -r win/$w/elements | grep -q 'Far down'"; s=$(date +%s%N); out=$(el $w); echo "brave: $(wc -l <<<"$out") elements in $((($(date +%s%N) - s) / 1000000)) ms"
	ok "Brave: lists the page's" grep -q 'link "More about it"' <<<"$out"; ok "Brave: and what is off" grep -q '"Off" .*how=off' <<<"$out"; at=$(rest)
	title() { p9msg -r win/$w/info | grep -q "title=\"$1"; }
	press $w '"Save"'; ok "Brave: pressed" until_ title saved; press $w 'more about'; ok "Brave: a link" until_ title linked
	press $w 'far down'; ok "Brave: one that is scrolled away" until_ title bottom; ok "Brave: pointer and focus as they were" still
	p9msg -w win/$w/ctl hide; press $w '"Save"'; ok "Brave: pressed in a hidden window" until_ title saved;; esac
echo "$((SECONDS)) s"; b() { out=$(printf '%s\n' "$@" | bash "$here/../scripts/batch" 2>&1); }
case $have in *" 4"*) # the same by batch, as agents do it
	w=$(id 'Test GTK 4'); : >$HD/home/gtk4; at=$(rest)
	b "press $w Save" "press $w Wrap lines"; ok "batch: press" got gtk4 save; ok "batch: a box" got gtk4 'wrap False'; out="before: $at
after: $(rest)"; ok "batch: pointer and focus as they were" still
	b "elements $w del"; ok "batch: elements" grep -q 'button "Delete"' <<<"$out"
	b "tap $w 60 260"; ok "batch: tap" until_ grep -q canvas $HD/home/gtk4; b "press $w Quit"; ok "batch: a name that isn't there" grep -q 'nothing here is called' <<<"$out"
	out=$(bash "$here/../scripts/look" -w "$w" 2>&1); ok "look: tells what can be pressed" grep -q 'button "Save as' <<<"$out";; esac
case $have in *brave*) w=$(id 'saved'); b "follow $w More about it"; ok "batch: follow, by name" title linked;; esac
case $have in *" 4"*) # from another workspace, and back to it
	w=$(id 'Test GTK 4'); p9msg -w win/$w/ctl 'workspace 7'; p9msg -w win/$term/ctl focus; p9msg -w input 'move 50 600'; sleep 0.3; at=$(rest); : >$HD/home/gtk4
	press $w wrap; ok "a tap on another workspace" until_ grep -q wrap $HD/home/gtk4; sleep 0.2; out="$at / $(rest)"; ok "and back: pointer and focus" still
	ok "and back: the workspace" sh -c "p9msg -r win/$term/info | grep -q visible=yes";; esac
out=$(el $term 2>&1); ok "a terminal: says what to do instead" grep -q 'tell its elements' <<<"$out"
