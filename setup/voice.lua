-- What you say goes to the Claude that uses /wmfs, with Return, whatever has the
-- focus; if none is open, one is started. Right Alt: while it is held. SUPER +
-- SHIFT + V: each sentence by itself, until it is pressed again.
local voice = "env PATH=$HOME/.local/bin:$PATH ${XDG_CONFIG_HOME:-$HOME/.config}/p9wm/scripts/voice"
if o and o.bind_hold then -- Omarchy, whose dictation has Right Alt otherwise
	o.bind("SUPER + SHIFT + V", "Voice to Claude, sentence by sentence", voice)
	pcall(hl.unbind, "ALT + Alt_R")
	o.bind_hold("ALT + Alt_R", "Talk to Claude (hold)", voice .. " hold", "Talk to Claude (let go)", voice .. " said", { ignore_mods = true })
else
	hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd(voice))
	hl.bind("ALT + Alt_R", hl.dsp.exec_cmd(voice .. " hold"), { ignore_mods = true })
	hl.bind("ALT + Alt_R", hl.dsp.exec_cmd(voice .. " said"), { ignore_mods = true, release = true, transparent = true, non_consuming = true })
end
