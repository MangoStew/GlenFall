#!/bin/bash
# agent, voice: who gets what is said, and what is started if none is open. The agents are
# stand-ins that write down what they get. On a desktop without a screen.
#	test/agent-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd) bad=0; export HD=${HD:-/tmp/hda}
bash "$here/headless.sh" >$HD.log 2>&1 & hd=$!
trap 'kill $hd 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" "$HD.log"' EXIT
export P9SRV=$HD/srv H=$HD/home
until_() { local i; for i in $(seq 100); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if until_ "$@"; then echo "PASS $what"; else echo "FAIL $what"; bad=1; tail -n 5 $H/*.log; p9msg -r win/$N/text | tail -n 8; fi; }
until_ p9msg -r host || { echo "FAIL no desktop"; cat $HD.log; exit 1; }
S=$H/.config/p9wm/scripts; mkdir -p $S; cp "$here"/../scripts/* $S/
fake() { cat >$HD/bin/$1; chmod +x $HD/bin/$1; }
for a in claude codex typer; do fake $a <<X
#!$(command -v bash)
printf 'args:%s\n' "\$*" >>$H/$a.log
[ ! -e $H/ask ] || { echo '› 1. Yes, proceed'; while [ -e $H/ask ]; do sleep 0.1; done; clear; }
echo ready; while read -r l; do printf 'typed:%s\n' "\$l" >>$H/$a.log; done
X
done
fake gemini <<X
#!$(command -v python3)
import sys
print("ready", flush=True)
open("$H/gemini.log", "a").write("args:" + " ".join(sys.argv[1:]) + "\n")
for l in sys.stdin: open("$H/gemini.log", "a").write("typed:" + l)
X
fake say <<X
#!$(command -v bash)
printf '%s\n' "\$*" >\$XDG_RUNTIME_DIR/wmfs-said; VOICE_TEST=1 $(command -v python3) $S/voice said
X
fake notify-send <<X
#!$(command -v bash)
printf '%s\n' "\$*" >>$H/shown.log
X
# in a terminal of that desktop: the numbers of its processes are its own
p9msg run true >/dev/null 2>$HD/n; N=$(sed -n 's/^\[window \([0-9]*\)\]$/\1/p' $HD/n)
r() { p9msg run -t 40 -in $N "$@" 2>&1 | grep -v '^\[window [0-9]*\]$'; }; a() { r "$(command -v python3) $S/agent $*"; }
has() { grep -qF -- "$2" $H/$1.log; }; hasno() { ! has "$@"; }; times() { [ "$(grep -c "$2" $H/$1.log)" = "$3" ]; }; is() { [ "$1" = "$2" ]; }
ok "as installed: claude" is "$(a)" "claude {}"
a nosuchagent >$HD/o; ok "one that isn't here is refused" grep -q 'no nosuchagent here; it stays claude' $HD/o; ok "and nothing changes" is "$(a)" "claude {}"
r "say open one" >/dev/null; ok "claude is started, with the skill, as before" has claude '--model haiku /wmfs open one'
a codex >/dev/null; r "say open two" >/dev/null
ok "codex is started, though claude is open" has codex 'open two'; ok "told where the skill is" has codex "Read $H/.claude/skills/wmfs/SKILL.md"; ok "claude got nothing" hasno claude 'open two'
r "say open three" >/dev/null; ok "the next goes to the one that is open" has codex 'typed:open three'; ok "no second one" times codex args: 1
nomark() { is "$(r 'ls $XDG_RUNTIME_DIR' | grep -c wmfs-spoken)" "$1"; }; r 'rm -f $XDG_RUNTIME_DIR/wmfs-spoken' >/dev/null; r "say open four" >/dev/null; ok "the overlay waits for no log of it" nomark 0
a gemini >/dev/null; r "say open five" >/dev/null; ok "gemini, a script that python runs" has gemini 'args:--prompt-interactive Read '; r "say open six" >/dev/null; ok "is found again" has gemini 'typed:open six'
r "$(command -v python3) $S/voice done 'It is **done**.'" >/dev/null; ok "voice done shows its answer" has shown 'Gemini It is done.'
touch $H/ask; a typer >/dev/null; ( r "say open seven" >/dev/null ) & s=$!; until_ has typer args:; sleep 4
ok "nothing is typed while it asks for a yes" hasno typer typed:; rm $H/ask; ok "then it is, to one that takes no request as it starts" has typer 'open seven'; wait $s
a "'typer --ask {}'" >/dev/null; ok "a command of one's own" is "$(a)" "typer --ask {}"
a claude --model opus >/dev/null; p9msg -r windows | grep -v "^id=$N " | sed 's/^id=\([0-9]*\) .*/\1/' | while read -r w; do p9msg -w win/$w/ctl close; done
only() { [ "$(p9msg -r windows | grep -c .)" = 1 ]; }; until_ only; r "say open eight" >/dev/null; ok "claude with another model" has claude '--model opus /wmfs open eight'; ok "only that one" hasno claude '--model haiku --model'
a claude >/dev/null; ok "and as it was" sh -c "[ ! -e $H/.config/wmfs/agent ]"
exit $bad
