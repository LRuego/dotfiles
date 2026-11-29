// components/editor/EditorStroke.qml
import QtQuick
import QtQuick.Shapes
import "../../lib/annotations.js" as Ann

// A brush stroke (Editor): the points the pointer went through, in the image's pixel coordinates, with round caps
// and joins.
Shape {
    id: root

    property var  a:          null
    property real imageWidth: 1920

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: root.a?.color ?? "transparent"
        strokeWidth: root.a ? Ann.stroke(root.a.size, root.imageWidth) : 1
        fillColor:   "transparent"
        capStyle:    ShapePath.RoundCap
        joinStyle:   ShapePath.RoundJoin
        PathPolyline { path: (root.a?.points ?? []).map(p => Qt.point(p.x, p.y)) }
    }
}
