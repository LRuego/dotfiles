// components/editor/EditorHighlight.qml
import QtQuick
import "../../lib/annotations.js" as Ann

// A block highlight (Editor), like satty's "block" highlighter: the color, see-through, over the box.
Rectangle {
    id: root

    property var  a:          null
    property real imageWidth: 1920

    readonly property var b: root.a ? Ann.box(root.a) : { x: 0, y: 0, w: 0, h: 0 }

    x:      root.b.x
    y:      root.b.y
    width:  root.b.w
    height: root.b.h
    color:  root.a ? Qt.alpha(root.a.color, 0.35) : "transparent"
}
