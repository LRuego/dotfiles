// services/ui/EmojiService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.system

// Data for the SUPER+. picker: the emoji, Nerd Font glyph and symbol tables, search, recents and skin tones.
Item {
    id: root

    // --- TABLES ---
    // assets/emoji.tsv from scripts/build_emoji.py: emoji, name, keywords, group, five tone variants.
    // assets/glyphs.tsv and symbols.tsv from scripts/build_glyphs.py: char, name, group.
    // Every item: { set, char, name, low, bare (name to match whole), keywords (footer), nameWords, group, section, tones, order }
    property var emoji:   []
    property var glyphs:  []
    property var symbols: []

    function listFor(set) {
        return set === "glyphs" ? root.glyphs : set === "symbols" ? root.symbols : root.emoji
    }

    readonly property var packNames: ({
        md: "Material Design", fa: "Font Awesome", fae: "Font Awesome extension", dev: "Devicons", cod: "Codicons",
        oct: "Octicons", seti: "Seti UI", weather: "Weather Icons", linux: "Font Logos", custom: "Custom",
        pl: "Powerline", ple: "Powerline Extra", pom: "Pomicons", extra: "Extra", indentation: "Indentation"
    })

    // Each set's sections in order; glyph sets without their own section go under "other".
    readonly property var sectionKeys: ({
        emoji:   ["smileys", "people", "animals", "food", "travel", "activities", "objects", "symbols", "flags"],
        symbols: ["arrows", "math", "punct", "greek", "super", "currency", "box", "shapes"],
        glyphs:  ["md", "fa", "cod", "dev", "oct", "weather", "linux", "other"]
    })

    function _codePoint(c) {
        return "U+" + c.codePointAt(0).toString(16).toUpperCase().padStart(4, "0")
    }

    function _rows(text) {
        return text.split("\n").filter(l => l !== "").map(l => l.split("\t"))
    }

    // Loads a table: items, its search index and its sections, all built once.
    function _load(set, items, words) {
        root._index[set] = root._buildIndex(items, words)
        root._sections[set] = root.sectionKeys[set].map(k => ({ key: k, items: items.filter(e => e.section === k) }))
        root[set] = items
    }

    FileView {
        path:        Quickshell.shellPath("assets/emoji.tsv")
        printErrors: false
        onLoaded: {
            let words = []
            root._load("emoji", root._rows(text()).map((f, i) => {
                let nameWords = f[1].toLowerCase().split(/[\s:,]+/)
                words.push(nameWords.concat(f[2].split(" ")))
                return { set: "emoji", char: f[0], name: f[1], low: f[1].toLowerCase(), bare: f[1].toLowerCase(), keywords: f[2],
                         nameWords: nameWords, group: f[3], section: f[3], tones: f[4] ? f[4].split(",") : [], order: i }
            }), words)
        }
    }

    // Glyph names are "md-clipboard_check": the set before the dash; search also matches the name without it.
    FileView {
        path:        Quickshell.shellPath("assets/glyphs.tsv")
        printErrors: false
        onLoaded: {
            let main  = root.sectionKeys.glyphs
            let words = []
            root._load("glyphs", root._rows(text()).map((f, i) => {
                let w = f[1].toLowerCase().split(/[-_\s]+/)
                words.push(w)
                return { set: "glyphs", char: f[0], name: f[1], low: f[1].toLowerCase(),
                         bare: f[1].slice(f[1].indexOf("-") + 1).replace(/_/g, " ").toLowerCase(),
                         keywords: root._codePoint(f[0]) + " · " + (root.packNames[f[2]] ?? f[2]),
                         nameWords: w, group: f[2], section: main.includes(f[2]) ? f[2] : "other", tones: [], order: i }
            }), words)
        }
    }

    FileView {
        path:        Quickshell.shellPath("assets/symbols.tsv")
        printErrors: false
        onLoaded: {
            let words = []
            root._load("symbols", root._rows(text()).map((f, i) => {
                let w = f[1].toLowerCase().split(/[\s-]+/)
                words.push(w)
                return { set: "symbols", char: f[0], name: f[1], low: f[1].toLowerCase(), bare: f[1].toLowerCase(),
                         keywords: root._codePoint(f[0]) + " · " + f[2], nameWords: w, group: f[2], section: f[2],
                         tones: [], order: i }
            }), words)
        }
    }

    // --- SECTIONS ---
    property var _sections: ({})

    // A set's sections ({ key, items }): "recent" (its own recents, if any), then its categories.
    function sectionsFor(set) {
        let recent = root.recentFor(set)
        return (recent.length > 0 ? [{ key: "recent", items: recent }] : []).concat(root._sections[set] ?? [])
    }

    function recentFor(set) {
        let now = Date.now()
        return root.listFor(set).filter(e => root.usage[e.char])
            .sort((a, b) => root._score(b, now) - root._score(a, now))
            .slice(0, root.recentCount)
    }

    readonly property int recentCount: 20 // two rows

    function hasRecents(set) {
        return root.listFor(set).some(e => root.usage[e.char])
    }

    // --- SEARCH ---
    // Per set, every item's words in one string ("\x01 word word …"), so a word start is one native indexOf scan
    // instead of a loop over 10k word arrays (~1 ms for the glyphs instead of 15–60 ms). `names` is the same for the
    // whole lowercased names, for the "name anywhere" fallback.
    property var _index: ({})

    function _buildIndex(items, words) {
        let hay = [], names = [], starts = [], nameStarts = [], pos = 0, npos = 0
        for (let i = 0; i < items.length; i++) {
            let h = "\x01 " + words[i].join(" ")
            let n = "\x01" + items[i].low
            starts.push(pos)
            nameStarts.push(npos)
            hay.push(h)
            names.push(n)
            pos  += h.length
            npos += n.length
        }
        return { hay: hay.join(""), names: names.join(""), starts: starts, nameStarts: nameStarts }
    }

    // Item indexes whose segment of `text` contains `needle`, ascending, each once.
    function _scan(text, starts, needle) {
        let out = [], item = 0, i = text.indexOf(needle)
        while (i >= 0) {
            while (item + 1 < starts.length && starts[item + 1] <= i) item++
            out.push(item)
            // The next hit can only count in a later item.
            i = item + 1 < starts.length ? text.indexOf(needle, starts[item + 1]) : -1
        }
        return out
    }

    // A set's items for a query. Every query word must start a word of the name or keywords, or the whole query be in
    // the name. Ranked: name equal, name start, a name word start, a keyword start, then name anywhere; recents, then
    // table order inside each.
    function search(set, query) {
        let q    = query.trim().toLowerCase()
        let list = root.listFor(set)
        let idx  = root._index[set]
        if (q === "" || !idx) return []
        let words = q.split(/\s+/)
        let hit   = null
        for (let w of words) {
            let found = new Set(root._scan(idx.hay, idx.starts, " " + w))
            hit = hit ? new Set([...hit].filter(i => found.has(i))) : found
            if (hit.size === 0) break
        }
        for (let i of root._scan(idx.names, idx.nameStarts, q)) hit.add(i)

        let now  = Date.now()
        let hits = []
        for (let i of hit) {
            let e    = list[i]
            let name = e.low
            let tier = name === q || e.bare === q ? 0
                     : name.startsWith(q) || e.bare.startsWith(q) ? 1
                     : e.nameWords.some(x => x.startsWith(words[0])) ? 2
                     : idx.hay.indexOf(" " + words[0], idx.starts[i]) < (idx.starts[i + 1] ?? idx.hay.length) ? 3
                     : 4
            hits.push({ e: e, tier: tier, score: root.usage[e.char] ? root._score(e, now) : 0 })
        }
        return hits.sort((a, b) => a.tier - b.tier || b.score - a.score || a.e.order - b.e.order).map(h => h.e)
    }

    // --- SKIN TONES ---
    // The base and its five variants, each pointing back at the base.
    function toneItems(base) {
        return [base.char].concat(base.tones).map(t => Object.assign({}, base, { tone: t, base: base }))
    }

    // The variant to show and type: the tone item's own, the remembered tone, else the char itself.
    function display(e) {
        return e.tone ?? root.tones[e.char] ?? e.char
    }

    // Picking the base itself forgets the tone.
    function setTone(base, tone) {
        let next = Object.assign({}, root.tones)
        if (tone === base.char) delete next[base.char]
        else                    next[base.char] = tone
        root.tones = next
        saveDelay.restart()
    }

    // --- RECENTS ---
    // Saved to ~/.local/state/quickshell/emoji.json: base char -> last 20 use times; base -> chosen tone variant.
    // Glyphs and symbols share the usage map; each set's recent tab lists only its own.
    property var usage: ({})
    property var tones: ({})

    function _score(e, now) {
        return Frecency.score(root.usage[e.char], now)
    }

    function record(e) {
        let next = Object.assign({}, root.usage)
        next[e.char] = (next[e.char] ?? []).concat(Date.now()).slice(-20)
        root.usage = next
        saveDelay.restart()
    }

    function forget(e) {
        if (!e || !root.usage[e.char]) return
        let next = Object.assign({}, root.usage)
        delete next[e.char]
        root.usage = next
        saveDelay.restart()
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
            } catch (e) {
                // Saving over it would lose recents and tone choices: keep a copy and stop saving this session.
                if (text().trim() === "") return
                root._loadFailed = true
                console.warn("[EmojiService] emoji.json is unreadable; kept a .bad copy, not saving until fixed:", e)
                Quickshell.execDetached(["cp", stateFile.path, stateFile.path + ".bad-" + Date.now()])
            }
        }
    }

    property bool _loadFailed: false

    Timer {
        id:          saveDelay
        interval:    1000
        onTriggered: if (!root._loadFailed) stateFile.setText(JSON.stringify({ usage: root.usage, tones: root.tones }))
    }

    // --- COPY ---
    // sensitive: cliphist skips it, so picks don't fill the clipboard history.
    function copyCommand(text, sensitive) {
        return ["wl-copy"].concat(sensitive ? ["--sensitive"] : []).concat(["--", text])
    }
}
