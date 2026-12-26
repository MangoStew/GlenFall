#!/usr/bin/env python3
"""voxtype.py MODEL: voxtype transcribes with this Parakeet model. Changes three
lines of ~/.config/voxtype/config.toml, and nothing if it isn't on whisper.
(`voxtype setup model --set` writes it under [whisper], where it doesn't work.)"""
import os, re, shutil, subprocess, sys, tomllib

conf = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "voxtype", "config.toml")
if not os.path.exists(conf):
    if not os.path.exists("/etc/voxtype/config.toml"):
        sys.exit("voxtype has no config.toml yet: run voxtype setup, then this again")
    os.makedirs(os.path.dirname(conf), exist_ok=True)
    shutil.copyfile("/etc/voxtype/config.toml", conf)
text = open(conf).read()
old = tomllib.loads(text)
if old.get("engine", "whisper") != "whisper":
    print(f"{conf}: engine {old['engine']}, left as it is")
    sys.exit()
line = 'engine = "parakeet"'
if "engine" in old:
    text = re.sub(r'(?m)^engine\s*=.*$', line, text, count=1)
else:  # before the first table
    m = re.search(r"(?m)^\[", text)
    at = m.start() if m else len(text)
    text = text[:at] + f'# wmfs: hears better than whisper\'s base.en. Back: engine = "whisper"\n{line}\n\n' + text[at:]
if "parakeet" not in old:
    text = text.rstrip("\n") + f'\n\n[parakeet]\nmodel = "{sys.argv[1]}"\n'
elif "model" in old["parakeet"]:
    head, rest = re.split(r"(?m)^(?=\[parakeet\])", text, maxsplit=1)
    text = head + re.sub(r"(?m)^model\s*=.*$", f'model = "{sys.argv[1]}"', rest, count=1)
else:
    text = re.sub(r"(?m)^\[parakeet\].*$", lambda m: f'{m[0]}\nmodel = "{sys.argv[1]}"', text, count=1)
new = tomllib.loads(text)
assert new["engine"] == "parakeet" and new["parakeet"]["model"] == sys.argv[1], "config.toml is written in a way that I don't know"
shutil.copyfile(conf, conf + ".before")
open(conf, "w").write(text)
print(f"{conf}: engine parakeet (before: {conf}.before)")
if not os.environ.get("WMFS_TEST"):
    subprocess.run(["systemctl", "--user", "try-restart", "voxtype.service"], stderr=subprocess.DEVNULL)
