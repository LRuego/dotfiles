// components/picker/PickerSearch.qml
import QtQuick
import qs.core
import qs.services.ui

// Search row: glyph, text field (always focused) and tab chips on the right.
Item {
    id: root

    // --- API ---
    property string glyph:       "󰍉"
    property string placeholder: ""
    property string query:       "" // mirrored into the field when changed from outside
    property var    tabs:        [] // { key, label, emoji: draw label with the emoji font, glyph: a one-character label }
    property string currentTab:  ""
    property var    sets:        [] // { key, label }: drawn left of the tabs with a divider (the emoji picker's sets)
    property string currentSet:  ""
    property int    textSize:    Theme.fontSizeLarge
    // False: the field ignores typing (keys still reach keyPressed) and the glyph dims; the pickers' navigation mode.
    property bool   active:      true

    readonly property alias input: field

    signal edited(string text)
    signal keyPressed(var event)
    signal tabClicked(string key)
    signal setClicked(string key)

    function focusField() {
        field.text = root.query
        field.forceActiveFocus()
    }

    width:  parent.width
    height: 52

    Text {
        id:             searchGlyph
        x:              20
        anchors.verticalCenter: parent.verticalCenter
        text:           root.glyph
        color:          root.active ? ThemeState.accent : Theme.subtext
        font.family:    Theme.fontFamily
        font.pixelSize: 20
    }

    TextInput {
        id: field
        anchors.left:           searchGlyph.right
        anchors.leftMargin:     14
        anchors.right:          setStrip.visible ? setStrip.left : tabStrip.left
        anchors.rightMargin:    12
        anchors.verticalCenter: parent.verticalCenter
        clip:           true
        color:          ThemeState.text
        selectionColor: ThemeState.hover
        selectedTextColor: ThemeState.text
        font.family:    Theme.fontFamily
        font.pixelSize: root.textSize
        readOnly:       !root.active

        onTextChanged:  if (root.query !== text) root.edited(text)
        Keys.onPressed: (event) => root.keyPressed(event)

        Text {
            visible: field.text === ""
            text:    root.placeholder
            color:   Theme.subtext
            opacity: 0.6
            font:    field.font
        }
    }

    // The query also changes from outside (choosing a bang, clearing), so mirror it back.
    onQueryChanged: {
        if (field.text === root.query) return
        field.text           = root.query
        field.cursorPosition = field.text.length
    }

    Row {
        id:      setStrip
        visible: root.sets.length > 0
        anchors.right:          tabStrip.left
        anchors.rightMargin:    8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Repeater {
            model: root.sets

            Rectangle {
                id: setChip
                required property var modelData
                readonly property bool current: modelData.key === root.currentSet
                width:  24
                height: 24
                radius: 12
                color:  current ? ThemeState.hover : "transparent"

                Text {
                    anchors.centerIn: parent
                    text:             setChip.modelData.label
                    color:            setChip.current ? Theme.secondary : Theme.subtext
                    opacity:          setChip.current ? 1 : 0.55
                    font.family:      Theme.fontFamily
                    font.pixelSize:   14
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    root.setClicked(setChip.modelData.key)
                }
            }
        }

        Rectangle {
            width:  1
            height: 18
            anchors.verticalCenter: parent.verticalCenter
            color:  ThemeState.border
        }
    }

    Row {
        id:      tabStrip
        anchors.right:          parent.right
        anchors.rightMargin:    14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Repeater {
            model: root.tabs

            Rectangle {
                id: chip
                required property var modelData
                readonly property bool current: modelData.key === root.currentTab
                readonly property bool icon: modelData.emoji === true || modelData.glyph === true
                width:  Math.max(chipText.implicitWidth + (icon ? 10 : 16), icon ? 24 : 0)
                height: icon ? 24 : 20
                radius: height / 2
                color:  current ? ThemeState.hover : "transparent"

                Text {
                    id:               chipText
                    anchors.centerIn: parent
                    text:             chip.modelData.label
                    color:            chip.current ? ThemeState.accent : Theme.subtext
                    opacity:          chip.current ? 1 : 0.6
                    font.family:      chip.modelData.emoji ? "Noto Color Emoji" : Theme.fontFamily
                    font.pixelSize:   chip.icon ? 14 : Theme.fontSizeTiny
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    root.tabClicked(chip.modelData.key)
                }
            }
        }
    }
}
