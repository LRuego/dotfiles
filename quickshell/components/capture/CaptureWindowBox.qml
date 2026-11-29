// components/capture/CaptureWindowBox.qml
import QtQuick
import Quickshell
import qs.core

// The window under the pointer in screenshot and record mode (CaptureOverlay): a border that glides from window to
// window (it follows the overlay's spot), and a chip with the app's icon, its title and the size that will be taken.
Item {
    id: root

    // --- API ---
    property var   target:  null // a CaptureService.windows entry
    property color tone:    Theme.primary
    property point pointer: Qt.point(-1, -1) // the pointer in this box's coordinates (the chip dodges it)

    readonly property string _icon: {
        let entry = root.target ? DesktopEntries.heuristicLookup(root.target.cls) : null
        return entry?.icon ? Quickshell.iconPath(entry.icon, true) : ""
    }

    // --- BORDER ---
    Rectangle {
        anchors.fill: parent
        color:        Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.05)
        border.color: root.tone
        border.width: 2
        radius:       Theme.cornerRadius
    }

    // --- CHIP ---
    // Inside the window's top left, so it stays on screen for a window at the top edge. It gets out of the pointer's
    // way like the HUD does: with the pointer near it, it moves to the bottom left (and back).
    Rectangle {
        id: chip
        readonly property int  margin: 10
        readonly property bool dodge: root.pointer.x >= 0 && root.pointer.x <= chip.margin + chip.width + 40
                                      && root.pointer.y >= 0 && root.pointer.y <= chip.margin + chip.height + 40
                                      && root.height > 2 * (chip.height + chip.margin) + 40
        x:      chip.margin
        y:      chip.dodge ? root.height - chip.height - chip.margin : chip.margin
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        width:  Math.min(chipRow.implicitWidth + 16, root.width - 20)
        height: 28
        radius: 8
        clip:   true
        visible: root.width > 80 && root.height > 48
        color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.92)
        border.color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.6)
        border.width: 1

        Row {
            id: chipRow
            anchors.verticalCenter: parent.verticalCenter
            x: 8
            spacing: 7

            Image {
                anchors.verticalCenter: parent.verticalCenter
                visible:      root._icon !== ""
                source:       root._icon
                width:        16
                height:       16
                sourceSize:   Qt.size(32, 32)
                fillMode:     Image.PreserveAspectFit
                asynchronous: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width:          Math.min(implicitWidth, 360)
                text:           root.target ? (root.target.title || root.target.cls) : ""
                elide:          Text.ElideRight
                color:          Theme.text
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold:      true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text:           root.target ? `${Math.round(root.target.w)} × ${Math.round(root.target.h)}` : ""
                color:          root.tone
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny + 1
            }
        }
    }
}
