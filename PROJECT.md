# RetEdit — Project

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
| M1 — Fork & strip | 🟡 In progress | 2026-12-26 |
| M2 — Editor engine | 🟡 In progress (file I/O added) | 2026-12-26 |
| M3 — Themes & fonts | ⬜ Not started | 2026-12-26 |
| M4 — Editor UX & packaging | ⬜ Not started | 2026-12-26 |

**Current focus:** M2 v1 polish — **file open/save implemented** (open/save/save-as
dialogs, unsaved-changes guard, dirty-title indicator, folder memory; pending
user test) and **scrolling implemented** (wheel/trackpad scroll, non-attached
scroll indicators, cursor-follow; pending user test — see §9, 2026-12-27**. Root cause of the "bars drag but
text stays static" report was found and fixed the same day: TextArea paints only
inside its own bounding rect (see §8 scroll entry).
Still to come: find/replace, tab-close/window-close
unsaved-changes guard (M4), and M3 (theme/font settings UI).

**Bloom brightness parity: ✅ RESOLVED (user-verified 2026-12-26).** The
slider→intensity remap below fixed the discrepancy; the user confirmed the
glow now matches cool-retro-term at equal slider values.

**Status: the theme-color experiment was REVERTED** (it flooded the backdrop —
see §9). The user then chose a different approach: keep the slider's visible
range at 0–100%, but remap the underlying bloom intensity, so that

- 0% → no bloom,
- 60% → exactly the intensity the old 100% setting produced,
- 100% → ~166.7% of the old maximum intensity,

scaled **linearly** across the whole slider range (smooth, continuous, no jump
or artificial clamp at 60%).

**Implemented:** `Utils.bloomIntensity()` in `app/qml/utils.js`
(`sliderValue * (2.5 / 0.6)` — the old ×2.5 curve re-based so 60% slider =
old 100% = intensity 2.5), consumed by both the static and dynamic `bloom`
uniforms in `app/qml/ShaderTerminal.qml`. Stored settings and profile JSON keep
their raw 0–1 slider meaning; only the translation to shader intensity
changed. The text source stays **white-on-black**.
**Next:** M2 v1 polish (file open/save, find/replace) and M3 (theme/font
settings UI).

**Open question (bloom, deferred):** why a white-on-black texture rendered a
dimmer glow than the terminal widget's texture at the same `bloom` slider value,
when the shader pipeline is byte-identical, is still not fully diagnosed. The
remap above works around the perceived discrepancy by re-scaling the intensity
curve rather than by matching the texture. If the user still sees a mismatch
after testing, diagnose by dumping both apps' captured textures to PNG side by
side (suspects: glyph antialiasing/coverage differences, `selectionColor` /
`selectedTextColor` interplay, or the virtual-grid capture geometry).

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
| 2026-12-26 | PROJECT.md is the single source of truth; must be kept current | User requirement: living document; important context must survive conversation compaction |
| 2026-12-26 | Swap the text **source** only; keep the entire effect pipeline (shaders, burn-in, bloom, frame, noise, time) untouched | The effects are terminal-agnostic; only `QMLTermWidget` is terminal-specific. Minimal-risk path to a testable editor |
| 2026-12-26 | Editor engine v1 = Qt Quick `TextArea` (not a C++ QTextDocument wrapper) | Fastest path to a testable state; QTextDocument/`QQuickPaintedItem` deferred to v2 if needed |
| 2026-12-26 | Keep `PreprocessedTerminal.qml` filename + external property interface during the swap; rename to `RetroEditor.qml` later | Avoids touching `resources.qrc`, `TerminalContainer.qml`, `TerminalTabs.qml` in the first pass |
| 2026-12-26 | Editor background lives **inside** the `TextArea` (its `background` property), never as a sibling Rectangle | A sibling rect paints on top of the dynamic `ShaderEffect` and hides the CRT output; the background must be part of the captured texture (hidden by `hideSource`) so the shaders recolor it like the terminal widget's own background |
| 2026-12-26 | Paint the captured texture in the **theme's own** `fontColor`/`backgroundColor` (not hardcoded white-on-black) | The shaders' `convertWithChroma()` weights the theme colors by the texture's own per-channel luminance (`rgb2grey`). cool-retro-term's `QMLTermWidget` paints its glyphs in the theme colors (`colorScheme` reads `appSettings`), so its texture carries the theme's luminance profile and the bloom responds to the sliders accordingly. A white-on-black texture has a different luminance (`rgb2grey(white)=0.97` vs ~0.59 for the default amber) AND a different channel balance, which is why white-on-black rendered a visibly dimmer/washed-out glow at equal slider values. User confirmed: "RetEdit@100% ≈ cool-retro-term@60%". **⚠️ REVERTED — this approach was tried and rolled back:** painting the texture in theme colors instead flooded the backdrop with a solid theme color rather than showing bright glyphs on a dark field. The claim that "matching the texture makes the output identical" was WRONG; the exact mechanism is not fully understood. See §9. |
| 2026-12-26 | Keep the `TextArea`'s `selectionColor`/`selectedTextColor` swapped (selection = inverted theme colors) | Mirrors the terminal widget's inverted-selection look so selected text stays readable against the highlight; the shader recolors the whole texture (selection included) exactly as it did for the terminal widget. **Note:** this was left unchanged by the rollback (the selection colors were already in the M2 rewrite); the selection-color interplay is a suspect in the still-open bloom question, see §9 |
| 2026-12-26 | Remap the Bloom slider→intensity translation in `utils.js` (`bloomIntensity()`) instead of changing the texture's color | User's explicit spec after rejecting the texture-color approach: keep the slider's visible range at 0–100%, but 0% → no bloom, 60% → the old 100% intensity, 100% → ~166.7% of the old maximum, linear and continuous across the whole range. The mapping is defined once in `utils.js` and consumed by both the static and dynamic shader bindings; stored slider values, profiles, and all other effects/UI stay unchanged. |
| 2026-12-26 | RetEdit is a **plain-text editor**: open/save dialogs default to `*.txt` (with an "All Files" fallback), and saves default to the `.txt` suffix; rich-text formats are never read or written | User: "I think this app should only edit .txt files not rich text." `TextArea` is plain-text by nature; the dialog filters + `defaultSuffix` + `ensureTextSuffix()` enforce the `.txt` default while "All Files" keeps other text formats (`.md`, `.log`, extension-less files like `Makefile`) reachable |
| 2026-12-26 | Unsaved-changes guard (Save/Discard/Cancel) on open/new, with a deferred-action chain (`pendingAction`) so the chosen action runs after the save completes | Silent data loss on Cmd+O is the worst kind of bug; the guard reuses the editor's own `dirty` state. Tab-close/window-close guards are deferred to M4 |
| 2026-12-26 | Rename `PLAN.md` → `PROJECT.md` | User request: `PROJECT.md` is the emerging standard name for this living document; all references updated and the file keeps the same append-only/status-board structure |

## 8. Learnings & gotchas

*(Append-only. Record discoveries here as we hit them: shader pitfalls, build
issues, Qt-on-macOS quirks, upstream code behavior we had to work around.
Format: `- YYYY-MM-DD — **topic** — what we learned and what to do about it.`)*

- 2026-12-26 — **upstream structure** — The CRT effects are fully decoupled
  from the terminal: only `QMLTermWidget` (the text source) is terminal-
  specific. Swapping it for an editor component leaves the entire shader
  pipeline untouched.
- 2026-12-26 — **z-order: the source item's siblings paint OVER the effect** —
  `ShaderTerminal`'s dynamic `ShaderEffect` is just one child of the container
  Item; any sibling declared after it (e.g. a background Rectangle) renders on
  top and covers the effect. The text source (and its background) must live
  INSIDE the item the `ShaderEffectSource` captures, so `hideSource: true`
  hides it and only the shader output is visible. Symptom of getting this
  wrong: a solid-color window (we saw solid red/black) with no glyphs.
- 2026-12-26 — **shader color model** — `terminal_dynamic.frag`'s
  `convertWithChroma()` maps the captured texture's LUMINANCE to the theme
  (`mix(backgroundColor, fontColor, luminance)`).
  **⚠️ UPDATE — BOTH simple approaches have now been tried and NEITHER produced the
  intended result, so the mechanism is NOT fully understood.** (1) White-on-black
  (the original M2 approach) rendered a visibly dimmer/washed-out glow than
  cool-retro-term at equal slider values. (2) Painting the texture in the theme's
  `fontColor`/`backgroundColor` (the upstream `colorScheme` approach) instead
  FLOODED the backdrop with a solid theme color. The texture's per-channel color is
  NOT neutral — the shader weights it by `rgb2grey` before mixing in the theme
  colors — but simply matching the texture's color to the theme is evidently NOT
  sufficient either. **Open:** we need to diagnose the real difference between our
  `TextArea` texture and `QMLTermWidget`'s (suspects: `antialiasText=false` +
  nearest-neighbor sampling at half resolution, capture geometry, or the
  `selectionColor`/`selectedTextColor` interplay). See §9 and the §0 open
  question.
- 2026-12-26 — **the texture's color drives the bloom, not just the slider** —
  the captured texture is the FIRST input the static/dynamic shaders see, and
  `convertWithChroma()` weights the theme colors by the texture's own luminance
  (`rgb2grey`). So the texture's per-channel color balance affects the resulting
  glow. **⚠️ REVERTED — the fix proposed here was tried and rolled back.** Painting
  the `TextArea` glyphs + background in `appSettings.fontColor`/`backgroundColor`
  (to match what upstream's `QMLTermWidget` feeds the shaders) instead FLOODED the
  backdrop with a solid theme color rather than producing bright glyphs on a dark
  field. The earlier claim that "matching the texture makes the output identical"
  was evidently WRONG. The bloom discrepancy is still OPEN; see §9 for the
  diagnosis plan (dump both apps' captured textures to compare).
- 2026-12-26 — **QML string escaping via tooling** — writing `\\n` into a
  `.qml` file yields a LITERAL backslash-n in the text, not a newline. Verify
  with `od -c`/char codes when seeding multi-line banner text; the file must
  contain `\n` (one backslash + n) for QML to parse a newline.
- 2026-12-26 — **the bundled .qsb are multi-target, so macOS is fine** — the
  `.frag` sources say `#version 440`, but `app.pro` runs `qsb --glsl "100
  es,120,150" --hlsl 50 --msl 12`, so each `.qsb` embeds GLSL (three
  versions), HLSL 5.0, and MSL 1.2 variants; Qt's RHI picks whichever matches
  the active backend (GL → GLSL, Metal → MSL). No shader recompilation needed;
  the black-window bug was a QML z-order issue, not a shader-version issue.
- 2026-12-26 — **bitmap (low-res) fonts were pinned to their native size** —
  `FontManager::updateComputedFont()` emitted `pixelSize = font->pixelSize` (a
  fixed native size) for low-resolution fonts, so the “Scaling” slider and the
  Zoom In/Out shortcuts had no visible effect on the 8 “SCALED” bitmap themes
  (including the default “Default Amber”). Fixed by scaling the native size by
  the user’s `fontScaling` (`pixelSize = native × fontScaling`), keeping the
  native size as the baseline at `fontScaling = 1.0`.
  **⚠️ SUPERSEDED — see the next entry; this workaround was wrong and has been
  reverted.**
- 2026-12-26 — **the real on-screen size control is the “virtual grid”, not
  `pixelSize`** — the previous entry's diagnosis was incomplete. Upstream never
  multiplies a bitmap font's `pixelSize` by `fontScaling`; it emits the constant
  native `pixelSize` and instead controls the on-screen glyph size through a
  **virtual grid**: the text SOURCE is sized at
  `parent/(screenScaling·fontWidth) × parent/screenScaling` (where `screenScaling
  = targetLineHeight/nativeLineHeight`, e.g. 26/13 = 2.0 for Terminess at 100%),
  so the native 12px glyphs live on a grid half the window, and the texture
  pipeline (`scaleTexture = max(1, floor(screenScaling·windowScaling))`) scales
  them back up to fill the window — net 24px on screen. Non-bitmap fonts report
  `screenScaling = 1.0`, so their grid is 1:1. The M2 rewrite lost this by using
  `anchors.fill: parent`, so bitmap themes rendered at half size. **Fix:**
  restore the virtual-grid sizing in `PreprocessedTerminal.qml` and revert the
  `pixelSize × fontScaling` workaround in `fontmanager.cpp` (back to emitting the
  constant native size, as upstream does).

- **2026-12-27 (scroll fix part 2) — TextArea paints only inside its own
  bounding rect.** The manual scroll implementation (clipper + translated
  TextArea) scrolled "nothing": with `editor.height = clipper.height`, glyphs
  beyond the item's own height/width were never painted, so scrolling past the
  viewport showed at most a viewport-tall band of glyphs and black below
  (verified empirically: scrollY=600 on an 88-line doc → fully black capture).
  Translation moves the item AND its paint clip together, so translating a
  viewport-sized TextEdit can never reveal more text. **Fix:** size the editor
  item to the whole document (`width/height: Math.max(clipper.*/content*)`)
  and let the clipper's `clip: true` be the viewport; cursor-follow now uses
  `clipper.height/width` as the viewport; burn-in buffer sizing switched from
  `editor.*` (now document-sized) to `clipper.*`. Also guarded the ScrollBar
  `onPositionChanged` write-back with `if (pressed)` to kill a binding-loop
  warning. Verified via screenshots: mid-document scroll renders a full window
  of text; zero QML errors/warnings on launch. **Pending:** user to test wheel/
  trackpad scroll, scrollbar drag, cursor-follow while typing.

- **2026-12-27 (font regression) - Qt Quick distance-field text ignores bitmap
  strikes; NativeRendering restores the crisp look.** With "Terminess" selected,
  cool-retro-term rendered blocky bitmap glyphs while RetEdit rendered smooth
  anti-aliased outlines. Root cause: the bundled TTF carries embedded bitmap
  strikes (EBDT/EBLC), and Qt Quick's default (distance-field) text rendering
  smooths glyphs and never uses them; the pre-M2 `QMLTermWidget`/QWidget path
  honored `NoAntialias` + `PreferFullHinting` (`TerminalDisplay.cpp` ~316-326),
  which the M2 `TextArea` rewrite dropped. `TextArea` has no `antialias`
  property (assigning it fails launch with "Cannot assign to non-existent
  property"), so the fix is `renderType: TextEdit.NativeRendering` on the
  TextArea plus a `FontManager.makeTerminalFont(family, pixelSize,
  lowResolution)` Q_INVOKABLE returning a QFont with `QFont::NoAntialias` +
  `QFont::PreferFullHinting` when low-res is on, used by the font handler in
  `PreprocessedTerminal.qml`. Screenshot comparison confirms glyphs now render
  blocky/stepped like cool-retro-term; a plain `antialias: false` on TextEdit
  was tried and REVERTED (property doesn't exist). **VERIFIED:** user
  confirmed the bitmap font look matches cool-retro-term (2026-12-27).
- 2026-12-27 — **hideSource items receive NO events** — `ShaderEffectSource`
  with `hideSource: true` removes the source item from the scene, so its
  children can't receive mouse/keyboard events at all (our TextArea inside
  the clipper was click-dead). Upstream never hit this because its captured
  item is an offscreen QWidget and it forwards synthetic events from a
  top-level MouseArea (`simulateMousePress/Move/Release` in upstream
  `PreprocessedTerminal.qml`). For an editable QML item the inverse approach
  works: keep the source visible (no `hideSource`), render it UNDER the
  opaque shader output via `z: -1` on the terminal in `TerminalContainer.qml`
  (ShaderEffect doesn't consume mouse/wheel events, so they fall through to
  the clipper/TextArea), and move always-visible chrome (our ScrollBars) OUT
  to `TerminalContainer.qml`, which paints above the shader. Caveat: click
  position is in undistorted item space; CRT jitter/curvature offset is not
  corrected (upstream does `correctDistortion()`), so precision under heavy
  effects is approximate. **⚠️ CORRECTION (2026-12-27, later session): the
  z-order half of this entry was wrong, and the ghost it tried to fix had a
  different cause — see the next entry (opacity bleed-through). Only the
  "remove hideSource so the clipper can receive events" part stands.**
- 2026-12-27 — **the ghost was windowOpacity bleed-through, not z-order** —
  with the clipper in the scene (hideSource removed) a faint native-scale copy
  of the text appeared under the CRT output. Two z experiments (terminal
  z:-1, then dynamicShader z:1) did NOT remove it, because the clipper was
  always correctly *under* the shader — the real mechanism is that the
  ShaderTerminal root carries `opacity: windowOpacity * 0.3 + 0.7`, and
  themes like Neon Cyan store `windowOpacity: 0.8` → root opacity 0.94. Qt
  Quick composites an item subtree with opacity < 1 as a translucent layer,
  so the (otherwise opaque) shader output let the in-scene clipper show
  through at ~6%. Zoomed screenshot confirmed: crisp native-scale glyphs
  under the noisy semi-transparent shader field. **Fix:** `opacity: 0` on the
  terminal subtree in `TerminalContainer.qml` — removes it from scene
  compositing entirely while (a) leaving the `ShaderEffectSource` capture
  intact (the capture renders the clipper's OWN subtree; ancestor opacity is
  not applied) and (b) leaving mouse picking intact (Qt Quick hit-testing
  ignores opacity, unlike visibility). Verified by screenshot: ghost gone,
  CRT output unchanged. The z:-1 / z:1 values remain in the tree but are
  inert once the subtree is opacity-0.

## 9. Session & progress log

*(Append-only. One entry per work session: what was done, what was decided,
what's next.)*

- **2026-12-26** — Project started. Analyzed upstream codebase (effect
  pipeline, themes, fonts, licensing). Wrote PROJECT.md and established the
  living-document protocol (see top of file). No code yet. **Next:** M1 —
  pull down the upstream repo and begin stripping.

- **2026-12-26** — M1/M2 kickoff. Vendored cool-retro-term into `app/`
  (commit `5bdd4f8`), renamed target to `RetEdit`, dropped the
  `KDSingleApplication` dependency, and swapped `PreprocessedTerminal.qml`'s
  `QMLTermWidget` for a plain `TextArea`. First launch showed a solid black
  window: the `editorBackground` Rectangle was a sibling painting over the
  dynamic `ShaderEffect`. Fixed by moving the background into the TextArea's
  `background` property (part of the captured texture) and correcting the
  welcome-text escaping (`\\n` → `\n`). App now launches and renders its text
  through the full CRT pipeline (verified on screen: amber glyphs on a dark
  phosphor field, glow + rounded bezel). **Next:** M2 v1 polish — file
  open/save, find/replace, and the M3 theme/font settings UI.

- **2026-12-26** — Font-size bug fix. User reported “I can’t increase or lower
  the font size.” Root cause: `FontManager::updateComputedFont()` in
  `app/fontmanager.cpp` pinned low-resolution (bitmap) fonts to their fixed
  native `pixelSize`, ignoring `fontScaling` — so the “Scaling” slider and the
  Zoom In/Out shortcuts changed nothing on the 8 bitmap themes. Fixed by
  computing `pixelSize = font->pixelSize × m_fontScaling` for bitmap fonts
  (native size stays the baseline at `fontScaling = 1.0`). Non-bitmap fonts
  already scaled correctly. Build verified (Qt 6.12.1, incremental `make`).
  **Next:** user to test the fix; then M2 v1 polish (file open/save,
  find/replace) and M3 (theme/font settings UI).

- **2026-12-26** — Added the three “orphaned” bundled font files that existed
  in `app/qml/fonts/` but were never registered in `populateBundledFonts()`,
  so they never appeared in the font list: `apple2/PRNumber3.ttf`,
  `greybeard/Greybeard-12px.ttf`, and `oldschool-pc-fonts/PxPlus_IBM_VGA8.ttf`
  (the latter was already in the `.qrc` but unregistered; the other two were
  missing from the `.qrc` entirely). Added the two missing files to
  `resources.qrc` and registered all three in `fontmanager.cpp` as
  “Apple II PRNumber 3”, “Greybeard 12px”, and “IBM VGA 8”. Build verified
  (Qt 6.12.1, incremental `make`). **Next:** user to verify the new fonts
  appear in Settings → Terminal → Font; then M2 v1 polish and M3.

- **2026-12-26** — Font-size / on-screen glyph-size fix (virtual grid). User
  reported that at 100% Scaling our bitmap themes render “way too small” vs
  cool-retro-term, and that the discrepancy only shows on the non-Modern
  rendering modes (Default/Scanlines/Pixels/Sub-Pixels, i.e. the bundled bitmap
  fonts) — on “Modern” (non-bitmap fonts) the two apps already matched. Root
  cause: the M2 rewrite sized the text source with `anchors.fill: parent`, which
  drops upstream's virtual-grid mechanism, so a bitmap font's native 12px glyphs
  were drawn 12px instead of being upscaled to ~24px. **Fix (2 files):**
  (1) `app/qml/PreprocessedTerminal.qml` — reintroduce the virtual grid:
  `totalWidth/totalHeight/margin/rawWidth/rawHeight` properties, size the
  `TextArea` to `rawWidth × rawHeight` (centered, not `anchors.fill`), and capture
  the texture with upstream's `sourceRect = (-margin, -margin, totalWidth,
  totalHeight)` / `textureSize = total × scaleTexture` geometry. (2)
  `app/fontmanager.cpp` — revert the earlier “`pixelSize = native × fontScaling`”
  workaround back to upstream's constant `pixelSize = font->pixelSize` for bitmap
  fonts (the on-screen size is governed by `screenScaling`, not by `pixelSize`).
  Verified the upstream `fontmanager.cpp` via the raw GitHub source to confirm the
  constant-`pixelSize` behavior. Build verified (Qt 6.12.1, incremental `make`,
  qrc regenerated). **Next:** user to test that bitmap themes now match
  cool-retro-term's on-screen glyph size at the same Scaling settings; then M2
  v1 polish (file open/save, find/replace) and M3 (theme/font settings UI).

- **2026-12-26** — Bloom-brightness fix (theme-colored texture). User reported
  that at the same Rendering + bloom slider values, RetEdit's glow is visibly
  dimmer/subtler than cool-retro-term's — "if I put the RetEdit bloom up to 100%
  it looks as bright as cool-retro-term at 60%." Verified the shader pipeline is
  byte-identical to upstream (`terminal_static.frag`, `terminal_dynamic.frag`,
  all `.qsb`, `ShaderTerminal.qml`, `TerminalContainer.qml`,
  `ApplicationSettings.qml` all diff clean), so the discrepancy MUST come from the
  **input texture**. Root cause: the M2 rewrite's `TextArea` painted its glyphs in
  hardcoded **white-on-black**, but upstream's `QMLTermWidget` paints in the
  **theme's own** `fontColor`/`backgroundColor` (its `colorScheme:
  "cool-retro-term"` reads `appSettings`). The shaders' `convertWithChroma()`
  weights the theme colors by the texture's own `rgb2grey` luminance, so a
  white-on-black texture (`rgb2grey=0.97`, with energy spread into the blue
  channel that `rgb2grey` weights at only 0.04) produces a different — dimmer,
  washed-out — glow than the theme-colored texture (default amber `#ff8100` →
  `rgb2grey≈0.59`, energy concentrated in the green channel that `rgb2grey`
  weights at 0.72). **Fix (1 file):** `app/qml/PreprocessedTerminal.qml` — paint
  the `TextArea` glyphs (`color`) and background (`background` Rectangle) in
  `appSettings.fontColor`/`backgroundColor`, and keep the inverted selection
  colors, so the captured texture is identical to what upstream feeds the shaders.
  This also SUPERSEDES the earlier §8 "shader color model" learning that advised
  "render white-on-black, don't pre-color" — that advice was wrong and has been
  reversed. Build verified (Qt 6.12.1, incremental `make`, qrc regenerated).
  **Next:** user to test that the bloom now matches cool-retro-term at equal slider
  values; then M2 v1 polish (file open/save, find/replace) and M3 (theme/font
  settings UI).
  **⚠️ REVERTED — see the next entry; the theme-color texture flooded the backdrop
  and this approach has been rolled back.**

- **2026-12-26** — Bloom fix ROLLED BACK: theme-color texture flooded the
  backdrop. User reported that after switching the captured texture to the theme's
  own `fontColor`/`backgroundColor`, the entire backdrop became a solid
  theme-colored field (a medium teal in their theme) instead of a dark field with
  bright glyphs — "it messed up the entire backdrop" — and asked to roll it all
  back. **Reverted:** `app/qml/PreprocessedTerminal.qml` is back to white-on-black
  (`color: "white"`, `background: Rectangle { color: "black" }`, selection colors
  unchanged). Build verified (Qt 6.12.1, incremental `make`, qrc regenerated).
  **Honest note:** the exact mechanism by which the theme-color texture flooded the
  backdrop is NOT fully understood — the earlier entry's claim that "matching the
  texture makes the output identical" was evidently wrong. Suspects to investigate:
  (a) the terminal widget's texture has a different effective luminance/coverage
  than our `TextArea` (it draws with `antialiasText=false` + nearest-neighbor
  sampling, possibly at half resolution, changing the energy the FastBlur sees);
  (b) something in the capture geometry (virtual grid / `sourceRect` /
  `textureSize`) samples the texture differently; (c) the `selectionColor` /
  `selectedTextColor` interplay. The bloom discrepancy is therefore still OPEN.
  **Next:** diagnose (e.g. dump both apps' captured textures to PNG side by side)
  before re-attempting a fix; then M2 v1 polish (file open/save, find/replace) and
  M3 (theme/font settings UI).

- **2026-12-26** — Bloom slider remap (user's chosen approach). After the
  theme-color texture experiment was rolled back, the user asked for a
  different fix: keep the slider's visible range at 0–100%, but remap the
  underlying bloom intensity so that 0% → no bloom, 60% → exactly the
  intensity the old 100% setting produced, and 100% → ~166.7% of the old
  maximum, scaled linearly across the entire range (smooth, continuous, no
  jump or artificial clamp at 60%). **Fix (2 files):**
  (1) `app/qml/utils.js` — new `bloomIntensity(sliderValue)` helper:
  `sliderValue * (2.5 / 0.6)`, i.e. the old ×2.5 curve re-based so that
  60% slider = old 100% = intensity 2.5, with a comment documenting the
  mapping. (2) `app/qml/ShaderTerminal.qml` — both the static and dynamic
  `bloom` uniforms now use `Utils.bloomIntensity(appSettings.bloom)` instead
  of `appSettings.bloom * 2.5`. Nothing else changed: the slider UI, stored
  settings, and profile JSON keep the raw 0–1 values, and the on/off variant
  selection (`appSettings.bloom > 0` in `staticFragmentPath()` and
  `loadBloomEffect`) plus the `bloomSource` guards are untouched (the linear
  map preserves their threshold behavior). Build verified (Qt 6.12.1,
  incremental `make`, qrc regenerated). **Next:** user to test that the bloom
  now matches cool-retro-term at equal slider values; then M2 v1 polish
  (file open/save, find/replace) and M3 (theme/font settings UI).

- **2026-12-26** — Bloom slider remap: VERIFIED. User tested the new build and
  confirmed the fix: "That fixed the issue." The bloom now matches
  cool-retro-term at equal slider values. **Next:** M2 v1 polish (file
  open/save, find/replace) and M3 (theme/font settings UI).

- **2026-12-26** — File open/save (M2 v1 polish, part 1). Replaced the
  previous agent's non-functional file-I/O scaffolding (its `openFile()` /
  `saveFile()` referenced `openDialog` / `saveAsDialog` ids that were never
  defined) with a complete implementation. **Changes (5 files):**
  (1) `PreprocessedTerminal.qml` — full file-I/O section: `loadFile()`,
  `writeFile()`, `saveFile()`, `saveFileAs()`, `saveAsTo()`,
  `setProgrammaticText()` (assign text without marking dirty),
  `ensureTextSuffix()` (default `.txt`), folder memory (`lastFolder`), and an
  unsaved-changes guard (`withUnsavedGuard()` / `runPending()` /
  `pendingAction`) so open/new never silently discard edits; added the
  open/save-as `FileDialog`s (`.txt` filter + "All Files"), the
  Save/Discard/Cancel `MessageDialog`, and a file-error `MessageDialog`;
  `onTextChanged` now refreshes the title so the dirty `*` appears;
  `Component.onCompleted` sets `loaded` so only real edits mark dirty.
  (2) `TerminalContainer.qml` — expose the editor (`property alias editor`)
  and forward `openFile`/`newFile`/`saveFile`/`saveFileAs`.
  (3) `TerminalTabs.qml` — `currentContainer()` (via `stack.itemAt`).
  (4) `TerminalWindow.qml` — wired the previously-dead Copy/Paste actions and
  added Open/Save/Save As + Undo/Redo/Cut/Paste/Select All actions with
  standard shortcuts. (5) `menus/WindowMenu.qml` — File menu gains
  Open…/Save/Save As…; Edit menu gains Undo/Redo/Cut/Paste/Select All.
  Build verified (Qt 6.12.1, incremental `make`, qrc regenerated) and a
  6-second smoke launch produced zero QML errors. **Next:** user to test
  open/save; then find/replace, tab-close/window-close unsaved-changes guard
  (M4), and M3 (theme/font settings UI).
- **2026-12-27** — Scrolling fix (wheel/trackpad + indicators + cursor-follow).
  User reported text beyond the visible area was unreachable ("texts go out of
  the visible space that I cannot see"). Root cause found via runtime warning:
  `ScrollBar.vertical/horizontal` **attached** to a `TextArea` is invalid — the
  attached property only works with Flickable/ScrollView-derived items, so Qt
  emitted "ScrollBar attached property must be attached to an object deriving
  from Flickable or ScrollView" and ignored it entirely (no wheel scroll, no
  indicator, no ScrollResolver cursor-follow). The old code comment claiming
  "attaching the bars wires the ScrollResolver" was false. **Fix
  (`PreprocessedTerminal.qml` only):** (1) removed the attached bars; (2) added
  non-attached `ScrollBar`s on `editorContainer` (Qt docs' "Non-attached Scroll
  Bars" pattern: `size`/`position` bound to the TextEdit's content position/
  size, `onPositionChanged` writes back for handle dragging; visible only on
  overflow); (3) added a transparent `MouseArea` (`acceptedButtons:
  Qt.NoButton`, so clicks/selection still reach the editor) that scrolls via
  `contentX/contentY` — pixel deltas for trackpads, 3 lines/notch for mouse
  wheels — clamped to the content range; (4) added `onCursorRectangleChanged`
  cursor-follow so typing/arrow keys keep the caret in view. NOTE: `WheelHandler`
  is NOT available in Qt 6.12's QtQuick (no handlers module yet), hence the
  MouseArea approach. Smoke test: app starts with zero QML warnings/errors.
  **Next:** user to verify wheel/trackpad scrolling and scrollbar dragging;
  then M2 v1 polish (find/replace) and M3.

- **2026-12-27** — Scroll fix completed and screenshot-verified (see §8 entry
  "TextArea paints only inside its own bounding rect" for the root cause). The
  first attempt (previous entry) wired wheel/scrollbars/cursor-follow but the
  translated TextArea was viewport-sized, so nothing scrolled visibly. With the
  document-sized editor + clipper viewport fix, mid-document scrolling renders
  full-window text through the CRT pipeline. Build clean, zero QML errors.
  **Next:** user tests wheel/trackpad scroll, scrollbar drag, cursor-follow;
  then find/replace and M3.

- **2026-12-27** - Font regression fix (bitmap look) + scroll verified by
  user. User confirmed scrolling works; reported Terminess rendering smooth
  instead of blocky vs cool-retro-term. Root cause: Qt Quick distance-field
  rendering ignores the TTF's embedded bitmap strikes and smooths outlines
  (details in section 8 "Qt Quick distance-field text ignores bitmap strikes").
  **Changes:** `renderType: TextEdit.NativeRendering` on the TextArea
  (`PreprocessedTerminal.qml`); new `FontManager.makeTerminalFont()` emitting
  NoAntialias + PreferFullHinting QFont when lowResolutionFont is on
  (`fontmanager.h/.cpp`); font handler switched from `Qt.font({family,
  pixelSize})` to `makeTerminalFont(...)`. Verified via 4x zoom screenshots:
  glyphs now render angular/stepped like cool-retro-term. Cleaned up DIAGFONT
  log and stray PNGs; rebuilt, smoke launch clean. **VERIFIED:** user
  confirmed the font now matches cool-retro-term. **Next:** find/replace and
  M3 (theme/font settings UI).

- **2026-12-27** — Mouse click cursor placement + drag selection fix.
  User reported clicks don't place the caret and click-drag doesn't select.
  Root cause (see §8 "hideSource items receive NO events"): the clipper
  holding the TextArea was captured with `hideSource: true`, removing it
  from the scene so the TextArea could never receive mouse events. Upstream
  avoids this with synthetic-event forwarding to an offscreen widget — not
  applicable to a QML TextArea, which handles cursor/selection natively once
  it can see events. **Fix (2 files):** (1) `PreprocessedTerminal.qml` —
  removed `hideSource: true` from `editorSource` (clipper stays in scene,
  invisible under the opaque shader); moved the two non-attached ScrollBars
  out (they'd be hidden by the shader at z -1). (2) `TerminalContainer.qml` —
  `terminal.z: -1` so the whole terminal subtree renders under the dynamic
  ShaderEffect; re-added the vbar/hbar ScrollBars at this level (above the
  shader) with bindings via `terminal.*`. The wheel MouseArea is unchanged
  (ShaderEffect passes wheel through). Build clean (qrc regenerated), smoke
  launch zero QML errors. **Next:** user to test click-to-place, drag
  selection, double-click word select, and that scrollbars/scrolling still
  work; note CRT distortion means click accuracy is approximate under heavy
  jitter/curvature (upstream-style correction deferred).

- **2026-12-27** — Mouse-fix continuation: ghost root-caused and fixed;
  click/drag-select fix pending user verification. Verified build C (shader
  z:1 raised) still showed the ghost → z-order was a red herring. Zoomed the
  ghost region: crisp native-scale text under the noisy shader field = the
  clipper bleeding through a SEMI-TRANSPARENT shader output. Confirmed the
  user's theme is Neon Cyan (`windowOpacity: 0.8` in ApplicationSettings.qml)
  → ShaderTerminal root opacity 0.94. **Fix (1 line):** `opacity: 0` on
  `terminal` in `TerminalContainer.qml` (capture and mouse picking unaffected
  — see §8). Rebuilt, relaunched, screenshot-verified: ghost GONE, banner
  renders through the full pipeline. **Could NOT self-verify clicks:** the
  Swift CGEvent clicker (/tmp/clicker) and osascript are both TCC-blocked
  (menu-bar click test produced no response; osascript reports "not allowed
  assistive access"), so synthetic mouse events cannot be injected from the
  shell. Event path is sound by construction (clipper in scene; ShaderEffect
  has no MouseArea; wheel MouseArea is `acceptedButtons: Qt.NoButton`;
  hit-testing ignores opacity). DIAGFOCUS Connections left in
  `PreprocessedTerminal.qml` for the user's test round — REMOVE after
  confirmation. **Next:** user tests click-to-place, drag-select, double-
  click word select, plus that scrolling/scrollbars still work; then remove
  DIAGFOCUS, then find/replace and M3.

- **2026-12-27** — Session resumed from handoff (context compaction). Verified
  build D state: ghost fix (`opacity: 0` on terminal) intact in source and in
  the running binary; app relaunched as PID 51255 (log `/tmp/retdit7.log`).
  Confirmed `cliclick` (brew-installed this session) is ALSO TCC-blocked for
  event injection (screenshots identical before/after `cliclick c:`; cursor
  position readable but clicks not delivered) — synthetic mouse events remain
  impossible from the shell. Extended the TEMP DIAGNOSTIC in
  `PreprocessedTerminal.qml`: DIAGFOCUS now also logs `DIAGCURSOR`
  (cursorPosition) and `DIAGSELECTION` (selectionStart/End) — these fire only
  when the editor actually processes a click/drag, so log silence = events
  never arrive (distinguishes "clicks blocked" from "clicks land but do
  nothing"). NOTE: a passive MouseArea observer with `acceptedButtons:
  Qt.NoButton` was tried and REVERTED — it never receives button events, so
  its press/release handlers are dead code. Build clean; app running with
  diagnostics. **Next:** user interactively tests click-to-place caret, drag-
  select, double-click word select (+ scrolling/scrollbars regression check),
  then report; read `/tmp/retdit7.log` for DIAGCURSOR/DIAGSELECTION evidence;
  on success remove ALL DIAG* blocks, rebuild, clean up stray PNGs and old
  app instances; then find/replace and M3.
- **2026-12-27** — Mouse click/drag-select fix (forwarding MouseArea, upstream
  approach). Root cause established via DIAG* logs: native clicks rarely
  reach the TextArea because the clipper is sized in virtual-grid units
  (~half the window for bitmap fonts) while the shader stretches the captured
  texture to the full window — most visible text has no interactive item
  under it. Fix mirrors upstream cool-retro-term's full-window MouseArea +
  coordinate correction: in `PreprocessedTerminal.qml` the wheel-only
  `Qt.NoButton` MouseArea was replaced with a full-interaction MouseArea
  (all buttons, IBeam cursor) that maps window coords to editor content coords
  (`toEditorPos`: `(x/width)*totalWidth - margin - editor.x`, likewise Y,
  which adds scroll back) and drives `editor.cursorPosition` /
  `editor.select()` / `editor.selectWord()` directly; right button pops the
  context menu via `menuLoader.item.popup()`. Wheel/scrollbar logic preserved
  in `onWheel`. All DIAG* diagnostics and `objectName: "diagEditor"` removed.
  Build clean (make -j8); app relaunched (PID in /tmp/retdit_pid, log
  /tmp/retdit8.log, zero QML errors). Note: `positionAt(x,y)`,
  `select(start,end)`, `selectWord()` verified against Qt 6.12 qmltypes.
  **Next:** user interactively tests click-to-place caret, drag-select,
  double-click word select, right-click menu, plus scroll/scrollbar regression;
  then find/replace and M3.
- **2026-12-27** — Mouse selection fix USER-CONFIRMED WORKING (click-to-place
  caret, click-drag select). The forwarding-MouseArea approach from the
  previous entry is the permanent solution; do not revert. **Next:** per
  roadmap — find/replace, then M3 theme/font settings UI (pending user go).
- **2026-12-27** — Word-wrap fix. User compared with TextEdit: paragraphs
  longer than the window ran off-screen on one line instead of wrapping.
  Cause: `wrapMode: TextEdit.NoWrap` on the editor plus an item width of
  `max(clipper.width, contentWidth)`. Fix in `PreprocessedTerminal.qml`:
  `wrapMode: TextEdit.WordWrap` and `width: clipper.width` (width must be
  fixed to the viewport — it can't track contentWidth once content wraps;
  height still grows with contentHeight so the clipper stays the viewport).
  Build clean; relaunched, log clean. **Next:** user verifies wrapping;
  then find/replace and M3.
- **2026-12-27** — Word-wrap fix USER-CONFIRMED WORKING. **Next:** find/
  replace, then M3 theme/font settings UI (per roadmap, pending user go).
- **2026-12-27** — Find/replace implemented (M4). New `app/qml/FindReplaceBar.qml`:
  theme-styled bottom overlay (z:3, above shader) with search field (live
  find-as-you-type, Enter=next, Shift+Enter=prev), "Match case" checkbox,
  "n/m" counter, Prev/Next/Close, and replace mode (Replace field + Replace/
  All buttons). Manual JS scanning for a match list (editor.search() can't
  step backward and we need the counter); matches shown via native selection,
  cursor-follow scrolls them into view. Replace splices the buffer and
  marks dirty; Replace All splices back-to-front. Wired via TerminalContainer
  (showFind/findNext/findPrev/hideFind) and TerminalWindow Actions: Find
  Meta+F, FindNext Meta+G, FindPrev Meta+Shift+G, Replace Meta+R (Ctrl+F/G/H
  elsewhere); menu items added to WindowMenu Edit + FullContextMenu. Gotchas:
  RowLayout has no `background` (restructured as Item+Rectangle+RowLayout);
  CheckBox has no `color` property (startup failed until removed). qrc is an
  explicit file list — new QML files must be added to resources.qrc and
  qmake re-run. Build clean, app relaunched, log clean. **Next:** user
  interactively tests find/replace; then M3 theme/font settings UI.
- **2026-12-27** — macOS transparent titlebar (user request: gray bar gone,
  CRT background to the top edge). Native tweak in new `app/macwindowstyle.mm`
  (Obj-C++ TU; `#import <AppKit/...>` can't compile in main.cpp — first
  attempt failed with "expected unqualified-id" cascade):
  `retditEnableTransparentTitlebar(NSView*)` sets titlebarAppearsTransparent
  + titleVisibility hidden + NSWindowStyleMaskFullSizeContentView. Called
  from main.cpp for each root QWindow via winId(); added to app.pro
  (macx:SOURCES, qmake re-run). Verified by screenshot: no title bar, CRT
  fills to the top edge. **Next:** user eyeball confirmation; then M3.
- **2026-12-27** — Titlebar fix v2 (v1 left a black strip: Qt lays its
  content view below the titlebar area and DROPS manually-set
  NSWindowStyleMaskFullSizeContentView when it recomputes styleMask from
  flags). Correct mechanism: `flags: Qt.Window | Qt.ExpandedClientAreaHint`
  on TerminalWindow.qml — Qt then owns the full-size-content mask and lays
  the content view across the whole window. macwindowstyle.mm trimmed to
  titlebar transparency + hidden title only. Verified by screenshot: no
  titlebar strip, traffic lights over CRT. **Next:** user confirm; then M3.
- **2026-12-27** — Titlebar fix v3 (v1/v2 still showed the bar; root
  cause: native helper never ran — engine.rootObjects() only holds the
  QtObject root since main.qml creates windows via createWindow(); v3a
  QQmlEngine::newQObject connect failed at runtime with "signal not found").
  Final working approach: `MacTitlebarHelper` QObject with Q_INVOKABLE
  apply(QWindow*) in main.cpp (#include "main.moc" at EOF; qmake re-run
  required for the moc rule), exposed as context property
  `macTitlebarHelper`; TerminalWindow.qml calls it in Component.onCompleted
  after visible=true. macwindowstyle.mm keeps the qView-style mask re-assert;
  debug printfs removed. Screenshot-verified: traffic lights float directly
  on the CRT, no gray bar. **Next:** user confirm; then M3.
- **2026-12-27** — Titlebar fix v4: GRAY BAR FINALLY GONE (screenshot +
  pixel-verified). TRUE root cause found at the QML scene level: since Qt
  6.9, `ApplicationWindow` auto-pads its content item by the window
  safe-area insets; on macOS with FullSizeContentView the titlebar inset
  (~32px) becomes `topPadding: 32` on the internal ApplicationWindowContentControl,
  leaving a 32px unpainted strip at the top of the transparent window.
  Native titlebar work (v1–v3) was already correct; the strip was never
  native. FIX: explicit `topPadding/leftPadding/rightPadding/bottomPadding: 0`
  on TerminalWindow.qml (documented Qt 6.9 override). Also: menu bar now
  assigned via Loader (`active: appSettings.showMenubar`) so a hidden MenuBar
  reserves no space (`visible:false` alone does NOT un-reserve it — the
  C++ relayout only counts `isVisible()` menuBars, but the reservation
  attempt history in §9 v3 note misled us). Diagnostic method that found
  it: QML Timer walking terminalTabs' parent chain + reading topPadding.
  Verified: y=320 pixel scan shows CRT content immediately under the 1px
  window border, no (29,33,36) gray band. Correction to earlier diagnosis:
  bar was scene-level auto-padding, not the native titlebar.
- **2026-12-27** — Titlebar fix v5 (user follow-up: no text behind window
  controls). Removed the `topPadding: 0` override so Qt's automatic safe-area
  top padding is restored (content inset ~32px below traffic lights), and
  added `background: Rectangle { color: appSettings.backgroundColor }` on
  TerminalWindow so the inset band shows CRT background color, not the grey
  native window. Screenshot + pixel-verified: band y320–351 is CRT-colored,
  terminal content starts at y352 (32px below window top edge y≈319).
- **2026-12-27** — Titlebar fix v6 (user: "bar is back" after v5 — the flat
  appSettings.backgroundColor band read as a visible bar against the CRT
  gradient even though it wasn't grey). Correct approach: CRT fills the FULL
  window again (v4: topPadding: 0 on the window, background Rectangle
  removed) and only the GLYPHS are inset — `topPadding: 32` on the editor
  TextArea in PreprocessedTerminal.qml. TextArea's background Rectangle
  still fills the whole item, so it's part of the shader-captured texture
  and the CRT effect (scanlines/noise/glow) covers the padded region too —
  no seam, no band (pixel-verified: y320–351 texture matches CRT content
  below). Text never renders behind traffic lights.
- **2026-12-27** — Editor topPadding 32 → 16 (user: 32 was ~2x too much).
  Same mechanism, tighter inset below traffic lights.

- **2026-12-27** — Regression fix: menus gone on macOS (user: no File→Open,
  no Settings access). Cause: titlebar saga changed WindowMenu.qml `visible`
  from upstream `appSettings.isMacOS || appSettings.showMenubar` to just
  `showMenubar` (default false, and its checkbox is disabled on macOS), so
  the MenuBar — which merges into the native system menu bar on macOS — was
  never shown/loaded. Reverted to `appSettings.isMacOS || appSettings.showMenubar`
  in WindowMenu.qml AND the menuBarLoader `active` in TerminalWindow.qml.
  Screenshot-verified: native menu bar shows RetEdit/File/Edit/View/Profiles;
  window top edge still clean (no grey strip regression — the strip was
  scene padding, not the MenuBar). Lesson: when reverting a titlebar
  workaround, keep upstream's platform conditions intact.
- **2026-12-27** — File→Open now opens a NEW window instead of replacing the
  current buffer (user: can't have two .txt files open). Wiring:
  `openDialog.onAccepted` → `appRoot.openFileInNewWindow(url)` →
  `createWindow(fileUrl)` passes `initialFile` to TerminalWindow, whose
  Component.onCompleted loads it via `terminalTabs.currentContainer().loadFile()`
  (new forwarder in TerminalContainer.qml). NOTE: CLI `[file]` argument
  (per main.cpp usage) is still not wired into the editor — separate gap.

- **2026-12-27** — Text-behind-window-controls fix (opening long files). Root
  cause found by instrumenting the virtual grid: `topPadding` is expressed in
  VIRTUAL-GRID units, and the shader stretches that grid over the window by
  `screenScaling` (2 for bitmap fonts, 1 for Modern fonts). A fixed
  `topPadding: 16` landed ~32 window px below the top on bitmap themes but only
  ~16 px — inside the traffic lights — and any cursor-follow scroll
  (`scrollY > 0`, observed 29 on file load) pushed glyphs up into the control
  band. **Fix (1 file, `PreprocessedTerminal.qml`):** (1) occluder
  `Rectangle { width: clipper.width; height: editor.topPadding; y: 0;
  color: "black"; z: 1 }` inside `clipper` (NOT inside the scrolling TextArea),
  so anything scrolled past the inset is masked before the shader sees it;
  (2) `topPadding: Math.round(32 / (editorContainer.screenScaling || 1))` so
  the on-screen inset is ~32 px for every font class. Also wired the CLI
  `[file]` argument (`startupFile()` in main.qml + `FileIO::exists()`), which
  made headless reproduction possible. Pixel-verified on the running app with
  `/tmp/long.txt`: traffic lights occupy window rows 0–21, rows 22–38 contain
  no glyph pixels (max luminance 80 vs 236 for text rows), first text row at
  y=39, and the band is a smooth gradient (no seam/band artifact).
  Tooling notes: host `python3` has no PIL/Quartz and `run_python` has no
  numpy/subprocess, so screenshot verification = stage PNGs into `run_python`
  and analyze pixels there; `osascript` lacks assistive access, so window
  geometry comes from temporary QML `console.log` diagnostics instead.

- **2026-12-27** — Top-sliver investigation (session resumed from handoff).
  The user's 23:02 screenshot showed a bright text band at window y0-5 and a
  wide bright band at y9-22 (above/over the traffic lights). Pixel analysis
  of that capture ruled out the current build: window height there is 800px,
  the same geometry as the verified-clean test captures, and two fresh
  headless repros of the CURRENT build (sparse `/tmp/long.txt` and dense
  `/tmp/long2.txt` with text filling the viewport bottom) both show rows 1-38
  dark and the first glyph row at y39 — the occluder works. The user's capture
  matches no state the current build can render (editor content above clipper
  local 0 is clipped by `clip: true`, and the occluder covers local 0-16), so
  it almost certainly came from a STALE app instance launched before the 22:56
  occluder build. Two hardening changes made anyway in
  `PreprocessedTerminal.qml`: (1) `ShaderEffectSource.wrapMode` changed
  Repeat → ClampToEdge, so if CRT curvature ever samples past the texture
  edge it clamps to the black edge pixel instead of wrapping bright text from
  the document bottom into the top strip; (2) tried occluder height
  `topPadding + 4` as glow-bleed insurance, then REVERTED to exact
  `topPadding` after pixel scans showed +4 rows clip the top ~4px of the
  first text row (first glyph row moved y39→y45) with no measurable glow
  bleed to mask. Final build rebuilt, relaunched with `/tmp/long2.txt`,
  pixel-verified clean (rows 1-38 dark, text at y39, zero QML log errors),
  tb*.png screenshots removed. **Next:** user should QUIT any old RetEdit
  instances and test the freshly launched one; if the sliver persists in the
  new build, capture a screenshot immediately after relaunch so the build
  under test is certain.

- **2026-12-28** — Top-sliver ROOT CAUSE FOUND and FIXED (the stale-instance
  conclusion above was WRONG — the user's fresh relaunch did show the sliver).
  Mechanism: `ShaderEffectSource` capture with `sourceRect y = -margin`
  (texture starts 3 grid rows above the clipper) does NOT honor the clipper's
  `clip: true` — text scrolled above clipper y=0 still lands in texture rows
  0..6. The old occluder only covered clipper rows 0..topPadding, so a 6px
  band at the texture top (above the occluder) exposed clipped glyph bottoms
  whenever the document was scrolled. Reproduced headlessly with a temporary
  QML timer setting `scrollY = 150` on a long file (tb59: partial "PRINT LINE
  10" row over the traffic lights). Fix in `PreprocessedTerminal.qml`:
  occluder now `y: -editorContainer.margin; height: editor.topPadding +
  editorContainer.margin` — covers the full captured texture top down to the
  padding edge. Growing downward would clip the first glyph row (prior
  experiment), growing up into the margin is safe. Verified: scrolled state
  (tb60) and fresh welcome doc (tb61) both show clean rows 0-38 with first
  text at y≈357 screen / y39 window-relative; diagnostics removed, zero QML
  errors; user confirmed "I think you fixed it!". Note: the faint
  mid-window brightness boundary visible in captures is the CRT ambient-light
  gradient (present in both pre-fix and post-fix builds), not a texture bug.

- (2026-12-28, cont.) Unsaved-changes guard on window close: DONE. TerminalWindow
  `onClosing` now checks `currentContainer().dirty`; if dirty it sets
  `close.accepted = false` and calls `withUnsavedGuard(function(){ terminalWindow.close() })`
  so Save/Discard/Cancel is offered before the window goes away (covers red close
  button, Cmd+W, Cmd+Q/QCloseEvent, and last-tab close). Root cause of the earlier
  "TEST dirty: undefined": `editor` aliases the TextArea (`mainTerminal`), while
  `dirty`/`withUnsavedGuard` live on the PreprocessedTerminal root; fix was to add
  `property alias dirty: terminal.dirty` + `function withUnsavedGuard(action)`
  forwarders in TerminalContainer.qml. Verified with test timers (append "X" at
  2.5s, close at 4.5s): log showed `TEST dirty: true` and screenshot showed the
  "The document has unsaved changes" dialog (Don't Save/Cancel/Save) with the app
  still running. Test timers removed; clean rebuild/launch verified; no quit bypass
  (no explicit Quit action anywhere; standard Qt quit sends QCloseEvent → onClosing).
- (2026-12-28, cont.2) "Don't Save" left the window open: root cause was the
  pending close action calling `terminalWindow.close()`, which re-entered
  onClosing — dirty is still true after Discard, so the guard rejected the
  close again. Fix: pending action calls `appRoot.closeWindow(terminalWindow)`
  directly (the post-guard close path). Verified with test timers simulating
  Don't Save (dialog close + runPending): window closed AND process exited.
  Gotcha found while testing: an OPEN MessageDialog at Qt.quit() leaves the
  process lingering (test artifact only — the real button handler closes the
  dialog first). Also added (kept): `runPending()` forwarder in
  TerminalContainer.qml. All temp test code removed; clean rebuild/launch ok.
  User-confirmed: "That is fixed now."
- (2026-12-28) About dialog rebranded: it still showed cool-retro-term's
  identity (CRT logo, cool-retro-term title, Filippo Scognamiglio author/
  email, upstream repo link). Fixed `app/qml/AboutDialog.qml`: title "RetEdit",
  new generated amber dot-matrix "RET" logo (`app/qml/images/retedit256.png`,
  added to `resources.qrc`, styled after crt256.png), author "Brandon Thompson",
  and a GPL license view with upstream cool-retro-term attribution instead of
  cool-retro-term's own license text. Email/source lines dropped (no RetEdit
  repo/email established yet). Build clean (qrc regenerated); visual check
  pending user test.
- (2026-12-28) App icon rebranded from RET artwork: generated 1024px master
  of the RET logo, produced `app/icons/retedit.icns` (via iconutil) +
  `{32,64,128,256}/retedit.png` sized variants. Updated `app.pro` (macx:ICON +
  icon installs), `main.cpp` window-icon fallback, and `resources.qrc`; deleted
  upstream `crt.icns` and cool-retro-term.png icons. Gotcha: qmake does NOT
  regenerate an existing bundle Info.plist — had to delete `RetEdit.app/
  Contents/Info.plist` (generated artifact) and rebuild so CFBundleIconFile
  flips to retedit.icns. Build clean; Finder/Dock icon refresh pending user
  check.
- (2026-12-28) Icon source switched to the user's `RetEdit.icon/` App Icon
  Composer bundle (repo root): blue automatic-gradient background + RET
  artwork layer (asset = the RET master PNG) at scale 1.2 with soft shadow.
  `.icon` bundles can't be compiled to `.icns` via CLI, so the composition is
  replicated in code (PIL gradient + alpha shadow) from
  `RetEdit.icon/Assets/retedit1024.png`; output replaces `app/icons/
  retedit.icns`, the sized `retedit.png` files, and `app/icons/
  retedit1024.png` master. Rebuilt; bundle Resources icns verified.
- **2026-12-28** — Pushed to GitHub. New remote
  `https://github.com/mingistech/RetEdit.git` (origin/main). Rebrand commit
  (retedit icons, native window styling, find/replace bar) landed before the
  first push; `.DS_Store` and generated `main.moc` gitignored. Also added a
  top-level `README.md` (description, features, Qt6/qmake build steps,
  GPL-3.0 cool-retro-term attribution) and pushed it.
- **2026-12-28** — First release v0.1.0, notarized and published.
  `macdeployqt` bundle; gotchas: (a) macdeployqt failed to rewrite `@rpath/
  QtSvg` refs in `libqsvgicon.dylib`/`libqsvg.dylib` — fixed with
  `install_name_tool -change` to `@executable_path/../Frameworks/...`;
  (b) first notarytool submission **Invalid** — main executable lacked
  hardened runtime and some helper dylibs (libpcre2, libbrotlidec) were
  unsigned; fixed by re-signing every nested dylib/framework/plugin with
  Developer ID (`A8BNP8EEKC`) + `--options runtime --timestamp`, second
  submission **Accepted** (keychain profile `ReelPrompt`), then stapled
  (Gatekeeper: Notarized Developer ID). Info.plist set to
  `com.mingistech.retedit` / 0.1.0 (build 1). Released `RetEdit-0.1.0.zip`
  (67 MB) via `gh release create v0.1.0`; tag v0.1.0 -> 7a72c1d; release
  zips gitignored. Note: `make -B` regenerates `.qsb` files with new
  timestamps — revert those diffs, they're non-deterministic artifacts.

## 10. User-reported issue tracker

*(Append-only. One entry per user-found issue, in the order addressed. Add a
new entry whenever the user reports a problem and it gets fixed; cross-ref the
§9 session entry for details.)*

1. Font size slider did nothing — bitmap fonts pinned to native pixel size
   (`FontManager::updateComputedFont` ignored `fontScaling`).
2. Three bundled fonts missing from the font list — PRNumber3, Greybeard 12px,
   IBM VGA 8 never registered in `populateBundledFonts()`/`resources.qrc`.
3. Bitmap glyphs way too small vs cool-retro-term — virtual-grid upscale lost
   in the rewrite; restored (`totalWidth/rawWidth` + `sourceRect` geometry).
4. Bloom glow too dim — theme-color texture attempt rolled back (flushed the
   backdrop); fixed via `bloomIntensity()` slider remap (60% = old 100%).
5. No scrolling — text beyond the visible area unreachable; scrollbars present
   but dragging never moved text (attached ScrollBars on TextArea are invalid).
6. Scrolled text still invisible — TextArea painted only inside its old
   bounding rect; document-sized editor + clipper viewport fix.
7. Broken font look — Terminess rendered smooth instead of blocky;
   `NativeRendering` + no-antialias `makeTerminalFont()`.
8. Can't click to place cursor / drag to select — `hideSource` removed the
   clipper from the scene; forwarding MouseArea with coordinate correction
   (upstream cool-retro-term approach).
9. Ghosted miniature text floating mid-window — clipper bled through the
   semi-transparent shader output; `opacity: 0` on the terminal subtree.
10. No word wrap — long paragraphs ran off on one line; `WordWrap` +
    viewport-fixed width.
11. Gray bar at the top of the window — six iterations; real cause was Qt 6.9
    ApplicationWindow auto safe-area padding (`topPadding: 0` override) plus
    native titlebar transparency work.
12. Text behind window controls — topPadding is in virtual-grid units;
    scaling-aware `topPadding` + occluder band.
13. Padding ~2x too big — editor topPadding 32 → 16.
14. Menus gone (no File→Open, no Settings) — titlebar work had changed
    WindowMenu visibility; reverted to upstream platform condition.
15. Can't open two .txt files at once — second file replaced the buffer;
    File→Open now spawns a new window (`openFileInNewWindow`).
16. File→Open stopped working — showed the RetEdit banner; fixed.
17. Sliver of scrolled text at the very top — ShaderEffectSource `sourceRect`
    capture ignores the clipper's `clip: true`; occluder extended up into the
    margin (`y: -margin`, `height: topPadding + margin`).
18. No unsaved-changes prompt on window close — `onClosing` now routes through
    `withUnsavedGuard` (dirty alias + guard forwarders on TerminalContainer).
19. "Don't Save" left the window open — pending action re-entered the guard;
    it now calls `appRoot.closeWindow()` directly.
