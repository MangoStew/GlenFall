#!/bin/bash
# batch with the line "background": the user has a browser and a terminal open, and
# nothing of theirs may change meanwhile. On a desktop without a screen.
#	BRAVE=brave-origin test/background-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); export HD=${HD:-/tmp/hdb}
bash "$here/headless.sh" >$HD.log 2>&1 & hd=$!; wa=
trap 'kill $hd $wa 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" "$HD.log"' EXIT
export P9SRV=$HD/srv H=$HD/home
until_() { local i; for i in $(seq 80); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $what"; else echo "FAIL $what"; [ -z "${out-}" ] || echo "$out" | head -n 14 | cut -c1-220; fi; }
b() { local s=$(date +%s%N); out=$(printf '%s\n' background "$@" | bash "$here/../scripts/batch" 2>&1); r=$?; echo "   $((($(date +%s%N)-s)/1000000)) ms: $1"; return $r; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat $HD.log; exit 1; }
cp "$here/testdata/notes.py" $H/
python3 - <<'P'
import wave,math,array,os
h=os.environ["H"]
w=wave.open(h+"/a.wav","wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000); w.writeframes(array.array("h",[int(9000*math.sin(i/3)) for i in range(8000*60)]).tobytes())
open(h+"/mine.html","w").write("<title>Mine</title><h1>Mine</h1>")
open(h+"/one.html","w").write("<title>Page one</title><h1>One</h1><a href=two.html>Second song</a><p><label for=q>Query</label><input id=q oninput='document.title=\"has \"+this.value' onkeydown='if(event.key==\"Enter\")document.title=\"sent \"+this.value'>")
open(h+"/two.html","w").write("<title>Page two</title><h1>Two</h1><audio src=a.wav autoplay loop controls></audio>")
P
br() { p9msg -r windows | grep -E 'app="(brave|google-chrome|chromium)'; }
p9msg -w new "${BRAVE:-brave} --no-sandbox --no-first-run --password-store=basic --force-renderer-accessibility --autoplay-policy=no-user-gesture-required file://$H/mine.html"
until_ br; sleep 2; w=$(br | tail -1 | sed 's/id=\([0-9]*\).*/\1/')
p9msg -w win/$w/elements 'press Proceed with Origin for free on Linux' 2>/dev/null && sleep 2; until_ br; w=$(br | tail -1 | sed 's/id=\([0-9]*\).*/\1/')
p9msg run true >/dev/null 2>&1; p9msg -w input 'move 300 300'; sleep 0.7
now() { p9msg -r windows | grep -v ' background=yes ' | tr '\n' ';'; p9msg -r workspaces | grep 'shown=yes' | cut -c1-20 | tr '\n' ' '; p9msg -r input | head -1; }
at=$(now); echo "the user has: $(p9msg -r windows | cut -c1-50 | paste -sd'|')"
( while [ ! -e $HD/enough ]; do now; sleep 0.02; done >$HD/seen ) & wa=$!
t() { p9msg -r windows | grep ' background=yes ' | grep -q "title=\"$1"; }
b "browse web . - file://$H/one.html" "page web second"; ok "browse: a window of its own there" t 'Page one'; ok "on 9, which nobody used" sh -c "p9msg -r windows | grep ' background=yes ' | grep -q 'workspace=\"9\"'"; ok "page: by name" grep -q 'link "Second song"' <<<"$out"
b "fill web Query = two words"; ok "fill" until_ t 'has two words'
b "press web Query" "type web , more"; ok "type, and Return" until_ t 'sent .*more'
b "follow web Second song"; ok "follow" until_ t 'Page two'
until_ sh -c 'p9msg -r media | grep -q playing'; b "media"; ok "it plays there" grep -q 'status=playing' <<<"$out"
b "media pause"; ok "and stops" grep -q status=paused <<<"$out"
b "go web file://$H/one.html"; ok "go: another address, the same NAME" t 'Page one'; ok "one window, not two" test $(p9msg -r windows | grep -c ' background=yes ') = 1
b "open job . - echo hi there; pwd" "wait job"; ok "open: a terminal there" grep -q 'ended, status 0' <<<"$out"
b "sh echo from sh"; ok "sh" grep -q '^from sh' <<<"$out"
out=$(bash "$here/../scripts/look" 'echo from look' 2>&1); ok "look" grep -q 'from look' <<<"$out"
for c in "tab $w file://$H/two.html" "close $w" "press $w Reload" "keys $w f5" "put $w 3 -" "show 3" "click web 10 10" "keys web ctrl-l"; do b "$c"; r=$?; ok "refused: ${c%% *} ${c##* }" test $r != 0; done
# a desktop's notifications, of which the first that is asked for is clicked
p9msg -w new "python3 $H/notes.py $H/notes"; until_ test -e $H/notes
b "notify - All <done> & well"; ok "notify" grep -q 'All &lt;done&gt; &amp; well' $H/notes
b "open pw . - read -sp 'Password: ' x; echo got \$x" "wait 20s pw" & bw=$!; until_ grep -q 'Your password' $H/notes; ok "a password: a notification" grep -q 'actions=default' $H/notes
sleep 0.5; out=$(p9msg -r windows); at2=$(now); ok "and nothing else" test "$at2" = "$at"
touch $HD/enough; wait $wa; seen=$(sort $HD/seen | uniq -c | grep -vF "$at" | head -5); [ -z "$seen" ] || diff <(tr ' ;' '\n\n' <<<"$at") <(head -1 <<<"$seen" | tr ' ;' '\n\n')
echo click >$H/notes.click; ok "a click shows that terminal" until_ sh -c "p9msg -r windows | grep focused=yes | grep -q ' background=yes '"
p9msg -w type 'secret
'; wait $bw; ok "it goes on, and the notification is taken back" until_ grep -q '^closed' $H/notes; pw=$(p9msg -r windows | grep focused=yes | sed 's/id=\([0-9]*\).*/\1/'); ok "what was typed came there" sh -c "p9msg -r win/$pw/text | grep -q 'got secret'"
p9msg -w workspaces 1
b "close web job $pw"; ok "close" test $(p9msg -r windows | grep -c ' background=yes ') = 0
out=$seen; ok "nothing of the user's ever changed ($(wc -l <$HD/seen) looks)" test -z "$out"
sleep 0.5; p9msg run "${BRAVE:-brave} --no-sandbox --new-window file://$H/two.html" >/dev/null 2>&1; ok "a window that the user opens then: where they are" until_ sh -c "p9msg -r windows | grep 'Page two' | grep -q 'workspace=\"1\"'"
echo "$SECONDS s"
