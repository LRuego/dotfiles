// components/editor/EditorShape.qml
import QtQuick
import QtQuick.Shapes
import "../../lib/annotations.js" as Ann

// A line, arrow, rectangle or ellipse (Editor), in the image's pixel coordinates; the arrow ends in a filled head,
// rectangles and ellipses are filled with the fill toggle. Paths not used by the kind are drawn transparent.
Shape {
    id: root

    property var  a:          null
    property real imageWidth: 1920

    readonly property real   w:    root.a ? Ann.stroke(root.a.size, root.imageWidth) : 1
    readonly property var    b:    root.a ? Ann.box(root.a) : { x: 0, y: 0, w: 0, h: 0 }
    readonly property bool   lineish: root.a?.kind === "line" || root.a?.kind === "arrow"
    readonly property var    head: root.a?.kind === "arrow" ? Ann.arrowHead(root.a, root.w) : null
    readonly property string ink:  root.a?.color ?? "transparent"

    preferredRendererType: Shape.CurveRenderer

    // --- LINE / SHAFT ---
    ShapePath {
        strokeColor: root.lineish ? root.ink : "transparent"
        strokeWidth: root.w
        fillColor:   "transparent"
        capStyle:    ShapePath.RoundCap
        startX: root.a?.x0 ?? 0
        startY: root.a?.y0 ?? 0
        PathLine { x: root.head ? root.head.base.x : (root.a?.x1 ?? 0); y: root.head ? root.head.base.y : (root.a?.y1 ?? 0) }
    }

    // --- ARROW HEAD ---
    ShapePath {
        strokeColor: root.head ? root.ink : "transparent"
        strokeWidth: Math.max(1, root.w * 0.6)
        fillColor:   root.head ? root.ink : "transparent"
        joinStyle:   ShapePath.RoundJoin
        startX: root.head?.tip.x ?? 0
        startY: root.head?.tip.y ?? 0
        PathLine { x: root.head?.left.x ?? 0;  y: root.head?.left.y ?? 0 }
        PathLine { x: root.head?.right.x ?? 0; y: root.head?.right.y ?? 0 }
        PathLine { x: root.head?.tip.x ?? 0;   y: root.head?.tip.y ?? 0 }
    }

    // --- RECTANGLE ---
    // An item, not a path: snapped to whole pixels it has crisp edges and square corners (a stroked path sat on half
    // pixels, blurred, with a notch where it closed). The border straddles the box, as a stroke would.
    Rectangle {
        readonly property int sw: Math.max(1, Math.round(root.w))
        visible:      root.a?.kind === "rectangle"
        x:            Math.round(root.b.x - sw / 2)
        y:            Math.round(root.b.y - sw / 2)
        width:        Math.round(root.b.x + root.b.w + sw / 2) - x
        height:       Math.round(root.b.y + root.b.h + sw / 2) - y
        color:        root.a?.fill ? root.ink : "transparent"
        border.color: root.ink
        border.width: sw
    }

    // --- ELLIPSE ---
    ShapePath {
        strokeColor: root.a?.kind === "ellipse" ? root.ink : "transparent"
        strokeWidth: root.w
        fillColor:   root.a?.kind === "ellipse" && root.a.fill ? root.ink : "transparent"
        PathAngleArc {
            centerX: root.b.x + root.b.w / 2
            centerY: root.b.y + root.b.h / 2
            radiusX: root.b.w / 2
            radiusY: root.b.h / 2
            startAngle: 0
            sweepAngle: 360
        }
    }
}
