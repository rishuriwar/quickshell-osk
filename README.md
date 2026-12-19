# quickshell-osk

A floating, bottom-docked on-screen keyboard for **Hyprland (Wayland)** built with
[QuickShell](https://quickshell.org). It has a dark, rounded keyboard with soft pink accents,
a compact control strip with system brightness and volume sliders, a number row, and a separate symbols page.

- **Always on top** — sits on the layer-shell `Overlay` layer
- **Never steals focus** — the app you're typing into keeps keyboard focus
- **Types into the focused app** — literal characters and special keys are injected with
  [`ydotool`](https://github.com/ReimuNotMoe/ydotool)
- **No Shift chords for text** — uppercase and punctuation are sent as literal characters;
  the ⇧ key toggles direct uppercase output for letters
- **Resizable** — drag the bottom-right corner (about 447×276 to 894×552 px on large displays; auto-fits smaller screens)
- **Movable** — drag the toolbar
- **Toggleable** — one IPC command to show or hide
- **Theme-aware** — dark by default; theme button cycles light/dark, IPC also supports auto
- **Hold-repeat** — hold ⌫ or space to repeat; repeats are throttled and skipped if injection is busy
- **Serialized input** — one tracked ydotool client runs at a time, with a bounded queue and timeout/error reporting
- **Unfreeze control** — priority toolbar action releases key-down state for keycodes 1–255 on
  the OSK virtual device
- **Custom toolbar actions** — replace media controls with up to three user scripts and Nerd Font icons
- US layout

## Requirements

```bash
sudo pacman -S quickshell ydotool brightnessctl wireplumber
```

- CachyOS + Hyprland (other Wayland compositors may work)
- `ydotool` needs access to `/dev/uinput`. Configure the ydotool daemon/service and device
  permissions for your distribution before launching the shell.
- `brightnessctl` needs permission to control a backlight device; `wpctl` (from WirePlumber)
  controls the default PipeWire audio sink. The toolbar sliders probe the current system levels.
- A Nerd Font is optional for the toolbar glyphs; set `iconFontFamily` to an installed Nerd Font family name
- A US keyboard layout is recommended

## Install

Copy this folder to your config directory:

```bash
mkdir -p ~/.config/quickshell
cp -r quickshell-osk ~/.config/quickshell/quickshell-osk
```

## Run

```bash
qs -p ~/.config/quickshell/quickshell-osk
```

It starts hidden. Show / toggle it over IPC:

```bash
qs -p ~/.config/quickshell/quickshell-osk ipc call osk show
qs -p ~/.config/quickshell/quickshell-osk ipc call osk toggle
```

## Hyprland keybind + autostart

```ini
# ~/.config/hypr/hyprland.conf
exec-once = qs -p ~/.config/quickshell/quickshell-osk

bind = SUPER, K, exec, qs -p ~/.config/quickshell/quickshell-osk ipc call osk toggle
```

> Always pass `-p` in the IPC call: it scopes the call to this shell instance.

## Using it

| Action | How |
| --- | --- |
| Show / hide | `qs -p … ipc call osk toggle` |
| Move | drag an open area of the toolbar |
| Resize | drag the bottom-right corner |
| Uppercase | tap ⇧ to switch the key labels and typed letters to uppercase; tap again for lowercase |
| Symbols page | tap `?!#` (tap `ABC` to return) |
| Repeat | hold ⌫ or space |
| Theme | tap the sun/moon icon to switch dark/light |
| Unfreeze | tap the toolbar recovery icon to release key-down state on the OSK virtual device |
| Custom actions | configure up to three script buttons in `toolbarActions` in `shell.qml` |

The toolbar brightness and volume strips control system backlight brightness through
`brightnessctl` and the default PipeWire sink through `wpctl`. The corner chevron collapses or
restores the key rows while keeping the toolbar available. The three media buttons have been
replaced by the unfreeze control and optional script buttons.

## IPC reference

```bash
qs -p ~/.config/quickshell/quickshell-osk ipc call osk <function>
```

| Function | Effect |
| --- | --- |
| `toggle` | show if hidden, hide if shown |
| `show` / `hide` | explicit visibility |
| `setTheme auto\|light\|dark` | set theme mode (`auto` follows desktop preference) |
| `getTheme` | returns current mode |
| `setSize 0.69` | set scale (0.345–0.69) |

List everything: `qs -p ~/.config/quickshell/quickshell-osk ipc show`

## Files

| File | Purpose |
| --- | --- |
| `shell.qml` | window, toolbar, theming, IPC, ydotool injection, drag/resize |
| `Key.qml` | rounded key visual, pressed state, hold-repeat |
| `Layouts.js` | character and special-key layouts |

QuickShell hot-reloads on save.

### Customizing

- **Colors / radius / key size** — palettes and responsive metrics at the top of `shell.qml`
- **Add a character key** — add `C("é", "é")` to a row in `Layouts.js`; the second
  argument is sent literally by `ydotool type`
- **Add a special key** — add `S("Tab", "Tab")`; special-key names are mapped to evdev codes
  in `sendKey()` and emitted as explicit ydotool press/release pairs.
- **Configure toolbar scripts and icons** — edit `toolbarActions` and `iconFontFamily` near the
  top of `shell.qml`. Each non-empty `script` gets a toolbar button; its `icon` is a glyph from
  the selected Nerd Font. Example:

  ```qml
  property string iconFontFamily: "JetBrainsMono Nerd Font"
  property var toolbarActions: [
      { icon: "󰈹", script: "firefox" },
      { icon: "󰆍", script: "kitty" },
      { icon: "󰍛", script: "notify-send 'OSK action' 'Hello'" }
  ]
  ```

  Scripts run as `sh -c` commands in the user session. Leave `script: ""` to hide a slot.

## Troubleshooting

- **Nothing appears** — run `qs -p …` in a terminal and read the QML errors.
- **Keys don't type** — check `command -v ydotool`, verify its daemon and `/dev/uinput`
  permissions, then test `ydotool type hello` and `ydotool key 28:1 28:0` in a terminal. Failed or
  stalled OSK injections are logged by QuickShell; a notification is shown once per failure
  streak.
- **Brightness or sound slider has no effect** — verify `brightnessctl` can control a backlight
  and `wpctl` can reach the default PipeWire sink from your user session.
- **Wrong characters come out** — `ydotool type` depends on your active keyboard layout; use
  the matching layout or adjust the literal character data in `Layouts.js`.
- **Keyboard focus behaves oddly** — `focusable: false` keeps the keyboard from stealing
  focus; leave it off only if you know you want that.
