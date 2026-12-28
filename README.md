# RetEdit

A macOS plain-text editor that renders everything through the full CRT effect
pipeline of [cool-retro-term](https://github.com/swordfish90/cool-retro-term) —
scanlines, phosphor glow, curvature, flicker, jitter, noise, and burn-in —
with all of its bundled retro fonts and themes.

## Features

- **CRT rendering** — the upstream shader pipeline (static + dynamic passes)
  reused essentially as-is, so the glow and effects match cool-retro-term.
- **Themes & fonts** — cool-retro-term's profile themes and 17 bundled bitmap
  and modern fonts, including its settings UI.
- **Plain-text editing** — open/save with an unsaved-changes guard, find/replace,
  selection/cursor, copy/paste, undo/redo.
- **macOS-native window styling** over the QML UI.

## Requirements

- macOS (developed on macOS 27.3)
- Qt 6 (built with Qt 6.12)

## Building

```sh
cd app
qmake app.pro
make
```

## Acknowledgments & license

RetEdit is a derivative of
[cool-retro-term](https://github.com/swordfish90/cool-retro-term) by
Andreafalco and contributors, and reuses its shaders, themes, and bundled
fonts. cool-retro-term is licensed under **GPL-3.0**; RetEdit is likewise
GPL-3.0. All upstream per-file headers and font licenses are retained.