// components/capture/CaptureLoupe.qml
import QtQuick
import qs.core
import "../../lib/colorFormat.js" as ColorFormat

// The color mode's magnifier (CaptureOverlay): the frozen frame around the pointer, blown up so each pixel is a
// square, with a grid, the picked pixel ringed, and its value underneath. Sits beside the pointer, flipped near the
// screen's edges. The color itself is read by the overlay (from the grab) and passed in.
Item {
    id: root

    // --- API ---
    property Item  source: null // the frozen ScreencopyView
    property real  px:     0    // pointer, in the source's coordinates
    property real  py:     0
    property bool  valid:  false
    property int   red:    0
    property int   green:  0
    property int   blue:   0
    property string format: "hex"

    readonly property int cells: 15 // pixels across; odd, so one is in the middle
    readonly property int zoom:  10
    readonly property int side:  root.cells * root.zoom

    width:  root.side
    height: root.side + 34

    // --- MAGNIFIED ---
    Rectangle {
        id: lens
        width:  root.side + 4
        height: root.side + 4
        x: -2
        y: -2
        radius: 6
        color:        Theme.base
        border.color: Theme.overlay
        border.width: 2

        ShaderEffectSource {
            x: 2
            y: 2
            width:  root.side
            height: root.side
            sourceItem: root.source
            sourceRect: Qt.rect(Math.floor(root.px) - (root.cells - 1) / 2, Math.floor(root.py) - (root.cells - 1) / 2,
                                root.cells, root.cells)
            smooth: false
            live:   true
        }

        // Grid
        Repeater {
            model: root.cells - 1
            Rectangle {
                required property int index
                x: 2 + (index + 1) * root.zoom
                y: 2
                width: 1
                height: root.side
                color: Qt.rgba(0, 0, 0, 0.18)
            }
        }
        Repeater {
            model: root.cells - 1
            Rectangle {
                required property int index
                x: 2
                y: 2 + (index + 1) * root.zoom
                width: root.side
                height: 1
                color: Qt.rgba(0, 0, 0, 0.18)
            }
        }

        // The picked pixel: a dark ring around a light one, readable on any color
        Rectangle {
            x: 2 + (root.cells - 1) / 2 * root.zoom - 2
            y: x
            width:  root.zoom + 4
            height: root.zoom + 4
            color:        "transparent"
            border.color: "#000000"
            border.width: 2
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                color:        "transparent"
                border.color: "#ffffff"
                border.width: 1
            }
        }
    }

    // --- VALUE ---
    Rectangle {
        anchors.horizontalCenter: lens.horizontalCenter
        y: lens.y + lens.height + 6
        width:  valueRow.implicitWidth + 16
        height: 26
        radius: 7
        color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.94)
        border.color: Theme.overlay
        border.width: 1

        Row {
            id: valueRow
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 4
                color:        root.valid ? Qt.rgba(root.red / 255, root.green / 255, root.blue / 255, 1) : "transparent"
                border.color: Theme.overlay
                border.width: 1
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text:           root.valid ? ColorFormat.format(root.red, root.green, root.blue, root.format) : "…"
                color:          Theme.text
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold:      true
            }
        }
    }
}
