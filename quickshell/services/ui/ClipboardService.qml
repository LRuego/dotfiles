// services/ui/ClipboardService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard data for the SUPER+V picker: cliphist history split into text and images, thumbnails, pins, the
// selected entry's preview, and the commands that copy or delete an entry.
Item {
    id: root

    // --- HISTORY ---
    // { id, line (as cliphist lists it, for delete), text (one-line preview) } or, for images, { id, line, ext, size, dims }
    property var history: []

    function refresh() {
        listProc.running = true
    }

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

    // --- FILTERING ---
    // Tabs: text, images, pinned. Every query word must appear (any case); history stays newest first.
    function itemsFor(tab, query) {
        let words = query.trim().toLowerCase().split(/\s+/).filter(w => w)
        let list  = tab === "pinned" ? root.pins : root.history.filter(h => h.image === (tab === "images"))
        return list.filter(i => {
            let text = (i.image ? `image ${i.ext} ${i.dims} ${i.size}` : (i.preview ?? i.text)).toLowerCase()
            return words.every(w => text.includes(w))
        })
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
    // { key, text, preview } or { key, from, image: file path, ext, dims, size }
    property var pins: []
    readonly property string _stateDir: Quickshell.env("HOME") + "/.local/state/quickshell"
    readonly property string _pinDir:   root._stateDir + "/clip-pins"

    // History rows matching a pin get its mark: images by the id they were pinned from, text by its preview.
    function pinFor(item) {
        if (!item) return null
        if (item.key) return item
        return root.pins.find(p => item.image ? p.from === item.id : p.preview === item.text) ?? null
    }

    function togglePin(item) {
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

    // --- PREVIEW ---
    // The entry in full (first 40 lines) and its size; images get their type, dimensions and size.
    property string previewText: ""
    property string previewInfo: ""
    property string _previewFor: ""
    property var    _wanted:     null

    function _keyOf(item) {
        return item ? (item.key ?? item.id) : ""
    }

    function previewReady(item) {
        return item !== null && item !== undefined && root._previewFor === root._keyOf(item)
    }

    function loadPreview(item) {
        root._wanted = item
        previewDelay.restart()
    }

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
        let item = root._wanted
        if (!item) {
            root._previewFor = ""
            return
        }
        if (item.image) {
            root.previewText = ""
            root.previewInfo = `${item.ext} · ${item.dims} · ${item.size}`
            root._previewFor = root._keyOf(item)
            return
        }
        if (item.key) {
            root.previewText = item.text.split("\n").slice(0, 40).join("\n")
            root.previewInfo = root._countInfo(item.text, false)
            root._previewFor = item.key
            return
        }
        if (previewProc.running) return // its exit handler starts the next run
        previewProc.itemId  = item.id
        previewProc.running = true
    }

    Process {
        id: previewProc
        property string itemId: ""
        command: ["sh", "-c", 'cliphist decode "$1" | head -c 20001', "sh", itemId]
        stdout: StdioCollector {
            onStreamFinished: {
                let cut  = text.length > 20000
                let body = cut ? text.slice(0, 20000) : text
                root.previewText = body.split("\n").slice(0, 40).join("\n")
                root.previewInfo = root._countInfo(body, cut)
                root._previewFor = previewProc.itemId
            }
        }
        onRunningChanged: {
            let w = root._wanted
            if (!running && w && !w.image && !w.key && w.id !== previewProc.itemId) Qt.callLater(root._runPreview)
        }
    }

    // --- COPY & DELETE ---
    // The command that puts the entry on the clipboard; input is written to its stdin (pinned text).
    function copyCommand(item) {
        let mime = item.ext === "jpg" ? "jpeg" : item.ext
        if (item.key) return item.image
            ? { command: ["sh", "-c", 'wl-copy --type "image/$2" < "$1"', "sh", item.image, mime], input: "" }
            : { command: ["wl-copy"], input: item.text }
        return item.image
            ? { command: ["sh", "-c", 'cliphist decode "$1" | wl-copy --type "image/$2"', "sh", item.id, mime], input: "" }
            : { command: ["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", item.id], input: "" }
    }

    // --- IMAGE ACTIONS ---
    // view: feh, edit: satty (saves to Screenshots, Esc copies), save: copy to ~/Pictures/Clipboard.
    // History images are decoded once to $XDG_RUNTIME_DIR/quickshell/clip-open; pins use their own file.
    readonly property string _openDir: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell/clip-open"
    readonly property string _pictures: Quickshell.env("HOME") + "/Pictures"

    function imageCommand(item, action) {
        let src   = item.key ? item.image : `${root._openDir}/${item.id}.${item.ext}`
        let stamp = Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")
        let out   = action === "edit" ? `${root._pictures}/Screenshots/${stamp}.png`
                                      : `${root._pictures}/Clipboard/${stamp}.${item.ext}`
        let run = {
            view: 'feh --scale-down --auto-zoom --image-bg black --title Clipboard "$1"',
            edit: 'satty --filename "$1" --output-filename "$3"',
            save: 'mkdir -p "${3%/*}" && cp "$1" "$3" && notify-send -a Clipboard -i "$3" "Image saved" "$3"'
        }[action]
        let decode = 'if [ -n "$2" ] && [ ! -s "$1" ]; then mkdir -p "${1%/*}"; '
                   + 'cliphist decode "$2" > "$1" || { rm -f "$1"; exit 1; }; fi; '
        return ["sh", "-c", decode + run, "sh", src, item.key ? "" : item.id, out]
    }

    // Drops the history entry (and its pin), or just the pin for a pinned entry.
    function remove(item) {
        if (!item) return
        let pin = root.pinFor(item)
        if (item.key) {
            root._unpin(item)
            return
        }
        if (pin) root._unpin(pin)
        deleter.input = item.line + "\n"
        deleter.running = true
        root.history = root.history.filter(h => h.id !== item.id)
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
