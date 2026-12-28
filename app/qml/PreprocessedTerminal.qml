/*******************************************************************************
* RetEdit — a text editor with the cool-retro-term CRT effect pipeline.
*
* The CRT effects (shaders, burn-in, bloom, frame, noise, time) are reused
* verbatim from cool-retro-term (GPL-3.0, "Filippo Scognamiglio",
* https://github.com/Swordfish90/cool-retro-term). Only the text SOURCE is
* swapped here: a QMLTermWidget terminal becomes an editable TextArea.
*
* This file is part of RetEdit.
*
* RetEdit is free software: you can redistribute it and/or modify
* it under the terms of the GNU General Public License as published by
* the Free Software Foundation, either version 3 of the License, or
* (at your option) any later version.
*
* RetEdit is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
* GNU General Public License for more details.
*
* You should have received a copy of the GNU General Public License
* along with this program.  If not, see <http://www.gnu.org/licenses/>.
*******************************************************************************/

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Window

import "menus"
import "utils.js" as Utils

Item {
    id: editorContainer

    // Kept for interface compatibility with the upstream terminal pipeline.
    // An editor has no "session", so this is never emitted.
    signal sessionFinished()

    // ---- public interface (consumed by TerminalContainer / TerminalTabs) ----
    property alias mainTerminal: editor
    property alias kterminal: editor
    property string title: "Untitled"
    property ShaderEffectSource mainSource: editorSource
    property BurnInEffect burnInEffect: burnInEffect
    // ---- virtual grid (mirrors the upstream terminal sizing) ----
    //
    // Upstream sizes the text SOURCE at parent/(screenScaling*fontWidth) ×
    // parent/screenScaling instead of letting it fill the window. Bitmap
    // fonts report screenScaling = targetLineHeight/nativeLineHeight (e.g.
    // 26/13 = 2.0 for Terminess at 100%), so their native 12px glyphs live
    // on a grid half the window size; the texture pipeline then scales them
    // back up to fill the window, which is why cool-retro-term's bitmap
    // themes look large at 100% Scaling. Non-bitmap fonts report
    // screenScaling = 1.0, so their grid is 1:1 with the window.
    // Without this, bitmap themes render at half the intended on-screen size.
    property int totalWidth: Math.floor(editorContainer.width / ((screenScaling || 1) * (fontWidth || 1)))
    property int totalHeight: Math.floor(editorContainer.height / (screenScaling || 1))
    // Upstream's per-source margin (space between the text and the screen
    // edge), expressed in the same virtual-grid units.
    property int margin: Math.round(appSettings.margin / (screenScaling || 1))
    property int rawWidth: Math.max(1, totalWidth - 2 * margin)
    property int rawHeight: Math.max(1, totalHeight - 2 * margin)

    property size virtualResolution: Qt.size(totalWidth, totalHeight)
    property size terminalSize: Qt.size(totalWidth, totalHeight)
    property size fontMetrics: Qt.size(0, 0)
    property bool isActive: false
    property real fontWidth: 1.0
    property real screenScaling: 1.0
    property real scaleTexture: 1.0
    property alias contextmenu: menuLoader.item

    // ---- editor state ----
    property string fileUrl: ""
    property bool dirty: false
    // Set once the initial banner has been installed, so that programmatic
    // text changes (opening a file, starting a new one) don't mark the
    // buffer dirty; only real user edits do.
    property bool loaded: false
    // Folder the open/save dialogs start in; updated from the dialogs.
    property url lastFolder: ""
    // Action deferred until the unsaved-changes question is answered.
    property var pendingAction: null

    // ---- scrolling (manual) ----
    //
    // Qt 6.12's TextEdit/TextArea has NO contentX/contentY (assignment
    // fails with "Cannot assign to non-existent property"), and wrapping in a
    // ScrollView would break the CRT capture (it translates the whole item
    // inside a clipping parent, which ShaderEffectSource ignores). So we
    // emulate scrolling ourselves: the TextArea sits in a clipped wrapper and
    // is translated by -scrollX/-scrollY, which the captured texture sees.
    property real scrollX: 0
    property real scrollY: 0

    function scrollMaxY() {
        return Math.max(0, editor.contentHeight - editorContainer.rawHeight)
    }
    function scrollMaxX() {
        return Math.max(0, editor.contentWidth - editorContainer.rawWidth)
    }
    function setScrollY(y) {
        editorContainer.scrollY = Math.max(0, Math.min(y, editorContainer.scrollMaxY()))
    }
    function setScrollX(x) {
        editorContainer.scrollX = Math.max(0, Math.min(x, editorContainer.scrollMaxX()))
    }

    function updateSources() {
        editor.update()
    }

    // ---- file I/O ----
    //
    // The editor owns its own buffer state (text, fileUrl, dirty). The menu
    // actions in TerminalWindow call these methods on the current editor via
    // the exposed `editorContainer` reference (see TerminalContainer/Tabs).
    //
    // RetEdit is a plain-text editor: it reads and writes the file's bytes
    // as UTF-8 text and never interprets or produces rich-text formats.

    // Assign text programmatically (file load / new file) without marking the
    // buffer dirty.
    function setProgrammaticText(text) {
        editorContainer.loaded = false
        editor.text = text
        editorContainer.loaded = true
    }

    // Update the window/tab title to reflect the current file and dirty state.
    function refreshTitle() {
        var name = fileUrl ? Utils.fileNameFromUrl(fileUrl) : "Untitled"
        if (dirty)
            name += " *"
        editorContainer.title = name
    }

    // Plain-text editor: default to .txt when the user hasn't specified an
    // extension. The save dialog's defaultSuffix does the same where the
    // platform honors it; this is the belt-and-braces fallback.
    function ensureTextSuffix(fileUrl) {
        var url = fileUrl.toString()
        var name = url.substring(url.lastIndexOf("/") + 1)
        if (name.indexOf(".") === -1)
            return url + ".txt"
        return url
    }

    function loadFile(url) {
        if (!url)
            return
        var text = fileIO.read(url)
        editorContainer.fileUrl = url
        setProgrammaticText(text)
        editorContainer.dirty = false
        editorContainer.refreshTitle()
    }

    function saveAsTo(url) {
        if (!url)
            return
        var target = ensureTextSuffix(url)
        editorContainer.fileUrl = target
        if (writeFile(editor.text)) {
            runPending()
        } else {
            editorContainer.pendingAction = null
        }
    }

    function writeFile(text) {
        var ok = fileIO.write(fileUrl, text)
        if (ok) {
            editorContainer.dirty = false
            editorContainer.refreshTitle()
        } else {
            fileErrorDialog.text = qsTr("Could not save the file:")
            fileErrorDialog.informativeText = Utils.fileNameFromUrl(fileUrl)
            fileErrorDialog.open()
        }
        return ok
    }

    function saveFile() {
        if (!editorContainer.fileUrl) {
            openSaveAsDialog()
            return
        }
        if (writeFile(editor.text))
            runPending()
        else
            editorContainer.pendingAction = null
    }

    function saveFileAs() {
        openSaveAsDialog()
    }

    // The save dialog starts in the last-used folder, like the open dialog.
    function openSaveAsDialog() {
        if (editorContainer.lastFolder)
            saveAsDialog.currentFolder = editorContainer.lastFolder
        saveAsDialog.open()
    }

    // Ask before discarding unsaved changes. `action` runs immediately if the
    // buffer is clean; otherwise it is deferred until the user answers the
    // question (Save runs it after a successful write; Discard runs it right
    // away; Cancel abandons it).
    function withUnsavedGuard(action) {
        if (!editorContainer.dirty) {
            action()
            return
        }
        editorContainer.pendingAction = action
        unsavedDialog.open()
    }

    function runPending() {
        if (editorContainer.pendingAction) {
            var action = editorContainer.pendingAction
            editorContainer.pendingAction = null
            action()
        }
    }


    function openFile() {
        withUnsavedGuard(function() {
            if (editorContainer.lastFolder)
                openDialog.currentFolder = editorContainer.lastFolder
            openDialog.open()
        })
    }

    function newFile() {
        withUnsavedGuard(function() {
            editorContainer.fileUrl = ""
            setProgrammaticText("")
            editorContainer.dirty = false
            editorContainer.refreshTitle()
        })
    }

    // ---- the editor itself ----
    //
    // A plain TextArea renders its glyphs and background itself; the CRT
    // shaders downstream then recolor the captured texture (bright glyphs ->
    // theme fontColor, dark -> theme backgroundColor), exactly as they did
    // for the terminal widget. The background lives inside the TextArea (via
    // its background property) so it is part of the captured texture and is
    // hidden along with it by hideSource — never a sibling painted on top of
    // the effect.
    // The clipped wrapper is what the shaders capture; the TextArea moves
    // inside it, so the capture shows the scrolled content.
    Item {
        id: clipper
        width: editorContainer.rawWidth
        height: editorContainer.rawHeight
        anchors.centerIn: parent
        clip: true

    // Occluder covering the whole padded strip at the top of the grid: text
    // scrolled past it (including the cursor-follow scroll that fires on
    // load) would otherwise appear over the macOS window controls. It lives
    // in the CLIPPER, not the scrolling TextArea, so it stays fixed over the
    // control strip; because it is inside the captured subtree the shaders
    // recolor it like any background pixel — no visible band, and all CRT
    // effects (scanlines/noise/glow) apply to it identically.
    Rectangle {
        id: topOccluder
        width: clipper.width
        // Extends from the TOP OF THE CAPTURED TEXTURE down to the padding
        // edge. The ShaderEffectSource's sourceRect starts at -margin (above
        // the clipper) and the texture capture ignores the clipper's clip:true
        // (verified: text scrolled above clipper y=0 was visible in the top
        // band), so covering only 0..topPadding left a sliver of scrolled
        // glyphs in the margin rows. Growing DOWNWARD past topPadding would
        // clip the first glyph row; growing upward into the margin is safe.
        y: -editorContainer.margin
        height: editor.topPadding + editorContainer.margin
        color: "black"
        z: 1
    }

    TextArea {
        id: editor
        // The editor item must be at least as large as the whole document's
        // HEIGHT: a TextEdit paints only within its own bounding rect, so an
        // item sized to the viewport would clip glyphs below the fold no
        // matter how far it is translated. The width is fixed to the viewport
        // so WordWrap knows where to break lines (it can't be sized from
        // contentWidth when the content wraps).
        width: clipper.width
        height: Math.max(clipper.height, editor.contentHeight)
        x: -editorContainer.scrollX
        y: -editorContainer.scrollY

        // The shaders map the captured texture's luminance -> theme colors
        // (bright glyphs -> fontColor, dark -> backgroundColor), so render
        // pure white glyphs on a pure black field for maximum contrast.
        // The background lives inside the TextArea (via its background
        // property) so it is part of the captured texture and is hidden along
        // with it by hideSource — never a sibling painted on top of the effect.
        color: "white"
        selectionColor: appSettings.fontColor
        selectedTextColor: appSettings.backgroundColor
        persistentSelection: true
        wrapMode: TextEdit.WordWrap
        // Bitmap/low-res fonts must render via the platform renderer with
        // antialiasing off, exactly like cool-retro-term's QPainter terminal
        // (QFont::NoAntialias). The default QtRendering distance-field path
        // smooths glyph edges and ignores embedded bitmap strikes.
        renderType: TextEdit.NativeRendering
        leftPadding: 0
        rightPadding: 0
        // Inset glyphs below the macOS traffic-light buttons. This padding is
        // in VIRTUAL-GRID units, and the shader stretches the grid over the
        // window by `screenScaling` (2 for the bitmap fonts, 1 for Modern
        // fonts), so a fixed 16 would only be ~32 window px on bitmap themes
        // and ~16 px — inside the traffic lights — on Modern ones. Divide the
        // desired on-screen inset (~32 px) by the scaling to keep the inset
        // constant on screen. The background Rectangle still fills the whole
        // item, so the CRT effect covers the full window with no visible band.
        topPadding: Math.round(32 / (editorContainer.screenScaling || 1))
        bottomPadding: 0

        // NOTE: no ScrollBar attached here on purpose. The attached
        // ScrollBar property only works with Flickable/ScrollView-derived
        // items; TextArea is neither, so Qt ignores it (with a runtime
        // warning) and wires no scrolling, indicator, or cursor-follow.
        // Scrolling is the manual scrollX/scrollY mechanism on
        // editorContainer; the indicators are the non-attached bars below.

        onCursorRectangleChanged: {
            // Cursor-follow (ScrollResolver's job for Flickable-based
            // controls, done manually): keep the caret in view as it moves
            // by typing, arrows, or selection. cursorRectangle is in
            // document coordinates, consistent with scrollX/scrollY.
            const r = editor.cursorRectangle
            if (r.y < editorContainer.scrollY)
                editorContainer.setScrollY(r.y)
            else if (r.y + r.height > editorContainer.scrollY + clipper.height)
                editorContainer.setScrollY(r.y + r.height - clipper.height)
            if (r.x < editorContainer.scrollX)
                editorContainer.setScrollX(r.x)
            else if (r.x + r.width > editorContainer.scrollX + clipper.width)
                editorContainer.setScrollX(r.x + r.width - clipper.width)
        }

        // The capture samples a region slightly larger than the text area
        // (upstream's sourceRect = (-margin, -margin, totalWidth,
        // totalHeight)), so the black field extends past the glyphs on every
        // side just like the terminal widget's own margins.

        background: Rectangle {
            color: "black"
        }

        // Welcome banner shown until a file is opened or the user types.
        text: "*** RetEdit ***\n\nA plain-text editor wrapped in the cool-retro-term\nCRT effect pipeline: scanlines, phosphor glow, bloom,\nnoise, flicker and burn-in.\n\nStart typing to edit, or open a file.\n"

        onTextChanged: {
            if (editorContainer.loaded) {
                editorContainer.dirty = true
            }
            editorContainer.refreshTitle()
            editorContainer.updateSources()
        }
    }
    } // clipper

    // ---- font management (mirrors the upstream terminal behavior) ----
    Connections {
        target: appSettings.fontManager

        function onTerminalFontChanged(fontFamily, pixelSize, lineSpacing,
                                      screenScaling, fontWidth,
                                      fallbackFontFamily, lowResolutionFont) {
            editor.font = appSettings.fontManager.makeTerminalFont(fontFamily, pixelSize, lowResolutionFont)
            editorContainer.fontWidth = fontWidth
            editorContainer.screenScaling = screenScaling
            editorContainer.scaleTexture =
                    Math.max(1.0, Math.floor(screenScaling * appSettings.windowScaling))
        }
    }

    Component.onCompleted: {
        appSettings.fontManager.refresh()
        // The banner is in place; from here on any text change is a real
        // edit and marks the buffer dirty.
        editorContainer.loaded = true
    }



    // ---- mouse interaction + wheel / trackpad scrolling ----
    //
    // Mirrors upstream cool-retro-term: a full-window MouseArea that forwards
    // events to the terminal (simulateMousePress/Move/Release there). It must
    // cover the whole window because the clipper is sized in virtual-grid
    // units (half the window for bitmap fonts) and the shader stretches the
    // captured texture to the window — most visible text has no interactive
    // item under it, so native clicks land on dead space. We map window
    // coords into editor content coords and drive cursorPosition/select
    // directly. Wheel events scroll via editorContainer.setScrollY/X
    // (TextArea is not a Flickable, so nothing else would scroll it).
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.IBeamCursor
        propagateComposedEvents: false

        property int anchorPosition: 0

        // Window coords -> editor content coords. The captured texture's
        // sourceRect is totalWidth x totalHeight grid units starting at
        // (-margin, -margin), stretched across the whole window, so
        // clipper = (x / width) * total - margin. The editor sits inside the
        // clipper translated by -scrollX/-scrollY, so subtracting editor.x/y
        // adds the scroll offset back.
        function toEditorPos(x, y) {
            var cx = (x / width) * editorContainer.totalWidth - editorContainer.margin
            var cy = (y / height) * editorContainer.totalHeight - editorContainer.margin
            return Qt.point(cx - editor.x, cy - editor.y)
        }

        onPressed: (mouse) => {
            editor.forceActiveFocus()
            if (mouse.button === Qt.RightButton) {
                if (menuLoader.item)
                    menuLoader.item.popup()
                return
            }
            var p = toEditorPos(mouse.x, mouse.y)
            mouseArea.anchorPosition = editor.positionAt(p.x, p.y)
            editor.cursorPosition = mouseArea.anchorPosition
        }
        onPositionChanged: (mouse) => {
            if (!(mouse.buttons & Qt.LeftButton))
                return
            var p = toEditorPos(mouse.x, mouse.y)
            var pos = editor.positionAt(p.x, p.y)
            editor.select(Math.min(mouseArea.anchorPosition, pos),
                          Math.max(mouseArea.anchorPosition, pos))
        }
        onDoubleClicked: (mouse) => {
            var p = toEditorPos(mouse.x, mouse.y)
            editor.cursorPosition = editor.positionAt(p.x, p.y)
            editor.selectWord()
        }
        onWheel: (wheel) => {
            var dy, dx
            if (wheel.pixelDelta.y !== 0 || wheel.pixelDelta.x !== 0) {
                // Trackpad: pixel-accurate deltas.
                dy = wheel.pixelDelta.y
                dx = wheel.pixelDelta.x
            } else {
                // Mouse wheel: 120 units per notch; 3 lines per notch.
                // TextEdit has no lineHeight in Qt 6.12; approximate the
                // line height from the document (uniform for our fonts).
                var lines = Math.max(1, editor.text.split("\n").length)
                var lh = editor.contentHeight / lines
                dy = (wheel.angleDelta.y / 120) * lh * 3
                dx = (wheel.angleDelta.x / 120) * lh * 3
            }
            editorContainer.setScrollY(editorContainer.scrollY - dy)
            editorContainer.setScrollX(editorContainer.scrollX - dx)
        }
    }

    // ---- scroll indicators ----
    //
    // The ScrollBar attached property only works with Flickable/ScrollView,
    // so scrolling uses standalone bars. They live in TerminalContainer.qml,
    // not here: this whole terminal subtree renders *under* the opaque shader
    // output (z = -1), so bars declared here would be invisible.

    // ---- capture the editor into a texture for the shaders ----
    // Mirrors the upstream kterminalSource geometry: the sampled region is the
    // full virtual grid (totalWidth × totalHeight) offset by the margin, and
    // the texture is rendered at scaleTexture × the grid resolution so the
    // glyphs are upscaled to fill the window.
    ShaderEffectSource {
        id: editorSource
        sourceItem: clipper
        // NOTE: no hideSource here (unlike upstream, where the captured item
        // is an offscreen widget). The clipper must stay in the scene so the
        // TextArea receives mouse/keyboard events natively; the dynamic
        // ShaderEffect (z: 1 in ShaderTerminal.qml) paints over it opaquely,
        // so it is never seen directly.
        // ClampToEdge (not Repeat): if CRT curvature ever samples past the
        // texture edge, Repeat would wrap bright text from the BOTTOM of the
        // document up into the top strip above the window controls. Clamping
        // samples the (black) edge pixel instead.
        wrapMode: ShaderEffectSource.ClampToEdge
        visible: false
        textureSize: Qt.size(editorContainer.totalWidth * editorContainer.scaleTexture,
                              editorContainer.totalHeight * editorContainer.scaleTexture)
        sourceRect: Qt.rect(-editorContainer.margin, -editorContainer.margin,
                            editorContainer.totalWidth, editorContainer.totalHeight)
    }

    // ---- context menu (copy / paste / settings) ----
    Component {
        id: shortContextMenu
        ShortContextMenu { }
    }

    Component {
        id: fullContextMenu
        FullContextMenu { }
    }

    Loader {
        id: menuLoader
        sourceComponent: (appSettings.isMacOS || (appSettings.showMenubar && !terminalWindow.fullscreen))
                         ? shortContextMenu : fullContextMenu
    }

    // ---- file dialogs & prompts (plain text only) ----
    FileDialog {
        id: openDialog
        fileMode: FileDialog.OpenFile
        nameFilters: [qsTr("Text Files (*.txt)"), qsTr("All Files (*)")]
        onAccepted: {
            editorContainer.lastFolder = currentFolder
            // Open in a NEW window so previously opened files stay available
            // (opening a second file must not replace the first).
            appRoot.openFileInNewWindow(selectedFile)
        }
    }

    FileDialog {
        id: saveAsDialog
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("Text Files (*.txt)"), qsTr("All Files (*)")]
        defaultSuffix: "txt"
        onAccepted: {
            editorContainer.lastFolder = currentFolder
            editorContainer.saveAsTo(selectedFile)
        }
    }

    MessageDialog {
        id: unsavedDialog
        title: qsTr("Unsaved changes")
        text: qsTr("The document has unsaved changes.")
        informativeText: qsTr("Do you want to save changes before continuing?")
        buttons: MessageDialog.Save | MessageDialog.Discard | MessageDialog.Cancel
        onButtonClicked: (button) => {
            unsavedDialog.close()
            if (button === MessageDialog.Save)
                editorContainer.saveFile()
            else if (button === MessageDialog.Discard)
                editorContainer.runPending()
            else
                editorContainer.pendingAction = null
        }
    }

    MessageDialog {
        id: fileErrorDialog
        title: qsTr("File error")
        text: qsTr("The file could not be accessed.")
        buttons: MessageDialog.Ok
        onButtonClicked: fileErrorDialog.close()
    }

    // ---- burn-in (phosphor ghosting) buffer ----
    Item {
        id: burnInContainer

        property int burnInScaling: scaleTexture * appSettings.burnInQuality

        width: Math.round(appSettings.lowResolutionFont
               ? clipper.width * Math.max(1, burnInScaling)
               : clipper.width * scaleTexture * appSettings.burnInQuality)

        height: Math.round(appSettings.lowResolutionFont
                ? clipper.height * Math.max(1, burnInScaling)
                : clipper.height * scaleTexture * appSettings.burnInQuality)

        BurnInEffect {
            id: burnInEffect
        }
    }
}