// services/network/VncService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.system
import qs.services.ui

// wayvnc.service: running state, connected clients (live from `wayvncctl event-receive`) and the capture setting.
Item {
    id: root

    readonly property string serviceName: "wayvnc.service"
    readonly property string configPath:  Quickshell.env("HOME") + "/.config/wayvnc/config"
    readonly property string capturePath: Quickshell.env("HOME") + "/.local/state/wayvnc/capture.env"

    // --- STATE ---
    property bool   active:        false
    property bool   transitioning: false   // between a start/stop/restart request and the next status check
    property var    clients:       []      // [{ id, address }] from wayvncctl client-list
    property string capture:       "all"   // saved setting: "all" (every monitor) or an output name
    property string address:       ""      // from the wayvnc config
    property string port:          "5900"
    readonly property string endpoint: root.address ? `${root.address}:${root.port}` : ""

    // A client's Tailscale peer ({ name, os, ... }), when its address is one; else null.
    function peerFor(address) {
        return TailscaleService.peers.find(p => p.ip === address) ?? null
    }

    function clientName(client) {
        return root.peerFor(client.address)?.name ?? client.address
    }

    // --- ACTIONS ---
    function toggle() {
        root._run(["systemctl", "--user", root.active ? "stop" : "start", root.serviceName])
    }

    function disconnect(id) {
        root._run(["wayvncctl", "client-disconnect", String(id)])
    }

    function copyAddress() {
        if (!root.endpoint) return
        UtilService.copyToClipboard(root.endpoint)
        NotificationService.notify({ source: "VNC", title: "Address copied", body: root.endpoint, icon: Assets.vnc,
                                     timeout: 1500, transient: true })
    }

    // "all" or an output name. Saved for the next start; single monitor to single monitor switches live,
    // anything involving "all" restarts wayvnc (it can't leave or enter all-monitors mode while running).
    // `capture` follows the file, so the menu never shows a setting that wasn't saved; a change made while one is
    // being written waits its turn.
    property string _pendingCapture: ""

    function setCapture(mode) {
        if (captureWriter.running) {
            root._pendingCapture = mode
            return
        }
        if (mode === root.capture) return
        let live = root.active && root.capture !== "all" && mode !== "all"
        captureWriter.after = live ? ["wayvncctl", "output-set", mode]
                                   : (root.active ? ["systemctl", "--user", "restart", root.serviceName] : [])
        captureWriter.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "WAYVNC_CAPTURE=%s\\n" "$2" > "$1"',
                                 "sh", root.capturePath, mode === "all" ? "--desktop" : `--output=${mode}`]
        captureWriter.running = true
    }

    function refresh() {
        statusProc.running = true
        if (root.active) clientsProc.running = true
    }

    // Actions run one after another; one asked for while another runs is queued, not dropped.
    property var _queue: []

    function _run(cmd) {
        root.transitioning = true
        root._queue = root._queue.concat([cmd])
        root._next()
    }

    function _next() {
        if (actionProc.running || root._queue.length === 0) return
        actionProc.command = root._queue[0]
        root._queue = root._queue.slice(1)
        actionProc.running = true
    }

    function _onEvent(line) {
        let ev
        try { ev = JSON.parse(line) } catch (e) { return }   // wayvncctl also prints plain error lines
        let p = ev.params ?? {}
        if (ev.method === "client-connected" || ev.method === "client-disconnected") {
            let who = root.peerFor(p.address)?.name ?? p.address
            if (ev.method === "client-connected")
                NotificationService.notify({ source: "VNC", title: "Viewer connected", body: who, icon: Assets.vnc,
                                             timeout: 3000, transient: true })
            else
                NotificationService.notify({ source: "VNC", title: "Viewer disconnected", icon: Assets.vnc,
                                             timeout: 2000, transient: true })
            clientsProc.running = true
        } else if (ev.method === "wayvnc-startup" || ev.method === "wayvnc-shutdown") {
            if (ev.method === "wayvnc-shutdown") root.clients = []
            root.refresh()
        }
    }

    // --- PROCESSES ---
    Process {
        id: actionProc
        stderr: StdioCollector { id: actionErr }
        onExited: (code) => {
            if (code !== 0)
                NotificationService.notify({ source: "VNC", title: "Command failed",
                                             body: `${command.join(" ")}: ${actionErr.text.trim() || "exit " + code}`,
                                             icon: Assets.vnc, timeout: 4000, transient: true })
            root.refresh()
            Qt.callLater(root._next)
        }
    }

    Process {
        id: captureWriter
        property var after: []
        onExited: (code) => {
            captureFile.reload()
            if (code !== 0) {
                NotificationService.notify({ source: "VNC", title: "Couldn't save the capture setting", icon: Assets.vnc,
                                             timeout: 4000, transient: true })
            } else if (after.length) {
                root._run(after)
            }
            if (root._pendingCapture !== "") {
                let next = root._pendingCapture
                root._pendingCapture = ""
                Qt.callLater(() => root.setCapture(next))
            }
        }
    }

    Process {
        id:      statusProc
        command: ["systemctl", "--user", "is-active", root.serviceName]
        stdout: StdioCollector {
            onStreamFinished: {
                root.active = text.trim() === "active"
                // Still busy while an action runs or waits.
                if (!actionProc.running && root._queue.length === 0) root.transitioning = false
                if (!root.active) root.clients = []
            }
        }
    }

    Process {
        id:      clientsProc
        command: ["wayvncctl", "--json", "client-list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.clients = JSON.parse(text) } catch (e) { root.clients = [] }
            }
        }
    }

    // Long-lived: waits for wayvnc to start (-w) and follows it across restarts (-r).
    Process {
        id:      eventProc
        command: ["wayvncctl", "--json", "--wait", "--reconnect", "event-receive"]
        running: true
        stdout: SplitParser { onRead: (line) => root._onEvent(line) }
        onExited: eventRestart.start()
    }

    Timer {
        id:          eventRestart
        interval:    5000
        onTriggered: eventProc.running = true
    }

    // Fallback in case an event is missed; event-receive already reports starts, stops and viewers.
    Timer {
        interval:         60000
        running:          true
        repeat:           true
        triggeredOnStart: true
        onTriggered:      root.refresh()
    }

    // --- FILES ---
    FileView {
        path:         root.configPath
        printErrors:  false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let t = text()
            root.address = (t.match(/^\s*address\s*=\s*(\S+)/m) ?? [])[1] ?? ""
            root.port    = (t.match(/^\s*port\s*=\s*(\d+)/m) ?? [])[1] ?? "5900"
        }
    }

    FileView {
        id:           captureFile
        path:         root.capturePath
        printErrors:  false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let m = text().match(/WAYVNC_CAPTURE=--output=(\S+)/)
            root.capture = m ? m[1] : "all"
        }
    }
}
