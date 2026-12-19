import QtQuick

// A single rounded key. Character keys carry literal text; no modifier chord
// is synthesized when a key is tapped.
Rectangle {
    id: key

    property var theme: null
    property var def: ({})
    property bool capsOn: false
    property string page: "main"
    property real k: 1
    property string fontFamily: ""
    signal triggered(var keyDef, bool repeatEvent)

    readonly property bool fnKey: def.key !== undefined || def.action !== undefined
    readonly property bool lit: def.action === "caps" && capsOn
    readonly property bool held: mouse.pressed

    radius: Math.round(14 * k)
    color: (lit || held) ? theme.keyActive : (fnKey ? theme.keyFn : theme.key)
    border.width: 1
    border.color: theme.keyBorder

    Behavior on color { ColorAnimation { duration: 90 } }

    function labelText() {
        if (def.action === "page") return page === "main" ? "?!#" : "ABC"
        if (def.action === "caps" && capsOn) return "⇧"
        if (capsOn && def.text && def.text.length === 1 && def.text >= "a" && def.text <= "z")
            return def.text.toUpperCase()
        return def.label
    }

    Text {
        anchors.centerIn: parent
        text: key.labelText()
        color: key.theme.label
        font.family: key.fontFamily || Qt.font({}).family
        font.pixelSize: Math.max(19, Math.round(27 * key.k))
        font.weight: Font.Light
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        onPressed: {
            key.triggered(key.def, false)
            if (key.def.repeat) {
                hold.interval = 430
                hold.start()
            }
        }
        onReleased: hold.stop()
        onCanceled: hold.stop()
    }

    Timer {
        id: hold
        repeat: true
        onTriggered: {
            key.triggered(key.def, true)
            interval = 105
        }
    }
}
