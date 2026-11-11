// services/ui/ClipboardService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services.system

// Clipboard picker state (SUPER+V): cliphist history split into text and images, pins, search, copy + paste.
Item {
    id: root

    // --- VISIBILITY ---
    property bool   open:       false
    property string screenName: ""

    // The window that had focus on open; picking pastes into it.
    property string targetAddress: ""
    property string targetClass:   ""

    function show(tab) {
        if (root.open) return
        let t = Hyprland.activeToplevel
        root.targetAddress = t?.address ?? ""
        root.targetClass   = t?.wayland?.appId || t?.lastIpcObject?.class || ""
        root.screenName = Hyprland.focusedMonitor?.name ?? ""
        root.tab      = tab ?? "text"
        root.query    = ""
        root.selected = 0
        root.open     = true
        listProc.running = true
    }

    function hide() {
        root.open = false
    }

    function toggle(tab) {
        root.open ? root.hide() : root.show(tab)
    }

    // SUPER+V and SUPER+SHIFT+V: Hyprland's `global` dispatcher, no process spawn.
    GlobalShortcut {
        name:        "clipboard"
        description: "Toggle the clipboard picker"
        onPressed:   root.toggle("text")
    }

    GlobalShortcut {
        name:        "clipboardImages"
        description: "Toggle the clipboard picker on its images tab"
        onPressed:   root.toggle("images")
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.toggle("text") }
        function open(): void   { root.show("text") }
        function images(): void { root.show("images") }
        function close(): void  { root.hide() }
    }

    // --- TABS ---
    readonly property var tabs: ["text", "images", "pinned"]
    property string tab: "text"

    function cycleTab(delta) {
        let i = root.tabs.indexOf(root.tab)
        root.setTab(root.tabs[(i + delta + root.tabs.length) % root.tabs.length])
    }

    function setTab(name) {
        if (root.tab === name) return
        root.tab      = name
        root.selected = 0
    }

    property string query:    ""
    property int    selected: 0

    onQueryChanged: root.selected = 0

    // --- HISTORY ---
    // { id, line (as cliphist lists it, for delete), text (one-line preview) } or, for images, { id, line, ext, size, dims }
    property var history: []

    Process {
        id: listProc
        command: ["cliphist", "-preview-width", "400", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.history = text.split("\n").filter(l => l.includes("\t")).map(l => {
                    let tab = l.indexOf("\t")
                    let id  = l.slice(0, tab)
                    let m   = l.slice(tab + 1).match(/^\[\[ binary data (\S+ \S+) (png|jpe?g|bmp|gif|webp) (\d+x\d+) \]\]$/)
                    return m ? { id: id, line: l, image: true, size: m[1], ext: m[2], dims: m[3].replace("x", "×") }
                             : { id: id, line: l, image: false, text: l.slice(tab + 1) }
                })
                root._makeThumbs()
            }
        }
    }

    // --- THUMBNAILS ---
    // Small copies for the grid and the preview card, made once per image by clip_thumbs.sh and kept until logout.
    readonly property string thumbDir: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell/clip-thumbs"
    property var thumbs: ({}) // id -> true once its thumbnail exists

    function thumbUrl(id) {
        return root.thumbs[id] ? "file://" + root.thumbDir + "/" + id + ".png" : ""
    }

    function _makeThumbs() {
        let ids = root.history.filter(h => h.image).map(h => h.id)
        thumbProc.command = [Quickshell.shellPath("scripts/clip_thumbs.sh"), root.thumbDir].concat(ids)
        thumbProc.running = true
    }

    Process {
        id: thumbProc
        stdout: SplitParser {
            onRead: (id) => {
                let next = Object.assign({}, root.thumbs)
                next[id] = true
                root.thumbs = next
            }
        }
    }

    // --- PINS ---
    // Kept in ~/.local/state/quickshell/clipboard.json (images as files beside it), outside cliphist's 1000-item cap.
    // { key, text, preview } or { key, image: file path, ext, dims, size }
    property var pins: []
    readonly property string _stateDir: Quickshell.env("HOME") + "/.local/state/quickshell"
    readonly property string _pinDir:   root._stateDir + "/clip-pins"

    // History rows matching a pin get its mark: images by the id they were pinned from, text by its preview.
    function pinFor(item) {
        if (!item) return null
        if (item.key) return item
        return root.pins.find(p => item.image ? p.from === item.id : p.preview === item.text) ?? null
    }

    function togglePinSelected() {
        let item = root.items[root.selected]
        if (!item) return
        let pin = root.pinFor(item)
        if (pin) {
            root._unpin(pin)
            return
        }
        let key = String(Date.now())
        if (item.image) {
            let path = `${root._pinDir}/${key}.${item.ext}`
            pinProc.pending = { key: key, from: item.id, image: path, ext: item.ext, dims: item.dims, size: item.size }
            pinProc.command = ["sh", "-c", 'mkdir -p "${2%/*}" && cliphist decode "$1" > "$2"', "sh", item.id, path]
        } else {
            pinProc.pending = { key: key, preview: item.text }
            pinProc.command = ["cliphist", "decode", item.id]
        }
        pinProc.running = true
    }

    Process {
        id: pinProc
        property var pending: null
        stdout: StdioCollector {
            onStreamFinished: {
                let pin = pinProc.pending
                if (!pin) return
                if (!pin.image) pin.text = text
                root.pins = [pin].concat(root.pins)
                pinProc.pending = null
                saveDelay.restart()
            }
        }
    }

    function _unpin(pin) {
        root.pins = root.pins.filter(p => p.key !== pin.key)
        if (pin.image) Quickshell.execDetached(["rm", "-f", pin.image])
        saveDelay.restart()
    }

    Process {
        running: true
        command: ["mkdir", "-p", root._stateDir]
    }

    FileView {
        id:          stateFile
        path:        root._stateDir + "/clipboard.json"
        printErrors: false
        onLoaded: {
            try {
                root.pins = JSON.parse(text()).pins ?? []
            } catch (e) {}
        }
    }

    Timer {
        id:          saveDelay
        interval:    500
        onTriggered: stateFile.setText(JSON.stringify({ pins: root.pins }))
    }

    // --- ROWS ---
    // Every query word must appear (any case); history stays newest first.
    function _matches(text) {
        let words = root.query.trim().toLowerCase().split(/\s+/).filter(w => w)
        let low   = text.toLowerCase()
        return words.every(w => low.includes(w))
    }

    function _searchText(item) {
        return item.image ? `image ${item.ext} ${item.dims} ${item.size}` : (item.preview ?? item.text)
    }

    readonly property var items: {
        let list = root.tab === "pinned" ? root.pins
                 : root.history.filter(h => h.image === (root.tab === "images"))
        return list.filter(i => root._matches(root._searchText(i)))
    }

    readonly property int gridColumns: 4

    function move(delta) {
        if (root.items.length === 0) return
        root.selected = Math.max(0, Math.min(root.items.length - 1, root.selected + delta))
    }

    // Up/down in the images grid jump a row.
    function moveRow(delta) {
        root.move(root.tab === "images" ? delta * root.gridColumns : delta)
    }

    // --- PREVIEW ---
    // The selected text in full (first 40 lines) and its size; images draw their thumbnail.
    property string previewText: ""
    property string previewInfo: ""
    property string _previewFor: ""

    readonly property var current: root.items[root.selected] ?? null

    onCurrentChanged: previewDelay.restart()

    Timer {
        id:          previewDelay
        interval:    60
        onTriggered: root._runPreview()
    }

    function _countInfo(text, cut) {
        let lines = text === "" ? 0 : text.replace(/\n$/, "").split("\n").length
        return `${lines}${cut ? "+" : ""} line${lines === 1 ? "" : "s"} · ${text.length}${cut ? "+" : ""} chars`
    }

    function _runPreview() {
        let item = root.current
        if (!item || root.open !== true) {
            root._previewFor = ""
            return
        }
        if (item.image) {
            root.previewText = ""
            root.previewInfo = `${item.ext} · ${item.dims} · ${item.size}`
            root._previewFor = item.key ?? item.id
            return
        }
        if (item.key) {
            root.previewText = item.text.split("\n").slice(0, 40).join("\n")
            root.previewInfo = root._countInfo(item.text, false)
            root._previewFor = item.key
            return
        }
        if (previewProc.running) return // its exit handler starts the next run
        previewProc.itemId      = item.id
        previewProc.running = true
    }

    Process {
        id: previewProc
        property string itemId: ""
        command: ["sh", "-c", 'cliphist decode "$1" | head -c 20001', "sh", itemId]
        stdout: StdioCollector {
            onStreamFinished: {
                let cut = text.length > 20000
                let body = cut ? text.slice(0, 20000) : text
                root.previewText = body.split("\n").slice(0, 40).join("\n")
                root.previewInfo = root._countInfo(body, cut)
                root._previewFor = previewProc.itemId
            }
        }
        onRunningChanged: if (!running && root.current && !root.current.image && !root.current.key
                              && root.current.id !== previewProc.itemId) Qt.callLater(root._runPreview)
    }

    readonly property bool previewReady: root.current !== null && root._previewFor === (root.current.key ?? root.current.id)

    // --- ACTIONS ---
    // Copies the item, closes, then pastes into the window that had focus (unless copyOnly: Enter only copies).
    function activate(index, copyOnly) {
        let item = root.items[index]
        if (!item) return
        root.hide()
        copier.paste = !copyOnly && root.targetAddress !== ""
        copier.input = item.key && !item.image ? item.text : ""
        copier.command = item.key
            ? (item.image ? ["sh", "-c", 'wl-copy --type "image/$2" < "$1"', "sh", item.image, root._mime(item.ext)]
                          : ["wl-copy"])
            : item.image ? ["sh", "-c", 'cliphist decode "$1" | wl-copy --type "image/$2"', "sh", item.id, root._mime(item.ext)]
                         : ["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", item.id]
        copier.running = true
    }

    function _mime(ext) {
        return ext === "jpg" ? "jpeg" : ext
    }

    Process {
        id: copier
        property bool   paste: false
        property string input: ""
        stdinEnabled: true
        onStarted: {
            if (input !== "") write(input)
            stdinEnabled = false // closes stdin so wl-copy takes what was written
        }
        onExited: {
            stdinEnabled = true
            if (paste) HyprlandService.pasteInto(root.targetAddress, root.targetClass)
        }
    }

    // Ctrl+H / Delete: drops the history entry (and its pin), or the pin on the pinned tab.
    function deleteSelected() {
        let item = root.current
        if (!item) return
        let pin = root.pinFor(item)
        if (item.key) {
            root._unpin(item)
        } else {
            if (pin) root._unpin(pin)
            deleter.input = item.line + "\n"
            deleter.running = true
            root.history = root.history.filter(h => h.id !== item.id)
        }
        root.selected = Math.min(root.selected, Math.max(0, root.items.length - 1))
    }

    Process {
        id: deleter
        property string input: ""
        command: ["cliphist", "delete"]
        stdinEnabled: true
        onStarted: {
            write(input)
            stdinEnabled = false
        }
        onExited: stdinEnabled = true
    }
}
