// components/tower/DockAction.qml
import QtQuick
import qs.core

// A one-click action on the Tower dock (the quick actions at its bottom): a glyph in a button, brighter on hover; right
// click: a second action (rightClicked), if the dock gives it one.
Rectangle {
    id: root

    property int    size:   40
    property string glyph:  ""
    property bool   active: false // shown lit
    signal clicked()
    signal rightClicked()

    width:  root.size
    height: root.size
    radius: 11
    color:  DockTheme.card
    border.width: 1.25
    border.color: root.active ? DockTheme.foreground : mouse.containsMouse ? DockTheme.mutedForeground : DockTheme.border
    scale:  mouse.pressed ? 0.93 : 1.0

    Behavior on scale { NumberAnimation { duration: 100 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    Text {
        anchors.centerIn: parent
        text:           root.glyph
        font.family:    DockTheme.fontIcons
        font.pixelSize: Math.round(root.size * 0.45)
        color:          root.active || mouse.containsMouse ? DockTheme.foreground : DockTheme.mutedForeground
    }

    MouseArea {
        id:           mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? root.rightClicked() : root.clicked()
    }
}
