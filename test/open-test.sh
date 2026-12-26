#!/bin/bash
# batch: what is open already is used, and brought to the workspace the user looks at. On a desktop without a screen.
#	BRAVE=brave-origin test/open-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); export HD=${HD:-/tmp/hdo}
bash "$here/headless.sh" >$HD.log 2>&1 & hd=$!
trap 'kill $hd 2>/dev/null; wait $hd 2>/dev/null; [ -n "${KEEP-}" ] || rm -rf "$HD" "$HD.log"' EXIT
export P9SRV=$HD/srv H=$HD/home
until_() { local i; for i in $(seq 80); do "$@" >/dev/null 2>&1 && return; sleep 0.1; done; return 1; }
ok() { local what=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $what"; else echo "FAIL $what"; echo "$out" | head -n 14 | cut -c1-220; p9msg -r windows | cut -c1-150; fi; }
b() { out=$(printf '%s\n' "$@" | bash "$here/../scripts/batch" 2>&1); }
out=; until_ p9msg -r host || { echo "FAIL no desktop"; cat $HD.log; exit 1; }
X=$H/thing; printf '#!/bin/sh\nexec foot -a org.example.Thing sleep 999\n' >$X; chmod +x $X
for i in one two; do echo "<title>Page $i</title><h1>$i</h1>" >$H/$i.html; done
of() { p9msg -r windows | grep -E "app=\"$1" | sed 's/^id=\([0-9]*\) .*/\1/'; }; n() { of "$1" | grep -c .; }
B='(brave|google-chrome|chromium)'; T=org.example.Thing
on() { p9msg -r windows | grep "^id=$1 " | grep -q " workspace=\"$2\""; }
shows() { p9msg -r workspaces | grep "name=\"$1\" " | grep -q shown=yes; }
p9msg -w new "${BRAVE:-brave} --no-sandbox --no-first-run --password-store=basic --force-renderer-accessibility file://$H/one.html"
until_ of "$B" ; until_ sh -c 'p9msg -r windows | grep -q "Page one"'; w=$(of "$B" | tail -1)
b "start a . - $X"; ok "start: none is open, so one is started" test "$(n $T)" = 1; t=$(of $T)
p9msg -w win/$t/ctl focus; sleep 0.3; echo 'mine' | p9msg -w clipboard; wt() { p9msg -r windows | grep focused=yes | sed 's/^id=\([0-9]*\).*/\1/'; }
( while [ ! -e $HD/enough ]; do wt; sleep 0.02; done >$HD/focus ) & wa=$!
cat >$H/long.html <<X
<title>Long</title><h1>Long page</h1><p>Pears cost <a href=one.html>five</a> euros.</p><ul><li>first</li><li>second</li></ul><table><tr><th>one<th>two<tr><td>a<td>b</table><p style="display:none">never seen</p><input aria-label="Your name"><script>setInterval(()=>{if(String(getSelection()).length)document.title="SELECTED"},20)</script>
X
b "browse lg . - file://$H/long.html" "page lg"; o1=$out; ok "page: the text" grep -qx "Pears cost five euros." <<<"$out"; ok "a table's row is a line" grep -q "^a.b$" <<<"$out"
hid() { ! grep -q "never seen" <<<"$out"; }; sel() { ! p9msg -r windows | grep -q SELECTED; }; ok "not what is hidden" hid; ok "nothing was selected" sel
b "page lg pears"; ok "page: lines like it" grep -q "Pears cost five euros" <<<"$out"
b "close lg"; ok "close: the tab is gone, the window stays" sh -c "p9msg -r windows | grep '^id=$w ' | grep -q 'Page one'"
touch $HD/enough; wait $wa; out="$o1 -- $out -- focus: $(sort $HD/focus | uniq -c | tr '\n' ' ')"; ok "the focus never moved ($(wc -l <$HD/focus) looks)" test "$(sort -u $HD/focus)" = "$t"; ok "the clipboard is as it was" test "$(p9msg -r clipboard)" = mine
p9msg -w workspaces 3; until_ shows 3
b "browse web . - file://$H/two.html"; ok "browse: the open browser comes to workspace 3" on $w 3; ok "a tab there, no second window" test "$(n "$B")" = 1; ok "with the page" sh -c 'p9msg -r windows | grep -q "Page two"'; ok "the user stays on 3" shows 3
b "start b . - $X"; ok "start: the open one comes too" on $t 3; ok "no second one" test "$(n $T)" = 1; ok "it is in front" sh -c "p9msg -r windows | grep '^id=$t ' | grep -q focused=yes"
b "close b"; ok "close by NAME leaves what was open before" test "$(n $T)" = 1
b "start c . - new $X"; ok "new: a second one all the same" test "$(n $T)" = 2
b "close c"; ok "and that one is closed" test "$(n $T)" = 1
b "start d 5 - $X"; ok "another workspace, if one is named" on $t 5; ok "without taking the user there" shows 3
p9msg -w workspaces 4; until_ shows 4
b background "browse bw . - file://$H/one.html" "start bt . - $X"; ok "background: theirs stay where they are" sh -c "p9msg -r windows | grep '^id=$w ' | grep -q 'workspace=\"3\"' && p9msg -r windows | grep '^id=$t ' | grep -q 'workspace=\"5\"'"; ok "it has its own" test "$(n $T)" = 2
b "browse web . - file://$H/two.html"; ok "browse afterwards takes the user's window, not the job's" on $w 4
pl() { p9msg -r windows | grep "^id=$w " | grep -oE ' (x|y|w|h|floating)=[^ ]*' | tr -d '\n'; }
p9msg -w win/$w/ctl float; p9msg -w win/$w/ctl 'place 200 150 700 450'; sleep 0.5; at=$(pl)
b "browse web . - file://$H/one.html"; out+=" $at, now $(pl)"; ok "a floating one stays as it is" test "$at" = "$(pl)"
p9msg -w workspaces 6; until_ shows 6; b "browse web . - file://$H/two.html"; out+=" $at, now $(pl)"; ok "also when it is brought" test "$at" = "$(pl)"; ok "to 6" on $w 6
b "close $t"; ok "close by number closes it" sh -c "! p9msg -r windows | grep -q '^id=$t '"
echo "$SECONDS s"
