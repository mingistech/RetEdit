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
| M1 — Fork & strip | 🟡 In progress | 2026-12-26 |
| M2 — Editor engine | 🟡 In progress (file I/O added) | 2026-12-26 |
| M3 — Themes & fonts | ⬜ Not started | 2026-12-26 |
| M4 — Editor UX & packaging | ⬜ Not started | 2026-12-26 |

**Current focus:** M2 v1 polish — **file open/save implemented** (open/save/save-as
dialogs, unsaved-changes guard, dirty-title indicator, folder memory; pending
user test). Still to come: find/replace, tab-close/window-close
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
| 2026-12-26 | PLAN.md is the single source of truth; must be kept current | User requirement: living document; important context must survive conversation compaction |
| 2026-12-26 | Swap the text **source** only; keep the entire effect pipeline (shaders, burn-in, bloom, frame, noise, time) untouched | The effects are terminal-agnostic; only `QMLTermWidget` is terminal-specific. Minimal-risk path to a testable editor |
| 2026-12-26 | Editor engine v1 = Qt Quick `TextArea` (not a C++ QTextDocument wrapper) | Fastest path to a testable state; QTextDocument/`QQuickPaintedItem` deferred to v2 if needed |
| 2026-12-26 | Keep `PreprocessedTerminal.qml` filename + external property interface during the swap; rename to `RetroEditor.qml` later | Avoids touching `resources.qrc`, `TerminalContainer.qml`, `TerminalTabs.qml` in the first pass |
| 2026-12-26 | Editor background lives **inside** the `TextArea` (its `background` property), never as a sibling Rectangle | A sibling rect paints on top of the dynamic `ShaderEffect` and hides the CRT output; the background must be part of the captured texture (hidden by `hideSource`) so the shaders recolor it like the terminal widget's own background |
| 2026-12-26 | Paint the captured texture in the **theme's own** `fontColor`/`backgroundColor` (not hardcoded white-on-black) | The shaders' `convertWithChroma()` weights the theme colors by the texture's own per-channel luminance (`rgb2grey`). cool-retro-term's `QMLTermWidget` paints its glyphs in the theme colors (`colorScheme` reads `appSettings`), so its texture carries the theme's luminance profile and the bloom responds to the sliders accordingly. A white-on-black texture has a different luminance (`rgb2grey(white)=0.97` vs ~0.59 for the default amber) AND a different channel balance, which is why white-on-black rendered a visibly dimmer/washed-out glow at equal slider values. User confirmed: "RetEdit@100% ≈ cool-retro-term@60%". **⚠️ REVERTED — this approach was tried and rolled back:** painting the texture in theme colors instead flooded the backdrop with a solid theme color rather than showing bright glyphs on a dark field. The claim that "matching the texture makes the output identical" was WRONG; the exact mechanism is not fully understood. See §9. |
| 2026-12-26 | Keep the `TextArea`'s `selectionColor`/`selectedTextColor` swapped (selection = inverted theme colors) | Mirrors the terminal widget's inverted-selection look so selected text stays readable against the highlight; the shader recolors the whole texture (selection included) exactly as it did for the terminal widget. **Note:** this was left unchanged by the rollback (the selection colors were already in the M2 rewrite); the selection-color interplay is a suspect in the still-open bloom question, see §9 |
| 2026-12-26 | Remap the Bloom slider→intensity translation in `utils.js` (`bloomIntensity()`) instead of changing the texture's color | User's explicit spec after rejecting the texture-color approach: keep the slider's visible range at 0–100%, but 0% → no bloom, 60% → the old 100% intensity, 100% → ~166.7% of the old maximum, linear and continuous across the whole range. The mapping is defined once in `utils.js` and consumed by both the static and dynamic shader bindings; stored slider values, profiles, and all other effects/UI stay unchanged. |
| 2026-12-26 | RetEdit is a **plain-text editor**: open/save dialogs default to `*.txt` (with an "All Files" fallback), and saves default to the `.txt` suffix; rich-text formats are never read or written | User: "I think this app should only edit .txt files not rich text." `TextArea` is plain-text by nature; the dialog filters + `defaultSuffix` + `ensureTextSuffix()` enforce the `.txt` default while "All Files" keeps other text formats (`.md`, `.log`, extension-less files like `Makefile`) reachable |
| 2026-12-26 | Unsaved-changes guard (Save/Discard/Cancel) on open/new, with a deferred-action chain (`pendingAction`) so the chosen action runs after the save completes | Silent data loss on Cmd+O is the worst kind of bug; the guard reuses the editor's own `dirty` state. Tab-close/window-close guards are deferred to M4 |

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

## 9. Session & progress log

*(Append-only. One entry per work session: what was done, what was decided,
what's next.)*

- **2026-12-26** — Project started. Analyzed upstream codebase (effect
  pipeline, themes, fonts, licensing). Wrote PLAN.md and established the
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