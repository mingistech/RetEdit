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
    TextArea {
        id: editor

        // Virtual grid: the text source is sized at parent/screenScaling (not
        // anchors.fill), exactly like the upstream QMLTermWidget. The texture
        // pipeline then scales it up to fill the window, so bitmap themes get
        // the same on-screen glyph size as cool-retro-term at the same
        // Scaling settings.
        width: editorContainer.rawWidth
        height: editorContainer.rawHeight
        anchors.centerIn: parent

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
        wrapMode: TextEdit.NoWrap
        leftPadding: 0
        rightPadding: 0
        topPadding: 0
        bottomPadding: 0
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

    // ---- font management (mirrors the upstream terminal behavior) ----
    Connections {
        target: appSettings.fontManager

        function onTerminalFontChanged(fontFamily, pixelSize, lineSpacing,
                                      screenScaling, fontWidth,
                                      fallbackFontFamily, lowResolutionFont) {
            editor.font = Qt.font({ family: fontFamily, pixelSize: pixelSize })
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

    // ---- capture the editor into a texture for the shaders ----
    // Mirrors the upstream kterminalSource geometry: the sampled region is the
    // full virtual grid (totalWidth × totalHeight) offset by the margin, and
    // the texture is rendered at scaleTexture × the grid resolution so the
    // glyphs are upscaled to fill the window.
    ShaderEffectSource {
        id: editorSource
        sourceItem: editor
        hideSource: true
        wrapMode: ShaderEffectSource.Repeat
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
            editorContainer.loadFile(selectedFile)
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
               ? editor.width * Math.max(1, burnInScaling)
               : editor.width * scaleTexture * appSettings.burnInQuality)

        height: Math.round(appSettings.lowResolutionFont
                ? editor.height * Math.max(1, burnInScaling)
                : editor.height * scaleTexture * appSettings.burnInQuality)

        BurnInEffect {
            id: burnInEffect
        }
    }
}