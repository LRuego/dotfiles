// services/ui/capture/CaptureState.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.core
import qs.lib
import qs.services.ui
import "../../../lib/annotations.js" as Ann

// The capture overlay's pointer, drag and target across every monitor, in global logical coordinates, so the
// monitors act as one desktop: a drag can cross from one to another and every monitor's overlay
// (components/capture/CaptureOverlay.qml) draws its part of the same target. Each overlay feeds its pointer events in
// (move, press, release); the dim, the boxes and the HUD read the rest. While a button is held, the monitor it was
// pressed on keeps getting the pointer, past its own edge, which is what carries a drag onto the next one.
Singleton {
    id: root

    // --- POINTER ---
    property real   px:            0
    property real   py:            0
    property bool   moved:         false // the pointer has been seen since the overlay opened
    property string pointerScreen: ""    // the monitor it's on: the HUD's
    property bool   pressing:      false
    property bool   dragging:      false
    property real   sx:            0     // where the drag started
    property real   sy:            0

    readonly property string mode:         CaptureService.mode
    readonly property bool   editing:      CaptureService.editing
    readonly property bool   picksWindows: (root.mode === "shot" || root.mode === "record") && !root.editing

    // The mode's color: the selection, the borders, the guides and the HUD take it (the HUD turns cyan over a code).
    readonly property color tone: root.mode === "record" ? Theme.urgent
                                : root.mode === "color" ? Theme.warning
                                : root.mode === "text" && CaptureService.oneLine ? Theme.secondary
                                : ThemeState.accent

    // --- TARGET ---
    readonly property rect selection: Qt.rect(Math.min(root.sx, root.px), Math.min(root.sy, root.py),
                                              Math.abs(root.px - root.sx), Math.abs(root.py - root.sy))
    // Monitors the selection touches
    readonly property var spans: Array.from(Quickshell.screens).filter(s => root._overlaps(root.selection, s))
                                                               .map(s => s.name)

    readonly property var hoverCode: root.mode === "text" && !root.editing && root.moved && !root.dragging
                                     ? root.codeAt(root.px, root.py) : null
    readonly property var hoverWindow: root.picksWindows && root.moved && !root.dragging
                                       ? root.windowAt(root.px, root.py) : null
    // A click would take this whole monitor (screenshot, record: the pointer is on no window)
    readonly property string wholeMonitor: root.picksWindows && root.moved && !root.dragging && !root.hoverWindow
                                           ? root.pointerScreen : ""

    // What a click (or the drag) would take: the overlays leave it undimmed. Codes get some room around them.
    readonly property rect target: {
        if (root.editing) return root.doc.crop // the region being edited
        if (root.dragging) return root.selection
        let c = root.hoverCode, w = root.hoverWindow
        if (c) return Qt.rect(c.x - 14, c.y - 14, c.w + 28, c.h + 28)
        if (w) return Qt.rect(w.x, w.y, w.w, w.h)
        let s = root.wholeMonitor ? root.screen(root.wholeMonitor) : null
        if (s) return Qt.rect(s.x, s.y, s.width, s.height)
        return Qt.rect(root.px, root.py, 0, 0)
    }

    // --- API ---
    // A new session starts with the HUD on the focused monitor, until the pointer is seen. Also on creation: this
    // singleton is first used by the overlays, after the session has started.
    Connections {
        target: CaptureService
        function onActiveChanged() { if (CaptureService.active) root._begin() }
    }
    Component.onCompleted: if (CaptureService.active) root._begin()

    function _begin() {
        root.moved = false
        root.abort()
        root.pointerScreen = Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""
    }

    function move(x, y) {
        root.px = x
        root.py = y
        root.moved = true
        let s = root.screenAt(x, y)
        if (s) root.pointerScreen = s.name
        if (root.pressing && !root.dragging && Math.hypot(x - root.sx, y - root.sy) > 4) root.dragging = true
    }

    // Color mode has no drag: a press there only moves.
    function press(x, y) {
        root.move(x, y)
        if (root.mode === "color") return
        root.pressing = true
        root.sx = x
        root.sy = y
    }

    // Ends a press without picking (released over the HUD)
    function abort() {
        root.pressing = false
        root.dragging = false
    }

    // A release: the drag's region, or what the click is on. right: a right click, which cancels. shift: Shift was
    // held (a code is copied instead of opened). Color mode picks in the overlay, which has the pixel.
    function release(x, y, right, shift) {
        root.move(x, y)
        let dragged = root.dragging, r = root.selection
        root.abort()
        if (right) return CaptureService.cancel()
        if (dragged) {
            if (r.width >= 4 && r.height >= 4) CaptureService.pickRegion(r.x, r.y, r.width, r.height)
            return
        }
        if (root.mode === "text") {
            let c = root.codeAt(x, y)
            if (c) CaptureService.pickCode(c, shift)
        } else if (root.picksWindows) {
            let w = root.windowAt(x, y)
            if (w) CaptureService.pickWindow(w)
            else   CaptureService.pickMonitor(root.screenAt(x, y)?.name ?? root.pointerScreen)
        }
    }

    // --- EDIT STAGE ---
    // The edit stage's document (CaptureService.editing): global logical coordinates, its crop the region. The crop tool
    // drags a new region, the pointer tool moves it from inside; handles resize it.
    readonly property EditorDoc doc: EditorDoc {
        imageWidth: 1920
        cropFree:   true
        movesCrop:  true
    }

    // The HUD's monitor: the pointer's, or in the edit stage (the HUD is the toolbar) the one holding most of the region,
    // so it doesn't jump monitors while drawing across them
    readonly property string hudScreen: root.editing ? root._mostOf(root.doc.crop) || root.pointerScreen
                                                     : root.pointerScreen

    readonly property int handleReach: 10 // keep in step with EditorHandles' size
    // The handle under the pointer (its id: "tl", "t", …), for the cursor
    readonly property string handleUnder: root.editing && root.moved && !root._resize
                                          ? (Ann.handleAt(root.doc.crop, root.px, root.py, root.handleReach)?.id ?? "")
                                          : ""
    property var _resize: null

    Connections {
        target: CaptureService
        function onEditingChanged() { if (CaptureService.editing) root.doc.reset(CaptureService.editRegion) }
    }
    Connections {
        target: root.doc
        function onFinished(action) {
            root.doc.settle() // text still being typed goes in
            CaptureService.finishEdit(action, root.doc.crop)
        }
    }

    // Pointer input in the edit stage (the overlays call these instead of press/release): a handle resizes the region,
    // anything else goes to the document's tools.
    function editPress(x, y, shift) {
        root.move(x, y)
        let h = Ann.handleAt(root.doc.crop, x, y, root.handleReach)
        // A copy of the region: a rect read from a property is a live reference, and the drag changes it
        let c = root.doc.crop
        if (h) root._resize = { id: h.id, x: x, y: y, from: { x: c.x, y: c.y, width: c.width, height: c.height },
                                before: root.doc.snapshot(), moved: false }
        else root.doc.press({ x: x, y: y }, shift, 1)
    }

    function editMove(x, y, shift) {
        root.move(x, y)
        let r = root._resize
        if (!r) return root.doc.move({ x: x, y: y }, shift, 1)
        let b = Ann.resized(r.from, r.id, x - r.x, y - r.y, 8)
        root.doc.crop = Qt.rect(b.x, b.y, b.w, b.h)
        r.moved = true
    }

    function editRelease(x, y) {
        root.move(x, y)
        let r = root._resize
        root._resize = null
        if (!r) return root.doc.release({ x: x, y: y }, 1)
        if (r.moved) root.doc.pushUndo(r.before)
    }

    // --- HIT TESTS ---
    // The code under (x, y), with CaptureCodeBox's padding around it (keep in step with its pad).
    function codeAt(x, y) {
        const p = 8
        return CaptureService.codes.find(c => x >= c.x - p && x <= c.x + c.w + p
                                           && y >= c.y - p && y <= c.y + c.h + p) ?? null
    }

    // The front-most window under (x, y): CaptureService lists them front-most first.
    function windowAt(x, y) {
        return CaptureService.windows.find(w => x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h) ?? null
    }

    function screenAt(x, y) {
        return Array.from(Quickshell.screens).find(s => x >= s.x && x < s.x + s.width
                                                     && y >= s.y && y < s.y + s.height) ?? null
    }

    function screen(name) {
        return Array.from(Quickshell.screens).find(s => s.name === name) ?? null
    }

    // The monitor holding most of r ("" when it's on none)
    function _mostOf(r) {
        let best = "", most = 0
        for (const s of Quickshell.screens) {
            let w = Math.min(r.x + r.width, s.x + s.width) - Math.max(r.x, s.x)
            let h = Math.min(r.y + r.height, s.y + s.height) - Math.max(r.y, s.y)
            if (w > 0 && h > 0 && w * h > most) { most = w * h; best = s.name }
        }
        return best
    }

    function _overlaps(r, s) {
        return r.width > 0 && r.height > 0 && r.x < s.x + s.width && r.x + r.width > s.x
            && r.y < s.y + s.height && r.y + r.height > s.y
    }
}
