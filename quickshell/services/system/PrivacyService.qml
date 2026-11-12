// services/system/PrivacyService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Mic, camera, location and screen-share indicators, event-driven: PipeWire links for mic and screen share,
// counted inotify opens/closes of /dev/video* for the camera. Replaced scripts/privacy_dots.sh, a 2 s poll that cost ~30% of a core.
Item {
    id: root

    // --- STATE ---
    readonly property bool micActive: root._micLinks.length > 0
    readonly property bool camActive: root.camApp !== ""
    readonly property bool locActive: root.locApp !== ""
    readonly property bool scrActive: root._shareNodes.length > 0

    readonly property string micApp: root._names(root._micLinks.map(g => g.target))
    property string          camApp: ""
    property string          locApp: ""
    readonly property string scrApp: root._shareApp()

    // For scripts and checks: `qs ipc call privacy status` prints the state as JSON.
    IpcHandler {
        target: "privacy"
        function status(): string {
            return JSON.stringify({ mic: root.micActive, micApp: root.micApp, cam: root.camActive, camApp: root.camApp,
                                    loc: root.locActive, locApp: root.locApp, scr: root.scrActive, scrApp: root.scrApp })
        }
    }

    // --- PIPEWIRE ---
    // Binding fills node properties (the ?? [] covers teardown on reload, when the lists read undefined) (media.class, media.name) and link states; unbound links read as Unlinked.
    PwObjectTracker {
        objects: (Pipewire.nodes?.values ?? []).concat(Pipewire.linkGroups?.values ?? [])
    }

    function _class(node) {
        return node?.properties?.["media.class"] ?? ""
    }

    function _mediaName(node) {
        return node?.properties?.["media.name"] ?? node?.name ?? ""
    }

    function _names(nodes) {
        return [...new Set(nodes.map(n => n.name || root._mediaName(n)).filter(s => s))].join(", ")
    }

    readonly property var _activeLinks: (Pipewire.linkGroups?.values ?? []).filter(g => g?.state === PwLinkState.Active && g.source && g.target)

    // An app's recording stream pulling from a mic (the old script's "Audio/Source is running").
    readonly property var _micLinks: root._activeLinks.filter(g =>
        ["Audio/Source", "Audio/Source/Virtual"].includes(root._class(g.source)) && root._class(g.target) === "Stream/Input/Audio")

    // xdg-desktop-portal-hyprland, gpu-screen-recorder or OBS capture nodes exist only while sharing.
    readonly property var _shareNodes: (Pipewire.nodes?.values ?? []).filter(n => /^(xdph-streaming|gsr-default|game capture)/.test(root._mediaName(n)))

    // Whatever is reading a share node (a browser, OBS), else the share node itself.
    function _shareApp() {
        let readers = root._activeLinks.filter(g => root._shareNodes.includes(g.source)).map(g => g.target)
        return root._names(readers.length > 0 ? readers : root._shareNodes)
    }

    // --- CAMERA ---
    // inotify reports every open and close of /dev/video*, so open handles are counted without scanning. Apps that only
    // probe the camera (Discord does, several times a second) open and close it at once; a handle still open after 1 s
    // is a real user, and only then is /proc scanned for its name. A scan also sets the count at startup.
    property int _camFds: 0
    // Bumped on every open/close, so a scan that raced one can be thrown away
    property int _camSeq: 0

    Process {
        id:      camWatch
        running: true
        command: ["sh", "-c", 'ls /dev/video* >/dev/null 2>&1 || exit 0; exec inotifywait -m -q -e open -e close --format "%e" /dev/video*']
        stdout: SplitParser {
            onRead: event => {
                root._camSeq++
                if (event.includes("OPEN"))       root._camFds++
                else if (event.includes("CLOSE")) root._camFds = Math.max(0, root._camFds - 1)
                if (root._camFds === 0) {
                    camHeld.stop()
                    root.camApp = ""
                } else if (!camHeld.running && root.camApp === "") {
                    camHeld.start()
                }
            }
        }
    }

    Timer {
        id:          camHeld
        interval:    1000
        onTriggered: if (root._camFds > 0 && !camScan.running) camScan.running = true
    }

    // Prints the comm of every process holding a video fd, one line per fd. Only our own processes are readable.
    // inotify can only watch nodes that exist, so a camera plugged in (or removed) later restarts the watcher.
    Process {
        running: true
        command: ["inotifywait", "-m", "-q", "-e", "create", "-e", "delete", "--format", "%f", "/dev"]
        stdout: SplitParser {
            onRead: name => { if (name.startsWith("video")) camRewatch.restart() }
        }
    }

    Timer {
        id:       camRewatch
        interval: 1000
        onTriggered: {
            camWatch.running = false
            root._camFds = 0
            root.camApp  = ""
            Qt.callLater(() => {
                camWatch.running = true
                camScan.running  = true
            })
        }
    }

    Process {
        id:      camScan
        running: true
        property int startSeq: 0
        onRunningChanged: if (running) startSeq = root._camSeq
        command: ["sh", "-c", 'for fd in $(find /proc/[0-9]*/fd -maxdepth 1 -lname "/dev/video*" 2>/dev/null); do ' +
                              'p=${fd#/proc/}; cat "/proc/${p%%/*}/comm" 2>/dev/null; done']
        stdout: StdioCollector {
            onStreamFinished: {
                // A camera opened or closed while scanning: this result is stale, so scan again if still in use
                if (camScan.startSeq !== root._camSeq) {
                    if (root._camFds > 0) camHeld.restart()
                    return
                }
                let holders = text.split("\n").filter(s => s)
                if (holders.length > 0) root._camFds = holders.length
                root.camApp = holders.length > 0 ? [...new Set(holders)].join(", ") : root._camFds > 0 ? "unknown app" : ""
            }
        }
    }

    // --- LOCATION ---
    // geoclue isn't installed here; when it is, its process is checked every 5 s.
    property bool _hasGeoclue: false

    Process {
        running: true
        command: ["test", "-x", "/usr/lib/geoclue"]
        onExited: (code) => root._hasGeoclue = code === 0
    }

    Timer {
        interval:         5000
        running:          root._hasGeoclue
        repeat:           true
        triggeredOnStart: true
        onTriggered:      locScan.running = true
    }

    Process {
        id: locScan
        command: ["pidof", "geoclue"]
        onExited: (code) => root.locApp = code === 0 ? "geoclue" : ""
    }
}
