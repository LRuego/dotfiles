// components/tower/LabRing.qml
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.core
import qs.services.tower

// One lab slot on the dock: a ring filling with the current level's progress, the level inside, the time left under
// it. An empty slot is a dashed ring and "empty". Names live in the hover card (LabsCard).
Item {
    id: root

    property var  slot: null
    property real now:  Date.now() / 1000

    readonly property bool idle:     !root.slot || root.slot.idle === true
    readonly property real progress: TowerSaveService.progress(root.slot, root.now)
    readonly property int  ringSize: 32
    readonly property int  stroke:   3

    implicitWidth:  58
    implicitHeight: 54

    // "1d10", "21h32", "12m": short enough for the dock.
    function shortLeft(s) {
        s = Math.max(0, Math.floor(s))
        let d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        let two = (n) => String(n).padStart(2, "0")
        return d > 0 ? `${d}d${two(h)}` : h > 0 ? `${h}h${two(m)}` : `${m}m`
    }

    Item {
        id: ring
        width:  root.ringSize
        height: root.ringSize
        y:      2
        anchors.horizontalCenter: parent.horizontalCenter

        readonly property real r: (root.ringSize - root.stroke) / 2

        // Track (dashed when the slot is empty)
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.idle ? TowerPalette.dim : TowerPalette.border
                strokeWidth: root.idle ? 2 : root.stroke
                fillColor:   "transparent"
                strokeStyle: root.idle ? ShapePath.DashLine : ShapePath.SolidLine
                dashPattern: [2.2, 1.6]
                PathAngleArc {
                    centerX: ring.width / 2; centerY: ring.height / 2
                    radiusX: ring.r; radiusY: ring.r
                    startAngle: 0; sweepAngle: 360
                }
            }
        }

        // Progress, with a soft glow
        Shape {
            anchors.fill: parent
            visible:      !root.idle && root.progress > 0
            preferredRendererType: Shape.CurveRenderer
            layer.enabled: visible
            layer.effect: MultiEffect {
                shadowEnabled:          true
                shadowColor:            Qt.rgba(TowerPalette.lab.r, TowerPalette.lab.g, TowerPalette.lab.b, 0.6)
                shadowBlur:             0.6
                blurMax:                8
                shadowHorizontalOffset: 0
                shadowVerticalOffset:   0
            }
            ShapePath {
                strokeColor: TowerPalette.lab
                strokeWidth: root.stroke
                fillColor:   "transparent"
                capStyle:    ShapePath.FlatCap
                PathAngleArc {
                    centerX: ring.width / 2; centerY: ring.height / 2
                    radiusX: ring.r; radiusY: ring.r
                    startAngle: -90; sweepAngle: 360 * root.progress
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible:        !root.idle
            text:           root.idle ? "" : String(root.slot.level)
            color:          TowerPalette.foreground
            font.family:    Theme.fontFamily
            font.pixelSize: 11
            font.bold:      true
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y:              ring.y + ring.height + 3
        text:           root.idle ? "empty" : root.shortLeft(TowerSaveService.secondsLeft(root.slot, root.now))
        color:          root.idle ? TowerPalette.dim : TowerPalette.mutedForeground
        font.family:    root.idle ? "Inter" : Theme.fontFamily
        font.pixelSize: 9
        font.weight:    root.idle ? Font.Medium : Font.Normal
    }
}
