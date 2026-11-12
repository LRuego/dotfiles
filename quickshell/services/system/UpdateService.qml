// services/system/UpdateService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * UpdateService — polls for pending pacman/AUR updates.
 *
 * Runs `checkupdates` (official repos) and `paru -Qua` (AUR) every hour, or on demand via refresh().
 * Official packages are also checked against `pacman -Sl core` so [core] packages can be flagged in the UI.
 * A failed check (offline, database locked, AUR down) sets `error` instead of reporting "up to date".
 * The time of the last check is kept, so a Quickshell reload doesn't hit the network again within the hour.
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
    property bool   panelCollapsed: true

    property bool   _extraDone:  false
    property bool   _aurDone:    false
    property bool   _coreDone:   false
    property var    _extraRaw:   []
    property var    _aurRaw:     []
    property var    _coreNames:  []
    property string _extraError: ""
    property string _aurError:   ""

    readonly property int    checkEveryMs: 60 * 60 * 1000
    readonly property string _checkedPath: Quickshell.env("HOME") + "/.local/state/quickshell/updates-checked"

    Timer {
        interval:    root.checkEveryMs
        repeat:      true
        running:     true
        onTriggered: root.refresh()
    }

    // On startup: check only if the last check is over an hour old (or unknown).
    FileView {
        id:          checkedFile
        path:        root._checkedPath
        printErrors: false
        onLoaded: {
            root.lastChecked = text().trim()
            let age = Date.now() - Date.parse(root.lastChecked)
            if (!(age >= 0 && age < root.checkEveryMs)) root.refresh()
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
        checkedFile.setText(lastChecked)
    }
}
