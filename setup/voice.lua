-- What you say goes to the Claude that uses /wmfs, with Return, whatever has the
-- focus; if none is open, one is started. Right Alt: while it is held. SUPER +
-- SHIFT + V: each sentence by itself, until it is pressed again. code:108 is the
-- key itself: its name changes with the layout, and where Alt and Super are swapped.
local voice = "env PATH=$HOME/.local/bin:$PATH ${XDG_CONFIG_HOME:-$HOME/.config}/p9wm/scripts/voice"
if o and o.bind_hold then -- Omarchy, whose dictation has Right Alt otherwise
	o.bind("SUPER + SHIFT + V", "Voice to Claude, sentence by sentence", voice)
	pcall(hl.unbind, "ALT + Alt_R")
	o.bind_hold("code:108", "Talk to Claude (hold)", voice .. " hold", "Talk to Claude (let go)", voice .. " said", { ignore_mods = true })
else
	hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd(voice))
	hl.bind("code:108", hl.dsp.exec_cmd(voice .. " hold"), { ignore_mods = true })
	hl.bind("code:108", hl.dsp.exec_cmd(voice .. " said"), { ignore_mods = true, release = true, transparent = true, non_consuming = true })
end
-- With Shift, held first: a task of its own, beside what is at work. The key counts as a modifier itself, which one is the layout's.
for _, m in ipairs({ "SHIFT", "SHIFT + ALT", "SHIFT + SUPER", "SHIFT + MOD5" }) do
	hl.bind(m .. " + code:108", hl.dsp.exec_cmd(voice .. " fresh"))
end
-- What was heard and what Claude answers, on the screen
hl.on("hyprland.start", function()
	hl.exec_cmd('d="${XDG_CONFIG_HOME:-$HOME/.config}/wmfs/overlay"; [ -e "$d/shell.qml" ] && command -v quickshell && PATH=$HOME/.local/bin:$PATH exec quickshell -n -p "$d"')
end)
