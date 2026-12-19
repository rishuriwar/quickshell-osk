import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "Layouts.js" as Layouts

// Bottom-docked floating keyboard for Hyprland + QuickShell.
// Characters are injected literally with ydotool, so the OSK never constructs
// Shift+key chords for punctuation or uppercase letters.
ShellRoot {
    id: root

    property bool shown: false
    property string themeMode: "dark"
    property real k: 0.37
    property string fontFamily: "Outfit"
    property string iconFontFamily: "Symbols Nerd Font Mono"
    property var toolbarActions: [
        { icon: "󰈹", script: "" },
        { icon: "󰆍", script: "" },
        { icon: "                         󰌏", script: "~/scripts/osk.sh" }
    ]
    property bool capsOn: false
    property string page: "main"
    property bool autoDark: true
    property real posX: 0
    property real posY: 14
    property bool posInit: false
    property real brightness: 0.82
    property real volume: 0.62
    property bool keyboardCollapsed: false
    property var inputQueue: []
    property bool inputBusy: false
    property bool inputTimedOut: false
    property bool inputFailureActive: false
    readonly property int maxInputQueue: 128

    readonly property bool dark: themeMode === "dark" || (themeMode === "auto" && autoDark)
    readonly property real screenW: panel.screen ? panel.screen.width : 1280
    readonly property real screenH: panel.screen ? panel.screen.height : 900
    // k scales the layout from about 447 × 276 px to 894 × 552 px on large
    // displays; the dimensions automatically fit smaller screens.
    readonly property real uW: Math.max(24, Math.min(112.35,
        Math.min(screenW / 11.53, (screenH - 30) / 7.12))) * k
    readonly property real uH: 1.18 * uW
    readonly property real g: 0.15 * uW
    readonly property real p: 0.09 * uW
    readonly property real hh: 0.64 * uW
    readonly property real rg: 0.075 * uW
    readonly property real contentW: 10 * uW + 9 * g
    readonly property real winW: Math.ceil(contentW + 2 * p)
    readonly property real winH: Math.ceil(2 * p + hh + 0.10 * uW + (keyboardCollapsed ? 0 : 5 * uH + 4 * rg))
    readonly property var currentRows: page === "main" ? Layouts.main : Layouts.symbols
    readonly property var theme: dark ? darkPal : lightPal

    QtObject {
        id: darkPal
        readonly property color panel: "#111111"
        readonly property color key: "#1c1c1c"
        readonly property color keyFn: "#252525"
        readonly property color keyActive: "#383838"
        readonly property color keyBorder: "#111111"
        readonly property color label: "#FFE2F3"
        readonly property color dim: "#888888"
        readonly property color accent: "#FFE2F3"
        readonly property color track: "#292929"
        readonly property color frame: "#222222"
    }

    QtObject {
        id: lightPal
        readonly property color panel: "#f0eef5"
        readonly property color key: "#ffffff"
        readonly property color keyFn: "#e7e3ee"
        readonly property color keyActive: "#d9d0ee"
        readonly property color keyBorder: "#d8d3e2"
        readonly property color label: "#302b3c"
        readonly property color dim: "#76669a"
        readonly property color accent: "#9273dc"
        readonly property color track: "#d5d0df"
        readonly property color frame: "#d8d3e2"
    }

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function enqueueInput(command, repeatEvent, timeoutMs, recoveryEvent) {
        // Recovery releases take priority and survive ordinary queue failures.
        if (recoveryEvent) {
            inputQueue = [{
                command: command,
                repeat: false,
                timeoutMs: timeoutMs || 3000,
                recovery: true
            }]
            dispatchNextInput()
            return
        }

        // Repeat is best-effort: never build a backlog while a client is slow.
        if (repeatEvent) {
            if (inputBusy || inputQueue.length > 0) return
        }

        if (inputQueue.length >= maxInputQueue) {
            if (repeatEvent) return
            var repeatIndex = -1
            for (var i = 0; i < inputQueue.length; ++i) {
                if (inputQueue[i].repeat) {
                    repeatIndex = i
                    break
                }
            }
            if (repeatIndex >= 0) inputQueue.splice(repeatIndex, 1)
            else {
                console.warn("OSK input queue is full; dropping an input event")
                return
            }
        }

        inputQueue.push({
            command: command,
            repeat: repeatEvent === true,
            timeoutMs: timeoutMs || 3000,
            recovery: false
        })
        dispatchNextInput()
    }

    function dispatchNextInput() {
        if (inputBusy || injector.running || inputQueue.length === 0) return
        var request = inputQueue.shift()
        inputBusy = true
        inputTimedOut = false
        injector.command = request.command
        injector.running = true
        inputWatchdog.interval = request.timeoutMs
        inputWatchdog.restart()
    }

    function keepQueuedRecovery() {
        var pending = []
        for (var i = 0; i < inputQueue.length; ++i) {
            if (inputQueue[i].recovery) pending.push(inputQueue[i])
        }
        inputQueue = pending
    }

    function finishInput(exitCode) {
        if (!inputBusy) return
        inputWatchdog.stop()
        inputKillTimer.stop()
        inputBusy = false

        if (inputTimedOut) {
            keepQueuedRecovery() // discard stale keystrokes but retain an unfreeze request
            reportInputFailure("ydotool client timed out")
        } else if (exitCode !== 0) {
            keepQueuedRecovery() // don't replay buffered input after a backend failure
            var detail = (injectorStderr.text || "").trim()
            reportInputFailure("ydotool exited with status " + exitCode
                               + (detail.length ? ": " + detail : ""))
        } else {
            inputFailureActive = false
        }

        dispatchNextInput()
    }

    function reportInputFailure(message) {
        if (inputFailureActive) return
        inputFailureActive = true
        console.warn("OSK input injection failed: " + message)
        inputAlert.command = ["notify-send", "On-screen keyboard", message]
        inputAlert.startDetached()
    }

    function keyTapCommand(code) {
        // ydotool key requires explicit press/release states; a bare code is ignored.
        var keyCode = String(code)
        return ["ydotool", "key", keyCode + ":1", keyCode + ":0"]
    }

    function sendKey(d, repeatEvent) {
        if (d.action === "caps") {
            capsOn = !capsOn
            return
        }
        if (d.action === "page") {
            page = page === "main" ? "symbols" : "main"
            return
        }

        if (d.key) {
            var codes = {
                "BackSpace": 14, "Return": 28, "Escape": 1, "Tab": 15,
                "Left": 105, "Up": 103, "Down": 108, "Right": 106
            }
            var code = codes[d.key]
            if (code !== undefined)
                enqueueInput(keyTapCommand(code), repeatEvent)
            return
        }

        if (d.text !== undefined) {
            var literal = d.text
            if (capsOn && literal.length === 1 && literal >= "a" && literal <= "z")
                literal = literal.toUpperCase()
            enqueueInput(["ydotool", "type", "--key-delay", "0", literal], repeatEvent)
        }
    }

    function releaseStuckKeys() {
        // Clear down-state from every standard keyboard key on the OSK uinput device.
        var command = ["ydotool", "key", "--key-delay", "0"]
        for (var code = 1; code <= 255; ++code)
            command.push(String(code) + ":0")
        enqueueInput(command, false, 15000, true)
    }

    function runToolbarAction(action) {
        var script = (action && action.script ? action.script : "").trim()
        if (!script) return
        scriptRunner.command = ["sh", "-c", script]
        scriptRunner.startDetached()
    }

    function updateBrightness(value) {
        brightness = clamp(value, 0, 1)
        brightnessTimer.restart()
    }

    function updateVolume(value) {
        volume = clamp(value, 0, 1)
        volumeTimer.restart()
    }

    function parseBrightness(value) {
        var match = (value || "").match(/([0-9]+)%/)
        if (match) brightness = clamp(Number(match[1]) / 100, 0, 1)
    }

    function parseVolume(value) {
        var match = (value || "").match(/Volume:\s*([0-9.]+)/)
        if (match) volume = clamp(Number(match[1]), 0, 1)
    }

    function initPos() {
        if (posInit || !panel.screen) return
        posX = Math.round((panel.screen.width - winW) / 2)
        posInit = true
    }

    function afterShow() { initPos(); probeTheme() }
    function probeTheme() { if (!themeProbe.running) themeProbe.running = true }
    function parseTheme(t) {
        t = (t || "").trim().toLowerCase()
        autoDark = t.indexOf("dark") >= 0 || t.indexOf("prefer-dark") >= 0
    }

    Component.onCompleted: {
        probeTheme()
        brightnessProbe.running = true
        volumeProbe.running = true
    }

    IpcHandler {
        target: "osk"
        function toggle(): void {
            root.shown = !root.shown
            if (root.shown) root.afterShow()
        }
        function show(): void { root.shown = true; root.afterShow() }
        function hide(): void { root.shown = false }
        function setTheme(mode: string): void { root.themeMode = mode; if (mode === "auto") root.probeTheme() }
        function getTheme(): string { return root.themeMode }
        function setSize(s: real): void { root.k = root.clamp(s, 0.345, 0.69) }
    }

    Process {
        id: injector
        stderr: StdioCollector { id: injectorStderr }
        onExited: (exitCode, exitStatus) => root.finishInput(exitCode)
    }
    Process { id: inputAlert }
    Process { id: scriptRunner }
    Process { id: brightnessSetter }
    Process { id: volumeSetter }

    Timer {
        id: inputWatchdog
        interval: 3000
        repeat: false
        onTriggered: {
            if (!root.inputBusy) return
            root.inputTimedOut = true
            if (!root.inputFailureActive)
                console.warn("OSK ydotool client timed out; terminating the stalled client")
            if (injector.running) {
                injector.signal(15) // SIGTERM: terminate only this client, not ydotoold
                inputKillTimer.start()
            } else {
                // Covers a client that failed to start and produced no exit signal.
                root.finishInput(-1)
            }
        }
    }

    Timer {
        id: inputKillTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (injector.running) injector.signal(9) // SIGKILL fallback for a stuck client
        }
    }

    Timer {
        id: brightnessTimer
        interval: 110
        repeat: false
        onTriggered: {
            brightnessSetter.command = ["brightnessctl", "set", String(Math.round(root.brightness * 100)) + "%"]
            brightnessSetter.startDetached()
        }
    }
    Timer {
        id: volumeTimer
        interval: 110
        repeat: false
        onTriggered: {
            volumeSetter.command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", String(Math.round(root.volume * 100) / 100)]
            volumeSetter.startDetached()
        }
    }

    Process {
        id: brightnessProbe
        command: ['sh', '-c', 'brightnessctl -m 2>/dev/null | head -n1 | cut -d, -f5 || true']
        stdout: StdioCollector { onStreamFinished: root.parseBrightness(text) }
    }
    Process {
        id: volumeProbe
        command: ['wpctl', 'get-volume', '@DEFAULT_AUDIO_SINK@']
        stdout: StdioCollector { onStreamFinished: root.parseVolume(text) }
    }

    Process {
        id: themeProbe
        command: ['sh', '-c', 'if [ -n "$GTK_THEME" ]; then echo "$GTK_THEME"; elif [ -n "$QT_QPA_COLOR_SCHEME" ]; then echo "$QT_QPA_COLOR_SCHEME"; elif command -v gsettings >/dev/null 2>&1; then gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null; else echo none; fi']
        stdout: StdioCollector { onStreamFinished: root.parseTheme(text) }
    }

    Process {
        command: ['sh', '-c', 'command -v ydotool >/dev/null 2>&1 || { command -v notify-send >/dev/null 2>&1 && notify-send "On-screen keyboard" "ydotool is missing. Install ydotool and enable its uinput access."; }']
        running: true
    }

    PanelWindow {
        id: panel
        visible: root.shown
        color: "transparent"
        anchors { left: true; bottom: true }
        exclusiveZone: 0
        focusable: false
        width: root.winW
        height: root.winH
        margins.left: Math.round(root.posX)
        margins.bottom: Math.round(root.posY)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-osk"
        Component.onCompleted: root.initPos()

        Rectangle {
            id: frame
            anchors.fill: parent
            radius: Math.round(24 * root.k)
            color: root.theme.panel
            opacity: 1
            border.width: 1
            border.color: root.theme.frame

            Item {
                id: header
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: root.p }
                height: root.hh

                // Keep a free area for dragging without blocking toolbar controls.
                MouseArea {
                    anchors.fill: parent
                    z: 0
                    property real pointerStartX: 0
                    property real pointerStartY: 0
                    property real windowStartX: 0
                    property real windowStartY: 0
                    onPressed: (m) => {
                        var pointer = header.mapToGlobal(m.x, m.y)
                        pointerStartX = pointer.x
                        pointerStartY = pointer.y
                        windowStartX = root.posX
                        windowStartY = root.posY
                    }
                    onPositionChanged: (m) => {
                        if (!pressed || !panel.screen) return
                        var pointer = header.mapToGlobal(m.x, m.y)
                        root.posX = root.clamp(windowStartX + pointer.x - pointerStartX,
                            0, Math.max(0, panel.screen.width - root.winW))
                        root.posY = root.clamp(windowStartY - (pointer.y - pointerStartY),
                            0, Math.max(0, panel.screen.height - root.winH))
                    }
                }

                // Theme button
                Text {
                    id: themeIcon
                    z: 2
                    anchors.left: parent.left
                    anchors.leftMargin: root.uW * 0.10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.dark ? "☼" : "☾"
                    color: root.theme.accent
                    font.pixelSize: root.uW * 0.30
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -8 * root.k
                        onClicked: root.themeMode = root.dark ? "light" : "dark"
                    }
                }

                Rectangle { x: root.uW * 0.94; y: root.hh * 0.22; width: 1; height: root.hh * 0.56; color: root.theme.frame }

                // System display brightness
                Text {
                    x: root.uW * 1.15; anchors.verticalCenter: parent.verticalCenter
                    text: "☼"; color: root.theme.dim; font.pixelSize: root.uW * 0.25
                }
                Rectangle {
                    id: brightnessTrack
                    x: root.uW * 1.72; width: root.uW * 1.48; height: Math.max(5, root.uW * 0.09)
                    anchors.verticalCenter: parent.verticalCenter; radius: height / 2; color: root.theme.track
                    Rectangle { width: parent.width * root.brightness; height: parent.height; radius: height / 2; color: root.theme.accent }
                    Rectangle { x: parent.width * root.brightness - width / 2; y: (parent.height - height) / 2; width: root.uW * 0.22; height: width; radius: width / 2; color: root.theme.accent }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -10 * root.k
                        onPressed: (m) => root.updateBrightness((m.x - 10 * root.k) / brightnessTrack.width)
                        onPositionChanged: (m) => { if (pressed) root.updateBrightness((m.x - 10 * root.k) / brightnessTrack.width) }
                    }
                }

                Rectangle { x: root.uW * 3.48; y: root.hh * 0.22; width: 1; height: root.hh * 0.56; color: root.theme.frame }

                Text {
                    x: root.uW * 3.70; anchors.verticalCenter: parent.verticalCenter
                    text: "♫"; color: root.theme.dim; font.pixelSize: root.uW * 0.26
                }
                Rectangle {
                    id: volumeTrack
                    x: root.uW * 4.25; width: root.uW * 1.48; height: Math.max(5, root.uW * 0.09)
                    anchors.verticalCenter: parent.verticalCenter; radius: height / 2; color: root.theme.track
                    Rectangle { width: parent.width * root.volume; height: parent.height; radius: height / 2; color: root.theme.accent }
                    Rectangle { x: parent.width * root.volume - width / 2; y: (parent.height - height) / 2; width: root.uW * 0.22; height: width; radius: width / 2; color: root.theme.accent }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -10 * root.k
                        onPressed: (m) => root.updateVolume((m.x - 10 * root.k) / volumeTrack.width)
                        onPositionChanged: (m) => { if (pressed) root.updateVolume((m.x - 10 * root.k) / volumeTrack.width) }
                    }
                }

                Rectangle { x: root.uW * 6.02; y: root.hh * 0.22; width: 1; height: root.hh * 0.56; color: root.theme.frame }

                Row {
                    z: 2
                    anchors.left: parent.left
                    anchors.leftMargin: root.uW * 6.15
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.uW * 0.12

                    Text {
                        text: "󰜉"
                        color: root.theme.accent
                        font.family: root.iconFontFamily
                        font.pixelSize: root.uW * 0.25
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6 * root.k
                            onClicked: root.releaseStuckKeys()
                        }
                    }

                    Repeater {
                        model: root.toolbarActions
                        delegate: Text {
                            required property var modelData
                            readonly property string actionScript: modelData.script || ""
                            visible: actionScript.trim().length > 0
                            text: modelData.icon || "󰘳"
                            color: root.theme.dim
                            font.family: root.iconFontFamily
                            font.pixelSize: root.uW * 0.25
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6 * root.k
                                onClicked: root.runToolbarAction(modelData)
                            }
                        }
                    }
                }

                Rectangle { x: root.uW * 8.02; y: root.hh * 0.22; width: 1; height: root.hh * 0.56; color: root.theme.frame }

                Text {
                    id: keyboardIcon
                    z: 2
                    anchors.right: parent.right
                    anchors.rightMargin: root.uW * 0.48
                    anchors.verticalCenter: parent.verticalCenter
                    text: "▦"
                    color: root.theme.accent
                    font.pixelSize: root.uW * 0.30
                    MouseArea { anchors.fill: parent; anchors.margins: -8 * root.k; onClicked: root.page = root.page === "main" ? "symbols" : "main" }
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: root.uW * 0.12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.keyboardCollapsed ? "⌃" : "⌄"
                    color: root.theme.dim
                    font.pixelSize: root.uW * 0.24
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -10 * root.k
                        onClicked: root.keyboardCollapsed = !root.keyboardCollapsed
                    }
                }
            }

            Column {
                visible: !root.keyboardCollapsed
                anchors { top: header.bottom; topMargin: root.uW * 0.10; horizontalCenter: parent.horizontalCenter }
                spacing: root.rg
                Repeater {
                    model: root.currentRows
                    delegate: Item {
                        required property var modelData
                        width: root.contentW
                        height: root.uH
                        Row {
                            anchors.centerIn: parent
                            spacing: root.g
                            Repeater {
                                model: modelData
                                delegate: Key {
                                    required property var modelData
                                    def: modelData
                                    theme: root.theme
                                    k: root.k
                                    fontFamily: root.fontFamily
                                    capsOn: root.capsOn
                                    page: root.page
                                    width: (modelData.units || 1) * root.uW
                                    height: root.uH
                                    onTriggered: (keyDef, repeatEvent) => root.sendKey(keyDef, repeatEvent)
                                }
                            }
                        }
                    }
                }
            }

            MouseArea {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                width: Math.max(20, 24 * root.k); height: Math.max(20, 24 * root.k)
                cursorShape: Qt.SizeFDiagCursor
                property real lx: 0; property real ly: 0
                onPressed: (m) => { lx = m.x; ly = m.y }
                onPositionChanged: (m) => {
                    if (!pressed) return
                    var dx = m.x - lx, dy = ly - m.y
                    lx = m.x; ly = m.y
                    root.k = root.clamp(root.k + (dx + dy) / 420, 0.345, 0.69)
                    root.posX = Math.min(root.posX, Math.max(0, panel.screen.width - root.winW))
                    root.posY = Math.min(root.posY, Math.max(0, panel.screen.height - root.winH))
                }
            }
        }
    }
}
