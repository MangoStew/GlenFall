// What you see while you talk to Claude: that it listens, what it heard, each
// step that it takes, its answer for a few seconds. scripts/voice tells it:
//	quickshell ipc -p DIR call glenfall say '{"kind":"answer","text":"Done.","result":"ok"}'
// kind: listening doing answer asks note, or "" for nothing; result: ok, bad, or
// not known; task: 1 to 4 for a small card of its own, at the right. It looks like Hyprland's windows: border, rounding, gaps, font and
// colours are read from there, and from Omarchy's theme if there is one, anew
// each time that it appears. Without any movement: touch ~/.config/wmfs/still
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
	id: root

	property string kind: ""
	property string look: "note" // the last kind that wasn't nothing: it leaves as it was
	property string result: ""
	property string said: ""
	property string text: ""
	property string win: ""
	property string step: "" // of what it does, the part right now
	property int secs: 0 // since it was asked
	property int ms: 5000
	property var screen: null
	readonly property bool busy: look === "doing"
	readonly property color tint: look === "asks" ? theme.urgent
		: look === "answer" && result === "ok" ? theme.good
		: look === "answer" && result === "bad" ? theme.warning : theme.border[0]

	function show(m) {
		if (!m.kind) { kind = ""; return }
		if (kind === "") theme.read()
		// the monitor that is looked at, and there it stays till it is gone
		if (kind === "" || !screen) {
			const f = Hyprland.focusedMonitor
			screen = Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0]
		}
		const fresh = m.kind === "doing" && (m.said !== said || look !== "doing" && look !== "asks" || kind === "")
		if (fresh) { secs = 0; steps.clear(); step = ""; text = "" }
		if (m.said) said = m.said
		if (m.kind === "listening" || m.kind === "note") said = ""
		if (m.kind === "doing") {
			const now = m.step || ""
			if (step && now !== step) ticked(step)
			else if (!step && text && m.text !== text && text !== "Thinking") ticked(text)
			step = now
		}
		text = m.text || ""
		win = m.win || win
		result = m.result || ""
		ms = m.ms || { doing: 45000, listening: 60000, asks: 20000 }[m.kind] || 5000
		look = kind = m.kind
		away.restart()
	}
	function ticked(s) {
		if (steps.count && steps.get(steps.count - 1).name === s) return
		steps.append({ name: s })
		if (steps.count > 3) steps.remove(0)
	}
	ListModel { id: steps }

	IpcHandler {
		target: "glenfall"
		function say(json: string): void {
			const m = JSON.parse(json)
			if (m.task) { const c = cards.instances.find(c => c.modelData === m.task); if (c) c.show(m) } else root.show(m)
		}
	}
	Timer { id: away; interval: root.ms; onTriggered: over.hovered ? restart() : root.kind = "" }
	Timer { interval: 1000; repeat: true; running: root.kind === "doing"; onTriggered: root.secs++ }

	QtObject {
		id: theme
		property color background: "#111111"
		property color foreground: "#dddddd"
		property color muted: "#888888"
		property color urgent: "#e06c75"
		property color good: "#98c379"
		property color warning: "#e5c07b"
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
			moves = !/^still$/m.test(s)
			const css = o["general:gaps_out"]
			if (css && css.css) gap = parseInt(css.css.split(" ")[2])
			const c = {}
			for (const l of s.split("\n")) { const m = l.match(/^(\w+)\s*=\s*"(#[0-9a-fA-F]{6,8})"/); if (m) c[m[1]] = m[2] }
			const bg = o["misc:background_color"]
			background = c.background || (bg && bg.int !== undefined ? "#" + (bg.int & 0xffffff).toString(16).padStart(6, "0") : "#111111")
			const dark = background.hslLightness < 0.5
			foreground = c.foreground || (dark ? "#dddddd" : "#222222")
			muted = mix(foreground, background, 0.38)
			urgent = c.red || "#e06c75"
			good = c.green || (dark ? "#98c379" : "#4f8a2f")
			warning = c.yellow || (dark ? "#e5c07b" : "#a87400")
			const f = o["misc:font_family"]
			font = f && f.set && f.str ? f.str : c.background ? "monospace" : "sans-serif"
		}
		function mix(a, b, k) { return Qt.rgba(a.r * (1 - k) + b.r * k, a.g * (1 - k) + b.g * k, a.b * (1 - k) + b.b * k, 1) }
	}
	Process {
		id: reader
		running: true
		command: ["sh", "-c", "for o in general:col.active_border general:border_size general:gaps_out decoration:rounding misc:font_family misc:background_color; do hyprctl -j getoption $o; done; [ ! -e \"${XDG_CONFIG_HOME:-$HOME/.config}/wmfs/still\" ] || echo still; cat ~/.config/omarchy/current/theme/colors.toml ~/.local/state/omarchy/current/theme/colors.toml 2>/dev/null"]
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
		visible: root.kind !== "" || card.opacity > 0
		color: "transparent"
		anchors.bottom: true
		margins.bottom: 2 * theme.gap + theme.thick + 6 - edge // clear of the edge of the windows below
		exclusiveZone: 0
		readonly property int edge: 14 // room around the card, for what flies
		implicitWidth: card.room + 2 * edge
		implicitHeight: 300
		mask: root.busy ? through : whole // while Claude works, a click there is meant for what is below
		Region { id: whole; item: card }
		Region { id: through }
		WlrLayershell.layer: WlrLayer.Overlay
		WlrLayershell.namespace: "glenfall"
		WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

		Item {
			id: card
			readonly property int room: Math.min(760, (root.screen ? root.screen.width : 800) - 2 * theme.gap)
			readonly property bool here: root.kind !== ""
			width: row.width + 2 * (20 + theme.thick)
			height: row.height + 2 * (15 + theme.thick)
			anchors.horizontalCenter: parent.horizontalCenter
			y: parent.height - height - panel.edge + (here ? 0 : 10)
			opacity: here ? 1 : 0
			scale: here ? 1 : 0.94
			transformOrigin: Item.Bottom
			Behavior on width { enabled: theme.moves && card.opacity > 0.5; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
			Behavior on height { enabled: theme.moves && card.opacity > 0.5; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
			Behavior on opacity { enabled: theme.moves; NumberAnimation { duration: 180 } }
			Behavior on scale { enabled: theme.moves; NumberAnimation { duration: 280; easing.type: Easing.OutBack } }

			Rectangle { // the border, as a window that has the focus has it
				anchors.fill: parent
				radius: theme.round > 0 ? theme.round + theme.thick : 0
				readonly property bool plain: root.busy || root.tint === theme.border[0]
				gradient: Gradient {
					orientation: theme.upright ? Gradient.Vertical : Gradient.Horizontal
					GradientStop { position: 0; color: root.tint }
					GradientStop { position: 1; color: root.look === "asks" || root.look === "answer" && root.result ? root.tint : theme.border[theme.border.length - 1] }
				}
			}
			Shape { // while it works a light runs around it
				anchors.fill: parent
				visible: root.busy && theme.moves
				ShapePath {
					strokeWidth: -1
					fillGradient: ConicalGradient {
						id: light
						centerX: card.width / 2; centerY: card.height / 2
						GradientStop { position: 0; color: theme.mix(root.tint, theme.foreground, 0.75) }
						GradientStop { position: 0.12; color: root.tint }
						GradientStop { position: 0.5; color: theme.mix(root.tint, theme.background, 0.75) }
						GradientStop { position: 0.94; color: theme.mix(root.tint, theme.background, 0.6) }
						GradientStop { position: 1; color: theme.mix(root.tint, theme.foreground, 0.75) }
					}
					PathRectangle { width: card.width; height: card.height; radius: theme.round > 0 ? theme.round + theme.thick : 0 }
				}
				NumberAnimation { target: light; property: "angle"; from: 360; to: 0; duration: 2600; loops: Animation.Infinite; running: root.busy && theme.moves && panel.visible }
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
				spacing: 18
				Badge { id: badge; anchors.verticalCenter: parent.verticalCenter }
				Column {
					anchors.verticalCenter: parent.verticalCenter
					spacing: 5
					Line { // what was said
						text: root.said
						visible: root.said !== "" && root.look !== "listening"
						color: theme.muted
						font.pixelSize: 15
					}
					Line { // what it does, or its answer
						id: main
						text: root.look === "listening" ? (root.text || "Listening") : root.text
						color: theme.foreground
						font.pixelSize: 21
						maximumLineCount: 4
						wrapMode: Text.Wrap
						onTextChanged: if (theme.moves) comes.restart()
						transform: Translate { id: slide }
						ParallelAnimation {
							id: comes
							NumberAnimation { target: main; property: "opacity"; from: 0; to: 1; duration: 240 }
							NumberAnimation { target: slide; property: "y"; from: 9; to: 0; duration: 280; easing.type: Easing.OutCubic }
						}
					}
					Repeater { // what is done, with a check
						model: root.busy ? steps : null
						Row {
							required property string name
							spacing: 9
							Tick { width: 14; height: 14; stroke: 2.2; color: theme.good; anchors.verticalCenter: parent.verticalCenter; Component.onCompleted: draw() }
							Line { text: parent.name; color: theme.muted; font.pixelSize: 15; less: 23 }
						}
					}
					Row { // and what it is at, and for how long
						visible: root.busy && (root.step !== "" || root.secs > 2)
						spacing: 9
						Arc { width: 14; height: 14; stroke: 2.2; color: root.tint; turns: 900; anchors.verticalCenter: parent.verticalCenter }
						Line {
							text: (root.step ? root.step + "  " : "") + (root.secs > 2 ? root.secs + " s" : "")
							color: root.tint
							font.pixelSize: 15
							less: 23
						}
					}
				}
			}
			HoverHandler { id: over }
			TapHandler { // to that Claude
				onTapped: { if (root.win !== "") go.running = true; root.kind = "" }
			}
		}
	}

	// Tasks that run beside: a small card each, one above the other in the corner.
	property var shown: [] // whose cards show, the lowest first
	Variants {
		id: cards
		model: [1, 2, 3, 4]
		PanelWindow {
			id: small
			required property int modelData
			property string kind: ""
			property string look: "doing"
			property string said: ""
			property string text: ""
			property string step: ""
			property string result: ""
			property int secs: 0
			readonly property bool busy: look === "doing"
			readonly property color tint: busy ? theme.border[0] : result === "bad" ? theme.warning : theme.good
			readonly property int at: root.shown.indexOf(modelData)

			function show(m) {
				if (!m.kind) { leave(); return }
				if (kind === "") {
					theme.read()
					const f = Hyprland.focusedMonitor
					screen = Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0]
					secs = 0
					root.shown = root.shown.concat([modelData])
				} else if (m.kind === "doing" && look !== "doing") secs = 0
				said = m.said || said
				text = m.text || ""
				step = m.step || ""
				result = m.result || ""
				look = kind = m.kind
				gone.interval = m.ms || 45000
				gone.restart()
				if (kind === "answer") tick.draw()
			}
			function leave() { kind = ""; root.shown = root.shown.filter(n => n !== modelData) }
			Timer { id: gone; onTriggered: onit.hovered ? restart() : small.leave() }
			Timer { interval: 1000; repeat: true; running: small.kind === "doing"; onTriggered: small.secs++ }
			Process { id: open; command: ["p9msg", "script", "voice", "open", String(small.modelData)] }

			visible: kind !== ""
			color: "transparent"
			anchors { bottom: true; right: true }
			margins { bottom: theme.gap + theme.thick + 6 + Math.max(0, at) * (height + 8); right: theme.gap + theme.thick + 6 }
			exclusiveZone: 0
			implicitWidth: 380
			implicitHeight: 92
			mask: busy ? none : all // as with the large one
			Region { id: all; item: box }
			Region { id: none }
			WlrLayershell.layer: WlrLayer.Overlay
			WlrLayershell.namespace: "glenfall-task"
			WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

			Rectangle {
				id: box
				anchors.fill: parent
				radius: theme.round
				color: theme.background
				border { width: Math.max(1, theme.thick); color: small.tint }
				Item {
					id: sign_
					x: 16; width: 30; height: 30
					anchors.verticalCenter: parent.verticalCenter
					Arc { anchors.fill: parent; stroke: 3; color: small.tint; visible: small.busy; still: !small.visible }
					Tick { id: tick; anchors.fill: parent; stroke: 3.5; color: small.tint; visible: !small.busy && small.result !== "bad" }
					Text { anchors.centerIn: parent; text: small.busy ? small.modelData : "!"; visible: small.busy || small.result === "bad"; color: small.tint; font { family: theme.font; pixelSize: small.busy ? 14 : 26; bold: true } }
				}
				Column {
					anchors { left: sign_.right; right: parent.right; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter }
					spacing: 3
					Words { text: small.said; color: theme.muted; font.pixelSize: 13 }
					Words { text: small.text; color: theme.foreground; font.pixelSize: 16; wrapMode: Text.Wrap; maximumLineCount: small.busy ? 1 : 3 }
					Words { visible: small.busy; text: (small.step ? small.step + "  " : "") + (small.secs > 2 ? small.secs + " s" : ""); color: small.tint; font.pixelSize: 13 }
				}
				HoverHandler { id: onit }
				TapHandler { onTapped: { open.running = true; small.leave() } } // the talk goes on in a terminal
			}
		}
	}
	component Words: Text {
		width: parent.width
		font.family: theme.font
		textFormat: Text.PlainText
		elide: Text.ElideRight
	}

	// The sign at the left: the parachute in a ring that turns while it works,
	// and closes around a check, a "!" or a cross.
	component Badge: Item {
		id: sign
		width: 58; height: 58
		readonly property bool ok: root.look === "answer" && root.result === "ok"
		readonly property bool bad: root.look === "answer" && root.result === "bad" || root.look === "asks"
		readonly property bool flies: !ok && !bad
		onOkChanged: if (ok) { check.draw(); if (theme.moves) { pop.restart(); burst.restart() } }
		onBadChanged: if (bad && theme.moves) shake.restart()

		Rectangle { // it goes out from the ring once
			id: wave
			anchors.centerIn: parent
			width: 58; height: 58; radius: 29
			color: "transparent"; border.color: root.tint; border.width: 2
			opacity: 0
		}
		Rectangle {
			anchors.fill: parent
			radius: 29
			color: Qt.alpha(root.tint, sign.flies ? 0.07 : 0.16)
			border.color: Qt.alpha(root.tint, sign.flies ? 0.22 : 1)
			border.width: sign.flies ? 2 : 2.5
			Behavior on color { ColorAnimation { duration: 250 } }
		}
		Arc { anchors.fill: parent; stroke: 3; color: root.tint; visible: root.busy; turns: 1300 }

		Item { // the parachute
			id: chute
			anchors.centerIn: parent
			anchors.verticalCenterOffset: 2
			width: 22 * 1.45; height: 24 * 1.45
			transformOrigin: Item.Top
			opacity: sign.flies ? 1 : 0
			scale: sign.flies ? 1 : 0.4
			Behavior on opacity { enabled: theme.moves; NumberAnimation { duration: 160 } }
			Behavior on scale { enabled: theme.moves; NumberAnimation { duration: 200 } }
			SequentialAnimation on rotation {
				running: root.busy && theme.moves && panel.visible
				loops: Animation.Infinite
				onRunningChanged: if (!running) chute.rotation = 0
				NumberAnimation { to: 14; duration: 900; easing.type: Easing.InOutSine }
				NumberAnimation { to: -14; duration: 900; easing.type: Easing.InOutSine }
			}
			SequentialAnimation {
				running: root.look === "listening" && theme.moves && panel.visible
				loops: Animation.Infinite
				ParallelAnimation {
					NumberAnimation { target: wave; property: "scale"; from: 0.7; to: 1.15; duration: 1000; easing.type: Easing.OutCubic }
					NumberAnimation { target: wave; property: "opacity"; from: 0.8; to: 0; duration: 1000 }
				}
				PauseAnimation { duration: 200 }
			}
			Shape {
				width: 22; height: 24; scale: 1.45; transformOrigin: Item.TopLeft
				preferredRendererType: Shape.CurveRenderer
				ShapePath { // the canopy, scalloped below
					fillColor: root.tint; strokeWidth: -1
					startX: 1; startY: 11
					PathCubic { x: 21; y: 11; control1X: 1; control1Y: -2.5; control2X: 21; control2Y: -2.5 }
					PathQuad { x: 14.3; y: 11; controlX: 17.7; controlY: 8 }
					PathQuad { x: 7.7; y: 11; controlX: 11; controlY: 8 }
					PathQuad { x: 1; y: 11; controlX: 4.3; controlY: 8 }
				}
				ShapePath { // the lines
					fillColor: "transparent"; strokeColor: root.tint; strokeWidth: 1.2
					startX: 1.6; startY: 11
					PathLine { x: 11; y: 21 }
					PathLine { x: 20.4; y: 11 }
					PathMove { x: 7.7; y: 11 }
					PathLine { x: 11; y: 21 }
					PathLine { x: 14.3; y: 11 }
				}
				ShapePath {
					fillColor: root.tint; strokeWidth: -1
					PathAngleArc { centerX: 11; centerY: 21.6; radiusX: 2.2; radiusY: 2.2; startAngle: 0; sweepAngle: 360 }
				}
			}
		}
		Tick { id: check; anchors.centerIn: parent; width: 30; height: 30; stroke: 4; color: root.tint; visible: sign.ok }
		Item { // "!"
			anchors.centerIn: parent
			width: 5; height: 28
			visible: sign.bad
			Rectangle { width: 5; height: 18; radius: 2.5; color: root.tint }
			Rectangle { y: 23; width: 5; height: 5; radius: 2.5; color: root.tint }
		}
		Repeater { // a small burst, in the theme's colours
			model: 10
			Rectangle {
				required property int index
				readonly property real a: index * Math.PI / 5 + 0.3
				x: 29 - width / 2 + Math.cos(a) * burst.far * (index % 2 ? 1 : 0.8)
				y: 29 - height / 2 + Math.sin(a) * burst.far * (index % 2 ? 1 : 0.8)
				width: index % 2 ? 5 : 4; height: width; radius: index % 3 ? width / 2 : 0
				color: [theme.good, theme.border[0], theme.warning, theme.urgent][index % 4]
				opacity: burst.running ? Math.min(1, 2.4 * (1 - burst.far / 48)) : 0
			}
		}
		NumberAnimation { id: burst; property real far: 0; target: burst; property: "far"; from: 18; to: 48; duration: 620; easing.type: Easing.OutCubic }
		ParallelAnimation {
			id: pop
			SequentialAnimation {
				NumberAnimation { target: sign; property: "scale"; from: 0.8; to: 1.12; duration: 170; easing.type: Easing.OutCubic }
				NumberAnimation { target: sign; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
			}
			NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.5; duration: 560; easing.type: Easing.OutCubic }
			NumberAnimation { target: wave; property: "opacity"; from: 0.9; to: 0; duration: 560 }
		}
		SequentialAnimation {
			id: shake
			loops: 2
			NumberAnimation { target: sign; property: "rotation"; to: 9; duration: 55 }
			NumberAnimation { target: sign; property: "rotation"; to: -9; duration: 110 }
			NumberAnimation { target: sign; property: "rotation"; to: 0; duration: 55 }
		}
	}

	component Arc: Shape { // a part of a ring, which turns
		id: arc
		property real stroke: 3
		property color color
		property int turns: 1200 // ms for one
		property real sweep: 100
		property bool still: !panel.visible
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			fillColor: "transparent"; strokeColor: arc.color; strokeWidth: arc.stroke; capStyle: ShapePath.RoundCap
			PathAngleArc {
				centerX: arc.width / 2; centerY: arc.height / 2
				radiusX: (arc.width - arc.stroke) / 2; radiusY: radiusX
				startAngle: -90; sweepAngle: arc.sweep
			}
		}
		NumberAnimation on rotation { from: 0; to: 360; duration: arc.turns; loops: Animation.Infinite; running: arc.visible && theme.moves && !arc.still }
		SequentialAnimation on sweep {
			running: arc.visible && theme.moves && !arc.still
			loops: Animation.Infinite
			NumberAnimation { to: 250; duration: 800; easing.type: Easing.InOutSine }
			NumberAnimation { to: 40; duration: 800; easing.type: Easing.InOutSine }
		}
	}

	component Tick: Shape { // a check that draws itself
		id: tick
		property real stroke: 3
		property color color
		property real drawn: 1
		function draw() { if (theme.moves) pen.restart(); else drawn = 1 }
		preferredRendererType: Shape.CurveRenderer
		NumberAnimation { id: pen; target: tick; property: "drawn"; from: 0; to: 1; duration: 380; easing.type: Easing.OutCubic }
		// two strokes, one after the other
		readonly property real one: Math.min(1, drawn / 0.35)
		readonly property real two: Math.max(0, (drawn - 0.35) / 0.65)
		ShapePath {
			fillColor: "transparent"; strokeColor: tick.color; strokeWidth: tick.stroke; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
			startX: tick.width * 0.12; startY: tick.height * 0.54
			PathLine { x: tick.width * (0.12 + 0.27 * tick.one); y: tick.height * (0.54 + 0.27 * tick.one) }
			PathLine { x: tick.width * (0.12 + 0.27 * tick.one + 0.5 * tick.two); y: tick.height * (0.54 + 0.27 * tick.one - 0.6 * tick.two) }
		}
	}

	component Line: Text {
		id: line
		property int less: 0 // what stands before it
		font.family: theme.font
		textFormat: Text.PlainText
		elide: Text.ElideRight
		maximumLineCount: 1
		wrapMode: Text.NoWrap
		width: Math.max((root.busy ? 400 : 0) - less, Math.min(Math.ceil(Math.max(whole.width, whole.advanceWidth)) + 2, card.room - 125 - less)) // steady while it works
		TextMetrics { id: whole; font: line.font; text: line.text }
	}
}
