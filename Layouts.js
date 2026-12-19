.pragma library

// Characters are sent as literal text by ydotool, not as Shift+key chords.
// That means uppercase and punctuation are independent characters, regardless
// of the active keyboard modifier state.
function C(label, text, opts) {
    var d = { label: label, text: text }
    if (opts) for (var p in opts) d[p] = opts[p]
    return d
}

function S(label, key, opts) {
    var d = { label: label, key: key }
    if (opts) for (var p in opts) d[p] = opts[p]
    return d
}

function A(label, action, opts) {
    var d = { label: label, action: action }
    if (opts) for (var p in opts) d[p] = opts[p]
    return d
}

function L(c) { return C(c, c) }

var main = [
    [C("1", "1"), C("2", "2"), C("3", "3"), C("4", "4"), C("5", "5"),
     C("6", "6"), C("7", "7"), C("8", "8"), C("9", "9"), C("0", "0")],
    [L("q"), L("w"), L("e"), L("r"), L("t"), L("y"), L("u"), L("i"), L("o"), L("p")],
    [L("a"), L("s"), L("d"), L("f"), L("g"), L("h"), L("j"), L("k"), L("l")],
    [A(" ", "caps", { units: 1.5 }), L("z"), L("x"), L("c"), L("v"), L("b"), L("n"), L("m"),
     S("󰁮", "BackSpace", { units: 1.5, repeat: true })],
    [A("󱔁 ", "page", { units: 1.5 }), C(",", ",", { units: 0.9 }), C(".", ".", { units: 0.9 }),
     C("", " ", { units: 4.52, repeat: true }), C("?", "?", { units: 0.9 }), S("󰌑", "Return", { units: 1.5 })]
]

var symbols = [
    [C("!", "!"), C("@", "@"), C("#", "#"), C("$", "$"), C("%", "%"),
     C("^", "^"), C("&", "&"), C("*", "*"), C("(", "("), C(")", ")")],
    [C("-", "-"), C("_", "_"), C("=", "="), C("+", "+"), C("[", "["),
     C("{", "{"), C("]", "]"), C("}", "}"), C("\\", "\\"), C("|", "|")],
    [C("`", "`"), C("~", "~"), C(";", ";"), C(":", ":"), C("'", "'"),
     C('"', '"'), C(",", ","), C(".", "."), C("/", "/")],
    [S("Esc", "Escape", { units: 1.5 }), S("Tab", "Tab", { units: 1.5 }),
     S("←", "Left"), S("↑", "Up"), S("↓", "Down"), S("→", "Right")],
    [A("󱀍 ", "page", { units: 1.5 }), C(",", ",", { units: 0.9 }), C(".", ".", { units: 0.9 }),
     C("", " ", { units: 5.42, repeat: true }), S("󰌑", "Return", { units: 1.5 })]
]
