<div align="center">

<img src="assets/logo.png" width="120" alt="Scurry" />

# Scurry

**Hover the menu bar. See every window. Click to scurry there.**

A tiny macOS menu-bar window switcher for people who keep *a lot* of windows
open — across iTerm2, VS Code, browsers, anything.

</div>

---

## Why

`⌘Tab` switches apps. `⌘\`` cycles windows blindly with no titles. When you
have ten iTerm2 windows named `✳ debug 429…`, `✳ small-pony multimodal…` and
six VS Code projects, neither helps you *find the one you want*.

Scurry lives as one small squirrel in your menu bar:

- **Hover** → a popover lists every window, **grouped by app**, with its real title.
- **Type** → fuzzy-filter instantly (it's a Spotlight for your windows).
- **↑ / ↓ + ↩**, or just **click** → that window jumps to the front, on whatever display it lives on.

No Dock icon. No window of its own. One permission. Stays out of your way.

## Install

Requires the Xcode **Command Line Tools** only (`xcode-select --install`) — no Xcode app.

```bash
git clone https://github.com/<you>/scurry.git
cd scurry
make run          # builds Scurry.app and launches it
# or: make install   (copies to /Applications)
```

A small squirrel appears in your menu bar.

### Grant Accessibility access (one time)
Scurry reads window titles and raises windows through macOS Accessibility.
On first launch it asks — click **Open System Settings**, enable **Scurry**
under **Privacy & Security → Accessibility**, then hover the icon again.

*Nothing leaves your machine. Scurry has no network code.*

### Start at login (optional)
System Settings → General → **Login Items** → add `Scurry.app`.

## Usage

| Action | How |
|--------|-----|
| Open the list | **Hover** the menu-bar squirrel (or click it) |
| Filter | Just start typing — matches window title or app name |
| Move selection | **↑ / ↓** |
| Switch | **↩** or **click** a row |
| Close | **Esc**, or move the mouse away |
| Toggle hover-to-open | the **Hover** button in the footer |
| Quit | the **Quit** button in the footer |

Windows are grouped by app; the frontmost app sorts first, then apps with the
most windows. The current window is tagged `current`; minimized ones `min`.

## How it works

- **Enumerate** — for every regular app, the macOS Accessibility API
  (`AXUIElementCopyAttributeValue` / `kAXWindowsAttribute`) yields its windows
  and titles. No Screen Recording permission needed.
- **Switch** — `AXRaise` the chosen window + `NSRunningApplication.activate`,
  which works across Spaces and displays.
- **UI** — AppKit `NSStatusItem` + `NSPopover` hosting a SwiftUI list. Hover is
  driven by lightweight global/local mouse monitors.

```
Sources/
├── main.swift           # entry point + headless icon export
├── AppDelegate.swift     # status item, popover, hover monitors
├── WindowSwitcher.swift  # Accessibility engine: enumerate + raise
├── SwitcherModel.swift   # search / selection state
├── PopoverView.swift     # SwiftUI list, rows, onboarding
├── SquirrelIcon.swift    # the squirrel mark, drawn in code
└── Models.swift          # AppWindow / AppGroup
```

## Roadmap

- [ ] Global hotkey to open (e.g. `⌥Space`)
- [ ] Per-app include/exclude preferences
- [ ] Universal (Intel + Apple Silicon) build + notarized release
- [ ] Window thumbnails (optional, behind Screen Recording permission)

## License

[MIT](LICENSE) © Peiwen Zhang. The squirrel mark is original artwork drawn in
code — no affiliation with any existing character.
