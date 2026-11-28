// components/tower/RailAction.qml
import QtQuick
import qs.core

// A one-click action on the Tower rail (the quick actions above ⋯): a glyph in a button, brighter on hover.
Rectangle {
    id: root

    property int    size:   40
    property string glyph:  ""
    property bool   active: false // shown lit
    signal clicked()

    width:  root.size
    height: root.size
    radius: 11
    color:  TowerPalette.card
    border.width: 1.25
    border.color: root.active ? TowerPalette.foreground : mouse.containsMouse ? TowerPalette.mutedForeground : TowerPalette.border
    scale:  mouse.pressed ? 0.93 : 1.0

    Behavior on scale { NumberAnimation { duration: 100 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    Text {
        anchors.centerIn: parent
        text:           root.glyph
        font.family:    Theme.fontFamilyAlt
        font.pixelSize: Math.round(root.size * 0.45)
        color:          root.active || mouse.containsMouse ? TowerPalette.foreground : TowerPalette.mutedForeground
    }

    MouseArea {
        id:           mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked:    root.clicked()
    }
}
