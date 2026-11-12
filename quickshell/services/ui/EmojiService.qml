// services/ui/EmojiService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Data for the SUPER+. picker: the emoji, Nerd Font glyph and symbol tables, search, recents and skin tones.
Item {
    id: root

    // --- TABLES ---
    // assets/emoji.tsv from scripts/build_emoji.py: emoji, name, keywords, group, five tone variants.
    // assets/glyphs.tsv and symbols.tsv from scripts/build_glyphs.py: char, name, group.
    // Every item: { char, name, bare (name to match whole), keywords (footer), nameWords, words, group, tones, order }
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

    // Glyph sets with their own tab; the rest go under "other".
    readonly property var mainGlyphGroups: ["md", "fa", "cod", "dev", "oct", "weather", "linux"]

    function _codePoint(c) {
        return "U+" + c.codePointAt(0).toString(16).toUpperCase().padStart(4, "0")
    }

    function _rows(text) {
        return text.split("\n").filter(l => l !== "").map(l => l.split("\t"))
    }

    FileView {
        path:        Quickshell.shellPath("assets/emoji.tsv")
        printErrors: false
        onLoaded: {
            root.emoji = root._rows(text()).map((f, i) => {
                let nameWords = f[1].toLowerCase().split(/[\s:,]+/)
                return { set: "emoji", char: f[0], name: f[1], low: f[1].toLowerCase(), bare: f[1].toLowerCase(), keywords: f[2], nameWords: nameWords,
                         words: nameWords.concat(f[2].split(" ")), group: f[3], tones: f[4] ? f[4].split(",") : [], order: i }
            })
        }
    }

    // Glyph names are "md-clipboard_check": the set before the dash; search also matches the name without it.
    FileView {
        path:        Quickshell.shellPath("assets/glyphs.tsv")
        printErrors: false
        onLoaded: {
            root.glyphs = root._rows(text()).map((f, i) => {
                let words = f[1].toLowerCase().split(/[-_\s]+/)
                return { char: f[0], name: f[1], low: f[1].toLowerCase(),
                         bare: f[1].slice(f[1].indexOf("-") + 1).replace(/_/g, " ").toLowerCase(),
                         keywords: root._codePoint(f[0]) + " · " + (root.packNames[f[2]] ?? f[2]),
                         nameWords: words, words: words, group: f[2], tones: [], order: i }
            })
        }
    }

    FileView {
        path:        Quickshell.shellPath("assets/symbols.tsv")
        printErrors: false
        onLoaded: {
            root.symbols = root._rows(text()).map((f, i) => {
                let words = f[1].toLowerCase().split(/[\s-]+/)
                return { char: f[0], name: f[1], low: f[1].toLowerCase(), bare: f[1].toLowerCase(), keywords: root._codePoint(f[0]) + " · " + f[2],
                         nameWords: words, words: words, group: f[2], tones: [], order: i }
            })
        }
    }

    // --- ITEMS ---
    // A set's items for a category ("recent", "other" for glyphs, else a group) or a search query.
    function itemsFor(set, group, query) {
        let list = root.listFor(set)
        let q = query.trim().toLowerCase()
        if (q !== "") return root._search(list, q)
        if (group === "recent") {
            let now = Date.now()
            return list.filter(e => root.usage[e.char])
                .sort((a, b) => root._score(b, now) - root._score(a, now))
                .slice(0, 60)
        }
        if (group === "other") return list.filter(e => !root.mainGlyphGroups.includes(e.group))
        return list.filter(e => e.group === group)
    }

    function hasRecents(set) {
        return root.listFor(set).some(e => root.usage[e.char])
    }

    // Name equal, name start, name word start, keyword start, then name anywhere; recents, then table order inside each.
    // Every query word must start a word of the name or keywords. Names are lowercased once at load (`low`).
    function _search(list, q) {
        let words = q.split(/\s+/).filter(w => w)
        let now   = Date.now()
        let hits  = []
        for (let e of list) {
            let name = e.low
            if (!words.every(w => e.words.some(x => x.startsWith(w))) && !name.includes(q)) continue
            let tier = name === q || e.bare === q ? 0
                     : name.startsWith(q) || e.bare.startsWith(q) ? 1
                     : e.nameWords.some(x => x.startsWith(words[0])) ? 2
                     : e.words.some(x => x.startsWith(words[0])) ? 3
                     : 4
            hits.push({ e: e, tier: tier, score: root._score(e, now) })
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

    readonly property real _halfLifeMs: 7 * 24 * 3600 * 1000

    function _score(e, now) {
        let times = root.usage[e.char]
        if (!times) return 0
        return times.reduce((sum, t) => sum + Math.pow(0.5, (now - t) / root._halfLifeMs), 0)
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
