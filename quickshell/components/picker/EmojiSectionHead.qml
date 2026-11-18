// components/picker/EmojiSectionHead.qml
import QtQuick
import qs.core

// A section header in the emoji picker's grid: the name in small caps and the count.
Item {
    id: root

    property string label: ""
    property int    count: 0

    height: 28

    Row {
        x:       20
        anchors.bottom:       parent.bottom
        anchors.bottomMargin: 6
        spacing: 8

        Text {
            text:               root.label.toUpperCase()
            color:              Theme.subtext
            opacity:            0.7
            font.family:        Theme.fontFamily
            font.pixelSize:     Theme.fontSizeTiny
            font.letterSpacing: 1.2
        }

        Text {
            text:           root.count
            color:          Theme.subtext
            opacity:        0.45
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
        }
    }
}
