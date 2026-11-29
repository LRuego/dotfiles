// components/capture/CaptureCodeBox.qml
import QtQuick
import qs.core

// One QR code on the frozen screen (CaptureOverlay): viewfinder corners that lock on when it appears, breathe while
// idle and spread out with a thin border and a scan sweep while hovered, plus a chip naming what it holds.
Item {
    id: root

    // --- API ---
    property var   code:    null          // a CaptureService.codes entry, in global logical coordinates
    property point origin:  Qt.point(0, 0) // the screen's position, to place it in the screen's own coordinates
    property bool  hovered: false
    readonly property int pad: 8 // keep in step with CaptureState.codeAt()

    x:      root.code.x - root.origin.x - root.pad
    y:      root.code.y - root.origin.y - root.pad
    width:  root.code.w + 2 * root.pad
    height: root.code.h + 2 * root.pad

    // Corners move this far out while hovered
    property real spread: root.hovered ? 7 : 0
    Behavior on spread { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2 } }

    readonly property real arm:   Math.max(10, Math.min(28, root.width * 0.3))
    readonly property int  thick: 3

    // --- LOCK ON ---
    opacity: 0
    scale:   1.35
    Component.onCompleted: lockOn.start()
    ParallelAnimation {
        id: lockOn
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "scale";   to: 1; duration: 320; easing.type: Easing.OutBack }
    }

    // --- BORDER ---
    // A thin full border while hovered, the corners stay the strong part.
    Rectangle {
        x:      -root.spread
        y:      -root.spread
        width:  root.width + 2 * root.spread
        height: root.height + 2 * root.spread
        radius: 6
        color:        Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, root.hovered ? 0.06 : 0)
        border.color: Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, root.hovered ? 0.55 : 0)
        border.width: 1
        Behavior on border.color { ColorAnimation { duration: 160 } }
        Behavior on color { ColorAnimation { duration: 160 } }
    }

    // --- CORNERS ---
    Item {
        id: corners
        x:      -root.spread
        y:      -root.spread
        width:  root.width + 2 * root.spread
        height: root.height + 2 * root.spread

        // Breathing while idle
        SequentialAnimation on opacity {
            running: !root.hovered
            loops:   Animation.Infinite
            NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1;    duration: 900; easing.type: Easing.InOutSine }
            onStopped: corners.opacity = 1
        }

        // index: 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right
        Repeater {
            model: 4
            Item {
                id: corner
                required property int index
                readonly property bool onRight:  index % 2 === 1
                readonly property bool onBottom: index > 1
                anchors.fill: parent

                Rectangle { // horizontal arm
                    x:      corner.onRight ? corner.width - root.arm : 0
                    y:      corner.onBottom ? corner.height - root.thick : 0
                    width:  root.arm
                    height: root.thick
                    radius: root.thick / 2
                    color:  Theme.info
                }
                Rectangle { // vertical arm
                    x:      corner.onRight ? corner.width - root.thick : 0
                    y:      corner.onBottom ? corner.height - root.arm : 0
                    width:  root.thick
                    height: root.arm
                    radius: root.thick / 2
                    color:  Theme.info
                }
            }
        }
    }

    // --- SWEEP ---
    // A scan line running down the code while hovered, with a fading tail above it.
    Item {
        anchors.fill: parent
        clip:         true
        visible:      root.hovered

        Item {
            id: sweep
            width:  parent.width
            height: 28

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, 0) }
                    GradientStop { position: 1; color: Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, 0.28) }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width:  parent.width
                height: 2
                color:  Theme.info
            }

            NumberAnimation on y {
                running: root.hovered
                loops:   Animation.Infinite
                from:    -sweep.height
                to:      root.height
                duration: 1300
                easing.type: Easing.InOutQuad
            }
        }
    }

    // --- CHIP ---
    // What the code holds, above it (below when it sits at the top of the screen).
    Rectangle {
        x:      -root.spread
        y:      root.code.y - root.origin.y < 40 ? root.height + root.spread + 6 : -root.spread - height - 6
        width:  chipRow.implicitWidth + 14
        height: 22
        radius: 6
        color:        root.hovered ? Theme.info : Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.9)
        border.color: Theme.info
        border.width: 1
        Behavior on color { ColorAnimation { duration: 160 } }

        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text:           root.code.info.glyph
                color:          root.hovered ? Theme.base : Theme.info
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall + 1
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text:           root.code.info.label
                color:          root.hovered ? Theme.base : Theme.info
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny + 1
                font.bold:      true
            }
        }
    }
}
