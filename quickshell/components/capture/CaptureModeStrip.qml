// components/capture/CaptureModeStrip.qml
import QtQuick
import qs.core
import "../../lib/captureModes.js" as CaptureModes

// The capture overlay's four modes at the top of the HUD (CaptureHud), each with its number key; the current one lit
// in the mode's tone. A click switches, like the keys.
Row {
    id: root

    property string mode: "text"
    property color  tone: Theme.primary

    signal picked(string mode)

    spacing: 6

    Repeater {
        model: CaptureModes.list

        Rectangle {
            id: chip
            required property var modelData
            readonly property bool current: chip.modelData.mode === root.mode

            width:  chipRow.implicitWidth + 16
            height: 24
            radius: 7
            color:        chip.current ? Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.2)
                        : chipHover.hovered ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.5)
                        : "transparent"
            border.color: chip.current ? Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.7) : "transparent"
            border.width: 1
            Behavior on color { ColorAnimation { duration: 140 } }

            HoverHandler { id: chipHover }
            TapHandler { onTapped: root.picked(chip.modelData.mode) }

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           chip.modelData.key
                    color:          chip.current ? root.tone : Theme.overlay
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold:      true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           chip.modelData.glyph
                    color:          chip.current ? root.tone : Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall + 1
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text:           chip.modelData.label
                    color:          chip.current ? Theme.text : Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold:      chip.current
                }
            }
        }
    }
}
