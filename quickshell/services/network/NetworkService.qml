// services/network/NetworkService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // --- STATE ---
    property string connection: "none" // "ethernet" | "wifi" | "none"
    property string ssid: ""
    property int    signal: 0

    // --- MONITORING ---
    // nmcli monitor prints a line per change. A monitor that keeps dying is restarted 5 times, then left alone;
    // any output resets the count.
    property int restartAttempts: 0

    Process {
        id: monitorProc
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: {
                root.restartAttempts = 0
                updateTimer.restart()
            }
        }
        onExited: {
            if (root.restartAttempts < 5) {
                root.restartAttempts++
                restartDelay.restart()
            } else {
                console.warn("[NetworkService] nmcli monitor failed too many times, giving up")
            }
        }
    }

    Timer {
        id: restartDelay
        interval: 2000
        onTriggered: monitorProc.running = true
    }

    // --- UPDATE DEBOUNCE ---
    // A change during a fetch runs one more fetch after it, so the last event of a burst is never lost.
    property bool _again: false

    Timer {
        id: updateTimer
        interval: 100
        onTriggered: root._fetch()
    }

    function _fetch() {
        if (statusProc.running) {
            root._again = true
            return
        }
        statusProc.running = true
    }

    Process {
        id: statusProc
        command: ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"]
        stdout: StdioCollector {
            onStreamFinished: root.parseStatus(text)
        }
        onExited: {
            if (!root._again) return
            root._again = false
            Qt.callLater(root._fetch)
        }
    }

    // --- SIGNAL ---
    // Signal strength changes don't show up in nmcli monitor, so it's read once a minute while on Wi-Fi.
    Timer {
        interval:         60000
        running:          root.connection === "wifi"
        repeat:           true
        triggeredOnStart: true
        onTriggered:      if (!signalProc.running) signalProc.running = true
    }

    Process {
        id: signalProc
        command: ["nmcli", "-t", "-f", "ACTIVE,SIGNAL", "dev", "wifi", "list", "--rescan", "no"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (let line of text.trim().split("\n")) {
                    if (line.startsWith("yes:")) {
                        root.signal = parseInt(line.split(":")[1])
                        break
                    }
                }
            }
        }
    }

    // --- PARSER ---
    function parseStatus(data) {
        let ethActive = false
        let ethName = ""
        let wifiActive = false
        let wifiName = ""

        for (let line of data.trim().split("\n")) {
            const parts = line.split(":")
            if (parts.length < 4) continue

            const type = parts[1]
            // "connected", or "connected (externally)" for connections NetworkManager didn't start
            const isConnected = parts[2].startsWith("connected")
            const connName = parts.slice(3).join(":")

            if (isConnected) {
                if (type === "ethernet") {
                    ethActive = true
                    ethName = connName
                } else if (type === "wifi") {
                    wifiActive = true
                    wifiName = connName
                }
            }
        }

        if (ethActive) {
            root.connection = "ethernet"
            root.ssid = ethName
            root.signal = 100
        } else if (wifiActive) {
            root.connection = "wifi"
            root.ssid = wifiName
        } else {
            root.connection = "none"
            root.ssid = ""
            root.signal = 0
        }
    }

    Component.onCompleted: statusProc.running = true
}
