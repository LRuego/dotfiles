// services/system/AurReviewService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "aurRules.js" as AurRules

// The launcher's AUR review: for each AUR package about to be built, the asked-for ones and the AUR dependencies paru
// would build with them (scripts/aur_deps.sh), what its build files change since you last approved it
// (scripts/aur_review.sh), lines flagged by aurRules.js, and badges from the AUR's package data (new, orphaned, few
// votes, maintainer changed, flagged out of date). Approvals are kept in aur-reviewed.json.
Singleton {
    id: root

    // { name, base, status: "loading" | "ready" | "error", error, head, first: no earlier version to compare with,
    //   approvedBefore: the diff starts at your last approval (else at your last build), files (aurRules.review),
    //   flagged: flagged line count, badges: [text], decision: "" | "approve" | "skip",
    //   dep: an AUR dependency (not asked for), neededBy: the package that pulls it in, roots: the asked-for packages
    //   it's built for }
    property var items: []
    // False while the dependencies are still being worked out.
    property bool depsReady: false
    readonly property bool decided: root.depsReady && root.items.length > 0 && root.items.every(i => i.decision !== "")
    // Asked-for packages only: dependencies aren't paru arguments, skipping one skips what needs it.
    readonly property var  approved: root.items.filter(i => !i.dep && i.decision === "approve").map(i => i.name)
    readonly property var  skipped:  root.items.filter(i => !i.dep && i.decision === "skip").map(i => i.name)

    property var _reviewed: ({}) // pkgbase -> { commit, maintainer, at }
    property var _queue:    []   // indexes still to fetch

    readonly property string _statePath: Quickshell.env("HOME") + "/.local/state/quickshell/aur-reviewed.json"

    function _item(name, extra) {
        return Object.assign({ name: name, base: name, status: "loading", error: "", head: "", first: false, files: [],
                               flagged: 0, badges: [], decision: "", maintainer: null, dep: false, neededBy: "",
                               roots: [] }, extra ?? {})
    }

    function start(names) {
        root.items     = names.map(n => root._item(n))
        root._queue    = []
        root.depsReady = false
        depsProc.command = [Quickshell.shellPath("scripts/aur_deps.sh")].concat(names)
        depsProc.running = true
    }

    function clear() {
        root.items     = []
        root._queue    = []
        root.depsReady = false
        depsProc.running = false
    }

    function decide(index, decision) {
        let item = root.items[index]
        if (!item || item.status === "loading") return
        root._set(index, { decision: decision })
        if (decision === "skip") root._cascadeSkip(item)
        if (decision !== "approve" || item.status !== "ready") return
        let next = Object.assign({}, root._reviewed)
        next[item.base] = { commit: item.head, maintainer: item.maintainer, at: new Date().toISOString() }
        root._reviewed = next
        stateFile.setText(JSON.stringify(root._reviewed, null, 1))
    }

    // Skipping a dependency skips the packages it's built for; a dependency none of whose packages are left is skipped too.
    function _cascadeSkip(item) {
        let off   = item.dep ? item.roots : [item.name]
        let items = root.items.map(x => !x.dep && off.includes(x.name) && x.decision !== "skip"
                                        ? Object.assign({}, x, { decision: "skip" }) : x)
        let gone  = items.filter(x => !x.dep && x.decision === "skip").map(x => x.name)
        root.items = items.map(x => x.dep && x.decision === "" && x.roots.every(r => gone.includes(r))
                                    ? Object.assign({}, x, { decision: "skip" }) : x)
    }

    function _set(index, change) {
        let next = root.items.slice()
        next[index] = Object.assign({}, next[index], change)
        root.items = next
    }

    FileView {
        id:          stateFile
        path:        root._statePath
        printErrors: false
        onLoaded: {
            try { root._reviewed = JSON.parse(text()) } catch (e) { root._reviewed = {} }
        }
    }

    // --- DEPENDENCIES ---
    // What paru would build alongside: listed after the asked-for packages and reviewed the same way. If the AUR can't
    // be asked, the review goes on with a badge on each package instead.
    Process {
        id: depsProc
        stdout: StdioCollector {
            onStreamFinished: {
                let err  = text.split("\n").find(l => l.startsWith("::error "))
                let deps = []
                for (let line of text.split("\n")) {
                    if (!line.startsWith("::dep ")) continue
                    let [name, by, roots] = line.slice(6).split("\t")
                    deps.push(root._item(name, { dep: true, neededBy: by ?? "", roots: (roots ?? "").split(",").filter(r => r) }))
                }
                root.items = err ? root.items.map(x => Object.assign({}, x, { badges: x.badges.concat(["couldn't check its AUR dependencies"]) }))
                                 : root.items.concat(deps)
                root.depsReady   = true
                infoProc.names   = root.items.map(x => x.name)
                infoProc.running = true
            }
        }
    }

    // --- AUR PACKAGE DATA ---
    // One RPC call for every package: its base (the clone's name) and the facts the badges come from.
    Process {
        id: infoProc
        property var names: []
        command: ["curl", "-sS", "--max-time", "20", "https://aur.archlinux.org/rpc/v5/info?" + names.map(n => "arg[]=" + encodeURIComponent(n)).join("&")]
        stdout: StdioCollector {
            onStreamFinished: {
                let byName = {}
                try {
                    for (let r of JSON.parse(text).results ?? []) byName[r.Name] = r
                } catch (e) {}
                let now = Date.now() / 1000
                root.items = root.items.map(item => {
                    let r = byName[item.name]
                    if (!r) return Object.assign({}, item, { status: "error", error: "not found on the AUR" })
                    let seen   = root._reviewed[r.PackageBase]
                    let badges = []
                    if (now - r.FirstSubmitted < 30 * 86400) badges.push("new package (" + Math.floor((now - r.FirstSubmitted) / 86400) + " days)")
                    if (!r.Maintainer) badges.push("orphaned")
                    else if (seen?.maintainer && seen.maintainer !== r.Maintainer) badges.push(`maintainer changed: ${seen.maintainer} → ${r.Maintainer}`)
                    if (r.NumVotes < 10) badges.push(r.NumVotes === 1 ? "1 vote" : `${r.NumVotes} votes`)
                    if (r.OutOfDate) badges.push("flagged out of date")
                    return Object.assign({}, item, { base: r.PackageBase, maintainer: r.Maintainer ?? "", badges: item.badges.concat(badges),
                                                     approvedBefore: !!seen?.commit })
                })
                root._queue = root.items.map((item, i) => i).filter(i => root.items[i].status === "loading")
                root._next()
            }
        }
        onExited: code => {
            if (code === 0) return
            root.items = root.items.map(item => Object.assign({}, item, { status: "error", error: "couldn't reach the AUR" }))
        }
    }

    // --- BUILD FILES ---
    // One package at a time; packages sharing a base share its diff.
    function _next() {
        if (root._queue.length === 0 || diffProc.running) return
        let i = root._queue[0]
        root._queue = root._queue.slice(1)
        let done = root.items.find(x => x.base === root.items[i].base && x.status === "ready")
        if (done) {
            root._set(i, { status: "ready", head: done.head, first: done.first, files: done.files, flagged: done.flagged })
            return root._next()
        }
        diffProc.index   = i
        diffProc.command = [Quickshell.shellPath("scripts/aur_review.sh"), root.items[i].base, root._reviewed[root.items[i].base]?.commit ?? ""]
        diffProc.running = true
    }

    Process {
        id: diffProc
        property int index: -1
        stdout: StdioCollector {
            onStreamFinished: {
                let i     = diffProc.index
                let cut   = text.indexOf("::diff\n")
                let head  = (cut >= 0 ? text.slice(0, cut) : text).split("\n")
                let err   = head.find(l => l.startsWith("::error "))
                if (err || cut < 0) return root._set(i, { status: "error", error: err ? err.slice(8) : "couldn't read its build files" })
                let first = head.includes("::base none")
                let old   = head.filter(l => l.startsWith("::oldhost ")).map(l => l.slice(10))
                let files = AurRules.review(text.slice(cut + 7), old, first)
                let flagged = 0
                for (let f of files) {
                    if (f.note !== "") flagged++
                    for (let l of f.lines) if (l.reasons.length > 0) flagged++
                }
                root._set(i, { status: "ready", head: (head.find(l => l.startsWith("::head ")) ?? "").slice(7),
                               first: first, files: files, flagged: flagged })
            }
        }
        onExited: Qt.callLater(root._next)
    }
}
