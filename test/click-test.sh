#!/bin/bash
# No click goes astray: a button that goes away as it is pressed, a mouse that
# moves meanwhile; and wmfs says which clicks were its own. Needs what
# elements-test.sh needs, and Brave or $BRAVE; quickshell for the card.
#	test/click-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); export HD=${HD:-/tmp/hdck}
bash "$here/headless.sh" >/tmp/hdck.log 2>&1 & hd=$!
trap 'kill $hd 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" /tmp/hdck.log' EXIT
export P9SRV=$HD/srv
until_() { local i; for i in $(seq 80); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $what"; else echo "FAIL $what"; [ -z "${out-}" ] || echo "$out" | head -n 12 | cut -c1-200; fi; }
not() { ! "$@"; }
id() { p9msg -r windows | sed -n "s/^id=\([0-9]*\) .*title=\"$1.*/\1/p" | tail -n 1; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat /tmp/hdck.log; exit 1; }
cp "$here"/testdata/* "$HD/home/"
# what is pressed goes away, and "Danger" is there instead, which counts the clicks it gets
cat >$HD/home/swap.html <<'X'
<title>Swap 0</title><style>button { position:absolute; left:40px; top:40px; width:400px; height:300px }</style><body><script>
let hit = 0
function next() { document.body.replaceChildren(); const b = document.createElement("button"); b.textContent = "Close it"
	b.onclick = () => { b.remove(); const d = document.createElement("button"); d.textContent = "Danger"; d.onclick = () => document.title = "Swap " + ++hit; document.body.append(d); setTimeout(next, 700) }
	document.body.append(b) }
next()
</script>
X
p9msg -w new "${BRAVE:-brave} --no-sandbox --no-first-run --password-store=basic --force-renderer-accessibility file://$HD/home/swap.html"
until_ sh -c 'p9msg -r windows | grep -q Swap'; w=$(id Swap); until_ sh -c "p9msg -r win/$w/elements | grep -q 'Close it'"
for i in $(seq ${N:-8}); do
	until_ sh -c "p9msg -r win/$w/elements | grep -q 'Close it'"
	for j in 1 2 3 4; do p9msg -w win/$w/elements 'press Close it' 2>>$HD/said & sleep 0.0$((j * 7 % 10)); done; wait $(jobs -p | grep -vx $hd); sleep 0.75
done
out=$(p9msg -r win/$w/info; sort $HD/said | uniq -c); ok "pressed as it goes away: what is there then gets no click" grep -q 'title="Swap 0' <<<"$out"
out=$(p9msg -r clicks 2>&1); ok "and no click was sent" grep -q 'no click since' <<<"$out"
cat >$HD/home/tap.html <<'X'
<title>Tap 0</title><style>html{height:100%}</style><script>let n = 0; addEventListener("click", () => document.title = "Tap " + ++n)</script>
X
p9msg -w win/$w/ctl "open file://$HD/home/tap.html"; until_ sh -c 'p9msg -r windows | grep -q "Tap 0"'; g=$(id 'Tap 0'); sleep 0.5
tapped() { p9msg -r win/$g/info | grep -q "title=\"Tap $1"; }
p9msg -w win/$g/ctl 'tap 60 260'; ok "a tap comes through" until_ tapped 1
out=$(p9msg -r clicks 2>&1); ok "and is in clicks, with why" grep -q 'tap 60 260 in .*Tap 0.* by win/' <<<"$out"
if command -v quickshell >/dev/null; then # the card is at the bottom, in the middle
	cp -r "$here/../overlay" $HD/home/overlay; qs=$HD/home/overlay
	p9msg -w new "sh -c 'exec quickshell -n -p $qs >$HD/home/qs 2>&1'"; sleep 3
	card() { printf 'quickshell ipc -p %s call glenfall say '"'"'{"kind":"%s","text":"Opening the page of the band","win":"%s"}'"'"' >>%s/home/qs 2>&1\n' $qs $1 $g $HD >$HD/home/say.sh; p9msg -w new "sh $HD/home/say.sh"; sleep 1.2; p9msg shot $HD/$1.png; }
	read -r x y < <(p9msg -r win/$g/info | sed -n 's/.* x=\([0-9-]*\) y=\([0-9-]*\) .*/\1 \2/p')
	at="$((640 - x)) $((${CARD:-655} - y))"
	card doing; p9msg -w win/$g/ctl "tap $at"; out="$at $(p9msg -r win/$g/info) $(cat $HD/home/qs)"; ok "a click goes through the card while Claude works" until_ tapped 2
	card answer; p9msg -w win/$g/ctl "tap $at"; sleep 0.5; out="$at $(p9msg -r win/$g/info)"; ok "but an answer takes it: the card was there" tapped 2
fi
now=$(p9msg -r win/$g/info | grep -o 'Tap [0-9]*')
cat >$HD/home/move.sh <<'X'
i=0; while [ $i -lt 4000 ]; do i=$((i + 1)); hyprctl eval "hl.dispatch(hl.dsp.cursor.move{x=$((100 + i % 90)), y=600})"; done >$0.log 2>&1
X
p9msg -w new "timeout 8 sh $HD/home/move.sh"; sleep 0.5
out=$(p9msg -w win/$g/ctl 'tap 60 260' 2>&1); ok "the mouse is being moved: no click, and it says so" grep -q 'moving the mouse' <<<"$out"
sleep 0.5; out="$(p9msg -r win/$g/info) $(tail -n 2 $HD/home/move.sh.log)"; ok "nothing was hit" tapped "${now#Tap }"
