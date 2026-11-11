// components/picker/PickerFooter.qml
import QtQuick
import qs.core
import qs.services.ui

// Footer: optional text on the left (the emoji name), key hints on the right.
Item {
    id: root

    // --- API ---
    property var    hints:     [] // [key, label] pairs
    property string leftText:  ""
    property string leftExtra: "" // dimmed, after leftText

    width:  parent.width
    height: 30

    Row {
        anchors.left:           parent.left
        anchors.leftMargin:     20
        anchors.right:          hintRow.left
        anchors.rightMargin:    16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        clip:    true

        Text {
            id:             left
            text:           root.leftText
            color:          ThemeState.text
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            font.bold:      true
        }

        Text {
            width:          parent.width - left.width - parent.spacing
            text:           root.leftExtra
            color:          Theme.subtext
            elide:          Text.ElideRight
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
        }
    }

    Row {
        id:      hintRow
        anchors.right:          parent.right
        anchors.rightMargin:    20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        Repeater {
            model: root.hints

            Row {
                required property var modelData
                spacing: 5

                Text {
                    text:           modelData[0]
                    color:          ThemeState.text
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold:      true
                }

                Text {
                    text:           modelData[1]
                    color:          Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTiny
                }
            }
        }
    }
}
