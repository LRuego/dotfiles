// components/editor/EditorText.qml
import QtQuick
import qs.core
import "../../lib/annotations.js" as Ann

// A text annotation (Editor): its top left at the click, in the color and size. While it's being typed the editor
// shows a TextEdit in its place instead (same font, so nothing moves when it's committed).
Text {
    id: root

    property var  a:          null
    property real imageWidth: 1920

    x:              root.a?.x0 ?? 0
    y:              root.a?.y0 ?? 0
    text:           root.a?.text ?? ""
    color:          root.a?.color ?? "transparent"
    font.family:    Theme.fontFamily
    font.pixelSize: root.a ? Ann.font(root.a.size, root.imageWidth) : 12
    font.bold:      true
    textFormat:     Text.PlainText
}
