#!/bin/sh
# swarm: who gets which task. Needs only python; starts no agent.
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
exit $bad
