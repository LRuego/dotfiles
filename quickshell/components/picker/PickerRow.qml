// components/picker/PickerRow.qml
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.core
import qs.services.ui

// One list row: icon or glyph, title, subtitle, pin and running marks. Used by the launcher and the clipboard picker.
Item {
    id: root

    // --- API ---
    property var  row:      ({})
    property bool selected: false
    property int  iconSize: 28
    property int  textSize: Theme.fontSize

    signal hoveredAt(point globalPos)
    signal clicked()

    readonly property bool isCalc: row.kind === "calc" && !row.history

    // --- SELECTION ---
    Rectangle {
        anchors.fill:        parent
        anchors.leftMargin:  6
        anchors.rightMargin: 6
        radius:  Theme.cornerRadius - 2
        color:   root.selected ? ThemeState.hover : "transparent"

        Rectangle {
            visible: root.selected
            width:   2
            height:  parent.height - 16
            radius:  1
            color:   ThemeState.accent
            anchors.left:           parent.left
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // --- ICON ---
    Item {
        id:     iconSlot
        x:      root.row.indent ? 42 : 18 // window rows sit under their app
        width:  root.iconSize
        height: root.iconSize
        anchors.verticalCenter: parent.verticalCenter

        IconImage {
            visible:      !!root.row.icon
            anchors.fill: parent
            implicitSize: root.iconSize
            asynchronous: true
            source: !root.row.icon ? ""
                  : root.row.icon.startsWith("/") ? "file://" + root.row.icon // a bare path resolves as qrc:
                  : Quickshell.iconPath(root.row.icon, "application-x-executable")
        }

        Text {
            visible:          !root.row.icon
            anchors.centerIn: parent
            text:             root.row.glyph ?? ""
            color:            root.selected ? ThemeState.accent : Theme.subtext
            font.family:      Theme.fontFamily
            font.pixelSize:   Math.round(root.iconSize * 0.75)
        }
    }

    // --- TEXT ---
    // Title keeps most of the line; the subtitle takes what's left and cuts off with …
    Text {
        id:    title
        anchors.left:           iconSlot.right
        anchors.leftMargin:     12
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, (trailing.x - x - 12) * 0.75)
        text:  root.row.title ?? ""
        color: root.row.accent ? ThemeState.accent : ThemeState.text
        elide: Text.ElideRight
        font.family:    Theme.fontFamily
        font.pixelSize: root.isCalc ? Theme.fontSizeLarge : root.textSize
        font.bold:      root.isCalc || !!root.row.accent
    }

    Text {
        anchors.left:       title.right
        anchors.leftMargin: 10
        anchors.right:      trailing.left
        anchors.rightMargin: 12
        anchors.baseline:   title.baseline
        text:  root.row.subtitle ?? ""
        color: root.row.warn ? Theme.urgent : Theme.subtext
        elide: Text.ElideRight
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }

    // --- TRAILING ---
    Row {
        id:      trailing
        anchors.right:          parent.right
        anchors.rightMargin:    18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // A short label like "core" or "AUR"; warn colors it.
        Rectangle {
            visible: !!root.row.tag
            anchors.verticalCenter: parent.verticalCenter
            width:   tagText.implicitWidth + 10
            height:  16
            radius:  8
            color:   "transparent"
            border.width: 1
            border.color: root.row.tagWarn ? Theme.urgent : ThemeState.border

            Text {
                id:               tagText
                anchors.centerIn: parent
                text:             root.row.tag ?? ""
                color:            root.row.tagWarn ? Theme.urgent : Theme.subtext
                font.family:      Theme.fontFamily
                font.pixelSize:   Theme.fontSizeTiny
            }
        }

        Text {
            visible:        !!root.row.pinned
            anchors.verticalCenter: parent.verticalCenter
            text:           "󰐃"
            color:          Theme.subtext
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        Rectangle {
            visible: !!root.row.running
            anchors.verticalCenter: parent.verticalCenter
            width:   6
            height:  6
            radius:  3
            color:   ThemeState.accent
        }
    }

    // --- INTERACTION ---
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onPositionChanged: (mouse) => root.hoveredAt(mapToGlobal(mouse.x, mouse.y))
        onClicked:         root.clicked()
    }
}
