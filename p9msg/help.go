package main

import "github.com/MangoStew/GlenFall/internal/usage"

// topic is the help that args ask for, as -rh, -r -h or do -h; "" if none.
func topic(args []string) string {
	switch {
	case len(args) == 1:
		return topics[args[0]]
	case len(args) == 2 && usage.Asked(args[1]):
		return topics[args[0]+"h"]
	}
	return ""
}

var topics = map[string]string{
	"runh": `usage: p9msg run [-b] [-in N] [-t SECONDS] COMMAND...

Open a terminal on the screen, put COMMAND and Return into it as from the
keyboard, where the user sees it, wait until it is done and print its output.
The keys go to that window whatever has the focus, and are checked to be there.
The exit status is the command's; the terminal stays open.
  -b           don't wait, for what goes on as top does: print only the number
               of its window. If it ends at once, as without -b
  -in N        type into window N, a terminal at its prompt, not a new one
  -t SECONDS   how long to wait, 30 if not given. Then p9msg fails with
               status 124, and the command still runs

  p9msg run 'uname -r | tee ~/kernel'
  p9msg run -in 14 make
  n=$(p9msg run -b 'tail -f log') && p9msg wait win/$n/text ready

COMMAND can be long and have many lines, so this writes a file there:

  p9msg run "cat >~/bin/a <<'EOF'
  ...
  EOF"

It says which window it was: read all of it with p9msg -r win/N/text. It works in
foot with bash, once setup.sh was run.
`,
	"scripth": `usage: p9msg script
       p9msg script NAME [ARG...]

List the scripts in ~/.config/p9wm/scripts, or run one.

To add one, put a file there. Its name is the command; the first comment in it
says how to call it and what it does, and is what the list shows. It must
be executable and start with #!/bin/sh or the like.

  #!/bin/sh
  # check DIR: run make test there in a new terminal; its output and status
  exec p9msg run "cd '$1' && make test"

A script can call others: p9msg script NAME.
`,
	"waith": `usage: p9msg wait [-t SECONDS] FILE REGEXP

Read a file of the desktop until a line of it matches REGEXP; print that line.
After SECONDS, 10 if not given, print what the file has, and fail.

  p9msg wait win/14/text 'tests? passed'
  p9msg wait windows 'title="Report'
`,
	"shoth": `usage: p9msg shot [-in N] [-r X0,Y0,X1,Y1] [-s [-t SECONDS]] FILE.jpg | FILE.png

Save a picture of the screen, or of less, which is quicker to send and to read.
  -in N            only window N, without its border, even if others cover it
  -r X0,Y0,X1,Y1   only that part of the screen, or of window N
  -s               first wait until it no longer changes: a page that loads.
                   A second at least, and at most 8, or -t SECONDS

  p9msg shot -in 14 a.jpg
  p9msg shot -r 0,0,1366,56 bar.png

p9msg -r windows says where the windows are. The words
in a terminal are p9msg -r win/N/text. The JPEG is a tenth of the PNG or less.
`,
	"-mh": `usage: p9msg MESSAGE...

Messages for the desktop, as wmfs has them:
  do terminal                    a new terminal; do terminal background: unseen
  do view WORKSPACE              go there
  new COMMAND                    run it
  background COMMAND             the same, its windows on a workspace that nobody uses

For one window, by its number: p9msg -w win/3/ctl MESSAGE (p9msg -r win/README).
The p9wm of Plan9Linux has others: p9msg -r README there.
`,
	"-rh": `usage: p9msg -r FILE

Print a file of the desktop: windows, screens, workspaces, clipboard, media,
win/N/text, win/N/elements ... All of them: p9msg -r README, p9msg -r win/README
`,
	"-fh": `usage: p9msg -f FILE

Print a file's lines as they come, until it is interrupted: for a server that
has such files, as p9wm's event. Of wmfs no read waits: read events again.
`,
	"-wh": `usage: p9msg -w FILE TEXT...

Write to a file of the desktop; without TEXT, what comes by a pipe:
  win/N/type 'some text'         win/N/keys ctrl-c
  win/N/ctl 'workspace 2'        win/N/elements 'press Save'
  clipboard TEXT                 media pause
  notify TEXT                    workspaces 3
All of them: p9msg -r README, p9msg -r win/README
`,
}
