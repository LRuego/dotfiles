// services/ui/ClipboardService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.system

// Clipboard data for the SUPER+V picker: cliphist history split into text and images, thumbnails, pins, the
// selected entry's preview, and the commands that copy or delete an entry.
Item {
    id: root

    // --- HISTORY ---
    // { id, line (as cliphist lists it, for delete), text (one-line preview) } or, for images, { id, line, ext, size, dims }
    property var history: []

    function refresh() {
        listProc.running = true
        // Images decoded for view/edit/save sit in RAM (tmpfs); drop ones untouched for an hour.
        Quickshell.execDetached(["find", root._openDir, "-type", "f", "-mmin", "+60", "-delete"])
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

    // Only images without a thumbnail yet are sent; new ones are applied in batches, not one map copy per line.
    function _makeThumbs() {
        let ids = root.history.filter(h => h.image && !root.thumbs[h.id]).map(h => h.id)
        if (ids.length === 0 || thumbProc.running) return
        thumbProc.command = [Quickshell.shellPath("scripts/clip_thumbs.sh"), root.thumbDir].concat(ids)
        thumbProc.running = true
    }

    property var _newThumbs: []

    Process {
        id: thumbProc
        stdout: SplitParser {
            onRead: (id) => {
                if (root.thumbs[id]) return
                root._newThumbs.push(id)
                if (!thumbFlush.running) thumbFlush.start()
            }
        }
        onExited: thumbFlush.triggered()
    }

    Timer {
        id:       thumbFlush
        interval: 100
        onTriggered: {
            if (root._newThumbs.length === 0) return
            let next = Object.assign({}, root.thumbs)
            for (let id of root._newThumbs) next[id] = true
            root._newThumbs = []
            root.thumbs = next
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

    // Each pin decodes in its own job, so two quick pins can't swap contents; an entry already being pinned is skipped.
    property var _pinning: ({})

    function togglePin(item) {
        if (!item) return
        let pin = root.pinFor(item)
        if (pin) {
            root._unpin(pin)
            return
        }
        if (root._pinning[item.id]) return
        let key = String(Date.now()) + "-" + item.id
        let job
        if (item.image) {
            let path = `${root._pinDir}/${key}.${item.ext}`
            job = { pin: { key: key, from: item.id, image: path, ext: item.ext, dims: item.dims, size: item.size },
                    command: ["sh", "-c", 'mkdir -p "${2%/*}" && cliphist decode "$1" > "$2"', "sh", item.id, path] }
        } else {
            job = { pin: { key: key, preview: item.text }, command: ["cliphist", "decode", item.id] }
        }
        root._pinning[item.id] = true
        pinJob.createObject(root, { itemId: item.id, pin: job.pin, command: job.command })
    }

    Component {
        id: pinJob
        Process {
            id: job
            property string itemId: ""
            property var    pin:    null
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    let pin = job.pin
                    if (!pin.image) pin.text = text
                    root.pins = [pin].concat(root.pins)
                    saveDelay.restart()
                }
            }
            onExited: {
                delete root._pinning[job.itemId]
                job.destroy()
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
            } catch (e) {
                // Saving over it would lose every pin: keep a copy and stop saving this session.
                if (text().trim() === "") return
                root._loadFailed = true
                console.warn("[ClipboardService] clipboard.json is unreadable; kept a .bad copy, not saving until fixed:", e)
                Quickshell.execDetached(["cp", stateFile.path, stateFile.path + ".bad-" + Date.now()])
            }
        }
    }

    property bool _loadFailed: false

    Timer {
        id:          saveDelay
        interval:    500
        onTriggered: if (!root._loadFailed) stateFile.setText(JSON.stringify({ pins: root.pins }))
    }

    // --- PREVIEW ---
    // The entry (first 20000 bytes, the card scrolls) and its size; images get their type, dimensions and size.
    property string previewText:     ""
    property string previewInfo:     ""
    property bool   previewMarkdown: false
    property string previewRendered: "" // the Markdown to render (see _renderable), "" when not Markdown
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

    // cliphist keeps no MIME type (and apps copy Markdown as text/plain), so it's guessed from the text: one fence or
    // table divider, or two different weaker marks. Scripts, HTML and code-heavy text never count.
    function _isMarkdown(text) {
        let lines = text.split("\n")
        if (lines.length < 2 || /^#!/.test(text) || /^\s*<[!?a-zA-Z]/.test(text)) return false
        if (lines.filter(l => /[;{]\s*$/.test(l)).length > lines.length / 3) return false
        if (/^ {0,3}(`{3,}|~{3,})/m.test(text)) return true
        if (/^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)+\|?\s*$/m.test(text)) return true
        let marks = [
            /^#{2,6} \S|^# \S[^\n]*\n[ \t]*$/m,       // heading (a lone # only before a blank line: shell/yaml comments)
            /^\s*[-*+] \[[ xX]\] /m,                // task
            /\[[^\]\n]+\]\([^)\s]+\)/,                // link
            /\*\*[^*\n]+\*\*/,                        // bold (not __x__: python dunders)
            /`[^`\n]+`/,                           // inline code
            /^> /m                                 // quote
        ].filter(re => re.test(text)).length
        if (lines.filter(l => /^\s*([-*+]|\d+\.) \S/.test(l)).length >= 2) marks++
        return marks >= 2
    }

    // What a Markdown preview renders: images become their alt text (nothing is fetched), a fence the cut left open is closed.
    function _renderable(text, cut) {
        let shown = text.replace(/!\[([^\]\n]*)\](\([^)\n]*\)|\[[^\]\n]*\])/g, "$1").replace(/<img\b[^>]*>/gi, "")
        if (!cut) return shown
        let open = ""
        for (let l of shown.split("\n")) {
            let m = l.match(/^ {0,3}(`{3,}|~{3,})/)
            if (!m) continue
            if (open === "") open = m[1]
            else if (m[1][0] === open[0] && m[1].length >= open.length && /^ {0,3}[`~]+\s*$/.test(l)) open = ""
        }
        return open === "" ? shown : shown + "\n" + open
    }

    function _setPreview(text, cut, key) {
        let md = root._isMarkdown(text)
        root.previewText     = text
        root.previewRendered = md ? root._renderable(text, cut) : ""
        root.previewMarkdown = md
        root.previewInfo     = (md ? "markdown · " : "") + root._countInfo(text, cut)
        root._previewFor     = key
    }

    function _runPreview() {
        let item = root._wanted
        if (!item || item.image || item.key) previewProc.cancel() // its text would hide this entry's preview
        if (!item) {
            root._previewFor = ""
            return
        }
        if (item.image) {
            root.previewText     = ""
            root.previewRendered = ""
            root.previewMarkdown = false
            root.previewInfo     = `${item.ext} · ${item.dims} · ${item.size}`
            root._previewFor = root._keyOf(item)
            return
        }
        if (item.key) {
            root._setPreview(item.text, false, item.key)
            return
        }
        previewProc.request(item.id)
    }

    LatestProcess {
        id:      previewProc
        command: id => ["sh", "-c", 'cliphist decode "$1" | head -c 20001', "sh", id]
        onAnswered: (id, text) => {
            let cut  = text.length > 20000
            let body = cut ? text.slice(0, 20000) : text
            root._setPreview(body, cut, id)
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
        root.history = root.history.filter(h => h.id !== item.id)
        root._deleteQueue.push(item.line)
        root._flushDeletes()
    }

    // Deletes made while cliphist is busy wait here and go out together, so quick presses all reach cliphist.
    property var _deleteQueue: []

    function _flushDeletes() {
        if (deleter.running || root._deleteQueue.length === 0) return
        deleter.input = root._deleteQueue.join("\n") + "\n"
        root._deleteQueue = []
        deleter.running = true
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
        onExited: {
            stdinEnabled = true
            Qt.callLater(root._flushDeletes)
        }
    }
}
