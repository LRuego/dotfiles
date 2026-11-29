// components/editor/EditorLayer.qml
import QtQuick
import qs.core
import qs.lib
import "../../lib/annotations.js" as Ann

// What an editor document shows (EditorDoc): its annotations, the one being drawn, the text being typed and the
// pointer tool's selection, in the document's coordinates; the host places this item so they line up. Used by the
// window editor (image pixels) and by each monitor's window of the capture overlay (the global desktop, offset by
// the monitor's position).
Item {
    id: root

    // --- API ---
    property EditorDoc doc:          null
    property real      imageWidth:   1920             // sizes scale with it
    property Item      image:        null             // what blur and pixelate read
    property point     sourceOffset: Qt.point(0, 0)   // the image's top left in document coordinates
    property real      zoom:         1                // screen pixels per document unit (selection lines)
    property bool      typingHere:   true             // this layer holds the text box (the overlay: its monitor)
    // What's drawn: the document's annotations, or a given list (the overlay's export, moved into its crop's pixels)
    property var       annotations:  root.doc?.annotations ?? []

    // Esc or Ctrl+Enter ended typing: the host takes the keys back
    signal typingEnded()

    // A text annotation's laid-out size, for the document's hit tests and the selection
    function textSizeOf(i) {
        let it = marks.itemAt(i)?.item
        return it ? { w: it.implicitWidth, h: it.implicitHeight } : null
    }

    function _renderer(kind) {
        return ({ line: shapeRenderer, arrow: shapeRenderer, rectangle: shapeRenderer, ellipse: shapeRenderer,
                  brush: strokeRenderer, highlight: highlightRenderer, blur: blurRenderer, marker: markerRenderer,
                  text: textRenderer, crop: cropRenderer })[kind] ?? null
    }

    // A renderer gets its annotation, the image's width and, for blur, the image and where it sits.
    function _feed(item, a) {
        if (a !== undefined) item.a = a
        item.imageWidth = root.imageWidth
        if (item.image !== undefined) {
            item.image = root.image
            item.sourceOffset = root.sourceOffset
        }
    }

    // --- ANNOTATIONS ---
    Repeater {
        id: marks
        model: root.annotations

        // Not sized: a sized Loader stretches what it loads, and each renderer places itself
        Loader {
            required property var modelData
            sourceComponent: root._renderer(modelData.kind)
            onLoaded: root._feed(item, modelData)
        }
    }

    // The one being drawn
    Loader {
        id: draft
        active: !!root.doc?.draft
        sourceComponent: root.doc?.draft ? root._renderer(root.doc.draft.kind) : null
        onLoaded: root._feed(item)
        Binding {
            target: draft.item
            property: "a"
            value: root.doc?.draft ?? null
            when: draft.item !== null && !!root.doc?.draft
        }
    }

    // --- TEXT ---
    // The text being typed, in the font EditorText draws it with
    TextEdit {
        id: typing
        visible:        !!root.doc?.typing && root.typingHere
        x:              root.doc?.text?.x ?? 0
        y:              root.doc?.text?.y ?? 0
        color:          root.doc?.color ?? "white"
        font.family:    Theme.fontFamily
        font.pixelSize: Ann.font(root.doc?.size ?? 1, root.imageWidth)
        font.bold:      true
        cursorVisible:  visible
        selectByMouse:  true
        onTextChanged:  if (visible) root.doc.typed = text
        // Focused once shown: an item can't take focus while hidden, and this shows after the document starts typing
        onVisibleChanged: if (visible) forceActiveFocus()
        Keys.onPressed: event => {
            let enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
            if (event.key === Qt.Key_Escape || (enter && (event.modifiers & Qt.ControlModifier))) {
                root.doc.finishText()
                root.typingEnded()
                event.accepted = true
            }
        }

        // Where it is, while typing (never in an export: typing ends before it)
        Rectangle {
            anchors.fill: parent
            anchors.margins: -6
            color: "transparent"
            border.color: Qt.alpha(root.doc?.color ?? "white", 0.6)
            border.width: Math.max(1, 1.5 / root.zoom)
            radius: 4
        }
    }

    Connections {
        target: root.doc
        function onTypingChanged() { if (!root.doc.typing) typing.text = "" }
    }

    // --- SELECTION ---
    EditorSelection {
        readonly property int  i:     root.doc?.selected ?? -1
        readonly property bool shown: i >= 0 && i < (root.doc?.annotations.length ?? 0)
        visible:    shown
        a:          shown ? root.doc.annotations[i] : null
        imageWidth: root.imageWidth
        zoom:       root.zoom
        textSize:   shown ? root.textSizeOf(i) : null
    }

    Component { id: cropRenderer; EditorSelection { zoom: root.zoom } }
    Component { id: shapeRenderer; EditorShape {} }
    Component { id: strokeRenderer; EditorStroke {} }
    Component { id: highlightRenderer; EditorHighlight {} }
    Component { id: blurRenderer; EditorBlur {} }
    Component { id: markerRenderer; EditorMarker {} }
    Component { id: textRenderer; EditorText {} }
}
