// services/system/AppIndexService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Installed apps for the launcher: fzf search, frecency, pins, run-mode command history, opened files, calc history, bang edits and running windows.
Item {
    id: root

    // --- APPS ---
    // Deduped by id: an app can ship the same entry in two data dirs.
    readonly property var apps: {
        let seen = {}
        return Array.from(DesktopEntries.applications.values).filter(a => {
            if (seen[a.id]) return false
            seen[a.id] = true
            return true
        })
    }

    function _clean(s) {
        return (s ?? "").replace(/[\t\n]/g, " ")
    }

    // fzf input, built once per app-list change: "index \t name \t genericName keywords".
    readonly property string candidates: apps.map((a, i) =>
        `${i}\t${_clean(a.name)}\t${_clean(a.genericName)} ${Array.from(a.keywords).map(_clean).join(" ")}`
    ).join("\n") + "\n"

    // --- SEARCH ---
    // Emits (query, rankedApps). Only the newest query is run; a stale result is never emitted.
    signal searched(string query, var results)

    property string _wanted: ""

    function search(query) {
        root._wanted = query
        if (!fzf.running) root._runFzf()
    }

    function _runFzf() {
        fzf.query   = root._wanted
        fzf.running = true
    }

    Process {
        id: fzf
        property string query: ""
        // fzf answers with line numbers into what it was given, so the app list it saw is kept for ranking:
        // a desktop-entry rescan mid-search would otherwise map them to the wrong apps.
        property var snapshot: []
        stdinEnabled: true
        command: ["fzf", "--filter", query, "--delimiter", "\t", "--nth", "2,3", "--tiebreak", "begin,length"]
        onStarted: {
            snapshot = root.apps
            write(root.candidates)
            stdinEnabled = false // closes stdin so fzf starts matching
        }
        onRunningChanged: {
            if (running) return
            stdinEnabled = true
            // Deferred so this run's output is handled before the query changes.
            Qt.callLater(() => { if (!fzf.running && fzf.query !== root._wanted) root._runFzf() })
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (fzf.query !== root._wanted) return
                let indexes = text.split("\n").filter(l => l !== "").map(l => parseInt(l))
                root.searched(fzf.query, root._rank(fzf.query, indexes, fzf.snapshot))
            }
        }
    }

    // Exact name, then name prefix, then word-start prefix, then the rest; frecency then fzf order inside each.
    // fzf also matches scattered letters across genericName and keywords ("nvim" in LibreOffice Draw's
    // "drawiNg Vector dIagraM"), so a hit that isn't a name match must have every query word as-is in that text.
    function _rank(query, indexes, apps) {
        let q     = query.trim().toLowerCase()
        let words = q.split(/\s+/)
        let now   = Date.now()
        return indexes.filter(i => apps[i]).map((i, order) => {
            let app  = apps[i]
            let name = app.name.toLowerCase()
            let tier = name === q ? 0
                     : name.startsWith(q) ? 1
                     : name.split(/[\s\-_.]+/).some(w => w.startsWith(q)) ? 2
                     : 3
            return { app: app, tier: tier, score: root._score(app.id, now), order: order }
        }).filter(r => r.tier < 3 || root._isSubsequence(q.replace(/\s+/g, ""), r.app.name.toLowerCase())
                                   || words.every(w => root._extraText(r.app).includes(w)))
          .sort((a, b) => a.tier - b.tier || b.score - a.score || a.order - b.order)
          .map(r => r.app)
    }

    function _isSubsequence(q, text) {
        let i = 0
        for (let c of text) if (c === q[i]) i++
        return i === q.length
    }

    function _extraText(app) {
        return `${app.genericName ?? ""} ${Array.from(app.keywords).join(" ")}`.toLowerCase()
    }

    // --- FRECENCY & PINS ---
    property var usage: ({}) // app id -> last launch timestamps (ms)
    property var pins:  []   // app ids, in pin order

    readonly property real _halfLifeMs: 7 * 24 * 3600 * 1000

    function _score(id, now) {
        let times = root.usage[id]
        if (!times) return 0
        return times.reduce((sum, t) => sum + Math.pow(0.5, (now - t) / root._halfLifeMs), 0)
    }

    function recordLaunch(id) {
        let next = Object.assign({}, root.usage)
        next[id] = (next[id] ?? []).concat(Date.now()).slice(-20)
        root.usage = next
        saveDelay.restart()
    }

    function isPinned(id) {
        return root.pins.includes(id)
    }

    function togglePin(id) {
        root.pins = root.isPinned(id) ? root.pins.filter(p => p !== id) : root.pins.concat(id)
        saveDelay.restart()
    }

    // Moves a pin up (-1) or down (+1); returns false at either end.
    function movePin(id, delta) {
        let i = root.pins.indexOf(id)
        let j = i + delta
        if (i < 0 || j < 0 || j >= root.pins.length) return false
        let next = root.pins.slice()
        next.splice(j, 0, next.splice(i, 1)[0])
        root.pins = next
        saveDelay.restart()
        return true
    }

    // Pins first, then the most-used apps.
    function homeList(limit) {
        let now    = Date.now()
        let pinned = root.pins.map(id => root.apps.find(a => a.id === id)).filter(a => a)
        let recent = root.apps
            .filter(a => !root.isPinned(a.id))
            .map(a => ({ app: a, score: root._score(a.id, now) }))
            .filter(r => r.score > 0)
            .sort((a, b) => b.score - a.score)
            .map(r => r.app)
        return pinned.concat(recent).slice(0, limit)
    }

    // --- COMMAND HISTORY ---
    property var commands: ({}) // command -> { times: [ms...], term: ran in a terminal }

    function _cmdScore(c, now) {
        return c.times.reduce((sum, t) => sum + Math.pow(0.5, (now - t) / root._halfLifeMs), 0)
    }

    function recordCommand(cmd, term) {
        let next = Object.assign({}, root.commands)
        next[cmd] = { times: (next[cmd]?.times ?? []).concat(Date.now()).slice(-20), term: term }
        // Keeps the 200 best so the file stays small.
        let now  = Date.now()
        let keys = Object.keys(next)
        if (keys.length > 200) {
            keys.sort((a, b) => root._cmdScore(next[a], now) - root._cmdScore(next[b], now))
            for (let k of keys.slice(0, keys.length - 200)) delete next[k]
        }
        root.commands = next
        saveDelay.restart()
    }

    function forgetCommand(cmd) {
        let next = Object.assign({}, root.commands)
        delete next[cmd]
        root.commands = next
        saveDelay.restart()
    }

    // Past commands containing the query: prefix, then word start, then anywhere; frecency inside each.
    function commandList(query, limit) {
        let q   = query.trim().toLowerCase()
        let now = Date.now()
        return Object.keys(root.commands)
            .map(cmd => {
                let low  = cmd.toLowerCase()
                let at   = low.indexOf(q)
                let tier = q === "" ? 0 : at === 0 ? 0 : at > 0 && /\s/.test(low[at - 1]) ? 1 : at > 0 ? 2 : -1
                return { cmd: cmd, term: root.commands[cmd].term, tier: tier, score: root._cmdScore(root.commands[cmd], now) }
            })
            .filter(r => r.tier >= 0)
            .sort((a, b) => a.tier - b.tier || b.score - a.score)
            .slice(0, limit)
    }

    // --- FILE HISTORY ---
    // Files and folders opened from the launcher's files tab; nothing else on this system records them.
    property var files: ({}) // path -> { times: [ms...], dir: is a folder }

    function recordFile(path, dir) {
        let next = Object.assign({}, root.files)
        next[path] = { times: (next[path]?.times ?? []).concat(Date.now()).slice(-20), dir: dir }
        let now  = Date.now()
        let keys = Object.keys(next)
        if (keys.length > 200) {
            keys.sort((a, b) => root._cmdScore(next[a], now) - root._cmdScore(next[b], now))
            for (let k of keys.slice(0, keys.length - 200)) delete next[k]
        }
        root.files = next
        saveDelay.restart()
    }

    function forgetFile(path) {
        let next = Object.assign({}, root.files)
        delete next[path]
        root.files = next
        saveDelay.restart()
    }

    // Most frecent first, as { path, dir }.
    function fileList(limit) {
        let now = Date.now()
        return Object.keys(root.files)
            .map(p => ({ path: p, dir: root.files[p].dir, score: root._cmdScore(root.files[p], now) }))
            .sort((a, b) => b.score - a.score)
            .slice(0, limit)
    }

    // --- CALC HISTORY ---
    // Results copied from the launcher, newest first; one entry per expression.
    property var calcs: [] // { expr, result, time }

    function recordCalc(expr, result) {
        root.calcs = [{ expr: expr, result: result, time: Date.now() }].concat(root.calcs.filter(c => c.expr !== expr)).slice(0, 50)
        saveDelay.restart()
    }

    function forgetCalc(expr) {
        root.calcs = root.calcs.filter(c => c.expr !== expr)
        saveDelay.restart()
    }

    // Past expressions starting with the query (all of them for an empty one).
    function calcList(query, limit) {
        let q = query.trim().toLowerCase().replace(/\s+/g, "")
        return root.calcs.filter(c => c.expr.toLowerCase().replace(/\s+/g, "").startsWith(q)).slice(0, limit)
    }

    // --- BANG EDITS ---
    // Changes made with `!bangs`, over UserConfig.launcherBangs: key -> { name, url }, or null for a removed default.
    property var bangEdits: ({})

    // defaults: UserConfig.launcherBangs. An edit that matches its default is dropped; removing an added bang deletes it.
    function setBang(key, name, url, defaults) {
        let next = Object.assign({}, root.bangEdits)
        let def  = defaults[key]
        if (def && def.name === name && def.url === url) delete next[key]
        else                                             next[key] = { name: name, url: url }
        root.bangEdits = next
        saveDelay.restart()
    }

    function removeBang(key, defaults) {
        let next = Object.assign({}, root.bangEdits)
        if (defaults[key]) next[key] = null
        else               delete next[key]
        root.bangEdits = next
        saveDelay.restart()
    }

    readonly property string statePath: Quickshell.env("HOME") + "/.local/state/quickshell/launcher.json"

    Process {
        running: true
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/quickshell"]
    }

    FileView {
        id:          stateFile
        path:        root.statePath
        printErrors: false
        onLoaded: {
            try {
                let data = JSON.parse(text())
                root.usage = data.usage ?? {}
                root.pins  = data.pins ?? []
                root.commands = data.commands ?? {}
                root.files    = data.files ?? {}
                root.calcs    = data.calcs ?? []
                root.bangEdits = data.bangs ?? {}
            } catch (e) {
                // Saving over it would wipe frecency, pins and history: keep a copy and stop saving this session.
                if (text().trim() === "") return
                root._loadFailed = true
                console.warn("[AppIndexService] launcher.json is unreadable; kept a .bad copy, not saving until fixed:", e)
                Quickshell.execDetached(["cp", root.statePath, root.statePath + ".bad-" + Date.now()])
            }
        }
    }

    property bool _loadFailed: false

    Timer {
        id:          saveDelay
        interval:    1000
        onTriggered: if (!root._loadFailed) stateFile.setText(JSON.stringify({ usage: root.usage, pins: root.pins, commands: root.commands, files: root.files, calcs: root.calcs, bangs: root.bangEdits }))
    }

    // --- RUNNING WINDOWS ---
    function _windowClass(t) {
        return (t.wayland?.appId || t.lastIpcObject?.class || "").toLowerCase()
    }

    function _keysFor(app) {
        return [app.startupClass, app.id, app.id.split(".").pop()]
            .filter(k => k).map(k => k.toLowerCase())
    }

    readonly property var runningClasses: {
        let set = {}
        for (let t of Hyprland.toplevels.values) set[root._windowClass(t)] = true
        return set
    }

    function isRunning(app) {
        return root._keysFor(app).some(k => root.runningClasses[k])
    }

    // Window class -> app, for naming and iconing windows.
    readonly property var classApps: {
        let map = {}
        for (let a of root.apps) for (let k of root._keysFor(a)) if (!map[k]) map[k] = a
        return map
    }

    function appForWindow(t) {
        return root.classApps[root._windowClass(t)] ?? null
    }

    function _byFocus(list) {
        return list.sort((a, b) => (a.lastIpcObject?.focusHistoryID ?? 1000) - (b.lastIpcObject?.focusHistoryID ?? 1000))
    }

    // The app's windows, most recently focused first.
    function windowsFor(app) {
        let keys = root._keysFor(app)
        return root._byFocus(Array.from(Hyprland.toplevels.values).filter(t => keys.includes(root._windowClass(t))))
    }

    // Windows whose title contains the query, most recently focused first.
    function windowsMatching(query) {
        let q = query.trim().toLowerCase()
        if (q.length < 2) return []
        return root._byFocus(Array.from(Hyprland.toplevels.values).filter(t => (t.title ?? "").toLowerCase().includes(q)))
    }

    // The app's most recently focused window, or null.
    function windowFor(app) {
        let keys = root._keysFor(app)
        let best = null
        let bestHistory = Infinity
        for (let t of Hyprland.toplevels.values) {
            if (!keys.includes(root._windowClass(t))) continue
            let history = t.lastIpcObject?.focusHistoryID ?? 1000
            if (history < bestHistory) {
                best = t
                bestHistory = history
            }
        }
        return best
    }
}
