/*******************************************************************************
* Copyright (c) 2013-2021 "Filippo Scognamiglio"
* https://github.com/Swordfish90/cool-retro-term
*
* This file is part of cool-retro-term.
*
* cool-retro-term is free software: you can redistribute it and/or modify
* it under the terms of the GNU General Public License as published by
* the Free Software Foundation, either version 3 of the License, or
* (at your option) any later version.
*
* This program is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
* GNU General Public License for more details.
*
* You should have received a copy of the GNU General Public License
* along with this program.  If not, see <http://www.gnu.org/licenses/>.
*******************************************************************************/
import QtQuick 2.2
import QtQuick.Controls
import Qt5Compat.GraphicalEffects

import "utils.js" as Utils

ShaderTerminal {
    property alias title: terminal.title
    property alias terminalSize: terminal.terminalSize
    property bool isActive: false
    signal sessionFinished()

    property bool loadBloomEffect: appSettings.bloom > 0 || appSettings._frameShininess > 0

    id: mainShader
    opacity: appSettings.windowOpacity * 0.3 + 0.7

    source: terminal.mainSource
    burnInEffect: terminal.burnInEffect
    virtualResolution: terminal.virtualResolution
    screenResolution: Qt.size(
        terminalWindow.width * Screen.devicePixelRatio * appSettings.windowScaling,
        terminalWindow.height * Screen.devicePixelRatio * appSettings.windowScaling
    )
    bloomSource: bloomSourceLoader.item

    PreprocessedTerminal {
        id: terminal
        // The captured clipper must stay in the scene (no hideSource) so the
        // TextArea gets native mouse/keyboard events, but it must never be
        // seen directly. Note: z-order alone is NOT enough — ShaderTerminal's
        // root has opacity = windowOpacity*0.3+0.7 (e.g. 0.94 for the Neon
        // Cyan theme), so the shader output composites semi-transparently and
        // any in-scene clipper bleeds through it as a faint native-scale
        // ghost. opacity: 0 on this subtree removes it from scene
        // compositing entirely, while leaving (a) the ShaderEffectSource
        // capture intact (the capture renders the clipper's own subtree,
        // without ancestor opacity) and (b) mouse picking intact (Qt Quick
        // hit-testing ignores opacity, unlike visibility).
        opacity: 0
        z: -1
        anchors.fill: parent
        isActive: mainShader.isActive
        onSessionFinished: mainShader.sessionFinished()
    }

    function activate() {
        terminal.mainTerminal.forceActiveFocus()
    }

    property alias editor: terminal.mainTerminal
    // dirty/withUnsavedGuard live on the PreprocessedTerminal root (not on
    // the TextArea `editor`), so forward them through the container.
    property alias dirty: terminal.dirty
    function withUnsavedGuard(action) { return terminal.withUnsavedGuard(action) }
    function runPending() { return terminal.runPending() }

    // Consume terminalWindow.initialFile (File > Open in a new window). The
    // first container is the one the user opened the window for.
    property bool initialFileConsumed: false
    Component.onCompleted: {
        if (!initialFileConsumed && terminalWindow.initialFile.toString() !== "") {
            initialFileConsumed = true
            var url = terminalWindow.initialFile
            terminalWindow.initialFile = ""
            loadFile(url)
        }
    }

    // File operations (forwarded to the embedded editor; see
    // PreprocessedTerminal.qml for the implementation).
    function openFile() { return terminal.openFile() }
    function loadFile(url) { return terminal.loadFile(url) }
    function newFile() { return terminal.newFile() }
    function saveFile() { return terminal.saveFile() }
    function saveFileAs() { return terminal.saveFileAs() }

    // Find/replace bar (rendered above the shader output, like the scroll
    // bars below; logic lives in FindReplaceBar.qml).
    FindReplaceBar {
        id: findBar
        editor: terminal.mainTerminal
    }
    function showFind(replaceMode) { findBar.show(replaceMode) }
    function hideFind() { findBar.hide() }
    function findNext() {
        if (findBar.visible) findBar.doFind(false)
        else findBar.show(false)
    }
    function findPrev() {
        if (findBar.visible) findBar.doFind(true)
        else findBar.show(false)
    }

    // Non-attached scroll indicators (see PreprocessedTerminal.qml). Declared
    // here so they render above the shader output, like upstream chrome.
    ScrollBar {
        id: vbar
        z: 2
        orientation: Qt.Vertical
        visible: terminal.scrollMaxY() > 0
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        size: terminal.mainTerminal.contentHeight > 0
              ? terminal.rawHeight / terminal.mainTerminal.contentHeight : 1
        position: terminal.scrollMaxY() > 0
                  ? terminal.scrollY / terminal.scrollMaxY() : 0
        onPositionChanged: if (pressed) terminal.setScrollY(position * terminal.scrollMaxY())
        contentItem: Rectangle {
            implicitWidth: 6
            implicitHeight: 6
            radius: 3
            color: appSettings.fontColor
        }
        background: Rectangle { color: "transparent" }
    }

    ScrollBar {
        id: hbar
        z: 2
        orientation: Qt.Horizontal
        visible: terminal.scrollMaxX() > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        size: terminal.mainTerminal.contentWidth > 0
              ? terminal.rawWidth / terminal.mainTerminal.contentWidth : 1
        position: terminal.scrollMaxX() > 0
                  ? terminal.scrollX / terminal.scrollMaxX() : 0
        onPositionChanged: if (pressed) terminal.setScrollX(position * terminal.scrollMaxX())
        contentItem: Rectangle {
            implicitWidth: 6
            implicitHeight: 6
            radius: 3
            color: appSettings.fontColor
        }
        background: Rectangle { color: "transparent" }
    }

    //  EFFECTS  ////////////////////////////////////////////////////////////////
    Loader {
        id: bloomEffectLoader
        active: loadBloomEffect
        asynchronous: true
        width: parent.width * appSettings.bloomQuality
        height: parent.height * appSettings.bloomQuality

        sourceComponent: FastBlur {
            radius: Utils.lint(16, 64, appSettings.bloomQuality)
            source: terminal.mainSource
            transparentBorder: true
        }
    }
    Loader {
        id: bloomSourceLoader
        active: loadBloomEffect
        asynchronous: true
        sourceComponent: ShaderEffectSource {
            id: _bloomEffectSource
            sourceItem: bloomEffectLoader.item
            wrapMode: ShaderEffectSource.Repeat
            hideSource: true
            smooth: true
            visible: false
        }
    }
}
