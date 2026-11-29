// services/tower/TowerService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.system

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

    // For ServiceNotices: real daemon starts/stops (byUser: asked for here in the last 15 s, so the user already knows),
    // launch failures, service toggle failures. A finished launch says nothing.
    signal daemonChanged(bool active, bool byUser)
    signal launchFailed(string reason)
    signal serviceToggleFailed(string action, string error)

    property real _userServiceAt: 0 // when a start/stop was last asked for here (ms)
    function _startService() {
        root._userServiceAt = Date.now()
        Quickshell.execDetached(["systemctl", "--user", "start", root.serviceName])
    }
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
    readonly property string logDir: root.status.logDir ?? (Paths.home + "/.local/state/towersuite/towerd/logs")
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
    property var    clients:        []

    // --- LAUNCH STATE ---
    property bool   launching:  false
    property string launchStep: ""

    // --- PUBLIC API ---
    // key: "run" | "gem"; starts the service too if it's down.
    function setPart(key, on) {
        Quickshell.execDetached([root.daemonPath, "set", key, on ? "on" : "off"])
        if (on && !root.daemonActive) root._startService()
    }

    function togglePart(key) {
        root.setPart(key, !root._part(key).enabled)
    }

    // Starts or stops towerd.service; the started/stopped notification comes from the status change.
    function toggleService() {
        if (serviceToggle.running) return
        root._userServiceAt = Date.now()
        serviceToggle.command = ["systemctl", "--user", root.daemonActive ? "stop" : "start", root.serviceName]
        serviceToggle.running = true
    }

    // key: "run" | "gem"; dryRun detects and logs without tapping. Works while the part is off.
    function runOnce(key, dryRun) {
        Quickshell.execDetached([root.daemonPath, "run", key].concat(dryRun ? ["--dry"] : []))
        if (!root.daemonActive) root._startService()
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
        root.refreshClients()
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
            root.daemonChanged(active, Date.now() - root._userServiceAt < 15000)
        root.daemonActive = active
        root._statusKnown = true
    }

    // Opens whatever is missing: Waydroid (the game brought to the front), Project Rend, and Helium in Rend's group.
    // hyprland.lua's rules put each one on the tower workspace as it opens (waydroid, tower-rend); nothing already open is
    // moved or resized, and the dock follows on its own (TowerDockService).
    function launch() {
        if (root.launching) return
        root._stopSequence()
        root._reopening    = false
        root._keepFailedAt = 0 // the user asked: reopening may try again
        root.launching = true
        root._step("Checking apps")
        prereqProcess.running = true
    }

    // --- KEEP TOGETHER ---
    // While the game is open (Waydroid), Project Rend and the Tower's Helium are kept open with it: one closed (by
    // accident, or crashed) is reopened and put back in place at once (its closewindow event, not the next client
    // list), the same way Launch does it, without
    // touching Waydroid or Android. Waydroid itself is never reopened here (towerd's recovery owns that). Off with
    // UserConfig.towerKeepApps. After a failed reopen it waits 10 minutes before trying on its own again.
    readonly property bool keepApps: UserConfig.towerKeepApps
    readonly property bool appsMissing: root.waydroidAddress !== "" && (root.rendAddress === "" || root.heliumAddress === "")
    property real _keepFailedAt: 0

    onAppsMissingChanged: root.appsMissing ? keepTimer.restart() : keepTimer.stop()
    onLaunchingChanged:    if (!root.launching && root.appsMissing) keepTimer.restart()

    Timer {
        id:       keepTimer
        interval: 250 // just enough for a regroup's close/open pair to settle
        onTriggered: {
            if (!root.keepApps || !root.appsMissing || root.launching) return
            if (Date.now() - root._keepFailedAt < 600000) return
            root._stopSequence()
            root.launching  = true
            root._reopening = true
            root._keepStartedAt = Date.now()
            console.log(`tower: reopening ${root.rendAddress === "" ? "Project Rend" : "Helium"}`)
            // A client list from after the close first, so nothing below sees the closed window as still there.
            root._waitFor("the window list", 3000, () => true, () => root._startRend())
        }
    }
    property bool _reopening: false // the running sequence is a reopen, not the user's Launch
    property real _keepStartedAt: 0
    onLaunchFailed: if (root._reopening) root._keepFailedAt = Date.now()

    // `qs ipc call tower layout`: towerd runs this after its crash recovery restarts Waydroid. Keep the name (towersuite
    // calls it); it opens whatever is missing.
    IpcHandler {
        target: "tower"

        function layout(): void {
            root.launch()
        }
    }

    // Hyprland client object for an address, or null.
    function client(address) {
        return address ? root._byAddress(address) : null
    }

    // --- CLIENTS ---
    // Refreshed on Hyprland window events (not polled while idle) and every 500 ms during a launch. Each list knows
    // which request produced it, so waits and retries only trust lists asked for after their own last action.
    property int  _clientsStarted: 0 // number of client requests started
    property int  _clientsSeen:    0 // request number of the newest list received
    property bool _clientsAgain:   false

    function refreshClients() {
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
            // Rend or the Tower's Helium closing: forget it now, so keeping them together starts without waiting
            // for the next client list.
            if (event.name === "closewindow") {
                let address = "0x" + String(event.data).split(",")[0].replace(/^0x/, "")
                if (address === root.rendAddress)   root.rendAddress   = ""
                if (address === root.heliumAddress) root.heliumAddress = ""
            }
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "moveintogroup", "moveoutofgroup",
                 "togglegroup", "fullscreen", "activewindowv2"].includes(event.name)) clientsDebounce.restart()
        }
    }

    Timer {
        id:          clientsDebounce
        interval:    root.launching ? 40 : 150 // during a launch, each step waits on the next window event
        onTriggered: root.refreshClients()
    }

    function _find(cls) {
        let lower = cls.toLowerCase()
        for (let c of root.clients) {
            if (c.mapped && String(c["class"]).toLowerCase() === lower) return c
        }
        return null
    }

    // Class is "Waydroid" for the full UI, then "waydroid.<package>" once an app is in front.
    function _findWaydroid() {
        for (let c of root.clients) {
            if (c.mapped && /^waydroid(\.|$)/i.test(c["class"])) return c
        }
        return null
    }

    function _byAddress(address) {
        for (let c of root.clients) {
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
        return root.clients.filter(c => /helium/i.test(c["class"])).map(c => c.address)
    }

    function _onClients(text, seq) {
        try {
            root.clients = JSON.parse(text)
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

    // --- LAUNCH ---
    property var _waiter: null

    // Waits for a client list requested after this call in which check() is truthy, then calls done(result).
    function _waitFor(label, timeoutMs, check, done) {
        root._waiter = { label: label, deadline: Date.now() + timeoutMs, check: check, done: done,
                         afterSeq: root._clientsStarted }
        pollTimer.restart()
        root.refreshClients()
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
        if (root._reopening) console.log(`tower: ${text} (+${Date.now() - root._keepStartedAt} ms)`)
    }

    function _stopSequence() {
        root._waiter = null
    }

    function _fail(reason) {
        root._stopSequence()
        root.launching  = false
        root.launchStep = ""
        root.launchFailed(reason)
    }

    function _done() {
        root._stopSequence()
        root.launching  = false
        root.launchStep = ""
        if (root.rendAddress !== "") HyprlandService.focusWindow(root.rendAddress)
        if (root._reopening) console.log(`tower: reopened in ${Date.now() - root._keepStartedAt} ms`)
    }

    // Game to the front inside the full UI (adb), never `waydroid app launch`: that gives the game its own window.
    function _towerFront() {
        Quickshell.execDetached([Quickshell.shellPath("scripts/tower_front.sh"), root.towerPackage])
    }

    function _startWaydroid() {
        root._step("Starting Waydroid")
        if (!root._findWaydroid()) Quickshell.execDetached(["waydroid", "show-full-ui"])
        root._waitFor("Waydroid", 90000, () => root._findWaydroid(), () => {
            root._towerFront()
            root._startRend()
        })
    }

    function _startRend() {
        root._step("Starting Project Rend")
        if (!root._find("rendapp")) Quickshell.execDetached([root.rendPath])
        root._waitFor("Project Rend", 45000, () => root._find("rendapp"), (rend) => root._startHelium(rend.address))
    }

    // A new window opens in the focused group, so Rend is focused first; _joinGroup covers a Helium that opened outside it.
    function _startHelium(rendAddress) {
        root._step("Starting Helium")
        if (root._groupedHelium(rendAddress)) {
            root._done()
            return
        }
        // The Tower's Helium is still open (Rend was closed and reopened): back into the new group, not a second one.
        let kept = root.heliumAddress
        if (kept !== "" && root._byAddress(kept)) {
            root._step("Grouping Project Rend and Helium")
            root._joinGroup(rendAddress, kept)
            root._waitFor("Helium to join Rend's group", 5000,
                          () => root._byAddress(rendAddress)?.grouped.includes(kept), () => root._done())
            return
        }
        HyprlandService.focusWindow(rendAddress)
        let before = root._heliumAddresses()
        Quickshell.execDetached([root.heliumLauncher, `--profile-directory=${root.heliumProfile}`])
        root._waitFor("Helium", 45000, () => root._heliumAddresses().find(a => !before.includes(a)), (address) => {
            root.heliumAddress = address
            root._step("Grouping Project Rend and Helium")
            root._joinGroup(rendAddress, address)
            root._waitFor("Helium to join Rend's group", 5000,
                          () => root._byAddress(rendAddress)?.grouped.includes(address), () => root._done())
        })
    }

    // Helium into Rend's group, Rend made a group first if it isn't one (tower-rend opens it as one).
    function _joinGroup(rendAddress, heliumAddress) {
        let rend = root._byAddress(rendAddress)
        if (rend && rend.grouped.includes(heliumAddress)) return
        let r = HyprlandService.luaString("address:" + rendAddress)
        let h = HyprlandService.luaString("address:" + heliumAddress)
        HyprlandService.dispatch(`function()
            local r = hl.get_window(${r})
            if r and not r.group then hl.dispatch(hl.dsp.group.toggle({ window = ${r} })) end
            r = hl.get_window(${r})
            local h = hl.get_window(${h})
            if r and h and r.group then r.group:add(h) end
        end`)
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
            root.refreshClients()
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
            Qt.callLater(root.refreshClients)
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
                root.serviceToggleFailed(command[2] === "stop" ? "stop" : "start", toggleErr.text.trim() || "exit " + code)
            }
            statusProcess.running = true
        }
    }

    Component.onCompleted: root.refreshClients()
}
