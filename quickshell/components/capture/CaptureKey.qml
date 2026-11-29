// components/capture/CaptureKey.qml
import QtQuick
import qs.core

// One hint in the text extractor's HUD (CaptureHud): a key cap and what it does. `lit` fills the cap, for a mode
// that's on (one-line). Separate from PickerFooter's hints: those are plain text in a footer row.
Row {
    id: root

    property string key:      ""
    property string label:    ""
    property bool   lit:      false
    property color  litColor: Theme.primary

    spacing: 6

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width:  keyText.implicitWidth + 12
        height: 20
        radius: 5
        color:        root.lit ? root.litColor : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.55)
        border.color: root.lit ? root.litColor : Theme.overlay
        border.width: 1
        Behavior on color { ColorAnimation { duration: 140 } }

        Text {
            id: keyText
            anchors.centerIn: parent
            text:           root.key
            color:          root.lit ? Theme.base : Theme.text
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny + 1
            font.bold:      true
        }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text:           root.label
        color:          root.lit ? root.litColor : Theme.subtext
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        Behavior on color { ColorAnimation { duration: 140 } }
    }
}
