// services/ui/capture/CaptureService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.system
import qs.services.ui
import qs.services.ui.editor
import "../../../lib/qrContent.js" as QrContent
import "../../../lib/colorFormat.js" as ColorFormat

// The capture overlay (components/capture/): one session of picking on the frozen screen, in one of four modes:
// screenshot (SUPER+SHIFT+S), text (SUPER+SHIFT+A), color (SUPER+SHIFT+P), record (SUPER+SHIFT+R). Holds every
// monitor's grab and the windows and QR codes on them (scripts/capture.sh), and turns a pick into its result: a
// screenshot (the edit stage, or capture.sh shot --quick), text (capture.sh text), a code or a color (copied or
// opened here), a recording (RecordService).
Singleton {
    id: root

    // --- MODES ---
    readonly property var modes: ["shot", "text", "color", "record"] // keys 1–4 in the overlay, in this order
    property string mode: "text"

    // --- STATE ---
    property bool   active:   false
    property bool   grabbed:  false // every monitor's grab is on disk: the overlays may draw over their frame
    property bool   scanned:  false // the QR scan is done (codes is final); text mode only
    // Codes and windows are in global logical coordinates, like CaptureState's pointer (the monitors are one desktop).
    // { screen, x, y, w, h, data, info }; info: QrContent.describe(data)
    property var    codes:    []
    // { x, y, w, h, cls, title, address }, front-most first
    property var    windows:  []
    // This freeze's grabs (DIR/NAME.ppm): a folder of its own, removed by whatever is last to use it
    property string dir:      ""
    // The edit stage (a screenshot pick with quick copy off): the overlay stays frozen and the region is annotated
    // and adjusted on it (CaptureState.doc: global logical coordinates, its crop the region; the HUD becomes the
    // toolbar). editRegion: where it started. exportFile: the region cut from the grabs once it's finished, which the
    // overlay's EditorExport draws the annotations on.
    property bool   editing:      false
    property rect   editRegion:   Qt.rect(0, 0, 0, 0)
    property string exportFile:   ""
    property string exportAction: ""

    // --- OPTIONS ---
    // Tab toggles the mode's own option (a and m the recording's audio); all kept between sessions.
    property bool   oneLine:     false // text: join what's read into one line
    property bool   quick:       false // shot: save and copy straight away instead of editing
    property string colorFormat: "hex" // color: hex, rgb, hsl
    property bool   gif:         false // record: make a GIF when it stops
    property bool   audio:       true  // record: desktop audio
    property bool   mic:         false // record: the microphone

    readonly property string _base: Paths.runtime + "/capture"

    property var  _frozen:  []    // screens whose overlay shows this freeze's frame
    property var  _frames:  ({})  // screen name -> { w, h } of its grab
    property var  _pending: null  // a pick made before the grabs were done: capture.sh arguments, or a function
    property var  _codes:   []    // codes read so far, published when the scan ends
    property bool _handedOff: false // a script got this freeze's folder and removes it itself

    // --- API ---
    // The mode's key: opens the overlay in that mode; again closes it, another mode's key switches to it.
    // SUPER+SHIFT+R while recording stops the recording instead.
    function start(mode) {
        if (mode === "record" && RecordService.recording) return RecordService.stop()
        if (root.active) {
            if (mode === root.mode) root.cancel()
            else root.setMode(mode)
            return
        }
        if (RecordService.busy && mode === "record") return
        root.mode = mode
        root.editing = false
        root.exportFile = ""
        root.active = true
        root._freeze()
    }

    function setMode(mode) {
        if (!root.modes.includes(mode) || root.editing) return
        root.mode = mode
        root._needCodes()
    }

    function toggleOption() {
        if (root.mode === "text") root.oneLine = !root.oneLine
        else if (root.mode === "shot") root.quick = !root.quick
        else if (root.mode === "record") root.gif = !root.gif
        else if (root.mode === "color") {
            let f = ColorFormat.formats
            root.colorFormat = f[(f.indexOf(root.colorFormat) + 1) % f.length]
        }
    }

    function cancel() {
        if (!root.active) return
        if (root.editing) return root.endEdit()
        root._close()
    }

    // The edit stage is done (copied, saved or discarded, the export written): its crop goes, the overlay closes.
    function endEdit() {
        if (!root.editing) return
        EditorService.removeTemp(root.exportFile)
        root.exportFile = ""
        root.editing = false
        root._close()
    }

    // The overlay on `name` shows its frozen frame. Grabs start once every overlay does, so they see the frame the
    // user picks from, not the live screen a moment later.
    function frozen(name) {
        if (!root.active || root._frozen.includes(name)) return
        root._frozen = root._frozen.concat([name])
        if (root._frozen.length >= Quickshell.screens.length) root._startScan()
    }

    // --- PICKS ---
    // A dragged region (or a window's), in global logical coordinates; it may span monitors (capture.sh stitches the
    // grabs). A recording keeps to the monitor the region covers most: gpu-screen-recorder records one output.
    function pickRegion(x, y, w, h) {
        if (root.mode === "color") return root.cancel()
        let geo = [x, y, w, h].map(v => Math.round(v))
        if (root.mode === "record") {
            let r = root.recordArea(geo[0], geo[1], geo[2], geo[3])
            root._close()
            return RecordService.start("region", r, root._recordOpts())
        }
        if (root.mode === "shot" && !root.quick) return root._startEdit(geo)
        let args = [root.mode === "shot" ? "shot" : "text", root.dir].concat(geo.map(String), [root._screens()])
        if (root.mode === "text" && root.oneLine) args.push("--one-line")
        root._handOff(args)
    }

    function pickWindow(win) {
        root.pickRegion(win.x, win.y, win.w, win.h)
    }

    // A click on nothing: the whole monitor.
    function pickMonitor(screenName) {
        let s = root._screen(screenName)
        if (!s) return root.cancel()
        if (root.mode === "record") {
            root._close()
            return RecordService.start(screenName, null, root._recordOpts())
        }
        root.pickRegion(s.x, s.y, s.width, s.height)
    }

    // What a recording of this region takes: its part on the monitor it covers most (the HUD says so).
    function recordArea(x, y, w, h) {
        let best = null, most = 0
        for (const s of Quickshell.screens) {
            let x0 = Math.max(x, s.x), y0 = Math.max(y, s.y)
            let x1 = Math.min(x + w, s.x + s.width), y1 = Math.min(y + h, s.y + s.height)
            let area = Math.max(0, x1 - x0) * Math.max(0, y1 - y0)
            if (area > most) { most = area; best = { x: x0, y: y0, w: x1 - x0, h: y1 - y0, screen: s.name } }
        }
        return best ?? { x: x, y: y, w: w, h: h, screen: "" }
    }

    // A click on a code: opens what it holds (a link in the browser, mail in the mail app), or copies it when there's
    // nothing to open (Wi-Fi: the password). copy: Shift+click, always copies.
    function pickCode(code, copy) {
        let info = code.info
        root._close()
        if (!copy && info.open !== "") {
            if (info.kind === "link") Quickshell.execDetached(Array.from(UserConfig.launcherBrowser).concat([info.open]))
            else Quickshell.execDetached(["xdg-open", info.open])
            root._notify("Text extraction", `Opened ${info.label.toLowerCase()}`, info.open, Assets.captureText)
            return
        }
        CopyService.copyText(info.copy, info.sensitive)
        root._notify("Text extraction", info.copied, info.sensitive ? info.title : info.copy, Assets.captureText)
    }

    // The color under the pointer (0–255 each), copied in the chosen format.
    function pickColor(r, g, b) {
        let text = ColorFormat.format(r, g, b, root.colorFormat)
        root._close()
        CopyService.copyText(text)
        root._notify("Color picker", "Copied color", text, Assets.captureColor)
    }

    // The same from the grab file, when the overlay couldn't read the pixel itself (capture.sh pixel).
    function pickPixel(screenName, x, y) {
        let s = root._screen(screenName)
        if (!s || !root.grabbed) return root.cancel()
        pixel.command = [Quickshell.shellPath("scripts/capture.sh"), "pixel", root.dir, screenName,
                         Math.round(x), Math.round(y), s.width, s.height].map(String)
        root._handedOff = true
        root._close()
        pixel.running = true
    }

    Process {
        id: pixel
        stdout: StdioCollector {
            onStreamFinished: {
                let v = text.trim().split(/\s+/).map(Number)
                if (v.length === 3 && v.every(n => n >= 0 && n <= 255)) root.pickColor(v[0], v[1], v[2])
            }
        }
    }

    // --- EDIT ---
    function _startEdit(geo) {
        root.editRegion = Qt.rect(geo[0], geo[1], geo[2], geo[3])
        root.editing = true
    }

    // The document finished (CaptureState): a discard closes; a copy or save cuts the (possibly resized) region from
    // the grabs (capture.sh crop, stitched across monitors, which removes them) for the overlay's export.
    function finishEdit(action, region) {
        if (!root.editing) return
        if (action === "discard") return root.endEdit()
        let geo = [region.x, region.y, region.width, region.height].map(v => Math.round(v))
        exportJob.action = action
        exportJob.file = `${root._base}/edit-${Date.now()}.png`
        exportJob.command = [Quickshell.shellPath("scripts/capture.sh"), "crop", root.dir]
                            .concat(geo.map(String), [root._screens(), exportJob.file])
        root._handedOff = true
        if (root.grabbed) exportJob.running = true
        else root._pending = () => { exportJob.running = true }
    }

    Process {
        id: exportJob
        property string file:   ""
        property string action: "copy"
        onExited: code => {
            if (code !== 0) {
                EditorService.removeTemp(exportJob.file)
                return root.endEdit()
            }
            root.exportAction = exportJob.action
            root.exportFile = exportJob.file
        }
    }

    // --- FREEZE ---
    // One per session: a folder of its own for the grabs, the last session's removed. The overlays open showing their
    // frozen frame and the grabs follow (frozen()). Record mode shows the live screen, so it doesn't wait for frames.
    function _freeze() {
        scan.running = false
        codeScan.running = false
        root._dispose()
        root.dir = `${root._base}/${Date.now()}`
        root._handedOff = false
        root._pending = null
        root.codes = []
        root._codes = []
        root.windows = []
        root._frozen = []
        root._frames = ({})
        root.grabbed = false
        root.scanned = false
        if (root.mode === "record") root._startScan()
        else freezeTimeout.restart()
    }

    // A screen that never shows its frame (it failed to capture) doesn't hold up the others.
    Timer {
        id: freezeTimeout
        interval: 400
        onTriggered: root._startScan()
    }

    // --- SCAN ---
    // Grabs and windows; the QR codes too in text mode. Another mode gets them when it switches to text (_needCodes).
    function _startScan() {
        if (scan.running || root.grabbed || !root.active) return
        freezeTimeout.stop()
        let names = Array.from(Quickshell.screens).map(s => s.name)
        scan.withCodes = root.mode === "text"
        scan.command = [Quickshell.shellPath("scripts/capture.sh"), "scan", root.dir]
                       .concat(scan.withCodes ? ["--codes"] : [], names)
        scan.running = true
    }

    Process {
        id: scan
        property bool withCodes: false
        stdout: SplitParser { onRead: line => root._scanLine(line) }
        onExited: {
            root._gotGrabs()
            if (scan.withCodes) root._publishCodes()
            else root._needCodes()
        }
    }

    // The codes on grabs already taken, for a switch to text mode
    function _needCodes() {
        if (root.mode !== "text" || root.scanned || !root.grabbed || scan.running || codeScan.running) return
        codeScan.command = [Quickshell.shellPath("scripts/capture.sh"), "codes", root.dir]
                           .concat(Array.from(Quickshell.screens).map(s => s.name))
        codeScan.running = true
    }

    Process {
        id: codeScan
        stdout: SplitParser { onRead: line => root._scanLine(line) }
        onExited: root._publishCodes()
    }

    // Codes are published together, so each box appears (and animates in) once.
    function _publishCodes() {
        root.codes = root._codes
        root._codes = []
        root.scanned = true
    }

    function _scanLine(line) {
        let o
        try { o = JSON.parse(line) } catch (e) { return }
        if (o.frame) {
            let frames = Object.assign({}, root._frames)
            frames[o.frame] = { w: o.w, h: o.h }
            root._frames = frames
            if (Object.keys(frames).length >= Quickshell.screens.length) root._gotGrabs()
        } else if (o.window) {
            let w = o.window
            root.windows = root.windows.concat([{ x: w.x, y: w.y, w: w.w, h: w.h, cls: String(w.class ?? ""),
                                                  title: String(w.title ?? ""), address: String(w.address ?? "") }])
        } else if (o.code) {
            let c = o.code, frame = root._frames[c.screen], s = root._screen(c.screen)
            if (!frame || !s) return
            // The grab is in the monitor's pixels; a scaled monitor's is larger than its logical size.
            let kx = s.width / frame.w, ky = s.height / frame.h
            root._codes.push({ screen: c.screen, x: s.x + c.x * kx, y: s.y + c.y * ky, w: c.w * kx, h: c.h * ky,
                               data: c.data, info: QrContent.describe(c.data) })
        }
    }

    function _gotGrabs() {
        if (root.grabbed) return
        root.grabbed = true
        let p = root._pending
        root._pending = null
        if (typeof p === "function") p()
        else if (p) root._run(p)
    }

    // --- HELPERS ---
    // A pick that capture.sh finishes: it gets the folder (and removes it); one made before the grabs waits for them.
    function _handOff(args) {
        root._handedOff = true
        root._close()
        if (root.grabbed) root._run(args)
        else root._pending = args
    }

    function _close() {
        root.active = false
        freezeTimeout.stop()
        if (root._pending) return // the scan finishes the grabs, then the pick runs
        scan.running = false
        codeScan.running = false
        root._dispose()
    }

    // Removes this freeze's folder, unless a script was handed it. Only ever a numbered folder inside _base.
    function _dispose() {
        if (root._handedOff || !/^\d+$/.test(root.dir.slice(root._base.length + 1))
                || !root.dir.startsWith(root._base + "/")) return
        Quickshell.execDetached(["rm", "-rf", "--", root.dir])
    }

    function _screens() {
        return Array.from(Quickshell.screens).map(s => `${s.name}:${s.x},${s.y},${s.width},${s.height}`).join(";")
    }

    function _run(args) {
        Quickshell.execDetached([Quickshell.shellPath("scripts/capture.sh")].concat(args))
    }

    function _recordOpts() {
        return { gif: root.gif, audio: root.audio, mic: root.mic }
    }

    function _screen(name) {
        return Array.from(Quickshell.screens).find(s => s.name === name) ?? null
    }

    // Popup only, like the scripts' (NotificationService's rules)
    function _notify(source, title, body, icon) {
        NotificationService.notify({ source: source, title: title, body: String(body).slice(0, 200), icon: icon,
                                     transient: true })
    }
}
