#!/bin/sh
# swarm: who gets which task; learn: what is kept. Needs only python; starts no agent.
#	test/swarm-test.sh
s=$(dirname "$0")/../scripts/swarm bad=0
t() { # WHAT WANTED OPTIONS, tasks from stdin
	got=$(python3 "$s" plan $3 2>&1 | sed 's/^agent [0-9]* //' | tr '\n' ';')
	[ "$got" = "$2" ] && echo "PASS $1" || { echo "FAIL $1: $got"; bad=1; }
}
printf 'Chrome | a\nsteam | b\nyoutube.com | c\n- | d\ncom.valvesoftware.Steam | e\n' | t "one program, one agent" "(browser): tasks 1, 3;(steam): tasks 2, 5;(terminal): task 4;"
printf 'browser | a\nspotify | b\nsteam | c\nweb, Spotify | d\n' | t "a task with two programs joins theirs" "(browser, spotify): tasks 1, 2, 4;(steam): task 3;"
printf '/p/shop | a\n/p/shop/api | b\n/p/shopping | c\n' | t "a folder in a folder is the same" "(shop, api): tasks 1, 2;(shopping): task 3;"
printf -- '- | a\n- | b\n- | c\n- | d\n- | e\n' | t "at most so many agents" "(terminal): tasks 1, 2, 5;(terminal): tasks 3, 4;" "-n 2"
printf 'steam | a\n  goes on\n' | t "a longer task" "(steam): task 1;"
printf 'no bar\n' | t "refused" 'swarm: "no bar": PROGRAMS | TASK (- | TASK, if it needs none). Nothing was started;'
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; l=$(dirname "$0")/../scripts/learn; export XDG_CONFIG_HOME=$T WMFS_SKILL=$T/S; echo "the page" >$T/S; echo "the page" >$T/S0
ok() { w=$1; shift; "$@" >/dev/null 2>&1 && echo "PASS $w" || { echo "FAIL $w"; bad=1; }; }
python3 "$l" 'Steam = a b=c' 'x = /x' >/dev/null; python3 "$l" 'steam = new' >/dev/null
ok "learn: one of each name, the last" test "$(python3 "$l" | tr '\n' ';')" = "- x = /x;- steam = new;"
ok "it stands in the skill" grep -q '^- steam = new' $T/S
no() { ! python3 "$l" "$1"; }; ok "no passwords" no 'my password = x'
cp $T/S0 $T/S; python3 "$l" -r; ok "and again after an update" grep -q '^- x = /x' $T/S
python3 "$l" -f x STEAM >/dev/null; ok "forgotten: the skill is as it was" cmp $T/S $T/S0
said() { python3 "$l" --searched "$1" | grep -q learn; }; quiet() { ! said "$1"; }
ok "a search is noticed" said 'ls; find ~ -name x'; ok "p9msg itself isn't one" quiet 'command -v p9msg'; ok "nor the word" quiet 'echo find me'
exit $bad
