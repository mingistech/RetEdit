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
import QtQuick
import QtQuick.Window
import QtQuick.Controls

import "menus"

ApplicationWindow {
    id: terminalWindow

    width: 1024
    height: 768

    // File to load at startup (set via createWindow(fileUrl) from File > Open).
    property url initialFile: ""

    // Show the window once it is ready, then apply the transparent
    // titlebar style (native helper, see macwindowstyle.mm).
    Component.onCompleted: {
        visible = true
        if (typeof macTitlebarHelper !== "undefined")
            macTitlebarHelper.apply(this)
        // initialFile is consumed by TerminalContainer's onCompleted: the
        // StackLayout/Repeater creates tab delegates asynchronously, so no
        // container exists yet here.
    }

    // Since Qt 6.9, ApplicationWindow auto-pads its content item by the
    // window safe-area insets; on macOS with FullSizeContentView that is the
    // titlebar inset (~32px), which shows as a grey strip at the top of this
    // transparent window. Override the auto padding so the CRT fills to the
    // very top edge; the text itself is inset below the window controls by
    // the editor's topPadding (see PreprocessedTerminal.qml).
    topPadding: 0
    leftPadding: 0
    rightPadding: 0
    bottomPadding: 0

    minimumWidth: 320
    minimumHeight: 240

    // ExpandedClientAreaHint makes Qt lay the content view out across the
    // FULL window including behind the (transparent) titlebar, keeping the
    // traffic-light buttons floating over the CRT. Set via window flags so
    // Qt itself owns NSWindowStyleMaskFullSizeContentView — setting the
    // styleMask from native code gets dropped when Qt recomputes flags.
    flags: Qt.Window | Qt.ExpandedClientAreaHint

    visible: false

    property bool fullscreen: false
    onFullscreenChanged: visibility = (fullscreen ? Window.FullScreen : Window.Windowed)

    // Only assign the menu bar when it is actually shown, so a hidden menu
    // bar never reserves space (visible:false alone does not).
    Loader {
        id: menuBarLoader
        active: appSettings.isMacOS || appSettings.showMenubar
        sourceComponent: WindowMenu { }
    }
    menuBar: menuBarLoader.item

    property real normalizedWindowScale: 1024 / ((0.5 * width + 0.5 * height))

    color: "#00000000"

    title: terminalTabs.currentTitle

    Action {
        id: fullscreenAction
        text: qsTr("Fullscreen")
        enabled: !appSettings.isMacOS
        shortcut: StandardKey.FullScreen
        onTriggered: fullscreen = !fullscreen
        checkable: true
        checked: fullscreen
    }
    Action {
        id: newWindowAction
        text: qsTr("New Window")
        shortcut: appSettings.isMacOS ? "Meta+N" : "Ctrl+Shift+N"
        onTriggered: appRoot.createWindow()
    }
    Action {
        id: quitAction
        text: qsTr("Quit")
        shortcut: appSettings.isMacOS ? StandardKey.Close : "Ctrl+Shift+Q"
        onTriggered: terminalWindow.close()
    }
    Action {
        id: showsettingsAction
        text: qsTr("Settings")
        onTriggered: {
            settingsWindow.show()
            settingsWindow.requestActivate()
            settingsWindow.raise()
        }
    }
    Action {
        id: openAction
        text: qsTr("Open...")
        shortcut: StandardKey.Open
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.openFile()
        }
    }
    Action {
        id: saveAction
        text: qsTr("Save")
        shortcut: StandardKey.Save
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.saveFile()
        }
    }
    Action {
        id: saveAsAction
        text: qsTr("Save As...")
        shortcut: appSettings.isMacOS ? "Meta+Shift+S" : "Ctrl+Shift+S"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.saveFileAs()
        }
    }
    Action {
        id: undoAction
        text: qsTr("Undo")
        shortcut: StandardKey.Undo
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.undo()
        }
    }
    Action {
        id: redoAction
        text: qsTr("Redo")
        shortcut: StandardKey.Redo
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.redo()
        }
    }
    Action {
        id: cutAction
        text: qsTr("Cut")
        shortcut: appSettings.isMacOS ? StandardKey.Cut : "Ctrl+Shift+X"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.cut()
        }
    }
    Action {
        id: copyAction
        text: qsTr("Copy")
        shortcut: appSettings.isMacOS ? StandardKey.Copy : "Ctrl+Shift+C"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.copy()
        }
    }
    Action {
        id: pasteAction
        text: qsTr("Paste")
        shortcut: appSettings.isMacOS ? StandardKey.Paste : "Ctrl+Shift+V"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.paste()
        }
    }
    Action {
        id: selectAllAction
        text: qsTr("Select All")
        shortcut: StandardKey.SelectAll
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.editor.selectAll()
        }
    }
    Action {
        id: zoomIn
        text: qsTr("Zoom In")
        shortcut: StandardKey.ZoomIn
        onTriggered: appSettings.incrementScaling()
    }
    Action {
        id: zoomOut
        text: qsTr("Zoom Out")
        shortcut: StandardKey.ZoomOut
        onTriggered: appSettings.decrementScaling()
    }
    Action {
        id: findAction
        text: qsTr("Find...")
        shortcut: appSettings.isMacOS ? "Meta+F" : "Ctrl+F"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.showFind(false)
        }
    }
    Action {
        id: findNextAction
        text: qsTr("Find Next")
        shortcut: StandardKey.FindNext
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.findNext()
        }
    }
    Action {
        id: findPrevAction
        text: qsTr("Find Previous")
        shortcut: StandardKey.FindPrevious
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.findPrev()
        }
    }
    Action {
        id: replaceAction
        text: qsTr("Replace...")
        shortcut: appSettings.isMacOS ? "Meta+R" : "Ctrl+H"
        onTriggered: {
            var c = terminalTabs.currentContainer()
            if (c) c.showFind(true)
        }
    }
    Action {
        id: showAboutAction
        text: qsTr("About")
        onTriggered: {
            aboutDialog.show()
            aboutDialog.requestActivate()
            aboutDialog.raise()
        }
    }
    Action {
        id: newTabAction
        text: qsTr("New Tab")
        shortcut: appSettings.isMacOS ? "Meta+T" : "Ctrl+Shift+T"
        onTriggered: terminalTabs.addTab()
    }
    Action {
        id: closeTabAction
        text: qsTr("Close Tab")
        shortcut: appSettings.isMacOS ? "Meta+W" : "Ctrl+Shift+W"
        onTriggered: terminalTabs.closeTab(terminalTabs.currentIndex)
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+1" : "Alt+1"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 0) terminalTabs.currentIndex = 0
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+2" : "Alt+2"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 1) terminalTabs.currentIndex = 1
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+3" : "Alt+3"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 2) terminalTabs.currentIndex = 2
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+4" : "Alt+4"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 3) terminalTabs.currentIndex = 3
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+5" : "Alt+5"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 4) terminalTabs.currentIndex = 4
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+6" : "Alt+6"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 5) terminalTabs.currentIndex = 5
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+7" : "Alt+7"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 6) terminalTabs.currentIndex = 6
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+8" : "Alt+8"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 7) terminalTabs.currentIndex = 7
    }
    Shortcut {
        sequence: appSettings.isMacOS ? "Meta+9" : "Alt+9"
        context: Qt.WindowShortcut
        onActivated: if (terminalTabs.count > 8) terminalTabs.currentIndex = 8
    }
    TerminalTabs {
        id: terminalTabs
        width: parent.width
        height: (parent.height + Math.abs(y))
    }
    Loader {
        anchors.centerIn: parent
        active: appSettings.showTerminalSize
        sourceComponent: SizeOverlay {
            z: 3
            terminalSize: terminalTabs.terminalSize
        }
    }
    onClosing: {
        // Unsaved-changes guard: route close through the current editor's
        // guard so Save/Discard/Cancel is offered before the window goes
        // away (covers Cmd+W, the red close button, Cmd+Q, and closing the
        // last tab).
        var c = terminalTabs.currentContainer()
        if (c && c.dirty) {
            close.accepted = false
            // On Save/Discard the pending action must NOT call close() again:
            // dirty is still set (Discard doesn't clear it), so onClosing would
            // re-enter the guard and the window would stay open. closeWindow()
            // is the post-guard close path, same as the fall-through below.
            c.withUnsavedGuard(function() { appRoot.closeWindow(terminalWindow) })
            return
        }
        appRoot.closeWindow(terminalWindow)
    }
}
