#!/bin/sh
# GlenFall, for you alone and without root: builds it, puts it into ~/.local, and
# has Hyprland start it. Run it again to update; what is there already stays.
# It asks nothing; only sudo wants your password if a package is missing.
#	./install.sh [--no-voice] [--no-start] [--any-language | --english]
#	./install.sh remove
#	curl -fsSL https://raw.githubusercontent.com/MangoStew/GlenFall/main/install.sh | sh
# --no-voice: without dictation and its speech model (730 MB). --no-start: not
# now, only from the next login on. --any-language: you speak something else than
# English to it (25 languages of Europe; it guesses which). It is remembered;
# --english takes it back.
set -eu
main() { # all of it is read before any of it runs, also from a pipe
repo=https://github.com/MangoStew/GlenFall
voice=1 start=1 remove= lang=
for a; do case $a in
	-y) ;; --no-voice) voice=;; --no-start) start=;; --any-language) lang=any;; --english) lang=en;; remove) remove=1;;
	*) echo "install.sh [--no-voice] [--no-start] [--any-language | --english] | remove" >&2; exit 2;;
esac; done
say() { printf '\033[1m%s\033[0m\n' "$*"; }
die() { echo "install.sh: $*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
english() { # FILE: the model for English only; voxtype doesn't fetch it by itself
	mkdir -p "${1%/*}"
	whole() { echo "f0d0e99cebb6d3b83f1f7069b82b5d3c2e39a54545b0da039cb4bafd9c4e5caa  $1" | sha256sum -c - >/dev/null 2>&1; }
	[ -e "$1.part" ] && whole "$1.part" || { # it goes on where it was stopped
		curl -fL --connect-timeout 15 --speed-limit 1000 --speed-time 30 --retry 3 -C - -o "$1.part" "https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v2-gguf/resolve/58239cf6d0ecb0af921e7936c1e5e0a8dba91dbb/${1##*/}" || return 1
		whole "$1.part" || { rm -f "$1.part"; echo "what came isn't the model"; return 1; }; }
	mv "$1.part" "$1"
}
packages() { # NAME...: from the system's repositories
	say "Installing $* (sudo may want your password)"
	sudo pacman -S --needed --noconfirm "$@" </dev/null
}
[ "$(id -u)" != 0 ] || die "as yourself, not as root"
bin=$HOME/.local/bin conf=${XDG_CONFIG_HOME:-$HOME/.config} data=${XDG_DATA_HOME:-$HOME/.local/share}

hypr() { have hyprctl && hyprctl -i 0 "$@" 2>/dev/null; }
cut_() { # FILE NAME: our lines out of it, from "NAME:" to "NAME."
	[ -e "$1" ] || return 0
	grep -q "^\(#\|--\) $2: " "$1" || return 0
	grep -q "^\(#\|--\) $2\.$" "$1" || { echo "$1: the lines from \"$2:\" have no end that I know; take them out by hand"; return 0; }
	t=$(mktemp) # and the empty line before them
	awk -v n="$2" '$0 ~ "^(#|--) " n ": " {skip=1; held=0} !skip {if (held) print ""; held=0; if ($0=="") held=1; else print} skip && ($0=="# " n "." || $0=="-- " n ".") {skip=0} END {if (held) print ""}' "$1" >"$t"
	if [ -s "$t" ]; then cat "$t" >"$1"; else rm -f "$1"; fi; rm -f "$t"; echo "$1: cleared"
}
if [ -n "$remove" ]; then
	for f in "$HOME/.bashrc" "$conf/foot/foot.ini" "$conf/hypr/hyprland.lua"; do cut_ "$f" wmfs; done
	for f in "$conf/hypr/hyprland.lua" "$conf/hypr/bindings.lua"; do cut_ "$f" wmfs-voice; done
	for f in brave brave-origin chromium chrome; do cut_ "$conf/$f-flags.conf" wmfs; done
	for f in "$HOME"/.var/app/*/config/*-flags.conf; do [ ! -e "$f" ] || cut_ "$f" wmfs; done
	[ -z "$start" ] || pkill -u "$(id -u)" -x wmfs || :
	rm -f "$data/glenfall.built" "$bin/wmfs" "$bin/wmfs.old" "$bin/p9msg" "$bin/p9msg.old"
	[ ! -e "$conf/wmfs/speech.before" ] || python3 "$conf/p9wm/scripts/speech" local || :
	for f in batch form look voice agent speech swarm learn slow where; do rm -f "$conf/p9wm/scripts/$f"; done
	rm -f "$HOME/.claude/skills/wmfs/SKILL.md" "$conf/wmfs/shell.bash" "$conf/wmfs/voice.lua" "$conf/wmfs/claude.json" "$conf/wmfs/still" "$conf/wmfs/any-language" "$conf/wmfs/agent" "$conf/wmfs/known.md" "$conf/wmfs/.known.lock"
	c=${XDG_CACHE_HOME:-$HOME/.cache}/glenfall; rm -f "$c/.claude/settings.json"; rmdir "$c/.claude" "$c" 2>/dev/null || : # what Claude made there stays
	! have quickshell || quickshell kill -p "$conf/wmfs/overlay" >/dev/null 2>&1 || :
	rm -rf "$conf/wmfs/overlay"
	rmdir "$HOME/.claude/skills/wmfs" "$conf/wmfs" "$conf/p9wm/scripts" "$conf/p9wm" 2>/dev/null || :
	say "GlenFall is gone. Left as they are: voxtype's model and settings ($conf/voxtype/config.toml; before us: config.toml.before)."
	exit
fi

# --- what it needs
[ -e "$conf/hypr/hyprland.lua" ] || die "no $conf/hypr/hyprland.lua: it is for Hyprland 0.55 or later with a Lua configuration, as Omarchy has"
need=
for p in grim:grim wl-copy:wl-clipboard foot:foot python3:python; do have "${p%%:*}" || need="$need ${p#*:}"; done
[ -e /usr/lib/at-spi-bus-launcher ] || [ -e /usr/libexec/at-spi-bus-launcher ] || ! have pacman || need="$need at-spi2-core"
if [ -n "$need" ]; then
	have pacman || die "install these first:$need"
	packages $need || die "pacman couldn't install$need. If it says 404, its list is old: update the system (sudo pacman -Syu), then run this again"
fi

# a stalled download is given up after 20 s and tried again; a terminal shows how far it is
get() { if [ -t 2 ]; then set -- "$1" "$2" -#; else set -- "$1" "$2" -sS; fi; curl -fL "$3" --connect-timeout 15 --speed-limit 1000 --speed-time 20 --retry 3 "$1" -o "$2"; }

# --- the source: beside this script, or fetched
here=$(cd "$(dirname "$0")" 2>/dev/null && pwd) || here=
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if [ ! -e "$here/wmfs/hypr.go" ]; then
	say "Fetching GlenFall"
	here=$data/glenfall
	get "$repo/archive/refs/heads/main.tar.gz" "$tmp/src.tgz"
	mkdir "$tmp/src"; tar -xzf "$tmp/src.tgz" -C "$tmp/src" --strip-components=1
	[ -e "$tmp/src/wmfs/hypr.go" ] || die "what came isn't GlenFall"
	rm -rf "$here"; mkdir -p "$data"; mv "$tmp/src" "$here"
fi

# --- the programs: built only if their source, or what is installed, is another than the last time
built=$data/glenfall.built go=
src=$(cd "$here" && find go.mod wmfs p9msg internal -type f ! -name '*_test.go' | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -d' ' -f1)
sums() { echo "$src"; sha256sum "$bin/wmfs" "$bin/p9msg" 2>/dev/null; }
same=; [ ! -s "$built" ] || [ "$(sums)" != "$(cat "$built")" ] || same=1
[ -n "$same" ] || go=$(command -v go || :)
if [ -z "$same$go" ]; then
	case $(uname -m) in x86_64) m=amd64;; aarch64) m=arm64;; *) die "no Go for $(uname -m): install it first";; esac
	say "Fetching Go to build with (about 70 MB; it goes again afterwards. Next time only if the programs have changed)"
	get 'https://go.dev/dl/?mode=json' "$tmp/go.json" 2>/dev/null || die "go.dev doesn't answer: try again, or install Go first"
	set -- $(python3 - "$tmp/go.json" $m <<'P'
import json, sys
for v in json.load(open(sys.argv[1])):
    for f in v["files"]:
        if v["stable"] and f["os"] == "linux" and f["arch"] == sys.argv[2] and f["kind"] == "archive":
            print(f["filename"], f["sha256"]); sys.exit()
P
)
	[ $# = 2 ] || die "can't find Go at go.dev: install it first"
	get "https://go.dev/dl/$1" "$tmp/go.tgz"
	echo "$2  $tmp/go.tgz" | sha256sum -c - >/dev/null || die "Go came damaged"
	tar -xzf "$tmp/go.tgz" -C "$tmp"; go=$tmp/go/bin/go
	export GOPATH="$tmp/gopath" GOCACHE="$tmp/gocache" GOFLAGS=-modcacherw
fi
new=
if [ -n "$same" ]; then echo "The programs are the newest already"; else
say "Building"
(cd "$here" && { [ ! -e "$tmp/go" ] || export XDG_CONFIG_HOME="$tmp"; }; CGO_ENABLED=0 "$go" build -trimpath -o "$tmp/bin/" ./wmfs ./p9msg)
mkdir -p "$bin"
for f in wmfs p9msg; do
	cmp -s "$tmp/bin/$f" "$bin/$f" && continue
	[ ! -e "$bin/$f" ] || cp "$bin/$f" "$bin/$f.old"
	cp "$tmp/bin/$f" "$bin/$f.new"; mv "$bin/$f.new" "$bin/$f"; new=1; echo "$bin/$f"
done
mkdir -p "$data"; sums >"$built"
fi
case :$PATH: in *:"$bin":*) ;; *) PATH=$bin:$PATH; export PATH; echo "Note: $bin isn't in your PATH: add it, or Claude won't find p9msg";; esac

say "Setting up"
sh "$here/setup/setup.sh"
sh "$here/setup/agent.sh" install
# browsers tell the names of what is in a page only if they are asked to as they start
for p in brave:brave brave-origin:brave-origin chromium:chromium google-chrome-stable:chrome \
	com.brave.Browser/brave com.google.Chrome/chrome org.chromium.Chromium/chromium; do
	case $p in
	*/*) [ -d "$HOME/.var/app/${p%%/*}" ] || flatpak info "${p%%/*}" >/dev/null 2>&1 || continue # a Flatpak has its own
		mkdir -p "$HOME/.var/app/${p%%/*}/config"; f=$HOME/.var/app/${p%%/*}/config/${p#*/}-flags.conf;;
	*) have "${p%%:*}" || continue; f=$conf/${p#*:}-flags.conf;;
	esac
	if grep -qs -e '^--force-renderer-accessibility' "$f"; then echo "$f: there already"; continue; fi
	[ ! -s "$f" ] || [ -z "$(tail -c 1 "$f")" ] || echo >>"$f"
	printf '# wmfs: buttons and links of pages are pressed by name\n--force-renderer-accessibility\n# wmfs.\n' >>"$f"; echo "$f: added (counts when that browser starts next)"
done

# --- voice
fresh=
if [ -n "$voice" ] && ! have voxtype; then # as omarchy-voxtype-install does it
	if have pacman && pacman -Si voxtype-bin >/dev/null 2>&1; then packages voxtype-bin wtype || :
	elif have yay; then say "Installing voxtype"; yay -S --needed --noconfirm voxtype-bin wtype </dev/null || :
	elif have paru; then say "Installing voxtype"; paru -S --needed --noconfirm voxtype-bin wtype </dev/null || :; fi
	hash -r
	if have voxtype; then fresh=1; else echo "voxtype didn't install, so no voice; the rest works. Install it (https://github.com/peteonrails/voxtype), then run this again."; voice=; fi
fi
if [ -n "$voice" ]; then
	ok=1 vc=$conf/voxtype/config.toml; mkdir -p "$conf/wmfs"
	case $lang in any) : >"$conf/wmfs/any-language";; en) rm -f "$conf/wmfs/any-language";; esac
	# v3 guesses the language, and took English for Russian; v2 knows only English
	m=parakeet-tdt-0.6b-v2-Q8_0.gguf; [ ! -e "$conf/wmfs/any-language" ] || m=parakeet-tdt-0.6b-v3-Q8_0.gguf
	if [ ! -e "$vc" ]; then
		for f in "${OMARCHY_PATH:-/usr/share/omarchy}" "$HOME/.local/share/omarchy" /usr/share/omarchy; do
			[ ! -e "$f/default/voxtype/config.toml" ] || { mkdir -p "$conf/voxtype"; cp "$f/default/voxtype/config.toml" "$vc"; break; }
		done
	fi
	if [ ! -e "$data/voxtype/models/$m" ]; then
		say "Fetching the speech model (730 MB). Speech stays on this machine."
		if [ $m = parakeet-tdt-0.6b-v2-Q8_0.gguf ]; then english "$data/voxtype/models/$m"; else voxtype setup --download --model $m --no-post-install </dev/null; fi || {
			ok=; echo "It didn't come: voice works with the model it had, or voxtype's usual one, which hears less well. Run this again to try once more."
			[ -z "$fresh" ] || voxtype setup --download --no-post-install </dev/null || :; }
	fi
	[ -z "$ok" ] || python3 "$here/setup/voxtype.py" $m || :
	if [ -z "${WMFS_TEST:-}" ] && ! systemctl --user is-enabled -q voxtype.service 2>/dev/null; then
		voxtype setup systemd </dev/null || echo "voxtype's service didn't start: voxtype setup systemd"
	fi
	mkdir -p "$conf/wmfs/overlay"
	if [ ! -e "$conf/wmfs/claude.json" ]; then # yours to change: it is left as it is then
		cp "$here/setup/claude.json" "$conf/wmfs/"; echo "$conf/wmfs/claude.json: the Claude that you talk to does everything without asking; delete the lines there if it should ask"; fi
	cp "$here/setup/voice.lua" "$conf/wmfs/"
	have quickshell || ! have pacman || packages quickshell || echo "no quickshell: answers show as notifications"
	cmp -s "$here/overlay/shell.qml" "$conf/wmfs/overlay/shell.qml" || cp "$here/overlay/shell.qml" "$conf/wmfs/overlay/"
	f=$conf/hypr/hyprland.lua; [ ! -e "$conf/hypr/bindings.lua" ] || f=$conf/hypr/bindings.lua
	if grep -qs 'wmfs-voice:' "$conf/hypr/hyprland.lua" "$conf/hypr/bindings.lua"; then echo "$f: voice is there already"
	else printf '\n-- wmfs-voice: hold Right Alt and talk to Claude\ndofile("%s/wmfs/voice.lua")\n-- wmfs-voice.\n' "$conf" >>"$f"; echo "$f: voice added"; fi
fi

# --- now
[ -z "$start" ] || hypr reload >/dev/null || :
if [ -n "$start" ] && hypr version >/dev/null; then
	if [ -n "$new" ] && pkill -u "$(id -u)" -x wmfs; then sleep 0.5; fi
	pgrep -u "$(id -u)" -x wmfs >/dev/null || hypr dispatch "hl.dsp.exec_cmd(\"$bin/wmfs\")" >/dev/null
	i=0; until "$bin/p9msg" -r host >/dev/null 2>&1; do i=$((i+1)); [ $i -lt 50 ] || die "wmfs doesn't answer; run it in a terminal to see why: $bin/wmfs"; sleep 0.1; done
	"$bin/p9msg" -r host
	if [ -n "$voice" ] && have quickshell; then # one that runs may be older than its file
		quickshell kill -p "$conf/wmfs/overlay" >/dev/null 2>&1 || :
		hypr dispatch "hl.dsp.exec_cmd(\"env PATH=$bin:$PATH quickshell -n -p $conf/wmfs/overlay\")" >/dev/null; fi
fi
have claude || echo "Note: no claude here. Claude Code: https://claude.com/claude-code"
say "Done."
echo "Open a new terminal, start claude, type /wmfs and say what you want.${voice:+ Or hold Right Alt and say it.}"
echo "Restart your browser once, so that pages can be read. To undo all: install.sh remove"
}
main "$@"
