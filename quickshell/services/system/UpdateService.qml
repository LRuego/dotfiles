// services/system/UpdateService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.ui

/**
 * UpdateService — pending pacman/AUR updates, package search, and the paru jobs the launcher's packages tab runs.
 *
 * Runs `checkupdates` (official repos) and `paru -Qua` (AUR) every hour, or on demand via refresh().
 * Official packages are also checked against `pacman -Sl core` so [core] packages can be flagged in the UI.
 * A failed check (offline, database locked, AUR down) sets `error` instead of reporting "up to date".
 * The last check (time and lists) is kept, so a Quickshell reload shows it without hitting the network again
 * within the hour.
 *
 * Jobs (upgrade, install, remove) run scripts/update_job.sh in their own user unit, so a reload or crash can't kill
 * pacman mid-transaction; this follows the job's log and picks it up again after a reload.
 */
Singleton {
    id: root

    property var    extraUpdates: []
    property var    aurUpdates:   []
    readonly property int totalCount: extraUpdates.length + aurUpdates.length
    property bool   checking:     false
    property string lastChecked:  ""
    // "" when the last check worked; otherwise what failed, e.g. "repos: Cannot fetch updates".
    readonly property string error: [_extraError, _aurError].filter(e => e !== "").join("  ·  ")

    // Asks the launcher to open on its packages tab (the notification center's updates row, the job notification).
    signal openRequested()

    function requestOpen() {
        root.openRequested()
    }

    property bool   _extraDone:  false
    property bool   _aurDone:    false
    property bool   _coreDone:   false
    property var    _extraRaw:   []
    property var    _aurRaw:     []
    property var    _coreNames:  []
    property string _extraError: ""
    property string _aurError:   ""

    readonly property int    checkEveryMs: 60 * 60 * 1000
    readonly property string _home:        Quickshell.env("HOME")
    readonly property string _checkedPath: root._home + "/.local/state/quickshell/updates-checked"

    Timer {
        interval:    root.checkEveryMs
        repeat:      true
        running:     true
        onTriggered: root.refresh()
    }

    // On startup: the last check's lists; check again only if it's over an hour old (or unknown, or the old
    // timestamp-only format).
    FileView {
        id:          checkedFile
        path:        root._checkedPath
        printErrors: false
        onLoaded: {
            let saved = null
            try { saved = JSON.parse(text()) } catch (e) {}
            if (saved?.checked) {
                root.lastChecked  = saved.checked
                root.extraUpdates = saved.extra ?? []
                root.aurUpdates   = saved.aur ?? []
                root._extraError  = saved.extraError ?? ""
                root._aurError    = saved.aurError ?? ""
            }
            if (root.extraUpdates.length > 0) sizesProc.running = true
            let age = Date.now() - Date.parse(root.lastChecked)
            if (!saved?.checked || !(age >= 0 && age < root.checkEveryMs)) root.refresh()
        }
        onLoadFailed: root.refresh()
    }

    // Each command runs under timeout, so a hung check can't leave `checking` stuck.
    Process {
        id:      checkupdatesProc
        command: ["timeout", "120", "checkupdates"]
        stdout: SplitParser {
            onRead: function(line) {
                const pkg = root._parseLine(line)
                if (pkg) root._extraRaw.push(pkg)
            }
        }
        stderr: StdioCollector { id: extraErr }
        // 0: updates, 2: none; anything else (1: can't fetch, 124: timed out, 127: missing) is a failure.
        onExited: function(code) {
            root._extraError = code === 0 || code === 2 ? "" : "repos: " + root._reason(extraErr.text, code)
            root._extraDone = true
            root._tryFinalize()
        }
    }

    Process {
        id:      paruProc
        command: ["timeout", "120", "paru", "-Qua"]
        stdout: SplitParser {
            onRead: function(line) {
                const pkg = root._parseLine(line)
                if (pkg) root._aurRaw.push(pkg)
            }
        }
        stderr: StdioCollector { id: aurErr }
        // paru exits 1 with nothing to say when there are no AUR updates; an error message or another code is a failure.
        onExited: function(code) {
            let failed = (code !== 0 && code !== 1) || /error/i.test(aurErr.text)
            root._aurError = failed ? "AUR: " + root._reason(aurErr.text, code) : ""
            root._aurDone = true
            root._tryFinalize()
        }
    }

    Process {
        id:      coreListProc
        command: ["pacman", "-Sl", "core"]
        stdout: SplitParser {
            onRead: function(line) {
                const parts = line.trim().split(" ")
                if (parts.length >= 2) root._coreNames.push(parts[1])
            }
        }
        onExited: function(code) {
            root._coreDone = true
            root._tryFinalize()
        }
    }

    // The tool's own last line, without its "==> ERROR:" prefix; else what the exit code means.
    function _reason(text, code) {
        let line = text.trim().split("\n").pop().replace(/^==> ERROR:\s*/, "").replace(/^error:\s*/i, "")
        if (line !== "") return line
        return code === 124 ? "timed out" : code === 127 ? "command not found" : `exit ${code}`
    }

    function refresh() {
        if (checking) return
        checking    = true
        _extraDone  = false
        _aurDone    = false
        _coreDone   = false
        _extraRaw   = []
        _aurRaw     = []
        _coreNames  = []

        checkupdatesProc.running = true
        paruProc.running         = true
        coreListProc.running     = true
    }

    function _parseLine(line) {
        line = line.trim()
        if (!line) return null
        const m = line.match(/^(\S+)\s+(\S+)\s+->\s+(\S+)/)
        if (!m) return null
        return { name: m[1], current: m[2], next: m[3], isCore: false }
    }

    function _tryFinalize() {
        if (!_extraDone || !_aurDone || !_coreDone) return
        const coreSet = new Set(_coreNames)
        // A failed source keeps its previous list rather than claiming there's nothing to update.
        if (_extraError === "") {
            extraUpdates = _extraRaw.map(pkg => ({
                name:    pkg.name,
                current: pkg.current,
                next:    pkg.next,
                isCore:  coreSet.has(pkg.name)
            }))
        }
        if (_aurError === "") aurUpdates = _aurRaw.slice()
        checking    = false
        lastChecked = new Date().toISOString()
        if (extraUpdates.length > 0 && !sizesProc.running) sizesProc.running = true
        checkedFile.setText(JSON.stringify({ checked: lastChecked, extra: extraUpdates, aur: aurUpdates,
                                             extraError: _extraError, aurError: _aurError }))
    }

    // --- PACKAGE INDEX ---
    // Every repo package from the local sync databases (expac, ~0.2 s for 15k), and what's installed; searched in
    // memory, so typing filters instantly and offline. Reloaded when the packages tab opens (if older than 10 min) and
    // after every job. Entries: { repo, name, version, date (s), size (bytes), desc, votes: -1, installed: version or "",
    // explicit, _hay: lowercase name and description }.
    property var repoIndex: []
    property var installed: ({}) // name -> version
    property var explicit:  ({}) // name -> true, installed on purpose (pacman -Qe)
    property var foreign:   []   // installed packages no repo has (AUR, local), as index entries
    property real _indexedAt: 0

    function loadIndex(force) {
        if (!force && Date.now() - root._indexedAt < 10 * 60 * 1000) return
        if (!indexProc.running) indexProc.running = true
    }

    // Three parts split by "\f": the sync packages, pacman -Q, pacman -Qe names, pacman -Qm.
    Process {
        id: indexProc
        command: ["sh", "-c", "expac -S --timefmt=%s '%r\t%n\t%v\t%b\t%k\t%d'; printf '\\f\\n'; pacman -Q; " +
                              "printf '\\f\\n'; pacman -Qqe; printf '\\f\\n'; pacman -Qm"]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.split("\f\n")
                if (parts.length < 4) return
                let inst = {}
                for (let l of parts[1].split("\n")) {
                    let i = l.indexOf(" ")
                    if (i > 0) inst[l.slice(0, i)] = l.slice(i + 1)
                }
                let expl = {}
                for (let l of parts[2].split("\n")) if (l !== "") expl[l] = true
                root.repoIndex = parts[0].split("\n").filter(l => l !== "").map(l => {
                    let f = l.split("\t")
                    return { repo: f[0], name: f[1], version: f[2], date: parseInt(f[3]) || 0, size: parseInt(f[4]) || 0,
                             desc: f[5] ?? "", votes: -1, installed: inst[f[1]] ?? "", explicit: !!expl[f[1]],
                             _hay: (f[1] + " " + (f[5] ?? "")).toLowerCase() }
                })
                root.foreign = parts[3].split("\n").filter(l => l !== "").map(l => {
                    let f = l.split(" ")
                    return { repo: "aur", name: f[0], version: f[1], date: 0, size: 0, desc: "", votes: -1,
                             installed: f[1], explicit: !!expl[f[0]], _hay: f[0].toLowerCase() }
                })
                root.installed  = inst
                root.explicit   = expl
                root._indexedAt = Date.now()
            }
        }
    }

    // Repo packages matching every word (name or description), with the tier the launcher ranks by:
    // 0 exact name, 1 name prefix, 2 name contains, 3 description only.
    function searchRepos(query) {
        let words = query.toLowerCase().split(/\s+/).filter(w => w !== "")
        if (words.length === 0) return []
        let whole = query.trim().toLowerCase()
        let out   = []
        for (let p of root.repoIndex) {
            if (!words.every(w => p._hay.includes(w))) continue
            let tier = p.name === whole ? 0 : p.name.startsWith(words[0]) ? 1 : words.every(w => p.name.includes(w)) ? 2 : 3
            out.push(Object.assign({ tier: tier }, p))
        }
        return out
    }

    // --- AUR SEARCH ---
    // The AUR's search API by the first word (name and description), the other words filtered here; 300 ms after the last
    // key. Entries as in the index, plus votes, popularity, maintainer and outOfDate.
    property var    aurResults: []
    property string aurFor:     ""

    function searchAur(query) {
        query = query.trim()
        if (query.length >= 2) return aurProc.request(query)
        aurProc.cancel()
        root.aurResults = []
        root.aurFor     = ""
    }

    LatestProcess {
        id:      aurProc
        delay:   300
        command: q => ["curl", "-sS", "--max-time", "15",
                       "https://aur.archlinux.org/rpc/v5/search/" + encodeURIComponent(q.split(/\s+/)[0]) + "?by=name-desc"]
        onAnswered: (q, text) => {
            let words = q.toLowerCase().split(/\s+/)
            let whole = q.toLowerCase()
            let list  = []
            try { list = JSON.parse(text).results ?? [] } catch (e) {}
            root.aurResults = list.map(r => {
                let hay = (r.Name + " " + (r.Description ?? "")).toLowerCase()
                if (!words.every(w => hay.includes(w))) return null
                let name = r.Name.toLowerCase()
                return { repo: "aur", name: r.Name, version: r.Version, date: r.LastModified, size: 0, desc: r.Description ?? "",
                         votes: r.NumVotes, popularity: r.Popularity, maintainer: r.Maintainer ?? "", outOfDate: !!r.OutOfDate,
                         installed: root.installed[r.Name] ?? "", explicit: !!root.explicit[r.Name],
                         tier: name === whole ? 0 : name.startsWith(words[0]) ? 1 : words.every(w => name.includes(w)) ? 2 : 3 }
            }).filter(r => r !== null).sort((a, b) => a.tier - b.tier || b.popularity - a.popularity).slice(0, 300)
            root.aurFor = q
        }
    }

    // --- PENDING SIZES ---
    // Download sizes of the new versions, from the fresh databases checkupdates keeps (the system's are older).
    property var pendingSizes: ({}) // name -> bytes

    Process {
        id: sizesProc
        command: ["sh", "-c",
            'db="${TMPDIR:-/tmp}/checkup-db-$(id -u)"; [ -d "$db" ] || exit 0; c=$(mktemp); ' +
            'awk -v db="$db/" \'/^\\[options\\]/ { print; print "DBPath = " db; next } 1\' /etc/pacman.conf > "$c"; ' +
            'expac -S --config "$c" "%n %k" "$@"; rm -f "$c"', "sh"].concat(root.extraUpdates.map(p => p.name))
        stdout: StdioCollector {
            onStreamFinished: {
                let sizes = {}
                for (let l of text.split("\n")) {
                    let f = l.split(" ")
                    if (f.length === 2) sizes[f[0]] = parseInt(f[1])
                }
                root.pendingSizes = sizes
            }
        }
    }

    // --- DETAILS ---
    // `pacman -Si` (repos) or `paru -Sai` (AUR) for the package the launcher has selected.
    property string detailsFor:  ""
    property string detailsText: ""

    function details(name, aur) {
        if (name === "") return detailsProc.cancel()
        detailsProc.request((aur ? "aur:" : "repo:") + name)
    }

    LatestProcess {
        id:      detailsProc
        delay:   120
        command: req => {
            let name = req.slice(req.indexOf(":") + 1)
            return req.startsWith("aur:") ? ["timeout", "20", "paru", "-Sai", "--color", "never", "--", name]
                                          : ["sh", "-c", 'pacman -Si -- "$1" 2>/dev/null || pacman -Qi -- "$1"', "sh", name]
        }
        onAnswered: (req, text) => {
            // Only the fields worth reading, as "Field: value" lines.
            let keep = /^(Repository|Version|Description|URL|Licenses|Depends On|Download Size|Installed Size|Maintainer|Votes|Popularity|First Submitted|Last Modified|Out-of-date|Build Date|Packager)\s*:/
            root.detailsText = text.split("\n").filter(l => keep.test(l)).map(l => l.replace(/\s*:\s+/, ": ")).join("\n")
            root.detailsFor  = req
        }
    }

    // --- JOBS ---
    // jobState: "" none, "starting", "running", "done", "failed", "badpw" (the sudo password was wrong).
    property string jobState:    ""
    property string jobTitle:    ""
    property var    jobLog:      [] // the last 400 lines, marker lines left out
    property string jobProgress: "" // "(3/12) upgrading foo" or "building foo"
    property real   jobFraction: 0
    property string jobLogPath:  ""
    property int    jobExit:     0

    signal jobFinished(bool ok)

    readonly property string _runDir:   (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell/update"
    readonly property string _fifo:     root._runDir + "/password"
    readonly property string _jobFile:  root._runDir + "/job.json"
    readonly property string _logDir:   root._home + "/.local/state/quickshell/updates"
    property var    _job:      null // { unit, log, title, notified }
    property string _password: ""
    property var    _args:     []

    // title: what the tab and the footer say ("Updating 19 packages"); args: paru's arguments.
    function startJob(title, args, password) {
        if (root.jobState === "starting" || root.jobState === "running") return
        let stamp = new Date().toISOString().replace(/[:.]/g, "-").slice(0, 19)
        root._job = { unit: "qs-update-" + stamp, log: `${root._logDir}/${stamp}.log`, title: title, notified: false }
        root._args       = args
        root._password   = password
        root.jobTitle    = title
        root.jobLog      = []
        root.jobProgress = ""
        root.jobFraction = 0
        root.jobExit     = 0
        root.jobLogPath  = root._job.log
        root.jobState    = "starting"
        prepProc.running = true
    }

    // Clears a finished job from the tab (its log file stays).
    function dismissJob() {
        if (root.jobState === "starting" || root.jobState === "running") return
        root.jobState = ""
        root._job     = null
        logTail.running = false
        Quickshell.execDetached(["rm", "-f", root._jobFile])
    }

    // The FIFO the password goes through (private dir, 0600), and the log folder.
    Process {
        id: prepProc
        command: ["sh", "-c", 'umask 077; mkdir -p "$1" "$3" && rm -f "$2" && mkfifo "$2"', "sh", root._runDir, root._fifo, root._logDir]
        onExited: code => {
            if (code !== 0) return root._fail("couldn't prepare the job")
            jobFile.setText(JSON.stringify(root._job))
            launchProc.command = ["systemd-run", "--user", "--collect", "--quiet", "--unit=" + root._job.unit,
                                  "--working-directory=" + root._home, "--",
                                  Quickshell.shellPath("scripts/update_job.sh"), root._job.log, root._fifo].concat(root._args)
            launchProc.running = true
        }
    }

    Process {
        id: launchProc
        stderr: StdioCollector { id: launchErr }
        onExited: code => {
            if (code !== 0) {
                root._password = ""
                return root._fail("systemd-run: " + root._reason(launchErr.text, code))
            }
            passwordProc.running = true
            root._follow()
        }
    }

    // cat blocks until the job opens the FIFO; timeout covers a job that died first.
    Process {
        id: passwordProc
        stdinEnabled: true
        command: ["timeout", "30", "sh", "-c", 'cat > "$1"', "sh", root._fifo]
        onStarted: {
            write(root._password + "\n")
            root._password = ""
            stdinEnabled   = false
        }
        onExited: stdinEnabled = true
    }

    function _fail(why) {
        root.jobLog   = [why]
        root.jobState = "failed"
        root.jobFinished(false)
    }

    function _follow() {
        root.jobState   = "running"
        root._inactive  = 0
        logTail.running = false
        logTail.running = true
    }

    // A unit that ended without its exit line (killed, crashed) would otherwise read "running" forever. Two misses in a
    // row, so the exit line the log is about to deliver wins the race.
    property int _inactive: 0

    Timer {
        interval:    3000
        repeat:      true
        running:     root.jobState === "running"
        onTriggered: if (!unitCheck.running) unitCheck.running = true
    }

    Process {
        id: unitCheck
        command: ["systemctl", "--user", "is-active", "--quiet", root._job?.unit ?? ""]
        onExited: code => {
            if (root.jobState !== "running") return
            root._inactive = code === 0 ? 0 : root._inactive + 1
            if (root._inactive < 2) return
            logTail.running = false
            root._flushLines()
            root.jobLog   = root.jobLog.concat(["The job stopped without finishing (its unit is gone)."])
            root.jobState = "failed"
            root.jobProgress = "stopped"
            root._finished()
        }
    }

    // From the start, so a reattach rebuilds the whole tab; -F waits for the file to appear.
    Process {
        id: logTail
        command: ["tail", "-n", "+1", "-F", root.jobLogPath]
        stdout: SplitParser {
            onRead: line => root._onLogLine(line)
        }
    }

    property var _pendingLines: []

    function _onLogLine(line) {
        let m = line.match(/^::qs:: (\S+)\s*(.*)$/)
        if (!m) {
            // sudo -S prints its prompt with no newline, so it sits in front of paru's first line.
            root._pendingLines.push(line.replace(/\x1b\[[0-9;]*[A-Za-z]/g, "").replace(/\r/g, "").replace(/^\[sudo\] password for [^:]*: /, ""))
            if (!logFlush.running) logFlush.start()
            root._progressFrom(line)
            return
        }
        if (m[1] === "badpw") {
            logTail.running = false
            root.jobState   = "badpw"
            Quickshell.execDetached(["rm", "-f", root._jobFile])
            root._job = null
        } else if (m[1] === "exit") {
            logTail.running = false
            logFlush.stop()
            root._flushLines()
            root.jobExit  = parseInt(m[2])
            root.jobState = root.jobExit === 0 ? "done" : "failed"
            root.jobProgress = root.jobExit === 0 ? "finished" : `failed (exit ${root.jobExit})`
            if (root.jobExit === 0) root.jobFraction = 1
            root._finished()
        }
    }

    // Lines arrive in bursts (pacman lists hundreds); one update per frame-ish keeps the log view cheap.
    Timer {
        id:          logFlush
        interval:    100
        onTriggered: root._flushLines()
    }

    function _flushLines() {
        if (root._pendingLines.length === 0) return
        root.jobLog = root.jobLog.concat(root._pendingLines).slice(-400)
        root._pendingLines = []
    }

    function _progressFrom(line) {
        let n = line.match(/^\((\d+)\/(\d+)\)\s+(.+?)\s*(?:\[[#\-\s]*\].*)?$/)
        if (n) {
            root.jobProgress = `(${n[1]}/${n[2]}) ${n[3]}`
            root.jobFraction = parseInt(n[1]) / Math.max(1, parseInt(n[2]))
            return
        }
        let b = line.match(/^==> Making package: (\S+)/)
        if (b) root.jobProgress = "building " + b[1]
    }

    // Notifies once per job (a reattach to a job that already ended and was reported stays quiet).
    function _finished() {
        refresh()
        root.loadIndex(true)
        if (!root._job || root._job.notified) return
        root._job = Object.assign({}, root._job, { notified: true })
        jobFile.setText(JSON.stringify(root._job))
        let ok = root.jobState === "done"
        NotificationService.notify({ source: "Updates", icon: Assets.packageIcon,
                                     title: ok ? root.jobTitle + ": done" : root.jobTitle + ": failed",
                                     body: ok ? "" : root.jobLog.slice(-3).join("\n"),
                                     onClick: () => root.requestOpen() })
        root.jobFinished(ok)
    }

    // After a reload: pick the job up again from its file (a running job keeps going on its own).
    FileView {
        id:          jobFile
        path:        root._jobFile
        printErrors: false
        onLoaded: {
            if (root._job) return
            try {
                let job = JSON.parse(text())
                root._job       = job
                root.jobTitle   = job.title
                root.jobLogPath = job.log
                root.jobLog     = []
                root._follow()
            } catch (e) {}
        }
    }
}
