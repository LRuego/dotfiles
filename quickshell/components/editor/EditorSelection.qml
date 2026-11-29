// components/editor/EditorSelection.qml
import QtQuick
import qs.core
import "../../lib/annotations.js" as Ann

// A box around something in the editor (Editor), in the image's pixel coordinates: the pointer tool's selected
// annotation (with corner handles), or the crop being dragged (with its size). Lines stay one screen pixel thick at
// any zoom. Never in the export: the editor drops the selection and the draft before it.
Item {
    id: root

    property var   a:          null  // the annotation, or a crop draft { kind: "crop", x0, y0, x1, y1 }
    property real  imageWidth: 1920
    property real  zoom:       1
    property var   textSize:   null  // a text annotation's laid-out size
    property color tone:       Theme.primary

    readonly property bool crop: root.a?.kind === "crop"
    readonly property var  b: !root.a ? { x: 0, y: 0, w: 0, h: 0 }
                              : root.crop ? Ann.box(root.a) : Ann.bounds(root.a, root.imageWidth, root.textSize)
    readonly property real pad: root.crop ? 0 : 6 / root.zoom
    readonly property real px:  1 / root.zoom // one screen pixel

    x:      root.b.x - root.pad
    y:      root.b.y - root.pad
    width:  root.b.w + 2 * root.pad
    height: root.b.h + 2 * root.pad

    Rectangle {
        anchors.fill: parent
        color:        root.crop ? Qt.alpha(root.tone, 0.08) : "transparent"
        border.color: root.tone
        border.width: 1.5 * root.px
        radius:       root.crop ? 0 : 4 * root.px
    }

    // Corner handles (selection)
    Repeater {
        model: root.crop ? 0 : 4
        Rectangle {
            required property int index
            width:  8 * root.px
            height: 8 * root.px
            x: (index % 2 === 1 ? root.width : 0) - width / 2
            y: (index > 1 ? root.height : 0) - height / 2
            radius: 2 * root.px
            color:        root.tone
            border.color: Theme.base
            border.width: root.px
        }
    }

    // The crop's size, under it
    Rectangle {
        visible: root.crop && root.b.w > 0
        x: 0
        y: root.height + 6 * root.px
        width:  (sizeText.implicitWidth + 12) * root.px
        height: 20 * root.px
        radius: 5 * root.px
        color:  root.tone

        Text {
            id: sizeText
            anchors.centerIn: parent
            scale:          root.px
            text:           `${Math.round(root.b.w)} × ${Math.round(root.b.h)}`
            color:          Theme.base
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny + 1
            font.bold:      true
        }
    }
}
