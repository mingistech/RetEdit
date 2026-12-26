# RetEdit — Plan

A macOS-only text editor with the CRT/retro visual effects from
[cool-retro-term](https://github.com/swordfish90/cool-retro-term), reusing as
much of their codebase as possible — including their bundled fonts and theme
definitions.

## 📋 Living document protocol (READ FIRST — for humans and agents)

This document is the **single source of truth** for the project, and it is a
**living document**: it must be updated *as* work happens, not retrofitted
later. It is append-only where history matters (§7–§9 are logs — never delete
old entries), and always-current where status matters (§0 board — edit in
place).

**Update this doc — without being asked — whenever any of these happen:**

1. An architectural or design **decision** is made → append a row to §7
   Decision log with date + rationale.
2. A **milestone** advances (started, in progress, blocked, completed) →
   update the §0 Status board, flip the milestone's checklist items to `[x]`
   in §4, and record the date in §9.
3. A **problem, quirk, or discovery** is hit (shader pitfall, build issue,
   Qt-on-macOS gotcha, upstream behavior we had to work around) → add it to
   §8 Learnings & gotchas.
4. **New open questions** arise → add to §6; when resolved, move the answer
   into §7 and strike it from §6.

**Format rules:**
- Every log entry starts with a date (`YYYY-MM-DD`).
- Log sections (§7–§9): append new entries at the bottom; never rewrite or
  delete history — future sessions need to see what changed and why.
- If context is ever lost (conversation compaction, new session, new
  contributor), the FIRST action is to read this file top to bottom before
  doing anything else.

---

## 0. Status board

| Milestone | Status | Last updated |
|---|---|---|
| M1 — Fork & strip | ⬜ Not started | 2026-12-26 |
| M2 — Editor engine | ⬜ Not started | 2026-12-26 |
| M3 — Themes & fonts | ⬜ Not started | 2026-12-26 |
| M4 — Editor UX & packaging | ⬜ Not started | 2026-12-26 |

**Current focus:** planning; no code yet. Next action: M1 (pull down the
upstream repo and begin stripping).

---

## 1. Goal & scope

- **Product:** A plain-text editor for macOS that renders its content through
  the cool-retro-term CRT effect pipeline (scanlines, phosphor glow,
  curvature, flicker, jitter, noise, burn-in, etc.).
- **Platform:** macOS only (developed on macOS 27.3). No cross-platform
  requirement — but we're choosing Qt 6 because it maximizes code reuse from
  cool-retro-term, which is itself a Qt 6 app that already runs on macOS.
- **Aesthetic:** Every visual effect and every theme (color scheme + font
  pairing) should look like cool-retro-term. We are NOT reinventing the
  effects.

## 2. Upstream codebase analysis (what we're reusing)

### 2.1 Where the magic lives (file map)

| Piece | Upstream file(s) | Role |
|---|---|---|
| **Static shader pass** | `app/shaders/terminal_static.frag` (+ `.qsb`) | Screen curvature, bloom, RGB shift, chroma conversion, brightness, frame shininess |
| **Dynamic shader pass** | `app/shaders/terminal_dynamic.frag` (+ `.qsb`) | Rasterization (scanlines/pixel masks), jitter, flickering, glowing line, horizontal sync roll, noise, burn-in compositing, frame blending |
| **Shader pipeline QML** | `app/qml/ShaderTerminal.qml` | Chains static + dynamic `ShaderEffect` passes; picks `.qsb` variant by settings (raster × burn-in × frame × chroma → filename builder functions `dynamicFragmentPath()` / `staticFragmentPath()`) |
| **Source capture** | `app/qml/PreprocessedTerminal.qml` | Wraps `QMLTermWidget` in `ShaderEffectSource`s (main source, burn-in source, noise texture); computes margins/scaling |
| **Burn-in** | `app/qml/BurnInEffect.qml` | Offscreen buffer that fades slowly → phosphor ghosting |
| **Time & noise** | `app/qml/TimeManager.qml`, tiled `Image` noise texture | Animation driver for flicker/roll/static |
| **Frame/bezel** | `app/qml/TerminalFrame.qml`, `shaders/terminal_frame.frag` | Optional CRT bezel/frame overlay |
| **Settings model** | `app/qml/ApplicationSettings.qml` | ~25 effect parameters + **built-in themes** (`profilesList` JSON blobs) |
| **Settings UI** | `app/qml/SettingsEffectsTab.qml`, `SettingsGeneralTab.qml`, `SettingsTerminalTab.qml`, `SettingsAdvancedTab.qml`, `SettingsWindow.qml`, sliders (`SimpleSlider.qml`, `CheckableSlider.qml`, `ColorButton.qml`) | Full effects/font/color settings UI |
| **Windows/tabs** | `app/qml/TerminalWindow.qml`, `TerminalTabs.qml`, `TerminalContainer.qml`, `SizeOverlay.qml`, `InsertNameDialog.qml`, `AboutDialog.qml` | Window chrome, tab management, dialogs |
| **Utilities** | `app/qml/utils.js` (color mixing, lerp, smoothing, `ensureMultiple` for HiDPI pixel-snapping) | Shared helpers |
| **Fonts** | `app/qml/fonts/**` (17 font dirs, see §3) | Bundled TTFs + license files |
| **Entry point** | `app/qml/main.qml` (QtObject app root, `windowsModel` ListModel, `createWindow()`) | App lifecycle |

### 2.2 The one terminal-specific thing

`QMLTermWidget` (+ `QMLTermSession`) from
[qmltermwidget](https://github.com/Swordfish90/qmltermwidget) is the ONLY
terminal-dependent component. Everything downstream of its render output is
terminal-agnostic. Our job: swap the source for an editor component.

### 2.3 Architecture diagram (target)

```
[Editor engine: TextEdit/QTextDocument]
        │  renders to
        ▼
[ShaderEffectSource: main texture]  ──► static shader (curvature, bloom, chroma, brightness)
        │                                     │
        │                                     ▼
        │                            dynamic shader (raster, flicker,
        │                            jitter, sync roll, noise, burn-in,
        │                            frame blending, glowing line)
        ▼                                     │
[BurnInEffect offscreen buffer] ───────────────┤
[Noise texture Image.Tile] ────────────────────┤
[TimeManager tick] ───────────────────────────┘
                                               ▼
                                        ApplicationWindow
```

## 3. Themes & fonts (must be preserved 1:1)

Themes in cool-retro-term are **profiles**: JSON blobs in a `profilesList`
(`ListModel`) in `ApplicationSettings.qml`, each pairing an effect recipe with
a bundled font. We keep ALL of them verbatim.

| Theme | Font |
|---|---|
| Default Amber | Terminess (SCALED) |
| Monochrome Green | Departure Mono (SCALED) |
| Big Blue Terminal | Big Blue Terminal (SCALED) |
| Commodore 64 | Commodore 64 (SCALED) |
| Commodore PET | Commodore PET (SCALED) |
| Apple II | Apple II (SCALED) |
| Atari 400 | Atari 400 (SCALED) |
| IBM VGA 8x16 | IBM VGA 8x16 |
| IBM 3278 Reborn | IBM 3278 |
| Neon Cyan | Iosevka |
| Ghost Terminal | JetBrains Mono |
| Plasma | Fira Code |
| Boring | JetBrains Mono |
| E-Ink | Hack |

Note: "SCALED" fonts are TTF conversions of **bitmap fonts** (part of the
authentic look — Apple II/Commodore fonts are genuinely 8×8-style glyphs).
Upstream bundles the converted TTFs plus each font's license file.

Bundled font directories in `app/qml/fonts/`: apple2, atari-400-800,
bigblue-terminal, cozette, departure-mono, fira-code, fixedsys-excelsior,
gohu, greybeard, hack, ibm-3278, iosevka, jetbrains-mono,
oldschool-pc-fonts, opendyslexic, pet-me, source-code-pro, terminus, unscii.

Effect parameters per profile (all in the `obj_string` JSON): ambientLight,
backgroundColor, bloom, brightness, burnIn, chromaColor, contrast,
flickering, fontColor, fontName, fontSource, fontWidth, lineSpacing,
glowingLine, horizontalSync, jitter, rasterization, rgbShift, saturationColor,
screenCurvature, screenRadius, staticNoise, windowOpacity, margin,
blinkingCursor, frameSize, frameColor, frameShininess.

## 4. Milestones

*(Living: flip items to `[x]` as they complete, update the §0 board, and log
the completion date in §9.)*

### M1 — Fork & strip
- [ ] Clone cool-retro-term into this repo's history/structure (decision:
      fork-and-modify vs. vendor-extract; see §7 Decision log).
- [ ] Keep entire `app/qml` + `app/shaders` trees.
- [ ] Rename `PreprocessedTerminal.qml` → `RetroEditor.qml`; remove
      `QMLTermWidget`/`QMLTermSession` usage.
- [ ] Get the app to launch with a blank editor area.

### M2 — Editor engine (the one piece we must build)
- [ ] v1 (fastest): Qt Quick `TextEdit`/`TextArea` wrapped in `ScrollView` —
      editing, selection, cursor, copy/paste, undo/redo work out of the box.
      Plain-text only, which matches the aesthetic.
- [ ] v2 (later, optional): C++ `QQuickPaintedItem` over `QTextDocument` for
      find/replace UI, line numbers, large files.
- [ ] Feed the editor into the existing `ShaderEffectSource` chain unchanged.

### M3 — Themes & fonts
- [ ] Keep upstream `profilesList` verbatim (all themes, all effect recipes).
- [ ] Keep the `fonts/` directories and the build steps (`.qrc`) that bundle
      the TTFs.
- [ ] Settings UI: keep upstream tabs, trimmed/adjusted for an editor
      (font picker per theme; effect sliders).

### M4 — Editor-specific UX
- [ ] Tabs/windows: port `TerminalWindow.qml`/`TerminalTabs.qml`/
      `TerminalContainer.qml` infrastructure almost as-is.
- [ ] File open/save, "unsaved changes" handling, recent files.
- [ ] macOS packaging: `macdeployqt`, `.app`, DMG, notarization.

## 5. Licensing & attribution

- cool-retro-term is **GPL-3.0**. A fork/derivative must be GPL-3.0 too.
  Keep all upstream per-file GPL headers; add our own attribution noting the
  derivative origin.
- qmltermwidget is GPL-2.0-or-later (we are removing it, but note it).
- Bundled fonts are mostly **OFL** (compatible); their license files come
  along in the font directories and must stay.
- **Consequence:** if a closed-source/distributed-sold version is ever wanted,
  the fork path forecloses that. (Stated explicitly so the decision is
  informed.)

## 6. Open questions

*(Resolved questions move into §7 Decision log and get struck here.)*

- [ ] Fork-and-modify in place vs. extract the effect layer as a standalone
      QML module ("RetroFX")? (Current lean: fork-and-modify — maximum reuse,
      fastest to working app.)
- [ ] Font picker: read-only per-theme font (theme owns its font) vs. fully
      configurable like upstream?
- [ ] Distribution: free/GitHub-only vs. paid (GPL-3.0 implications above)?

## 7. Decision log

*(Append-only. New rows at the bottom, with date + rationale.)*

| Date | Decision | Rationale |
|---|---|---|
| 2026-12-26 | Choose Qt 6 path over native Swift/Metal | Maximum code reuse from cool-retro-term; proven on macOS; user wants to reuse their codebase rather than reinvent effects |
| 2026-12-26 | Keep ALL upstream themes + bundled fonts 1:1 | User requirement: "use the default font of each of those themes" |
| 2026-12-26 | PLAN.md is the single source of truth; must be kept current | User requirement: living document; important context must survive conversation compaction |
| 2026-12-26 | Swap the text **source** only; keep the entire effect pipeline (shaders, burn-in, bloom, frame, noise, time) untouched | The effects are terminal-agnostic; only `QMLTermWidget` is terminal-specific. Minimal-risk path to a testable editor |
| 2026-12-26 | Editor engine v1 = Qt Quick `TextArea` (not a C++ QTextDocument wrapper) | Fastest path to a testable state; QTextDocument/`QQuickPaintedItem` deferred to v2 if needed |
| 2026-12-26 | Keep `PreprocessedTerminal.qml` filename + external property interface during the swap; rename to `RetroEditor.qml` later | Avoids touching `resources.qrc`, `TerminalContainer.qml`, `TerminalTabs.qml` in the first pass |

## 8. Learnings & gotchas

*(Append-only. Record discoveries here as we hit them: shader pitfalls, build
issues, Qt-on-macOS quirks, upstream code behavior we had to work around.
Format: `- YYYY-MM-DD — **topic** — what we learned and what to do about it.`)*

- 2026-12-26 — **upstream structure** — The CRT effects are fully decoupled
  from the terminal: only `QMLTermWidget` (the text source) is terminal-
  specific. Swapping it for an editor component leaves the entire shader
  pipeline untouched.

## 9. Session & progress log

*(Append-only. One entry per work session: what was done, what was decided,
what's next.)*

- **2026-12-26** — Project started. Analyzed upstream codebase (effect
  pipeline, themes, fonts, licensing). Wrote PLAN.md and established the
  living-document protocol (see top of file). No code yet. **Next:** M1 —
  pull down the upstream repo and begin stripping.