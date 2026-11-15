// components/launcher/LauncherPackages.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.system
import qs.services.ui

// The launcher's packages tab: a table of pending updates or packages (repos searched in memory, the AUR through its
// API), filtered by repo or installed, sortable, with several packages marked for one job. It opens in navigation like
// the clipboard and emoji pickers (letters are commands, Tab searches). Then the steps of a job: confirm, review the
// AUR packages it builds, the sudo password (typed, the only step that searches), and the job's live log (the job
// itself runs detached, see UpdateService). While it waits on you (review, password), closing asks first.
Scope {
    id: root

    required property var launcher

    // --- STEPS ---
    // "" (the table, or the job's log while one is shown), "confirm", "review", "password", "leave".
    property string step:    ""
    property string _back:   "" // where "leave" returns to
    property var    plan:    null // { title, question, command, yes, args, aur: names to review }
    property string pwError: ""

    readonly property bool needsYou:   ["review", "password", "leave"].includes(root.step)
    readonly property bool showingJob: root.step === "" && !["", "badpw"].includes(UpdateService.jobState)
    readonly property bool jobRunning: ["starting", "running"].includes(UpdateService.jobState)
    readonly property bool password:   root.step === "password"
    // The table, where typed text searches (never in the password step).
    readonly property bool tableMode:  root.step === "" && !root.showingJob

    readonly property string placeholder:    root.password ? "sudo password" : "Search packages"
    readonly property string navPlaceholder: root.step === "review" ? "Reviewing AUR packages"
                                           : root.tableMode ? "Tab to search" : ""

    // Only the password step types; every other step navigates.
    // Read step itself: `password` (bound to it) may still hold the old value here.
    onStepChanged: root.launcher.searching = root.step === "password"

    // Esc or a click outside while the job waits on you: ask first.
    function holdClose() {
        if (!["review", "password"].includes(root.step)) return false
        root._ask()
        return true
    }

    function _ask() {
        root._back = root.step
        if (root.password) root.launcher.query = ""
        root.step  = "leave"
    }

    function cancel() {
        if (root.password) root.launcher.query = ""
        root.step    = ""
        root.plan    = null
        root.pwError = ""
        AurReviewService.clear()
    }

    // The launcher closed without asking (IPC close): nothing waits half-done, and the field never keeps a password.
    function onClosed() {
        if (root.password) root.launcher.query = ""
        if (root.needsYou || root.step === "confirm") root.cancel()
        root.marked = ({})
    }

    function opened() {
        UpdateService.loadIndex(false)
    }

    // Typing searches the AUR (the repos are searched in memory by `rows`).
    function refresh(q) {
        if (root.tableMode && ["", "aur"].includes(root.filter)) UpdateService.searchAur(q)
    }

    Connections {
        target: UpdateService
        function onJobStateChanged() {
            if (UpdateService.jobState === "badpw") {
                UpdateService.dismissJob()
                root.pwError = "Wrong password, try again (3 misses lock sudo for a while)"
                root.step    = "password"
            } else if (["done", "failed"].includes(UpdateService.jobState)) {
                root.plan = null
                AurReviewService.clear()
            }
        }
    }

    // --- FILTER & SORT ---
    // Chips over the table; [ / ] (Ctrl+F / Ctrl+Shift+F while searching) cycle them. "installed" with no query lists
    // what you installed on purpose (pacman -Qe), the place to remove things from.
    // official vs AUR is the trust line (only the AUR gets reviewed); core/extra/multilib stay visible in the Repo column.
    readonly property var filters: [{ key: "", label: "all" }, { key: "official", label: "official" }, { key: "aur", label: "aur" },
                                    { key: "installed", label: "installed" }]
    property string filter: ""

    function setFilter(key) {
        root.filter = key
        root.launcher.selected = 0
        root.refresh(root.launcher.query)
    }

    function cycleFilter(delta) {
        let i = root.filters.findIndex(f => f.key === root.filter)
        root.setFilter(root.filters[(i + delta + root.filters.length) % root.filters.length].key)
    }

    // s (Ctrl+S while searching) cycles the sort the current view offers; "best" is relevance (search) or repo order
    // (pending).
    property string _sortWanted: "best"
    // A view that doesn't offer the chosen sort (size only fits pending) uses its own default.
    readonly property string sortKey: root.sorts.includes(root._sortWanted) ? root._sortWanted : "best"
    readonly property var sorts: root._view === "pending" ? ["best", "name", "size"] : ["best", "name", "repo", "updated", "votes"]

    // core, extra, multilib, any other repo, then the AUR.
    function _repoRank(repo) {
        let i = ["core", "extra", "multilib"].indexOf(repo)
        return i >= 0 ? i : repo === "aur" ? 4 : 3
    }

    function _byRepo(a, b) {
        return root._repoRank(a.repo) - root._repoRank(b.repo) || a.repo.localeCompare(b.repo) || a.name.localeCompare(b.name)
    }

    function cycleSort() {
        let i = root.sorts.indexOf(root.sortKey)
        root._sortWanted = root.sorts[(i + 1) % root.sorts.length]
        root.launcher.selected = 0
    }

    // --- MARKS ---
    // Space (Ctrl+Space while searching) marks a package and moves on; Enter or d then act on every marked one in one job.
    property var marked: ({}) // key -> package

    readonly property var markedList: Object.keys(root.marked).map(k => root.marked[k])

    function toggleMark(row) {
        if (row?.kind !== "pkg") return
        let next = Object.assign({}, root.marked)
        if (next[row.key]) delete next[row.key]
        else               next[row.key] = row.pkg
        root.marked = next
        root.launcher.move(1)
    }

    // --- PLANS ---
    function _start(plan) {
        root.plan    = plan
        root.pwError = ""
        root.step    = "confirm"
        root.marked  = ({})
        root.launcher.selected = 0
    }

    function _names(pkgs) {
        let names = pkgs.map(p => p.name)
        return names.length <= 3 ? names.join(", ") : `${names.slice(0, 3).join(", ")} and ${names.length - 3} more`
    }

    // What the update row covers under the current filter: everything (-Syu), the repos only (-Syu --repo: still a full
    // upgrade of every official package, so no partial upgrade), or the AUR only (-Sua).
    readonly property var upgradeScope: {
        let official = UpdateService.extraUpdates.length
        let aur      = UpdateService.aurUpdates.length
        switch (root.filter) {
        case "":         return { label: "all", count: official + aur, args: ["-Syu"], aur: true }
        case "official": return { label: "official", count: official, args: ["-Syu", "--repo"], aur: false }
        case "aur":      return { label: "AUR", count: aur, args: ["-Sua"], aur: true }
        default:         return null
        }
    }

    function upgradeAll() {
        let s = root.upgradeScope
        if (!s || s.count === 0) return
        let what = s.label === "all" ? "" : s.label + " "
        root._start({ title: `Updating ${s.count} ${what}package${s.count === 1 ? "" : "s"}`,
                      question: `Update all ${s.count} ${what}packages?`, command: "paru " + s.args.join(" "), yes: "Update",
                      args: s.args, aur: s.aur ? UpdateService.aurUpdates.map(p => p.name) : [], upgrade: s.count })
    }

    function install(pkgs) {
        let aur  = pkgs.filter(p => p.repo === "aur").map(p => p.name)
        let all  = pkgs.every(p => p.installed !== "")
        let one  = pkgs.length === 1
        root._start({ title: one ? `Installing ${pkgs[0].name}` : `Installing ${pkgs.length} packages`,
                      question: `${all ? "Reinstall" : "Install"} ${root._names(pkgs)}?`,
                      command: "paru -S " + pkgs.map(p => p.name).join(" "),
                      yes: all ? "Reinstall" : "Install", args: ["-S"].concat(pkgs.map(p => p.name)), aur: aur })
    }

    function remove(pkgs) {
        pkgs = pkgs.filter(p => p.installed !== "")
        if (pkgs.length === 0) return
        root._start({ title: pkgs.length === 1 ? `Removing ${pkgs[0].name}` : `Removing ${pkgs.length} packages`,
                      question: `Remove ${root._names(pkgs)}?`,
                      command: "paru -Rns " + pkgs.map(p => p.name).join(" ") + "  ·  also their unneeded dependencies",
                      yes: "Remove", args: ["-Rns"].concat(pkgs.map(p => p.name)), aur: [] })
    }

    function answer(yes) {
        if (root.step === "leave") {
            if (!yes) return root.step = root._back
            root.cancel()
            root.launcher.hide()
        } else if (root.step === "confirm") {
            if (!yes) return root.cancel()
            if (root.plan.aur.length > 0) {
                AurReviewService.start(root.plan.aur)
                root.step = "review"
            } else {
                root._askPassword()
            }
            root.launcher.selected = 0
        }
    }

    // --- REVIEW ---
    function decide(decision) {
        let i = root.launcher.selected
        AurReviewService.decide(i, decision)
        let items = AurReviewService.items
        if (AurReviewService.decided) return Qt.callLater(root._reviewed)
        // On to the next package still waiting.
        for (let k = 1; k <= items.length; k++) {
            let j = (i + k) % items.length
            if (items[j].decision === "") return root.launcher.selected = j
        }
    }

    function _reviewed() {
        if (root.step !== "review") return
        let skipped = AurReviewService.skipped
        let upgrade = root.plan.upgrade !== undefined
        let left    = upgrade ? root.plan.upgrade - skipped.length : root.plan.args.length - 1 - skipped.length
        if (left <= 0) {
            root.cancel()
            return
        }
        // A skipped package is ignored by an upgrade and left out of an install.
        let args = upgrade ? root.plan.args.concat(skipped.length > 0 ? ["--ignore", skipped.join(",")] : [])
                           : root.plan.args.filter(a => !skipped.includes(a))
        root.plan = Object.assign({}, root.plan, { args: args.concat(["--skipreview"]) })
        root._askPassword()
    }

    function _askPassword() {
        root.launcher.query = ""
        root.step = "password"
    }

    function _submit() {
        let pw = root.launcher.query
        if (pw === "") return
        root.launcher.query = "" // still the password step here, so nothing searches it
        root.step    = ""
        root.pwError = ""
        UpdateService.startJob(root.plan.title, root.plan.args, pw)
    }

    // --- BUSY DOTS ---
    // Anything still working (the update check, the AUR search, a review fetch, a starting job) cycles 0-3 dots, like
    // the Bluetooth menu's "Scanning".
    readonly property bool _aurSearching: root._view === "search" && ["", "aur"].includes(root.filter)
                                          && root.launcher.query.trim().length >= 2 && UpdateService.aurFor !== root.launcher.query.trim()
    readonly property bool busy: root.launcher.open === true && root.launcher.tab === "packages"
                                 && (UpdateService.checking || root._aurSearching || UpdateService.jobState === "starting"
                                     || (root.step === "review" && AurReviewService.items.some(i => i.status === "loading")))
    property int dots: 0

    Timer {
        interval:    400
        repeat:      true
        running:     root.busy
        onTriggered: root.dots = (root.dots + 1) % 4
        onRunningChanged: root.dots = 0
    }

    function _busy(text) {
        return text + ".".repeat(root.dots)
    }

    // --- TABLE ---
    // What the table shows: "pending" (no query), "installed" (no query, installed filter) or "search".
    readonly property string _view: root.launcher.query.trim() !== "" ? "search" : root.filter === "installed" ? "installed" : "pending"

    readonly property var columns: root._view === "pending"
        ? [{ key: "name", title: "Name", width: 0, sort: "name" }, { key: "version", title: "Version", width: 230 },
           { key: "repo", title: "Repo", width: 70, sort: "best" }, { key: "size", title: "Size", width: 70, align: "right", sort: "size" }]
        : [{ key: "name", title: "Name", width: 0, sort: "name" }, { key: "version", title: "Version", width: 150 },
           { key: "repo", title: "Repo", width: 70, sort: "repo" }, { key: "votes", title: "★ / ✓", width: 60, align: "right", sort: "votes" },
           { key: "updated", title: "Updated", width: 84, sort: "updated" }]

    readonly property string _checked: {
        NotificationService.minuteTick // re-reads every minute
        if (UpdateService.checking) return root._busy("checking")
        let t = Date.parse(UpdateService.lastChecked)
        if (isNaN(t)) return "not checked yet"
        let m = Math.floor((Date.now() - t) / 60000)
        return m < 1 ? "checked just now" : m < 60 ? `checked ${m}m ago` : `checked ${Math.floor(m / 60)}h ago`
    }

    function _size(bytes) {
        if (!bytes) return ""
        let u = ["B", "K", "M", "G"]
        let i = Math.min(3, Math.floor(Math.log(bytes) / Math.log(1024)))
        return (bytes / Math.pow(1024, i)).toFixed(i >= 2 ? 1 : 0) + u[i]
    }

    function _date(s) {
        return s ? new Date(s * 1000).toISOString().slice(0, 10) : ""
    }

    function _pkgRow(p) {
        return { key: `pkg:${p.repo}/${p.name}`, kind: "pkg", pkg: p, warn: !!p.outOfDate,
                 cells: { name: p.name, version: p.installed !== "" && p.installed !== p.version ? `${p.installed} → ${p.version}` : p.version,
                          repo: p.repo, votes: p.installed !== "" ? "✓" : p.votes >= 0 ? String(p.votes) : "",
                          updated: root._date(p.date) } }
    }

    function _hint(title, subtitle, warn) {
        return { key: "hint:" + title, kind: "hint", title: title, subtitle: subtitle, glyph: "󰏗", warn: !!warn }
    }

    // The table's packages for the view, filter and sort, before the 300-row cut; `found` counts them.
    readonly property var _packages: {
        if (root.launcher.open !== true || !root.tableMode) return []
        let q = root.launcher.query.trim()
        let f = root.filter

        if (root._view === "pending") {
            let list = UpdateService.extraUpdates.map(p => Object.assign({ repo: p.isCore ? "core" : "" }, p))
                .concat(UpdateService.aurUpdates.map(p => Object.assign({}, p, { repo: "aur" })))
            // checkupdates doesn't name the repo; the index does.
            let repoOf = {}
            for (let p of UpdateService.repoIndex) repoOf[p.name] = p.repo
            list = list.map(p => Object.assign({}, p, { repo: p.repo || repoOf[p.name] || "" }))
            if (f === "official") list = list.filter(p => p.repo !== "aur")
            if (f === "aur")      list = list.filter(p => p.repo === "aur")
            if (root.sortKey === "best") list.sort(root._byRepo)
            if (root.sortKey === "name") list.sort((a, b) => a.name.localeCompare(b.name))
            if (root.sortKey === "size") list.sort((a, b) => (UpdateService.pendingSizes[b.name] ?? 0) - (UpdateService.pendingSizes[a.name] ?? 0))
            return list
        }

        let list
        if (root._view === "installed") {
            list = UpdateService.repoIndex.filter(p => p.explicit).concat(UpdateService.foreign.filter(p => p.explicit))
                .map(p => Object.assign({ tier: 0 }, p))
        } else {
            let repos = f === "aur" ? [] : UpdateService.searchRepos(q)
            let aurs  = f === "official" ? [] : UpdateService.aurFor === q ? UpdateService.aurResults : []
            if (f === "installed") {
                aurs  = UpdateService.foreign.filter(p => q.toLowerCase().split(/\s+/).every(w => p._hay.includes(w)))
                                             .map(p => Object.assign({ tier: 1 }, p))
                repos = repos.filter(p => p.installed !== "")
            }
            list = repos.concat(aurs)
        }
        switch (root.sortKey) {
        case "name":    return list.sort((a, b) => a.name.localeCompare(b.name))
        case "repo":    return list.sort(root._byRepo)
        case "updated": return list.sort((a, b) => b.date - a.date)
        case "votes":   return list.sort((a, b) => b.votes - a.votes || a.name.localeCompare(b.name))
        // Tier, then repo before AUR (popularity inside the AUR), then name.
        default:        return list.sort((a, b) => a.tier - b.tier || (a.repo === "aur") - (b.repo === "aur")
                                                   || (b.popularity ?? 0) - (a.popularity ?? 0) || a.name.localeCompare(b.name))
        }
    }

    readonly property int found: root._packages.length

    readonly property var rows: {
        if (root.launcher.open !== true) return []

        switch (root.step) {
        case "leave":
            return [{ key: "leave", kind: "upconfirm", title: "The update is waiting for you", subtitle: "leaving cancels it",
                      yes: "Leave", no: "Stay" }]
        case "confirm":
            return [{ key: "confirm", kind: "upconfirm", title: root.plan.question, subtitle: root.plan.command,
                      yes: root.plan.yes, no: "Cancel" }]
        case "review":
            return AurReviewService.items.map(it => {
                let what = !AurReviewService.depsReady ? [root._busy("checking its AUR dependencies")]
                         : it.status === "loading" ? [root._busy("fetching its build files")]
                         : it.status === "error" ? [it.error]
                         : [it.first ? "first install: every file in full"
                            : it.approvedBefore ? "changes since you last approved it" : "changes since your last build",
                            it.flagged > 0 ? `${it.flagged} flagged` : "nothing flagged"]
                // A dependency says what pulls it in; skipping it skips that too.
                let dep = it.dep ? ["dependency of " + it.neededBy] : []
                return { key: "rev:" + it.name, kind: "review", title: it.name, glyph: it.dep ? "󰘬" : "󰈈",
                         subtitle: dep.concat(what, it.badges).join("  ·  "),
                         warn: it.status === "error" || it.flagged > 0 || it.badges.length > 0,
                         tag: it.decision === "approve" ? "approved" : it.decision === "skip" ? "skipped" : "",
                         tagWarn: it.decision === "skip" }
            })
        case "password":
            return [root._hint(root.pwError || "Type your sudo password", root.plan.command, root.pwError !== "")]
        }

        if (root.showingJob) {
            let s = UpdateService.jobState
            return [{ key: "job", kind: "job", title: UpdateService.jobTitle, warn: s === "failed",
                      glyph: s === "done" ? "󰄬" : s === "failed" ? "󰅚" : "󰚰",
                      subtitle: s === "starting" ? root._busy("starting")
                              : s === "running" ? (UpdateService.jobProgress || "running…")
                              : UpdateService.jobProgress + "  ·  log in " + UpdateService.jobLogPath.replace(Quickshell.env("HOME"), "~") }]
        }

        let q = root.launcher.query.trim()
        if (root._view === "pending") {
            let head = []
            let scope = root.upgradeScope
            if (scope && scope.count > 0) {
                let split = scope.label === "all" ? `${UpdateService.extraUpdates.length} official, ${UpdateService.aurUpdates.length} AUR`
                          : `paru ${scope.args.join(" ")}`
                head.push({ key: "updateall", kind: "updateall", accent: true, glyph: "󰚰",
                            title: `Update ${scope.label} · ${scope.count}`, subtitle: `${split}  ·  ${root._checked}` })
            }
            if (UpdateService.error !== "") head.push(root._hint("Couldn't check for updates", UpdateService.error, true))
            let pending = root._packages.map(p => ({
                key: "pending:" + p.name, kind: "pending", pkg: Object.assign({ installed: p.current, version: p.next }, p),
                cells: { name: p.name, version: `${p.current} → ${p.next}`, repo: p.repo,
                         size: root._size(UpdateService.pendingSizes[p.name]) } }))
            if (head.length + pending.length > 0) return head.concat(pending)
            return [root._hint(UpdateService.checking ? root._busy("Checking for updates") : "Everything is up to date",
                               `${root._checked}  ·  type to search packages`)]
        }

        if (root._view === "search" && q.length < 2) return [root._hint("Type a little more to search", "repos and the AUR")]
        let rows = root._packages.slice(0, 300).map(root._pkgRow)
        if (rows.length > 0) return rows
        return [root._hint(root._aurSearching ? root._busy("Searching") : "No packages found", q)]
    }

    // --- FOOTER ---
    readonly property string footerText: {
        if (!root.tableMode) return ""
        let n     = root.markedList.length
        let count = root._view === "pending" ? (root.found > 0 ? `${root.found} pending` : "")
                  : root.found > 300 ? `${root.found} found, first 300` : `${root.found} found`
        return [count].concat(root._aurSearching ? [root._busy("searching AUR")] : [], n > 0 ? [`${n} marked`] : [])
            .filter(t => t !== "").join("  ·  ")
    }

    readonly property string sortLabel: "sorted by " + ({ best: root._view === "pending" ? "repo" : "relevance",
                                                          name: "name", repo: "repo", updated: "last update", votes: "votes",
                                                          size: "size" })[root.sortKey]

    readonly property var hints: {
        let row  = root.launcher.current
        let nav  = !root.launcher.searching
        let keys = nav ? { mark: "spc", del: "d", sort: "s", filter: "[ ]", check: "r" }
                       : { mark: "^spc", del: "^h", sort: "^s", filter: "^f", check: "^r" }
        let leave = root.launcher.leaveHints
        switch (root.step) {
        case "leave":    return [["↵", "leave"], ["esc", "stay"]]
        case "confirm":  return [["↵", root.plan?.yes.toLowerCase() ?? "ok"], ["esc", "cancel"]]
        case "review":   return [["j/k", "move"], ["↵", "approve"], ["x", "skip"], ["esc", "cancel"]]
        case "password": return [["↵", "run"], ["esc", "cancel"]]
        }
        if (root.showingJob) return root.jobRunning ? [["esc", "hide (keeps running)"]] : [["↵", "dismiss"], ["esc", "close"]]
        let n = root.markedList.length
        if (n > 0) {
            let removable = root.markedList.some(p => p.installed !== "")
            return [["↵", `install ${n}`]].concat(removable ? [[keys.del, `remove ${n}`]] : [])
                .concat([[keys.mark, "mark"], ["esc", "clear marks"]])
        }
        switch (row?.kind) {
        case "updateall": return [["↵", "update " + (root.upgradeScope?.label ?? "all")], [keys.sort, "sort"], [keys.filter, "filter"], [keys.check, "check again"]].concat(leave)
        case "pkg":       return [["↵", row.pkg.installed !== "" ? "reinstall" : "install"], [keys.mark, "mark"]]
                                 .concat(row.pkg.installed !== "" ? [[keys.del, "remove"]] : [])
                                 .concat([[keys.sort, "sort"], [keys.filter, "filter"]], leave)
        case "pending":   return [[keys.sort, "sort"], [keys.filter, "filter"], [keys.check, "check again"]].concat(leave)
        default:          return [[keys.filter, "filter"], [keys.check, "check again"]].concat(leave)
        }
    }

    // --- KEYS & CLICKS ---
    // Returns true when it handled the key. Navigating, letters are commands; searching, the same commands take Ctrl.
    // Picker handles the rest: j/k, g/G, H/L (tabs), Tab (search), arrows, Ctrl+J/K.
    function handleKey(event) {
        let ctrl   = event.modifiers & Qt.ControlModifier
        let shift  = event.modifiers & Qt.ShiftModifier
        let alt    = event.modifiers & Qt.AltModifier
        let key    = event.key
        let enter  = key === Qt.Key_Return || key === Qt.Key_Enter
        let escape = key === Qt.Key_Escape
        let nav    = !root.launcher.searching
        let cmd    = nav && !ctrl && !alt ? event.text : ""
        let row    = root.launcher.current

        switch (root.step) {
        case "leave":
        case "confirm":
            if (enter || escape) root.answer(enter)
            return enter || escape || key === Qt.Key_Tab
        case "review":
            if (enter)                                      root.decide("approve")
            else if ((ctrl && key === Qt.Key_H) || cmd === "x") root.decide("skip")
            else if (escape)                                root._ask()
            else return key === Qt.Key_Tab
            return true
        case "password":
            if (enter)       root._submit()
            else if (escape) root._ask()
            else return key === Qt.Key_Tab
            return true
        }

        if (root.showingJob) {
            if (enter && !root.jobRunning) UpdateService.dismissJob()
            return enter || key === Qt.Key_Tab
        }
        if ((ctrl && key === Qt.Key_R) || cmd === "r") {
            UpdateService.refresh()
        } else if ((ctrl && key === Qt.Key_F) || cmd === "]" || cmd === "[") {
            root.cycleFilter(shift || cmd === "[" ? -1 : 1)
        } else if ((ctrl && key === Qt.Key_S) || cmd === "s") {
            root.cycleSort()
        } else if ((ctrl && key === Qt.Key_H) || cmd === "d") {
            root.remove(root.markedList.length > 0 ? root.markedList : row?.pkg ? [row.pkg] : [])
        } else if (key === Qt.Key_Space && (nav || ctrl)) {
            root.toggleMark(row)
        } else if (escape && nav && root.markedList.length > 0) {
            root.marked = ({})
        } else if (enter) {
            root.activate(row)
        } else {
            return false
        }
        return true
    }

    function activate(row) {
        if (root.showingJob)           return root.jobRunning ? undefined : UpdateService.dismissJob()
        if (root.markedList.length > 0) return root.install(root.markedList)
        if (row?.kind === "updateall")  root.upgradeAll()
        else if (row?.kind === "pkg")   root.install([row.pkg])
        else if (row?.kind === "review") root.decide("approve")
    }

    // --- PREVIEW ---
    // A package's details beside the table; the selected AUR package's build-file changes while reviewing.
    readonly property var _selectedPkg: root.tableMode ? (root.launcher.current?.pkg ?? null) : null
    readonly property var reviewItem: root.step === "review" ? (AurReviewService.items[root.launcher.selected] ?? null) : null

    on_SelectedPkgChanged: {
        if (root._selectedPkg) UpdateService.details(root._selectedPkg.name, root._selectedPkg.repo === "aur")
        else                   UpdateService.details("", false)
    }

    readonly property string _detailsKey: root._selectedPkg ? (root._selectedPkg.repo === "aur" ? "aur:" : "repo:") + root._selectedPkg.name : ""

    readonly property string previewKind: root.reviewItem ? "diff"
                                        : root._selectedPkg && UpdateService.detailsFor === root._detailsKey ? "details" : ""
    readonly property string previewTitle: root.reviewItem?.name ?? root._selectedPkg?.name ?? ""
    readonly property string previewInfo: {
        let it = root.reviewItem
        if (it) return it.status === "ready" ? (it.first ? "first install" : it.approvedBefore ? "since your last approval" : "since your last build")
                                             + (it.head ? "  ·  " + it.head.slice(0, 8) : "")
                     : it.status === "error" ? it.error : "loading…"
        return root._selectedPkg?.repo === "aur" ? "AUR" : root._selectedPkg?.repo ?? ""
    }
}
