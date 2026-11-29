// lib/EditorDoc.qml
import QtQuick
import "annotations.js" as Ann

// An image editor's document: the annotations, the crop, the tool and style, undo/redo, and the tools' pointer and key
// input, in the host's own coordinates. The window editor (components/editor/Editor.qml) uses image pixels; the
// capture overlay's edit stage (CaptureState) uses the global logical desktop, its crop being the region. Hosts map
// the pointer into these coordinates, draw the document (components/editor/EditorLayer.qml) and finish it.
QtObject {
    id: root

    // --- STYLE ---
    property string tool:  "arrow" // satty's initial tool
    property string color: Ann.palette[0]
    property int    size:  1       // 0 small, 1 medium, 2 large
    property bool   fill:  false
    property bool   pixel: false   // blur style: pixelate

    // --- CONTENT ---
    property var  annotations: []
    property rect crop:        Qt.rect(0, 0, 0, 0) // empty: no crop
    property real imageWidth:  1920 // sizes scale with it (Ann.factor)

    // --- HOST ---
    // A text annotation's laid-out size (the renderer knows it): i -> { w, h } or null
    property var  textSize:  i => null
    // The crop tool sets the crop freely (the overlay's region), rather than within the current one (an image)
    property bool cropFree:  false
    // The pointer tool moves the crop when dragged on empty space inside it (the overlay's region)
    property bool movesCrop: false

    // --- STATE ---
    property var    draft:    null // the annotation (or crop) being drawn
    property var    text:     null // { x, y }: the text being typed
    property string typed:    ""   // what's typed so far (the host's TextEdit writes it)
    property int    selected: -1   // pointer tool

    readonly property bool canUndo: root._undo.length > 0
    readonly property bool canRedo: root._redo.length > 0
    readonly property bool typing:  root.text !== null

    // copy, save, discard: the host exports and closes
    signal finished(string action)

    property var _undo: []
    property var _redo: []
    property var _move: null

    // --- EDITING ---
    function style() {
        return { color: String(root.color), size: root.size, fill: root.fill, pixel: root.pixel }
    }

    function snapshot() {
        return { a: Ann.clone(root.annotations), crop: { x: root.crop.x, y: root.crop.y, w: root.crop.width,
                                                         h: root.crop.height } }
    }

    // An undo step for a change already made (a drag): the state before it
    function pushUndo(before) {
        root._undo = root._undo.concat([before]).slice(-100)
        root._redo = []
    }

    // Every other change goes through here.
    function commit(list, crop) {
        root.pushUndo(root.snapshot())
        root.annotations = list
        if (crop !== undefined) root.crop = crop
    }

    function undo() {
        if (!root.canUndo) return
        root.finishText()
        let s = root._undo[root._undo.length - 1]
        root._redo = root._redo.concat([root.snapshot()])
        root._undo = root._undo.slice(0, -1)
        root._restore(s)
    }

    function redo() {
        if (!root.canRedo) return
        let s = root._redo[root._redo.length - 1]
        root._undo = root._undo.concat([root.snapshot()])
        root._redo = root._redo.slice(0, -1)
        root._restore(s)
    }

    // A fresh document (the overlay reuses one per session)
    function reset(crop) {
        root.annotations = []
        root._undo = []
        root._redo = []
        root.draft = null
        root.text = null
        root.typed = ""
        root.selected = -1
        root._move = null
        root.crop = crop ?? Qt.rect(0, 0, 0, 0)
    }

    function setTool(tool) {
        root.finishText()
        root.selected = -1
        root.tool = tool
    }

    function removeSelected() {
        if (root.selected < 0) return
        let list = root.annotations.slice()
        list.splice(root.selected, 1)
        root.selected = -1
        root.commit(list)
    }

    // Before an export: typing, the draft and the selection end, so nothing of the editing UI is in it.
    function settle() {
        root.finishText()
        root.draft = null
        root.selected = -1
    }

    // --- TEXT ---
    function startText(p) {
        root.typed = ""
        root.text = p
    }

    function finishText() {
        if (!root.text) return
        let p = root.text, t = root.typed
        root.text = null
        root.typed = ""
        if (t.trim() !== "") root.commit(root.annotations.concat([Ann.makeText(root.style(), p, t)]))
    }

    // --- POINTER ---
    // p: in the document's coordinates; scale: screen pixels per document unit (click thresholds); shift: constrain.
    function press(p, shift, scale) {
        let wasTyping = root.typing
        root.finishText() // a click elsewhere ends typing
        let s = root.style()
        if (Ann.dragKinds.includes(root.tool)) root.draft = Ann.make(root.tool, s, p, p)
        else if (root.tool === "brush") root.draft = Ann.makeStroke(s, [p])
        else if (root.tool === "marker")
            root.commit(root.annotations.concat([Ann.makeMarker(s, p, Ann.nextMarker(root.annotations))]))
        else if (root.tool === "text" && !wasTyping) root.startText(p)
        else if (root.tool === "crop") root.draft = { kind: "crop", x0: p.x, y0: p.y, x1: p.x, y1: p.y }
        else if (root.tool === "pointer") {
            let i = root._hitAt(p)
            root.selected = i
            if (i >= 0)
                root._move = { x: p.x, y: p.y, before: root.snapshot(), orig: root.annotations[i], moved: false }
            else if (root.movesCrop && root._inCrop(p))
                // A copy: a rect read from a property is a live reference, and the move changes it
                root._move = { x: p.x, y: p.y, before: root.snapshot(), moved: false,
                               crop: { x: root.crop.x, y: root.crop.y, width: root.crop.width, height: root.crop.height } }
        }
    }

    function move(p, shift, scale) {
        let m = root._move
        if (m) {
            // Moved live; one undo step for the whole drag, on release
            let dx = p.x - m.x, dy = p.y - m.y
            if (m.crop) root.crop = Qt.rect(m.crop.x + dx, m.crop.y + dy, m.crop.width, m.crop.height)
            else {
                let list = root.annotations.slice()
                list[root.selected] = Ann.moved(m.orig, dx, dy)
                root.annotations = list
            }
            m.moved = true
            return
        }
        let d = root.draft
        if (!d) return
        if (d.kind === "crop") {
            root.draft = Object.assign({}, d, { x1: p.x, y1: p.y })
        } else if (Ann.dragKinds.includes(d.kind)) {
            let q = shift ? Ann.constrain(d.kind, { x: d.x0, y: d.y0 }, p) : p
            root.draft = Object.assign({}, d, { x1: q.x, y1: q.y })
        } else if (d.kind === "brush") {
            // A point every ~2 screen pixels
            let last = d.points[d.points.length - 1]
            if (Math.hypot(p.x - last.x, p.y - last.y) * scale >= 2)
                root.draft = Object.assign({}, d, { points: d.points.concat([p]) })
        }
    }

    function release(p, scale) {
        let m = root._move
        root._move = null
        if (m?.moved) root.pushUndo(m.before)
        let d = root.draft
        root.draft = null
        if (!d) return
        if (d.kind === "crop") return root._applyCrop(Ann.box(d), scale)
        // A click without a drag draws nothing (a few screen pixels, whatever the zoom); a brush click is a dot
        if (Ann.dragKinds.includes(d.kind) && Math.hypot(d.x1 - d.x0, d.y1 - d.y0) * scale < 4) return
        if (d.kind === "brush" && d.points.length === 1) d.points = d.points.concat([d.points[0]])
        root.commit(root.annotations.concat([d]))
    }

    // --- KEYS ---
    // satty's tool keys; Ctrl+Z / Ctrl+Shift+Z (Ctrl+Y) undo/redo; Delete removes the selection; [ ] size; f fill;
    // Tab blur or pixelate; Esc, Enter and Ctrl+C copy, Ctrl+S saves, Ctrl+W discards. True when handled.
    function handleKey(event) {
        let ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier
        if (ctrl && event.key === Qt.Key_Z) shift ? root.redo() : root.undo()
        else if (ctrl && event.key === Qt.Key_Y) root.redo()
        else if (ctrl && event.key === Qt.Key_S) root.finished("save")
        else if (ctrl && event.key === Qt.Key_W) root.finished("discard")
        else if (ctrl && event.key === Qt.Key_C) root.finished("copy")
        else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.finished("copy")
        else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) root.removeSelected()
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) root.pixel = !root.pixel
        else if (!ctrl && event.text === "[") root.size = Math.max(0, root.size - 1)
        else if (!ctrl && event.text === "]") root.size = Math.min(2, root.size + 1)
        else if (!ctrl && event.text === "f") root.fill = !root.fill
        else if (!ctrl && Ann.toolByKey(event.text)) root.setTool(Ann.toolByKey(event.text).tool)
        else return false
        return true
    }

    // --- HELPERS ---
    function _restore(s) {
        root.selected = -1
        root.annotations = s.a
        root.crop = Qt.rect(s.crop.x, s.crop.y, s.crop.w, s.crop.h)
    }

    // The topmost annotation at p
    function _hitAt(p) {
        for (let i = root.annotations.length - 1; i >= 0; i--)
            if (Ann.hit(root.annotations[i], p.x, p.y, root.imageWidth, root.textSize(i))) return i
        return -1
    }

    function _inCrop(p) {
        let c = root.crop
        return c.width > 0 && p.x >= c.x && p.x <= c.x + c.width && p.y >= c.y && p.y <= c.y + c.height
    }

    // A dragged crop box: the new region (overlay), or the part of the current crop it covers (image). Too small (a
    // click) does nothing.
    function _applyCrop(b, scale) {
        if (b.w * scale < 8 || b.h * scale < 8) return
        if (root.cropFree) return root.commit(root.annotations, Qt.rect(b.x, b.y, b.w, b.h))
        let a = root.crop.width > 0 ? root.crop : Qt.rect(b.x, b.y, b.w, b.h)
        let x0 = Math.max(b.x, a.x), y0 = Math.max(b.y, a.y)
        let x1 = Math.min(b.x + b.w, a.x + a.width), y1 = Math.min(b.y + b.h, a.y + a.height)
        if ((x1 - x0) * scale < 8 || (y1 - y0) * scale < 8) return
        root.commit(root.annotations, Qt.rect(Math.round(x0), Math.round(y0), Math.round(x1 - x0), Math.round(y1 - y0)))
    }
}
