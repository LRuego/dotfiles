// components/editor/Editor.qml
import QtQuick
import qs.core
import qs.lib

// The window editor's canvas (EditorWindow.qml): an image file and its document (EditorDoc, in image pixels), drawn
// at `zoom` from `panX`/`panY`, the pointer mapped into the image, and the export at the image's full resolution. The
// tools, undo/redo and keys are the document's; the toolbar (EditorToolbar.qml) drives the same document. The capture
// overlay edits on the frozen screen with its own document instead (CaptureState.doc).
Item {
    id: root

    // --- API ---
    property string source: ""   // image file path
    property real   zoom:   1    // display scale of the image's pixels
    property real   panX:   0    // where the (cropped) image's top left is drawn
    property real   panY:   0

    readonly property EditorDoc doc: EditorDoc {
        imageWidth: root.imageWidth
        textSize:   i => layer.textSizeOf(i)
    }

    readonly property bool ready:       img.status === Image.Ready
    readonly property int  imageWidth:  img.implicitWidth
    readonly property int  imageHeight: img.implicitHeight
    // The part of the image shown and exported (the document's crop; the whole image until cropped)
    readonly property rect area: root.doc.crop.width > 0 ? root.doc.crop
                                                          : Qt.rect(0, 0, root.imageWidth, root.imageHeight)

    // Esc and Enter: copy; Ctrl+S: save; Ctrl+W: discard (the document's keys). The host does the rest
    // (EditorService.finish).
    signal finished(string action)
    // The wheel over the image, at (x, y) in this item: the window zooms with it
    signal wheeled(real x, real y, real delta)

    Connections {
        target: root.doc
        function onFinished(action) { root.finished(action) }
    }

    // The crop starts as the whole image, so the crop tool cuts within it. The image loads synchronously, so it's
    // often ready before anything could see it change.
    function _initCrop() {
        if (root.ready && root.doc.crop.width === 0) root.doc.crop = Qt.rect(0, 0, root.imageWidth, root.imageHeight)
    }
    onReadyChanged: root._initCrop()
    Component.onCompleted: root._initCrop()

    // Draws the export at the image's pixel size (the cropped area) to `path`; done(ok). Nothing of the editing UI is
    // in it (EditorDoc.settle).
    function exportTo(path, done) {
        root.doc.settle()
        canvas.grabToImage(result => done(result.saveToFile(path)),
                           Qt.size(Math.round(root.area.width), Math.round(root.area.height)))
    }

    // --- DISPLAY ---
    // The view scales and places the canvas; the canvas (untransformed, so its export is at full resolution) clips
    // the image to the crop.
    Item {
        id: view
        x:      root.panX
        y:      root.panY
        width:  canvas.width
        height: canvas.height
        scale:  root.zoom
        transformOrigin: Item.TopLeft

        Item {
            id: canvas
            width:  root.area.width
            height: root.area.height
            clip:   true

            Item {
                id: page
                x:      -root.area.x
                y:      -root.area.y
                width:  root.imageWidth
                height: root.imageHeight

                Image {
                    id: img
                    source:       root.source !== "" ? "file://" + root.source : ""
                    cache:        false
                    smooth:       true
                    mipmap:       true
                    asynchronous: false
                }

                EditorLayer {
                    id: layer
                    doc:        root.doc
                    imageWidth: root.imageWidth
                    image:      img
                    zoom:       root.zoom
                    onTypingEnded: root.forceActiveFocus()
                }
            }
        }
    }

    // --- INPUT ---
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: root.doc.tool === "pointer" ? Qt.ArrowCursor : Qt.CrossCursor

        function at(mouse) {
            let p = page.mapFromItem(root, mouse.x, mouse.y)
            return { x: p.x, y: p.y }
        }

        onPressed: mouse => {
            root.forceActiveFocus()
            root.doc.press(at(mouse), (mouse.modifiers & Qt.ShiftModifier) !== 0, root.zoom)
        }
        onPositionChanged: mouse => root.doc.move(at(mouse), (mouse.modifiers & Qt.ShiftModifier) !== 0, root.zoom)
        onReleased: mouse => root.doc.release(at(mouse), root.zoom)
        onWheel: wheel => root.wheeled(wheel.x, wheel.y, wheel.angleDelta.y)
    }

    // --- KEYS ---
    focus: true
    Keys.onPressed: event => { if (root.doc.handleKey(event)) event.accepted = true }
}
