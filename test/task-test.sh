#!/bin/bash
# Tasks of their own (Shift + Right Alt): several at once, each with a card. Claude is a stand-in
# that works till the file go-N is there. With quickshell the cards too.
#	test/task-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd) bad=0; export HD=${HD:-/tmp/hdt}
bash "$here/headless.sh" >$HD.log 2>&1 & hd=$!
trap 'kill $hd 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" "$HD.log"' EXIT
export P9SRV=$HD/srv H=$HD/home
until_() { local i; for i in $(seq 100); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if until_ "$@"; then echo "PASS $what"; else echo "FAIL $what"; bad=1; tail -n 5 $H/*.log; p9msg -r win/$N/text | tail -n 8; fi; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat $HD.log; exit 1; }
S=$H/.config/p9wm/scripts; mkdir -p $S; cp "$here"/../scripts/* $S/
fake() { cat >$HD/bin/$1; chmod +x $HD/bin/$1; }
fake claude <<X
#!$(command -v bash)
[ "\$1" = -p ] || { printf 'args:%s\n' "\$*" >>$H/main.log; echo ready; while read -r l; do printf 'typed:%s\n' "\$l" >>$H/main.log; done; exit; }
read -r l; i=\${l##* }; { echo "\$l"; cat; } >$H/ask-\$i; printf '%s\n' "\$*" >$H/args-\$i; echo "\$WMFS_LOOK" >$H/look-\$i
echo '{"type":"system","subtype":"init","session_id":"sess-'\$i'"}'
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"description":"Looking for number '\$i'"}}]}}'
printf 'press 3 Save as' >\$WMFS_LOOK/doing
while [ ! -e $H/go-\$i ]; do sleep 0.1; done
[ \$i != bad ] || { echo '{"type":"result","is_error":true,"result":"No such thing."}'; exit; }
echo '{"type":"result","is_error":false,"result":"Number **'\$i'** is done."}'
X
fake notify-send <<X
#!$(command -v bash)
printf '%s\n' "\$*" >>$H/shown.log
X
PY=$(command -v python3); V="$PY $S/voice"
fake say <<X
#!$(command -v bash)
# as the keys do: with Shift both commands run
export VOICE_TEST=1; run=\$XDG_RUNTIME_DIR
[ "\$1" != -s ] || { shift; touch \$run/wmfs-fresh; }; touch \$run/wmfs-held
printf '%s\n' "\$*" >\$run/wmfs-said; $V said
X
p9msg run true >/dev/null 2>$HD/n; N=$(sed -n 's/^\[window \([0-9]*\)\]$/\1/p' $HD/n)
r() { p9msg run -t 40 -in $N "$@" 2>&1 | grep -v '^\[window [0-9]*\]$'; }; v() { r "$V $*"; }
has() { grep -qF -- "$2" $H/$1; }; hasno() { ! has "$@"; }; is() { [ "$1" = "$2" ]; }; there() { [ -e $H/$1 ]; }; notthere() { [ ! -e $H/$1 ]; }
mkdir -p $H/.config/wmfs; cp "$here/../setup/claude.json" $H/.config/wmfs/
r "say do main" >/dev/null; ok "Right Alt alone: the agent with a window" has main.log '/wmfs do main'
for i in 1 2 3 4 5; do r "say -s do thing $i" >/dev/null; until_ there ask-$i & [ $i = 5 ] || wait $!; done
ok "with Shift: four at once" there ask-4; ok "the main one got none of it" hasno main.log 'do thing'
ok "each has a place of its own" is "$(cat $H/look-* | sort -u | grep -c .)" 4; ok "in the background" has ask-1 'the line background'; ok "it knows what the others do" has ask-2 '1: do thing 1'
ok "with the rights and the model of voice" has args-1 '--settings'; ok "haiku" has args-1 '--model haiku'
ok "the fifth waits" notthere ask-5; ok "and says so" has shown.log 'this one waits'
v tasks >$H/list; ok "voice tasks" has list '3 at work'
touch $H/go-2; ok "an answer shows, with what was asked" has shown.log 'do thing 2 Number 2 is done.'; ok "then the fifth begins" there ask-5
( v wait 1 >$H/waited ) & s=$!; sleep 1; ok "wait: not before its end" hasno waited ended; touch $H/go-1; ok "wait: then" has waited 'task 1 has ended'; wait $s
v stop 3 >/dev/null; v tasks >$H/list; ok "stop: one" has list '3 done: stopped'; ok "not the others" has list '4 at work'
gone() { is "$(r 'pgrep -fc "claude -p"')" "$1"; }; touch $H/go-4 $H/go-5; ok "no process is left" gone 0
r "say -s do thing bad" >/dev/null; touch $H/go-bad; ok "a failure is told" has shown.log 'No such thing.'
v open 4 >/dev/null; ok "open: goes on in a terminal" has main.log '--resume sess-4'
r "say do more" >/dev/null; ok "and Right Alt alone is as before" has main.log 'typed:do more'
cp "$here/../setup/voice.lua" $HD/voice.lua; r "hyprctl eval 'dofile(\"$HD/voice.lua\")'; hyprctl -j binds | tr -d ' ' | grep -c 'key.:.., *$'" >$H/binds; ok "the keys: with and without Shift" grep -qx 6 $H/binds # as code:108 is listed: without a name
if command -v quickshell >/dev/null; then
	mkdir -p $H/.config/wmfs; cp -r "$here/../overlay" $H/.config/wmfs/overlay; rm -f $H/go-*
	for i in 6 7 8; do r "say -s play some music and open the page of number $i" >/dev/null; done; sleep 2; touch $H/go-7; sleep 1.5
	p9msg shot $HD/cards.png; r "quickshell log -p $H/.config/wmfs/overlay 2>&1 | grep -i 'warn\|error'" >$H/qslog; ok "the cards: nothing is wrong with them" sh -c "! grep -i 'shell.qml' $H/qslog"
	touch $H/go-6 $H/go-8; sleep 1.5; p9msg shot $HD/cards2.png
	mapped() { r "hyprctl layers" | grep -c glenfall-task; }; ok "three cards" is "$(mapped)" 3
	# the lowest one, in the corner; a tap is told from the window below it
	read -r g x y < <(p9msg -r windows | sed -n 's/^id=\([0-9]*\) .* x=\([0-9-]*\) y=\([0-9-]*\) .* visible=yes .*/\1 \2 \3/p' | awk '$2 > 600 && $3 > 300' | tail -n 1)
	p9msg -w win/$g/ctl "tap $((1060 - x)) $((647 - y))"; ok "a click on a card: that task in a terminal" has main.log '--resume sess-6'
fi
exit $bad
