// components/editor/EditorBlur.qml
import QtQuick
import QtQuick.Effects
import "../../lib/annotations.js" as Ann

// A blurred or pixelated box (Editor, the capture overlay): the image under it, made unreadable. Blur reads a margin
// around the box and is clipped to it, so its edges don't fade to transparent; pixelate (a.pixel) draws the box from
// a tiny copy of itself, unsmoothed, so it comes out in blocks.
Item {
    id: root

    property var   a:            null
    property real  imageWidth:   1920
    property Item  image:        null           // the image (or frozen frame) under the annotations
    property point sourceOffset: Qt.point(0, 0) // the image's top left in the annotation's coordinates

    readonly property var  b:    root.a ? Ann.box(root.a) : { x: 0, y: 0, w: 0, h: 0 }
    readonly property real pad:  32 * Ann.factor(root.imageWidth)
    readonly property real cell: 12 * Ann.factor(root.imageWidth) // a pixelate block
    readonly property bool pixel: !!root.a?.pixel

    x:      root.b.x
    y:      root.b.y
    width:  root.b.w
    height: root.b.h
    clip:   true

    // --- BLUR ---
    ShaderEffectSource {
        id: under
        x:      -root.pad
        y:      -root.pad
        width:  root.b.w + 2 * root.pad
        height: root.b.h + 2 * root.pad
        sourceItem: root.pixel ? null : root.image
        sourceRect: Qt.rect(root.b.x - root.pad - root.sourceOffset.x, root.b.y - root.pad - root.sourceOffset.y,
                            width, height)
        visible:    false
    }

    MultiEffect {
        visible:      !root.pixel
        anchors.fill: under
        source:       under
        blurEnabled:  true
        blur:         1.0
        blurMax:      64
        autoPaddingEnabled: false
    }

    // --- PIXELATE ---
    ShaderEffectSource {
        visible:      root.pixel
        anchors.fill: parent
        sourceItem:   root.pixel ? root.image : null
        sourceRect:   Qt.rect(root.b.x - root.sourceOffset.x, root.b.y - root.sourceOffset.y, root.b.w, root.b.h)
        textureSize:  Qt.size(Math.max(1, Math.round(root.b.w / root.cell)), Math.max(1, Math.round(root.b.h / root.cell)))
        smooth:       false
    }
}
