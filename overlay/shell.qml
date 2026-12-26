// What you see while you talk to Claude: that it listens, what it heard, that it
// works, its answer for a few seconds. scripts/voice tells it what to show:
//	quickshell ipc -p DIR call glenfall say '{"kind":"answer","text":"Done."}'
// kind: listening heard answer asks note, or "" for nothing. It looks like Hyprland's
// windows: border, rounding, gaps, font and colours are read from there, and
// from Omarchy's theme if there is one, anew each time that it appears.
//@ pragma UseQApplication
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
	id: root

	property string kind: ""
	property string said: ""
	property string text: ""
	property string win: ""
	property int ms: 0
	property bool folded: false // it works for some time: only a small sign
	property var screen: null

	function show(m) {
		if (kind === "") theme.read()
		// the monitor that is looked at, and there it stays till it is gone
		if (kind === "" || !screen) {
			const f = Hyprland.focusedMonitor
			screen = Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0]
		}
		if (m.kind === "heard") said = m.text || ""
		if (m.kind === "listening" || m.kind === "note") said = ""
		text = m.text || ""
		win = m.win || win
		ms = m.ms || { heard: 180000, listening: 60000, asks: 20000 }[m.kind] || 5000
		folded = false
		kind = m.kind || ""
		away.restart()
		if (kind === "heard") fold.restart(); else fold.stop()
	}

	IpcHandler {
		target: "glenfall"
		function say(json: string): void { root.show(JSON.parse(json)) }
	}
	Timer { id: away; interval: root.ms; running: false; onTriggered: over.hovered ? restart() : root.kind = "" }
	Timer { id: fold; interval: 3000; onTriggered: root.folded = true }

	QtObject {
		id: theme
		property color background: "#111111"
		property color foreground: "#dddddd"
		property color muted: "#888888"
		property color urgent: "#e06c75"
		property var border: ["#888888"]
		property bool upright: false // the border's colours go from top to bottom
		property int thick: 1
		property int round: 0
		property int gap: 10
		property bool moves: true
		property string font: "sans-serif"

		function read() { if (!reader.running) reader.running = true }
		function take(s) {
			const o = {}
			for (const j of s.match(/\{[^{}]*\}/g) || []) {
				try { const v = JSON.parse(j); o[v.option] = v } catch (e) {}
			}
			const hex = c => "#" + c.padStart(8, "0") // both have aarrggbb
			const g = o["general:col.active_border"]
			if (g && g.gradient) {
				const l = g.gradient.split(" ")
				const deg = parseInt(l.find(x => x.endsWith("deg")) || "0")
				border = l.filter(x => !x.endsWith("deg")).map(hex)
				upright = Math.abs(Math.sin(deg * Math.PI / 180)) > 0.71
			}
			const n = (k, d) => o[k] && o[k].int !== undefined ? o[k].int : d
			thick = n("general:border_size", 1)
			round = n("decoration:rounding", 0)
			moves = o["animations:enabled"] ? (o["animations:enabled"].bool ?? o["animations:enabled"].int === 1) : true
			const css = o["general:gaps_out"]
			if (css && css.css) gap = parseInt(css.css.split(" ")[2])
			const c = {}
			for (const l of s.split("\n")) { const m = l.match(/^(\w+)\s*=\s*"(#[0-9a-fA-F]{6,8})"/); if (m) c[m[1]] = m[2] }
			const bg = o["misc:background_color"]
			background = c.background || (bg && bg.int !== undefined ? "#" + (bg.int & 0xffffff).toString(16).padStart(6, "0") : "#111111")
			const dark = background.hslLightness < 0.5
			foreground = c.foreground || (dark ? "#dddddd" : "#222222")
			muted = Qt.rgba(foreground.r * 0.62 + background.r * 0.38, foreground.g * 0.62 + background.g * 0.38, foreground.b * 0.62 + background.b * 0.38, 1)
			urgent = c.red || "#e06c75"
			const f = o["misc:font_family"]
			font = f && f.set && f.str ? f.str : c.background ? "monospace" : "sans-serif"
		}
	}
	Process {
		id: reader
		running: true
		command: ["sh", "-c", "for o in general:col.active_border general:border_size general:gaps_out decoration:rounding animations:enabled misc:font_family misc:background_color; do hyprctl -j getoption $o; done; cat ~/.config/omarchy/current/theme/colors.toml ~/.local/state/omarchy/current/theme/colors.toml 2>/dev/null"]
		stdout: StdioCollector { onStreamFinished: theme.take(this.text) }
	}
	Connections {
		target: Hyprland
		function onRawEvent(e) { if (e.name === "configreloaded" && root.kind !== "") theme.read() }
	}
	Process { id: go; command: ["p9msg", "-w", "win/" + root.win + "/ctl", "focus"] }

	PanelWindow {
		id: panel
		screen: root.screen
		visible: root.kind !== ""
		color: "transparent"
		anchors.bottom: true
		margins.bottom: 2 * theme.gap + theme.thick + 6 // clear of the edge of the windows below
		exclusiveZone: 0
		implicitWidth: Math.ceil(card.width)
		implicitHeight: Math.ceil(card.height)
		WlrLayershell.layer: WlrLayer.Overlay
		WlrLayershell.namespace: "glenfall"
		WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

		Rectangle { // the border, as a window that has the focus has it
			id: card
			readonly property color tint: root.kind === "asks" ? theme.urgent : theme.border[0]
			readonly property int room: Math.min(560, (root.screen ? root.screen.width : 800) - 2 * theme.gap)
			width: row.width + 2 * (14 + theme.thick)
			height: row.height + 2 * (10 + theme.thick)
			radius: theme.round > 0 ? theme.round + theme.thick : 0
			gradient: Gradient {
				orientation: theme.upright ? Gradient.Vertical : Gradient.Horizontal
				GradientStop { position: 0; color: card.tint }
				GradientStop { position: 1; color: root.kind === "asks" ? theme.urgent : theme.border[theme.border.length - 1] }
			}
			Rectangle {
				anchors.fill: parent
				anchors.margins: theme.thick
				radius: theme.round
				color: theme.background
			}

			Row {
				id: row
				anchors.centerIn: parent
				spacing: 12

				Item { // the parachute
					id: chute
					width: 22; height: 24
					anchors.verticalCenter: parent.verticalCenter
					transformOrigin: Item.Top
					readonly property bool busy: root.kind === "heard"
					SequentialAnimation on rotation {
						running: chute.busy && theme.moves && panel.visible
						loops: Animation.Infinite
						onRunningChanged: if (!running) chute.rotation = 0
						NumberAnimation { to: 14; duration: 900; easing.type: Easing.InOutSine }
						NumberAnimation { to: -14; duration: 900; easing.type: Easing.InOutSine }
					}
					SequentialAnimation on opacity {
						running: root.kind === "listening" && theme.moves && panel.visible
						loops: Animation.Infinite
						onRunningChanged: if (!running) chute.opacity = 1
						NumberAnimation { to: 0.35; duration: 600; easing.type: Easing.InOutSine }
						NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
					}
					Shape {
						anchors.fill: parent
						preferredRendererType: Shape.CurveRenderer
						ShapePath { // the canopy, scalloped below
							fillColor: card.tint; strokeWidth: -1
							startX: 1; startY: 11
							PathCubic { x: 21; y: 11; control1X: 1; control1Y: -2.5; control2X: 21; control2Y: -2.5 }
							PathQuad { x: 14.3; y: 11; controlX: 17.7; controlY: 8 }
							PathQuad { x: 7.7; y: 11; controlX: 11; controlY: 8 }
							PathQuad { x: 1; y: 11; controlX: 4.3; controlY: 8 }
						}
						ShapePath { // the lines
							fillColor: "transparent"; strokeColor: card.tint; strokeWidth: 1.2
							startX: 1.6; startY: 11
							PathLine { x: 11; y: 21 }
							PathLine { x: 20.4; y: 11 }
							PathMove { x: 7.7; y: 11 }
							PathLine { x: 11; y: 21 }
							PathLine { x: 14.3; y: 11 }
						}
					}
					Rectangle { x: 8.8; y: 19.4; width: 4.4; height: 4.4; radius: 2.2; color: card.tint }
				}

				Column {
					anchors.verticalCenter: parent.verticalCenter
					spacing: 3
					Line { // what was said, above the answer
						text: root.said
						visible: root.said !== "" && (root.kind === "answer" || root.kind === "asks")
						color: theme.muted
						font.pixelSize: 13
						maximumLineCount: 1
						wrapMode: Text.NoWrap
					}
					Line {
						text: root.kind === "listening" ? (root.text || "Listening") : root.folded ? "Working" : root.text
						color: root.folded ? theme.muted : theme.foreground
						font.pixelSize: 16
						maximumLineCount: 4
						wrapMode: Text.Wrap
					}
				}
			}
			HoverHandler { id: over }
			TapHandler { // to that Claude
				onTapped: { if (root.win !== "") go.running = true; root.kind = "" }
			}
		}
	}

	component Line: Text {
		id: line
		font.family: theme.font
		textFormat: Text.PlainText
		elide: Text.ElideRight
		width: Math.min(Math.ceil(Math.max(whole.width, whole.advanceWidth)) + 2, card.room - 70)
		TextMetrics { id: whole; font: line.font; text: line.text }
	}
}
