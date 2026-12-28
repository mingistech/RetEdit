/*******************************************************************************
* RetEdit — find/replace bar overlay.
*
* Rendered above the CRT shader output (z above the terminal subtree, which
* sits at z: -1 with opacity 0), so it reads as app chrome like the scroll
* bars in TerminalContainer.qml. All search operations run against the
* editor's text buffer; matches are shown with the editor's native
* selection highlight, and cursor-follow scrolling brings off-screen
* matches into view for free.
*
* This file is part of RetEdit. RetEdit is free software: you can
* redistribute it and/or modify it under the terms of the GNU General
* Public License as published by the Free Software Foundation, either
* version 3 of the License, or (at your option) any later version.
*******************************************************************************/
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: bar

    property var editor: null
    property bool replaceMode: false

    // ---- search engine -------------------------------------------------
    // Collects every match of the query in the buffer (case-folded when
    // "match case" is off) and steps through them, wrapping around. Manual
    // scanning (instead of editor.search) because we need the full match
    // list for the "n/m" counter and backward stepping; search() can only
    // step forward.

    function query() {
        return caseField.checked ? searchField.text : searchField.text.toLowerCase()
    }
    function matches() {
        var s = query()
        if (!s || !editor)
            return []
        var t = caseField.checked ? editor.text : editor.text.toLowerCase()
        var out = [], i = t.indexOf(s)
        while (i !== -1) {
            out.push(i)
            i = t.indexOf(s, i + Math.max(1, s.length))
        }
        return out
    }
    function doFind(backward) {
        var ms = matches()
        if (!ms.length) {
            statusLabel.text = searchField.text ? qsTr("not found") : ""
            return
        }
        var cur = editor.cursorPosition
        var pos = ms[0]
        if (backward) {
            pos = ms[ms.length - 1]
            for (var i = ms.length - 1; i >= 0; i--) {
                if (ms[i] < cur) { pos = ms[i]; break }
            }
        } else {
            for (var j = 0; j < ms.length; j++) {
                if (ms[j] > cur) { pos = ms[j]; break }
            }
        }
        editor.select(pos, pos + searchField.text.length)
        statusLabel.text = (ms.indexOf(pos) + 1) + "/" + ms.length
    }
    function doReplace() {
        var s = query()
        if (!s || !editor)
            return
        // Replace only when the current selection is an actual match.
        var start = editor.selectionStart
        if (editor.text.substring(start, start + s.length).toLowerCase() !== s)
            return
        var rep = replaceField.text
        editor.text = editor.text.substring(0, start) + rep
                     + editor.text.substring(start + s.length)
        doFind(false)
    }
    function doReplaceAll() {
        var ms = matches()
        if (!ms.length || !editor)
            return
        var t = editor.text
        var rep = replaceField.text
        // Splice back-to-front so earlier match offsets stay valid.
        for (var i = ms.length - 1; i >= 0; i--)
            t = t.substring(0, ms[i]) + rep + t.substring(ms[i] + searchField.text.length)
        editor.text = t
        statusLabel.text = qsTr("%n replaced", "", ms.length)
    }

    // ---- visibility API (driven by TerminalWindow actions) -------------
    function show(replace) {
        replaceMode = !!replace
        visible = true
        searchField.forceActiveFocus()
        searchField.selectAll()
    }
    function hide() {
        visible = false
        if (editor)
            editor.forceActiveFocus()
    }

    visible: false
    z: 3
    height: 44
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }

    // The bar paints above the shader, so it needs its own opaque backing
    // tied to the theme, like the rest of the app chrome.
    Rectangle {
        anchors.fill: parent
        color: appSettings.backgroundColor
        border.color: appSettings.fontColor
        border.width: 1
        radius: 4
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 6

        TextField {
            id: replaceField
            visible: bar.replaceMode
            Layout.preferredWidth: 160
            placeholderText: qsTr("Replace with")
            color: appSettings.fontColor
            selectionColor: appSettings.fontColor
            selectedTextColor: appSettings.backgroundColor
            background: Rectangle {
                color: "transparent"
                border.color: appSettings.fontColor
                border.width: 1
                radius: 3
                opacity: replaceField.activeFocus ? 1.0 : 0.5
            }
            Keys.onReturnPressed: (event) => { bar.doReplace(); event.accepted = true }
        }
        Button {
            visible: bar.replaceMode
            text: qsTr("Replace")
            onClicked: bar.doReplace()
        }
        Button {
            visible: bar.replaceMode
            text: qsTr("All")
            onClicked: bar.doReplaceAll()
        }
        Item { Layout.fillWidth: true }

        Label {
            text: qsTr("Find:")
            color: appSettings.fontColor
        }
        TextField {
            id: searchField
            Layout.preferredWidth: 200
            placeholderText: qsTr("search text")
            color: appSettings.fontColor
            selectionColor: appSettings.fontColor
            selectedTextColor: appSettings.backgroundColor
            background: Rectangle {
                color: "transparent"
                border.color: appSettings.fontColor
                border.width: 1
                radius: 3
                opacity: searchField.activeFocus ? 1.0 : 0.5
            }
            onTextChanged: bar.doFind(false)
            Keys.onReturnPressed: (event) => { bar.doFind(!(event.modifiers & Qt.ShiftModifier)); event.accepted = true }
            Keys.onEnterPressed: (event) => { bar.doFind(false); event.accepted = true }
        }
        CheckBox {
            id: caseField
            text: qsTr("Match case")
            contentItem: Text {
                text: caseField.text
                color: appSettings.fontColor
                font: caseField.font
                verticalAlignment: Text.AlignVCenter
                leftPadding: caseField.indicator.width + caseField.spacing
            }
            indicator: Rectangle {
                x: caseField.leftPadding
                y: (caseField.height - height) / 2
                width: 14; height: 14
                radius: 3
                color: "transparent"
                border.color: appSettings.fontColor
                border.width: 1
            }
            onToggled: if (bar.visible) bar.doFind(false)
        }
        Label {
            id: statusLabel
            color: appSettings.fontColor
        }
        Button {
            text: qsTr("Prev")
            onClicked: bar.doFind(true)
        }
        Button {
            text: qsTr("Next")
            onClicked: bar.doFind(false)
        }
        Button {
            text: qsTr("Close")
            onClicked: bar.hide()
        }
    }

    // Escape closes the bar even with focus inside a field.
    Shortcut {
        sequence: "Escape"
        enabled: bar.visible
        onActivated: bar.hide()
    }
}