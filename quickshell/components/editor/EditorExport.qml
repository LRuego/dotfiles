// components/editor/EditorExport.qml
import QtQuick
import qs.lib
import qs.services.ui.editor
import "../../lib/annotations.js" as Ann

// The capture overlay's export (its edit stage): the region cut from the grabs at full resolution (capture.sh crop,
// stitched across monitors) with the document's annotations moved into its pixels (k = crop pixels per logical
// pixel; sizes scale through imageWidth), drawn once and grabbed. Annotations outside the region are cut. Finishes
// through EditorService (clipboard, save, notification); done() after, so the overlay can close.
Item {
    id: root

    property string    source: ""                  // the crop file
    property EditorDoc doc:    null
    property rect      region: Qt.rect(0, 0, 0, 0)  // global logical
    property string    action: "copy"

    signal done()

    readonly property bool ready: img.status === Image.Ready
    readonly property real k: img.implicitWidth > 0 && root.region.width > 0 ? img.implicitWidth / root.region.width : 1

    width:  img.implicitWidth
    height: img.implicitHeight
    clip:   true

    // EditorService.finish's exporter
    function exportTo(path, done) {
        root.grabToImage(result => done(result.saveToFile(path)), Qt.size(root.width, root.height))
    }

    Image {
        id: img
        source:       root.source !== "" ? "file://" + root.source : ""
        cache:        false
        asynchronous: false
    }

    EditorLayer {
        id: layer
        doc:         null
        annotations: root.ready && root.doc
                     ? root.doc.annotations.map(a => Ann.transformed(a, root.region.x, root.region.y, root.k)) : []
        imageWidth:  1920 * root.k
        image:       img
    }

    // Once the image and the annotations are laid out. The image loads synchronously, so it's usually ready as soon as
    // this is made: that counts too.
    property bool _started: false
    function _start() {
        if (root._started || !root.ready) return
        root._started = true
        Qt.callLater(() => EditorService.finish(root, root.action, "", () => root.done()))
    }
    onReadyChanged: root._start()
    Component.onCompleted: root._start()
}
