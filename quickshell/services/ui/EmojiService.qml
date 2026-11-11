// services/ui/EmojiService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services.system

// Emoji picker state (SUPER+.): the emoji table, categories, search, skin tones, recents, copy + paste.
Item {
    id: root

    // --- VISIBILITY ---
    property bool   open:       false
    property string screenName: ""

    // The window that had focus on open; picking pastes into it.
    property string targetAddress: ""
    property string targetClass:   ""

    function show() {
        if (root.open) return
        let t = Hyprland.activeToplevel
        root.targetAddress = t?.address ?? ""
        root.targetClass   = t?.wayland?.appId || t?.lastIpcObject?.class || ""
        root.screenName = Hyprland.focusedMonitor?.name ?? ""
        root.toneBase = null
        root.tab      = Object.keys(root.usage).length > 0 ? "recent" : "smileys"
        root.query    = ""
        root.selected = 0
        root.open     = true
    }

    function hide() {
        root.open     = false
        root.toneBase = null
    }

    function toggle() {
        root.open ? root.hide() : root.show()
    }

    GlobalShortcut {
        name:        "emoji"
        description: "Toggle the emoji picker"
        onPressed:   root.toggle()
    }

    IpcHandler {
        target: "emoji"
        function toggle(): void { root.toggle() }
        function open(): void   { root.show() }
        function close(): void  { root.hide() }
        // Opens with the query filled in, e.g. `qs ipc call emoji search "thumbs"`.
        function search(text: string): void {
            root.show()
            root.query = text
        }
    }

    // --- DATA ---
    // assets/emoji.tsv from scripts/build_emoji.py: emoji, name, keywords, group, five tone variants.
    property var emoji: []

    FileView {
        path:        Quickshell.shellPath("assets/emoji.tsv")
        printErrors: false
        onLoaded: {
            root.emoji = text().split("\n").filter(l => l !== "").map((l, i) => {
                let f = l.split("\t")
                return { char: f[0], name: f[1], keywords: f[2], words: f[1].toLowerCase().split(/[\s:,]+/).concat(f[2].split(" ")),
                         group: f[3], tones: f[4] ? f[4].split(",") : [], order: i }
            })
        }
    }

    // --- TABS ---
    readonly property var tabs: [
        { key: "recent",     label: "🕘" },
        { key: "smileys",    label: "😀" },
        { key: "people",     label: "👋" },
        { key: "animals",    label: "🐻" },
        { key: "food",       label: "🍔" },
        { key: "travel",     label: "🚗" },
        { key: "activities", label: "⚽" },
        { key: "objects",    label: "💡" },
        { key: "symbols",    label: "🔣" },
        { key: "flags",      label: "🏁" }
    ]
    property string tab: "smileys"

    function cycleTab(delta) {
        let i = root.tabs.findIndex(t => t.key === root.tab)
        root.setTab(root.tabs[(i + delta + root.tabs.length) % root.tabs.length].key)
    }

    // Picking a category leaves the search.
    function setTab(name) {
        root.toneBase = null
        root.query    = ""
        root.tab      = name
        root.selected = 0
    }

    property string query:    ""
    property int    selected: 0

    onQueryChanged: {
        root.toneBase = null
        root.selected = 0
    }

    // --- RECENTS & TONES ---
    // Saved to ~/.local/state/quickshell/emoji.json: base emoji -> last 20 use times; base -> chosen tone variant.
    property var usage: ({})
    property var tones: ({})

    readonly property real _halfLifeMs: 7 * 24 * 3600 * 1000

    function _score(e, now) {
        let times = root.usage[e.char]
        if (!times) return 0
        return times.reduce((sum, t) => sum + Math.pow(0.5, (now - t) / root._halfLifeMs), 0)
    }

    function _record(e) {
        let next = Object.assign({}, root.usage)
        next[e.char] = (next[e.char] ?? []).concat(Date.now()).slice(-20)
        root.usage = next
        saveDelay.restart()
    }

    function forgetSelected() {
        let e = root.items[root.selected]
        if (!e || root.toneBase || !root.usage[e.char]) return
        let next = Object.assign({}, root.usage)
        delete next[e.char]
        root.usage = next
        root.selected = Math.min(root.selected, Math.max(0, root.items.length - 1))
        saveDelay.restart()
    }

    // The variant to show and type: the remembered tone, else the emoji itself.
    function display(e) {
        return e.tone ?? root.tones[e.char] ?? e.char
    }

    Process {
        running: true
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/quickshell"]
    }

    FileView {
        id:          stateFile
        path:        Quickshell.env("HOME") + "/.local/state/quickshell/emoji.json"
        printErrors: false
        onLoaded: {
            try {
                let data = JSON.parse(text())
                root.usage = data.usage ?? {}
                root.tones = data.tones ?? {}
            } catch (e) {}
        }
    }

    Timer {
        id:          saveDelay
        interval:    1000
        onTriggered: stateFile.setText(JSON.stringify({ usage: root.usage, tones: root.tones }))
    }

    // --- ITEMS ---
    // Tab on an emoji with skin tones lists the base and its five variants.
    property var toneBase: null

    function showTones() {
        let e = root.items[root.selected]
        if (root.toneBase || !e?.tones.length) return
        root.toneBase = e
        let current = root.tones[e.char]
        root.selected = current ? e.tones.indexOf(current) + 1 : 0
    }

    function hideTones() {
        if (!root.toneBase) return
        let base = root.toneBase
        root.toneBase = null
        root.selected = Math.max(0, root.items.findIndex(e => e.char === base.char))
    }

    // Name equal, name start, name word start, keyword start, then name anywhere; recents, then table order inside each.
    // Every query word must start a word of the name or keywords.
    function _search(q) {
        let words = q.split(/\s+/).filter(w => w)
        let now   = Date.now()
        let hits  = []
        for (let e of root.emoji) {
            let name = e.name.toLowerCase()
            if (!words.every(w => e.words.some(x => x.startsWith(w))) && !name.includes(q)) continue
            let tier = name === q ? 0
                     : name.startsWith(q) ? 1
                     : name.split(/[\s:,]+/).some(x => x.startsWith(words[0])) ? 2
                     : e.words.some(x => x.startsWith(words[0])) ? 3
                     : 4
            hits.push({ e: e, tier: tier, score: root._score(e, now) })
        }
        return hits.sort((a, b) => a.tier - b.tier || b.score - a.score || a.e.order - b.e.order).map(h => h.e)
    }

    readonly property var items: {
        if (root.toneBase) {
            let b = root.toneBase
            return [b.char].concat(b.tones).map(t => Object.assign({}, b, { tone: t, base: b }))
        }
        let q = root.query.trim().toLowerCase()
        if (q !== "") return root._search(q)
        if (root.tab === "recent") {
            let now = Date.now()
            return root.emoji.filter(e => root.usage[e.char])
                .sort((a, b) => root._score(b, now) - root._score(a, now))
                .slice(0, 60)
        }
        return root.emoji.filter(e => e.group === root.tab)
    }

    readonly property var current: root.items[root.selected] ?? null

    readonly property int gridColumns: 10

    function move(delta) {
        if (root.items.length === 0) return
        root.selected = Math.max(0, Math.min(root.items.length - 1, root.selected + delta))
    }

    function moveRow(delta) {
        root.move(delta * root.gridColumns)
    }

    // --- ACTIONS ---
    // Copies the emoji, closes, then pastes into the window that had focus (unless copyOnly).
    // Picking from the tone row remembers that tone for the emoji.
    function activate(index, copyOnly) {
        let e = root.items[index]
        if (!e) return
        let base = e.base ?? e
        if (e.base) {
            let next = Object.assign({}, root.tones)
            if (e.tone === base.char) delete next[base.char]
            else                      next[base.char] = e.tone
            root.tones = next
        }
        let text = root.display(e)
        root._record(base)
        root.hide()
        copier.paste   = !copyOnly && root.targetAddress !== ""
        // --sensitive: cliphist skips it, so emoji don't fill the clipboard history.
        copier.command = ["wl-copy", "--sensitive", "--", text]
        copier.running = true
    }

    Process {
        id: copier
        property bool paste: false
        onExited: if (paste) HyprlandService.pasteInto(root.targetAddress, root.targetClass)
    }
}
