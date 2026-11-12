// services/system/TheTowerService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.ui

Item {
    id: root

    // --- CONFIG ---
    // Values live in UserConfig; aliased here so the rest of the service reads cleanly.
    readonly property string serviceName:    UserConfig.towerService
    readonly property string daemonPath:     UserConfig.towerDaemon
    readonly property string statusPath:     UserConfig.towerStatusFile
    readonly property string towerPackage:   UserConfig.towerPackage
    readonly property string rendPath:       UserConfig.towerRendPath
    readonly property string heliumLauncher: UserConfig.towerHeliumLauncher
    readonly property string heliumProfile:  UserConfig.towerHeliumProfile
    readonly property int    waydroidWidth:  UserConfig.towerWaydroidWidth
    readonly property int    workspace:      UserConfig.towerWorkspace

    // --- DAEMON STATE (from towerd's status.json) ---
    // towerd rewrites status.json on every change and at least every 30 s (updatedAt), and writes running: false on a
    // clean stop. A heartbeat older than this means it may have crashed, so systemd is asked instead.
    readonly property int staleAfterSec: 75

    property bool daemonActive: false
    property var  status:       ({})

    // Each part: enabled, state (off|idle|busy|waiting|error), detail, error, next, plus stats.
    readonly property var run: _part("run")
    readonly property var gem: _part("gem")

    // What each part counts, summed for "taps today".
    readonly property var counterNames: ({ run: ["triggers"], gem: ["gems", "rewards"] })

    function count(part, scope, name) {
        return part.counts?.[scope]?.[name] ?? 0
    }

    function todayTaps() {
        let total = 0
        for (let key in root.counterNames)
            for (let name of root.counterNames[key]) total += root.count(root._part(key), "today", name)
        return total
    }

    readonly property bool scriptsEnabled: run.enabled || gem.enabled
    readonly property bool scriptsBusy:    run.state === "busy" || gem.state === "busy"

    // --- LOGS (one file per part, written by the daemon) ---
    readonly property string logDir: root.status.logDir ?? (Quickshell.env("HOME") + "/.local/state/towersuite/towerd/logs")
    // Part whose log is followed ("" = none). One menu owns it at a time, so two monitors' menus can't fight over it.
    property string logPart:  ""
    property var    _logOwner: null
    // true: follow <part>.debug.log (everything, incl. DEBUG) instead of <part>.log (INFO and up).
    property bool   logDebug: false
    // Last 100 lines, newest last: { seq, date, time, level, text }. Entries keep their identity as lines arrive.
    property var    logEntries: []

    function requestLog(owner, part) {
        if (part !== "") {
            root._logOwner = owner
            root.logPart   = part
        } else if (root._logOwner === owner) {
            root._logOwner = null
            root.logPart   = ""
        }
    }

    // --- WINDOW STATE (hyprctl addresses, "" when absent) ---
    property string waydroidAddress: ""
    property string rendAddress:     ""
    property string heliumAddress:   "" // the Helium window grouped with Rend, not any Helium
    property var    _clients:        []

    // --- LAUNCH STATE ---
    property bool   launching:  false
    property string launchStep: ""
    property string mode:       "" // "launch" | "fix"

    // --- PUBLIC API ---
    // key: "run" | "gem"; starts the service too if it's down.
    function setPart(key, on) {
        Quickshell.execDetached([root.daemonPath, "set", key, on ? "on" : "off"])
        if (on && !root.daemonActive) Quickshell.execDetached(["systemctl", "--user", "start", root.serviceName])
    }

    function togglePart(key) {
        root.setPart(key, !root._part(key).enabled)
    }

    // Starts or stops towerd.service; the started/stopped notification comes from the status change.
    function toggleService() {
        if (serviceToggle.running) return
        serviceToggle.command = ["systemctl", "--user", root.daemonActive ? "stop" : "start", root.serviceName]
        serviceToggle.running = true
    }

    // key: "run" | "gem"; dryRun detects and logs without tapping. Works while the part is off.
    function runOnce(key, dryRun) {
        Quickshell.execDetached([root.daemonPath, "run", key].concat(dryRun ? ["--dry"] : []))
        if (!root.daemonActive) Quickshell.execDetached(["systemctl", "--user", "start", root.serviceName])
    }

    // Opens the part's full log in the floating terminal (term-float window rule); says so if there's none yet.
    function openLog(key) {
        let path = root._logPath(key)
        Quickshell.execDetached(["sh", "-c",
            '[ -s "$1" ] || { notify-send -a "The Tower" "No log yet" "$1"; exit; }; ' +
            'exec ghostty --title=term-float -e bat --pager="less -R +G" "$1"', "sh", path])
    }

    function _logPath(key) {
        return `${root.logDir}/${key}${root.logDebug ? ".debug" : ""}.log`
    }

    function refresh() {
        statusFile.reload()
        root._refreshClients()
    }

    // --- STATUS ---
    function _part(key) {
        let p = root.daemonActive && root.status.parts ? root.status.parts[key] : null
        return p ?? { enabled: false, state: "off", detail: root.daemonActive ? "" : "Service stopped", error: "" }
    }

    property string _statusText: ""

    function _onStatus(text) {
        if (text === root._statusText) return // unchanged: nothing downstream rebuilds
        let next
        try {
            next = JSON.parse(text)
        } catch (e) {
            return
        }
        root._statusText = text
        root.status = next
        root._updateActive()
    }

    // Running with a fresh heartbeat: up. A clean stop wrote running: false: down. Otherwise ask systemd.
    function _updateActive() {
        let s = root.status
        if (s.running === undefined) {
            statusProcess.running = true
            return
        }
        let fresh = Date.now() / 1000 - (s.updatedAt ?? 0) < root.staleAfterSec
        if (s.running && fresh) root._setActive(true)
        else if (!s.running)    root._setActive(false)
        else                    statusProcess.running = true
    }

    property bool _statusKnown: false

    function _setActive(active) {
        // Only on a real change: the first state after a reload is just learned.
        if (root._statusKnown && active !== root.daemonActive)
            NotificationService.notify({ source: "The Tower", title: active ? "Service started" : "Service stopped",
                                         icon: Assets.theTower, timeout: 1500, transient: true })
        root.daemonActive = active
        root._statusKnown = true
    }

    // Opens Waydroid, Rend and Helium on the tower workspace.
    function launch() {
        root._begin("launch")
    }

    // Reopens missing apps, pulls them onto Waydroid's workspace, regroups and resizes.
    function fixLayout() {
        root._begin("fix")
    }

    function launchOrFix() {
        if (root.waydroidAddress === "") root.launch()
        else root.fixLayout()
    }

    // `qs ipc call tower layout`: towerd runs this after its crash recovery restarts Waydroid.
    IpcHandler {
        target: "tower"

        function layout(): void {
            root.launchOrFix()
        }
    }

    // Hyprland client object for an address, or null.
    function client(address) {
        return address ? root._byAddress(address) : null
    }

    function _begin(mode) {
        if (root.launching) return
        root._stopSequence()
        root.launching = true
        root.mode      = mode
        root._step("Checking apps")
        prereqProcess.running = true
    }

    // --- CLIENTS ---
    // Refreshed on Hyprland window events (not polled while idle) and every 500 ms during a launch. Each list knows
    // which request produced it, so waits and retries only trust lists asked for after their own last action.
    property int  _clientsStarted: 0 // number of client requests started
    property int  _clientsSeen:    0 // request number of the newest list received
    property bool _clientsAgain:   false

    function _refreshClients() {
        if (clientsProcess.running) {
            root._clientsAgain = true
            return
        }
        clientsProcess.seq = ++root._clientsStarted
        clientsProcess.running = true
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "moveintogroup", "moveoutofgroup",
                 "togglegroup", "fullscreen", "activewindowv2"].includes(event.name)) clientsDebounce.restart()
        }
    }

    Timer {
        id:          clientsDebounce
        interval:    150
        onTriggered: root._refreshClients()
    }

    function _find(cls) {
        let lower = cls.toLowerCase()
        for (let c of root._clients) {
            if (c.mapped && String(c["class"]).toLowerCase() === lower) return c
        }
        return null
    }

    // Class is "Waydroid" for the full UI, then "waydroid.<package>" once an app is in front.
    function _findWaydroid() {
        for (let c of root._clients) {
            if (c.mapped && /^waydroid(\.|$)/i.test(c["class"])) return c
        }
        return null
    }

    function _byAddress(address) {
        for (let c of root._clients) {
            if (c.address === address) return c
        }
        return null
    }

    // A Helium window already in Rend's group, if any.
    function _groupedHelium(rendAddress) {
        let rend = root._byAddress(rendAddress)
        if (!rend) return undefined
        return rend.grouped.find(a => a !== rendAddress && /helium/i.test(root._byAddress(a)?.["class"] ?? ""))
    }

    function _heliumAddresses() {
        return root._clients.filter(c => /helium/i.test(c["class"])).map(c => c.address)
    }

    function _onClients(text, seq) {
        try {
            root._clients = JSON.parse(text)
        } catch (e) {
            return
        }
        root._clientsSeen = seq
        let w = root._findWaydroid()
        let r = root._find("rendapp")
        root.waydroidAddress = w ? w.address : ""
        root.rendAddress     = r ? r.address : ""
        if (root.heliumAddress !== "" && !root._byAddress(root.heliumAddress)) root.heliumAddress = ""
        if (root.heliumAddress === "" && r) root.heliumAddress = root._groupedHelium(r.address) ?? ""
        if (root._waiter && root._clientsSeen > root._waiter.afterSeq) root._checkWaiter()
    }

    // Tiles a window and moves it onto the tower workspace if it opened elsewhere.
    function _place(address) {
        let c = root._byAddress(address)
        if (!c) return
        if (c.floating) HyprlandService.tileWindow(address)
        if (c.workspace.id !== root.workspace) HyprlandService.moveWindowToWorkspace(address, root.workspace)
    }

    // --- LAUNCH SEQUENCE ---
    property var _waiter: null

    // Waits for a client list requested after this call in which check() is truthy, then calls done(result).
    // timeoutMs: Infinity for steps whose retry timer decides when to give up.
    function _waitFor(label, timeoutMs, check, done) {
        root._waiter = { label: label, deadline: Date.now() + timeoutMs, check: check, done: done,
                         afterSeq: root._clientsStarted }
        pollTimer.restart()
        root._refreshClients()
    }

    function _checkWaiter() {
        let w = root._waiter
        let result = w.check()
        if (result) {
            root._waiter = null
            w.done(result)
        } else if (Date.now() > w.deadline) {
            root._fail(`Timed out waiting for ${w.label}`)
        }
    }

    function _step(text) {
        root.launchStep = text
    }

    // Every retry and grace timer belongs to one run: a new run, a failure or the finish stops them all.
    function _stopSequence() {
        groupRetry.stop()
        arrangeRetry.stop()
        sizeGrace.stop()
        root._waiter = null
    }

    function _fail(reason) {
        root._stopSequence()
        root.launching  = false
        root.launchStep = ""
        let what = root.mode === "fix" ? "Layout fix" : "Launch"
        NotificationService.notify({ source: "The Tower", title: `${what} failed`, body: reason, icon: Assets.theTower,
                                     timeout: 4000, transient: true })
    }

    // Fix mode: pulls whatever is open onto the tower workspace; with neither open it falls back to a normal launch.
    function _fixFromWaydroid() {
        root._step("Finding the apps")
        // Always truthy: just waits for one fresh client list.
        root._waitFor("the apps", 3000, () => ({ waydroid: root._findWaydroid(), rend: root._find("rendapp") }), (found) => {
            if (found.waydroid) {
                let win = found.waydroid
                root._place(win.address)
                // Full UI only, so bring the game to the front.
                if (!/^waydroid\./i.test(win["class"])) Quickshell.execDetached(["waydroid", "app", "launch", root.towerPackage])
                root._startRend()
            } else if (found.rend) {
                root._startWaydroid()
            } else {
                root.mode = "launch"
                root._startWaydroid()
            }
        })
    }

    function _startWaydroid() {
        root._step("Starting Waydroid")
        if (!root._findWaydroid()) Quickshell.execDetached(["waydroid", "show-full-ui"])
        root._waitFor("Waydroid", 90000, () => root._findWaydroid(), (win) => {
            root._place(win.address)
            Quickshell.execDetached(["waydroid", "app", "launch", root.towerPackage])
            root._startRend()
        })
    }

    function _startRend() {
        root._step("Starting Project Rend")
        if (!root._find("rendapp")) Quickshell.execDetached([root.rendPath])
        root._waitFor("Project Rend", 45000, () => root._find("rendapp"), (win) => {
            root._place(win.address)
            if (win.grouped.length === 0) HyprlandService.toggleGroup(win.address)
            root._startHelium(win.address)
        })
    }

    function _startHelium(rendAddress) {
        root._step("Starting Helium")

        // Reuse the Helium already grouped with Rend; re-read clients first since Rend may have just moved.
        let existing = root.heliumAddress !== "" ? root.heliumAddress : root._groupedHelium(rendAddress)
        if (existing) {
            root._waitFor("Helium", 3000, () => root._byAddress(existing) ? existing : null, (address) => {
                root.heliumAddress = address
                root._place(address)
                root._ensureGrouped(rendAddress, address, ["left", "right", "up", "down"])
            })
            return
        }

        // Helium joins the focused unlocked group on open.
        HyprlandService.focusWindow(rendAddress)
        let before = root._heliumAddresses()
        Quickshell.execDetached([root.heliumLauncher, `--profile-directory=${root.heliumProfile}`])
        root._waitFor("Helium", 45000, () => root._heliumAddresses().find(a => !before.includes(a)), (address) => {
            root.heliumAddress = address
            root._place(address)
            root._ensureGrouped(rendAddress, address, ["left", "right", "up", "down"])
        })
    }

    // Falls back to moving Helium into Rend's group one direction at a time.
    function _ensureGrouped(rendAddress, heliumAddress, directions) {
        root._step("Grouping Project Rend and Helium")
        root._waitFor("the group", Infinity, () => {
            let rend = root._byAddress(rendAddress)
            return rend && rend.grouped.includes(heliumAddress)
        }, () => root._arrangeTiles())
        groupRetry.rendAddress   = rendAddress
        groupRetry.heliumAddress = heliumAddress
        groupRetry.directions    = directions
        groupRetry.afterSeq      = -1
        groupRetry.restart()
    }

    // Waydroid and Rend's group side by side, either way round; fixes a stacked split.
    function _tilesArranged(w, r) {
        return w.at[0] + w.size[0] <= r.at[0] + 4 || r.at[0] + r.size[0] <= w.at[0] + 4
    }

    // Waydroid must be its own tile: a group (e.g. dragged into Rend's) makes the split check and resize act on the group.
    function _ungroupWaydroid(then) {
        let w = root._findWaydroid()
        if (!w || w.grouped.length === 0) {
            then()
            return
        }
        root._step("Taking Waydroid out of the group")
        if (w.grouped.length === 1) HyprlandService.toggleGroup(w.address) // a group of just Waydroid: dissolve it
        else HyprlandService.moveWindowOutOfGroup(w.address, "left")
        root._waitFor("Waydroid to leave the group", 2000, () => {
            let c = root._byAddress(w.address)
            return c && c.grouped.length === 0
        }, () => then())
    }

    function _arrangeTiles() {
        groupRetry.stop()
        root._ungroupWaydroid(() => root._arrangeSplit())
    }

    function _arrangeSplit() {
        root._step("Arranging tiles")
        let waydroid = root._findWaydroid()
        if (!waydroid || root.rendAddress === "") {
            root._finishLayout()
            return
        }
        root._waitFor("the tiles", Infinity, () => {
            let w = root._byAddress(waydroid.address)
            let r = root._byAddress(root.rendAddress)
            return !w || !r || root._tilesArranged(w, r)
        }, () => root._finishLayout())
        arrangeRetry.waydroidAddress = waydroid.address
        arrangeRetry.attempts        = 3
        arrangeRetry.afterSeq        = -1
        arrangeRetry.restart()
    }

    function _finishLayout() {
        groupRetry.stop()
        arrangeRetry.stop()
        root._step("Sizing Waydroid")
        let waydroid = root._findWaydroid()
        if (!waydroid) {
            root._fail("Waydroid window disappeared")
            return
        }
        root._place(waydroid.address)
        // Dwindle moves the shared edge by dx either way, so on the right side the delta flips.
        let rend    = root._byAddress(root.rendAddress)
        let onRight = rend && waydroid.at[0] > rend.at[0]
        let dx      = root.waydroidWidth - waydroid.size[0]
        HyprlandService.resizeWindowBy(waydroid.address, onRight ? -dx : dx, 0)
        // Size is cosmetic, so a miss warns instead of failing (sizeGrace).
        root._waitFor("Waydroid to resize", Infinity, () => {
            let w = root._byAddress(waydroid.address)
            return w && Math.abs(w.size[0] - root.waydroidWidth) <= 6
        }, () => root._done(""))
        sizeGrace.restart()
    }

    function _done(warning) {
        root._stopSequence()
        root.launching  = false
        root.launchStep = ""
        if (root.mode === "launch" && root.rendAddress !== "") HyprlandService.focusWindow(root.rendAddress)
        NotificationService.notify({ source: "The Tower", title: root.mode === "fix" ? "Layout fixed" : `Ready on workspace ${root.workspace}`,
                                     body: warning, icon: Assets.theTower, timeout: 2500, transient: true })
    }

    // One group move per fresh client list: the next direction is only tried once a list asked for after the
    // previous move shows it didn't work.
    Timer {
        id:       groupRetry
        interval: 400
        repeat:   true
        property string rendAddress:   ""
        property string heliumAddress: ""
        property var    directions:    []
        property int    afterSeq:      -1
        onTriggered: {
            if (root._clientsSeen <= afterSeq) return // no list newer than the last move yet
            let rend = root._byAddress(rendAddress)
            if (rend && rend.grouped.includes(heliumAddress)) return // already grouped, the waiter will pick it up
            if (directions.length === 0) {
                stop()
                root._fail("Could not group Project Rend and Helium")
                return
            }
            HyprlandService.moveWindowIntoGroup(heliumAddress, directions[0])
            directions = directions.slice(1)
            afterSeq = root._clientsStarted
            root._refreshClients()
        }
    }

    // One split toggle per fresh client list: togglesplit flips, so acting on an old list could undo the last one.
    Timer {
        id:       arrangeRetry
        interval: 600
        repeat:   true
        property string waydroidAddress: ""
        property int    attempts:        0
        property int    afterSeq:        -1
        onTriggered: {
            if (root._clientsSeen <= afterSeq) return
            let w = root._byAddress(waydroidAddress)
            let r = root._byAddress(root.rendAddress)
            if (!w || !r || root._tilesArranged(w, r)) return // the waiter will pick it up
            if (attempts <= 0) {
                stop()
                root._finishLayout() // couldn't arrange (e.g. extra windows); still resize
                return
            }
            attempts--
            HyprlandService.layoutMessageOn(waydroidAddress, "togglesplit")
            afterSeq = root._clientsStarted
            root._refreshClients()
        }
    }

    Timer {
        id:       sizeGrace
        interval: 2000
        onTriggered: {
            if (root.launching && root._waiter) root._done(`Waydroid width not ${root.waydroidWidth}`)
        }
    }

    // During a wait: fresh client lists, and the deadline checked even if hyprctl stops answering.
    Timer {
        id:       pollTimer
        interval: 500
        repeat:   true
        running:  root._waiter !== null
        onTriggered: {
            let w = root._waiter
            if (w && Date.now() > w.deadline) {
                root._fail(`Timed out waiting for ${w.label}`)
                return
            }
            root._refreshClients()
        }
    }

    // Heartbeat check (a crashed towerd stops updating status.json) and a re-read in case the file watch dropped.
    Timer {
        interval: 30000
        running:  true
        repeat:   true
        onTriggered: {
            statusFile.reload()
            root._updateActive()
        }
    }

    // --- LOG FOLLOWING ---
    // tail -F follows the file across rotation, so only new lines arrive; nothing runs while no page shows a log.
    property var _logBuffer: []
    property int _logSeq:    0

    onLogPartChanged:  root._restartTail()
    onLogDebugChanged: root._restartTail()

    function _restartTail() {
        logTail.running  = false
        logFlush.stop()
        root._logBuffer  = []
        root.logEntries  = []
        if (root.logPart === "") return
        logTail.command = ["tail", "-n", "100", "-F", root._logPath(root.logPart)]
        Qt.callLater(() => { if (root.logPart !== "") logTail.running = true })
    }

    Process {
        id: logTail
        stdout: SplitParser {
            onRead: (line) => {
                if (line === "") return
                root._logBuffer.push(line)
                if (!logFlush.running) logFlush.start()
            }
        }
    }

    // Lines arriving together (the first 100, a burst) are applied at once.
    Timer {
        id:       logFlush
        interval: 50
        onTriggered: {
            let added = root._logBuffer.map(l => {
                let m = l.match(/^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}:\d{2}) (\w+) (.*)$/)
                let e = m ? { date: m[1], time: m[2], level: m[3], text: m[4] } : { date: "", time: "", level: "INFO", text: l }
                e.seq = ++root._logSeq
                return e
            })
            root._logBuffer = []
            root.logEntries = root.logEntries.concat(added).slice(-100)
        }
    }

    // The daemon rewrites this atomically on every change.
    FileView {
        id:           statusFile
        path:         root.statusPath
        watchChanges: true
        printErrors:  false
        onFileChanged: reload()
        onLoaded:      root._onStatus(text())
        onLoadFailed:  root._updateActive()
    }

    // --- PROCESSES ---
    Process {
        id:      clientsProcess
        property int seq: 0
        command: ["timeout", "3", "hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._onClients(text, clientsProcess.seq)
        }
        onExited: {
            if (!root._clientsAgain) return
            root._clientsAgain = false
            Qt.callLater(root._refreshClients)
        }
    }

    // Prints whatever is missing, one per line; empty output means all good.
    Process {
        id:      prereqProcess
        command: ["sh", "-c", "command -v waydroid >/dev/null || echo waydroid; [ -x \"$1\" ] || echo 'Project Rend AppImage'; [ -x \"$2\" ] || echo helium-safe-launch", "sh", root.rendPath, root.heliumLauncher]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.launching) return
                let missing = text.trim()
                if (missing !== "") root._fail("Missing " + missing.split("\n").join(", "))
                else if (root.mode === "fix") root._fixFromWaydroid()
                else root._startWaydroid()
            }
        }
    }

    // Only when status.json can't tell (missing, or a stale heartbeat while it says running).
    Process {
        id:      statusProcess
        command: ["systemctl", "--user", "is-active", root.serviceName]
        stdout: StdioCollector {
            onStreamFinished: root._setActive(text.trim() === "active")
        }
    }

    // systemctl's complaint, if any, goes into the failure notification.
    Process {
        id: serviceToggle
        stderr: StdioCollector { id: toggleErr }
        onExited: (code) => {
            if (code !== 0) {
                let what = command[2] === "stop" ? "stop" : "start"
                NotificationService.notify({ source: "The Tower", title: `Couldn't ${what} ${root.serviceName}`,
                                             body: toggleErr.text.trim() || "exit " + code, icon: Assets.theTower,
                                             timeout: 4000, transient: true })
            }
            statusProcess.running = true
        }
    }

    Component.onCompleted: root._refreshClients()
}
