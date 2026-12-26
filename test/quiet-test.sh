#!/bin/bash
# A browser on another workspace, used by batch, and what plays in it: does the
# user's focus, workspace or pointer ever move? On a desktop without a screen.
#	BRAVE=brave-origin test/quiet-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); export HD=${HD:-/tmp/hdq}
bash "$here/headless.sh" >$HD.log 2>&1 & hd=$!
trap 'kill $hd $wa 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" "$HD.log"' EXIT; wa=
export P9SRV=$HD/srv H=$HD/home
until_() { local i; for i in $(seq 80); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $what"; else echo "FAIL $what"; [ -z "${out-}" ] || echo "$out" | head -n 14 | cut -c1-220; fi; }
b() { local s=$(date +%s%N); out=$(printf '%s\n' "$@" | bash "$here/../scripts/batch" 2>&1); r=$?; echo "   $((($(date +%s%N)-s)/1000000)) ms: $1"; return $r; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat $HD.log; exit 1; }
python3 - <<'P'
import wave,math,array,os
h=os.environ["H"]
w=wave.open(h+"/a.wav","wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000); w.writeframes(array.array("h",[int(9000*math.sin(i/3)) for i in range(8000*60)]).tobytes())
open(h+"/one.html","w").write("<title>Page one</title><h1>One</h1><a href=two.html>Second song</a><p>Only text here</p><input id=q><label for=q>Query</label>")
open(h+"/two.html","w").write("<title>Page two</title><h1>Two</h1><audio src=a.wav autoplay loop controls></audio>")
P
p9msg -w new "${BRAVE:-brave} --no-sandbox --no-first-run --password-store=basic ${FLAGS---force-renderer-accessibility} --autoplay-policy=no-user-gesture-required about:blank"
browser() { w=$(p9msg -r windows | sed -nE 's/^id=([0-9]+) .*app="(brave|google-chrome|chromium)[^"]*".*/\1/p' | tail -1); [ -n "$w" ]; }
until_ browser; sleep 2 # Brave Origin first asks if it is to be free, and has another window then
p9msg -w win/$w/elements 'press Proceed with Origin for free on Linux' 2>/dev/null && sleep 2; until_ browser
p9msg -w win/$w/ctl 'workspace 7'; p9msg run true >/dev/null; t=$(p9msg -r windows | sed -n 's/^id=\([0-9]*\) .*app="foot".*/\1/p' | tail -1)
p9msg -w win/$t/ctl focus; p9msg -w input 'move 300 300'; sleep 0.5
now() { echo "$(p9msg -r windows | sed -n 's/^\(id=[0-9]*\) .*focused=yes.*/\1/p') $(p9msg -r workspaces | grep 'shown=yes' | cut -c1-20) $(p9msg -r input | head -1)"; }
at=$(now); echo "at rest: $at"; still() { [ "$(now)" = "$at" ]; }
( while :; do now; sleep 0.02; done >$HD/seen ) & wa=$!
moved() { sort -u $HD/seen | grep -vxF "$at"; }
title() { p9msg -r win/$w/info | grep -q "title=\"$1"; }
b "tab $w file://$H/one.html"; ok "tab: opened" title 'Page one'; ok "tab: the batch says so" grep -q 'all done' <<<"$out"
if [ -n "${FLAGS-x}" ]; then
	b "page $w second"; ok "page: a link, by name" grep -q 'Second song' <<<"$out"
	b "follow $w Second song"; ok "follow: opened" title 'Page two'
	out=$(moved); ok "focus, workspace and pointer never moved" test -z "$out"
else b "follow $w Second song"; ok "follow without elements: opened" title 'Page two'; ok "and all is given back" still; fi
until_ sh -c 'p9msg -r media | grep -q status=playing'; out=$(p9msg -r media); echo "   media: $out"; ok "media: it plays" grep -q playing <<<"$out"
b "media pause"; ok "media pause" grep -q status=paused <<<"$out"
b "media play"; ok "media play" grep -q status=playing <<<"$out"
b "go $w file://$H/one.html" "page $w Only text"; ok "what needs the focus: done" grep -q 'Only text here' <<<"$out"; sleep 0.2; ok "and given back" still
p9msg -w win/$w/ctl borrow; p9msg -w win/$t/ctl focus; p9msg -w input 'move 500 500'; p9msg -w win/$w/ctl return; ok "return: not if the user went elsewhere" sh -c 'p9msg -r input | grep -q "500,500"'
sleep 3; ok "what asks for the focus gets it again as before" sh -c "p9msg run 'hyprctl getoption misc:focus_on_activate' | grep -qE 'bool: false|int: 0'"
echo "$SECONDS s"
