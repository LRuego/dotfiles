// services/network/TailscaleService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.ui

Item {
    id: root

    // --- STATE ---
    property bool connected:     false
    property bool targetActive:  false
    property bool transitioning: false

    readonly property bool active: transitioning ? targetActive : connected

    // --- DATA ---
    property var peers: []

    // --- STATUS ---
    // Polled every 10 s; an unchanged answer is skipped, so the peer list only rebuilds when something changed.
    property string _lastStatus: ""

    Process {
        id: statusProc
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.transitioning) return
                if (text === root._lastStatus) return
                root._lastStatus = text
                root._parse(text)
            }
        }
        onExited: (code) => {
            if (code !== 0 && !root.transitioning) {
                root._lastStatus = ""
                root.connected   = false
                root.peers       = []
            }
        }
    }

    function _peer(p, isSelf) {
        return {
            "name":             (!isSelf && p.HostName === "localhost") ? (p.DNSName ?? "").split(".")[0] : (p.HostName ?? ""),
            "dnsName":          p.DNSName ?? "",
            "ip":               p.TailscaleIPs?.[0] ?? "", // a fresh or expired node can have none
            "os":               p.OS ?? "",
            "online":           isSelf || (p.Online ?? false),
            "tags":             p.Tags ?? [],
            "lastSeen":         p.LastSeen ?? "",
            "isSelf":           isSelf,
            "isExitNode":       !isSelf && (p.ExitNodeOption ?? false),
            "isActiveExitNode": !isSelf && (p.ExitNode ?? false) // the peer's own flag; IP lists differ in form
        }
    }

    function _parse(text) {
        let parsed
        try {
            parsed = JSON.parse(text)
        } catch (e) {
            return
        }
        root.connected = parsed.BackendState === "Running"
        let list = []
        if (parsed.Self) list.push(root._peer(parsed.Self, true))
        for (let key in parsed.Peer ?? {}) list.push(root._peer(parsed.Peer[key], false))
        // Self first, then online, then alphabetical
        list.sort((a, b) => {
            if (a.isSelf)              return -1
            if (b.isSelf)              return 1
            if (a.online && !b.online) return -1
            if (!a.online && b.online) return 1
            return a.name.localeCompare(b.name)
        })
        root.peers = list
    }

    Timer {
        interval:         10000
        running:          !root.transitioning
        repeat:           true
        triggeredOnStart: true
        onTriggered:      statusProc.running = true
    }

    // --- CONNECT / DISCONNECT ---
    // Output is read as it arrives: `tailscale up` that needs a login prints a URL and then waits for it.
    property string _output:   ""
    property string _loginUrl: ""

    Process {
        id: switchProc
        stdout: SplitParser {
            onRead: (line) => {
                root._output += line + "\n"
                let url = line.match(/https:\/\/login\.tailscale\.com\/\S+/)
                if (url && root._loginUrl === "") {
                    root._loginUrl = url[0]
                    let link = url[0]
                    NotificationService.notify({ source: "Tailscale", title: "Login needed", body: "Click to open " + link,
                                                 icon: Assets.tailscaleIcon, timeout: 15000,
                                                 onClick: () => Qt.openUrlExternally(link) })
                }
            }
        }
        onExited: (code) => {
            watchdog.stop()
            if (code !== 0 && root._loginUrl === "") {
                let what = command[4] === "up" ? "connect" : "disconnect"
                let msg  = root._output.trim().split("\n").slice(-2).join(" ") || `exit ${code}`
                NotificationService.notify({ source: "Tailscale", title: `Couldn't ${what}`, body: msg,
                                             icon: Assets.tailscaleIcon, timeout: 5000, transient: true })
            }
            root._finish()
        }
    }

    // A login that's never finished would block forever; the URL has been shown by then.
    Timer {
        id:       watchdog
        interval: 10000
        onTriggered: {
            if (root._loginUrl === "")
                NotificationService.notify({ source: "Tailscale", title: "No answer", body: "tailscale didn't respond within 10 s",
                                             icon: Assets.tailscaleIcon, timeout: 5000, transient: true })
            switchProc.running = false
        }
    }

    // Lets the backend settle, then reads the real state again.
    Timer {
        id:       settle
        interval: 1000
        onTriggered: {
            root.transitioning = false
            root._lastStatus   = ""
            statusProc.running = true
        }
    }

    function _finish() {
        if (!settle.running) settle.start()
    }

    // --- ACTIONS ---
    function toggle() {
        if (root.transitioning) return
        root.transitioning = true
        root.targetActive  = !root.connected
        root._output   = ""
        root._loginUrl = ""
        switchProc.command = ["sh", "-c", 'exec tailscale "$1" 2>&1', "sh", root.connected ? "down" : "up"]
        switchProc.running = true
        watchdog.start()
    }
}
