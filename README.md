<p align="center"><img src="art/glenfall.png" width="300" alt="Glenda, the Plan 9 bunny, in her space helmet, coming down under a parachute"></p>

# GlenFall

> [!WARNING]
> **This is an early experiment. It is not well tested, and it will probably break.** The agent can get things wrong,
> and the local dictation model isn't perfect either: it can mishear you, and what it heard is sent as it is. The agent
> you start by voice runs commands **without asking you first**. Don't use it on a computer with anything you can't afford to lose.

Tell an agent what to do on your desktop, by voice or in writing, and go on working.

It opens programs and web pages, runs commands in terminals you can see, presses buttons by their
names, fills in forms, plays and pauses music, arranges windows. It doesn't take your pointer or
your focus for that. Say *in the background* and it happens on a workspace that you don't use.

<p align="center"><a href="docs/demo.mp4"><img src="docs/demo.gif" width="720" alt="Demo, sped up: an agent finishes a browser game in the background, the theme changes, the game is played while the agent writes a post beside it"></a><br>
<b><a href="docs/demo.mp4">Watch the demo</a></b> (1:15, with music, at 1.5 times the speed). The requests were spoken by a computer voice, and the agent was told beforehand how to do them.</p>

It is for **Hyprland 0.55 or later with a Lua configuration, such as [Omarchy](https://omarchy.org)**, and
[Claude Code](https://claude.com/claude-code). Hyprland stays as it is: no patch, no plugin.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/MangoStew/GlenFall/main/install.sh | sh
```

or, to read it first:

```sh
git clone https://github.com/MangoStew/GlenFall
GlenFall/install.sh
```

It asks nothing and gets what it needs: missing packages (sudo wants your password for them), dictation
([voxtype](https://github.com/peteonrails/voxtype)) and its speech model (730 MB). `--no-voice` leaves dictation out.
The model knows **only English**; if you speak another language to it: `install.sh --any-language` (25 languages of Europe; it guesses which one, sometimes wrong).
Run it again to update. `GlenFall/install.sh remove` takes it out again.

Then restart your browser once, open a new terminal, start `claude` and type `/wmfs`.

## Use

| | |
|---|---|
| `/wmfs play The Final Countdown on YouTube` | in Claude Code; after that just write |
| hold **Right Alt**, speak, let go | goes to that agent, whatever window you are in; if none is open, one starts |
| **Super+Shift+V** | the same without hands: each sentence is sent when you pause. The key again, or "stop listening", ends it |
| hold **Shift**, then **Right Alt**, speak, let go | a new task, beside what is at work already; see below |
| "Do these **with a swarm**: ..." | several agents at once, hidden; the one you talk to hands out the work and gives you one answer. Tasks that use the same program go to one of them. Some 25% faster for small things, little for bigger ones, at 2 to 3 times the use of your plan |
| "... **in the background**" | it works on a workspace you don't use; see below |

When you speak, a small overlay ([Quickshell](https://quickshell.org)) shows what was heard, what the agent is doing right now, and its
answer for a few seconds; click an answer or a question to go to that agent (while it works, clicks go through to what is below). It takes its colours, border and font from your Hyprland or Omarchy theme.

<img src="art/overlay.png" width="640" alt="The overlay, twice: at work, with a turning ring, the steps that are done with a check and the one it is at; and done, with a big check.">

### Several tasks at once

Hold **Shift**, then Right Alt, to begin a new task while others are at work. Each one gets an agent of its own, works in the background, and has a small card in the
corner with what it does and then its answer. Right Alt alone goes to your main agent as before.

- Four work at once; the next one waits for its turn. Each uses your plan like a session of its own.
- Click an answer to go on with that task in a terminal.
- `p9msg script voice tasks` lists them, `voice stop 2` ends one, `voice stop` all, and `voice task "look up the weather"` begins one without speaking.
- They can't ask you anything while they work. Two that need the same program, other than the browser, are told to wait for each other.

It is always Claude Code that does them.

### In the background

Say or write it anywhere in what you ask:

> play The Final Countdown on YouTube **in the background**
>
> **in the background**, update the system and tell me if anything fails

- It opens everything on a workspace that is empty: 9, or the next one below that you don't use. **Super+9** takes you there, as to any other.
- Your windows, tabs, focus and pointer stay as they are, and the agent can't touch the windows you had open.
- A notification says when it is done, or if it needs you; a click on it takes you there.
- "Show me the background" shows it. "Close what is in the background" ends it.

If something asks for your password, you get a notification; a click takes you to that terminal. The agent never types it.

**Installs, downloads, updates and builds run in a terminal that you see**; the hidden ways refuse the usual commands for them. `p9msg script where godot` says
in about two seconds whether a program is here and how it starts, or how to install it (the system's packages, the AUR, Flathub).

**"Like that post"**, "open this one": it looks at your screen, does it by the button's name or else with the mouse, and looks if it worked.
A click that you didn't make? `p9msg -r clicks` lists the last ones that came from the agent, and why.

**It remembers where things are.** What the agent had to search for, a program, a script, a folder, it keeps in `~/.config/wmfs/known.md` and in the
skill, so the next one goes straight there. `p9msg script learn` shows it, `learn -f NAME` forgets one, and you can tell it yourself:
`p9msg script learn 'backup = ~/tools/backup.sh'`.

What you say is transcribed on your machine. **If it hears you badly**, an API hears better, above all names and accents:

```sh
p9msg script speech groq      # or openai, or the URL and model of any other of that kind
p9msg script speech local     # back
```

It asks for your API key and tries it first. What you say goes to that company then.

## Change the agent

Right Alt and Super+Shift+V talk to Claude Code with Haiku, and start it if none is open. To change that:

```sh
p9msg script agent codex                 # or opencode, or gemini
p9msg script agent claude --model opus   # Claude Code with another model, or other options
p9msg script agent claude                # as installed
p9msg script agent                       # which it is now
```

It counts at once; what is open stays open. Any other agent that runs in a terminal and can run shell commands goes too. `{}` is where it takes its first
request; without it the request is typed when it runs:

```sh
p9msg script agent 'myagent --ask {}'
```

An agent other than Claude Code is told to read the skill, `~/.claude/skills/wmfs/SKILL.md`, and to show you its answer with `p9msg script voice done`. What is different with it:

- It asks for permission by its own settings; `claude.json` is only for Claude Code. If it keeps commands in a sandbox, it must let `p9msg` out.
- The overlay shows its answer, but not the steps on the way.
- The swarm, and tasks begun with Shift, are always Claude Code.
- **It is new**: tried with stand-ins, not yet at work with a real Codex, OpenCode or Gemini.

To speak to one window, whatever runs in it: `p9msg -r windows` tells its number, then `p9msg script voice 12`. The same again, or "stop listening", ends it.

## How it works

`wmfs` serves the desktop as files, by 9P, the protocol of Plan 9; `p9msg` reads and writes them:

```sh
p9msg -r windows                          # every window, a line each
p9msg run 'uname -r'                      # in a new terminal; its output and exit status
p9msg -w win/3/type 'hello'               # whatever has the focus
p9msg -w win/3/elements 'press Save'
p9msg -w media pause
p9msg -r README                           # all the files
```

So any agent or script can use it, not only Claude Code. For whole jobs there are scripts: `p9msg script batch -h`.

**Whoever can open these files can do what you can on your desktop.** The socket is in
`$XDG_RUNTIME_DIR/p9/srv`, which only you can enter.

**The agent that you talk to doesn't ask before it does something.** Right Alt starts it in `~/.cache/glenfall`, and
`~/.config/wmfs/claude.json` allows it all commands and files, as nobody wants to walk to a terminal to say yes. It reads web pages, and
a page can try to talk it into something. If you want to be asked, take the names out of `"allow"` in that file; updates leave it alone.
A `claude` that you start elsewhere asks as always.

## With Plan9Linux

[Plan9Linux](https://github.com/MangoStew/Plan9Linux) is the other half: networks, processes, devices and whole
desktops of other machines as files, and `p9wm`, a window system made of them. Neither needs the other. Together:

- `p9msg` is the same in both, and finds whichever desktop runs.
- With its `p9d`, `mount /srv/wsys /wm` gives these files to `cat`, `echo` and any program, and other machines can import them.

## More

- [docs/HACKING.org](docs/HACKING.org): the code, the tests, what is missing.
- [docs/NOTES.org](docs/NOTES.org): what was measured and learned.

MIT licence. Glenda was drawn by [Renée French](https://www.instagram.com/reneefrench/); her drawing is from
[the Plan 9 site](https://9p.io/plan9/glenda.html), © Plan 9 Foundation, whose terms are there, not MIT.
The parachute, the pack and its straps were added here.
