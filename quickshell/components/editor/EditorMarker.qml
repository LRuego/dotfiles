// components/editor/EditorMarker.qml
import QtQuick
import qs.core
import "../../lib/annotations.js" as Ann

// A numbered step marker (Editor): a dot in the color with its number, dark or light to read on it.
Rectangle {
    id: root

    property var  a:          null
    property real imageWidth: 1920

    readonly property real r: root.a ? Ann.markerRadius(root.a.size, root.imageWidth) : 0
    readonly property color ink: root.a ? root.a.color : "transparent"
    // Relative luminance, roughly: light colors get dark digits
    readonly property bool light: 0.2126 * root.ink.r + 0.7152 * root.ink.g + 0.0722 * root.ink.b > 0.55

    x:      (root.a?.x0 ?? 0) - root.r
    y:      (root.a?.y0 ?? 0) - root.r
    width:  2 * root.r
    height: 2 * root.r
    radius: root.r
    color:  root.ink
    border.color: Qt.rgba(1, 1, 1, 0.85)
    border.width: Math.max(1.5, root.r * 0.12)

    Text {
        anchors.centerIn: parent
        text:           root.a?.n ?? ""
        color:          root.light ? Theme.base : "#ffffff"
        font.family:    Theme.fontFamily
        font.pixelSize: root.r * 1.15
        font.bold:      true
    }
}
