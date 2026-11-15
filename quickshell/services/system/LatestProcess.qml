// services/system/LatestProcess.qml
import QtQuick
import Quickshell
import Quickshell.Io

// "Latest request wins": runs `command(request)` one at a time for the newest request. Output for a request that's
// no longer wanted is dropped, and the newest one runs as soon as the current run ends.
Scope {
    id: root

    // --- API ---
    property var  command: req => []  // argv for a request
    property var  stdin:   null       // optional: req => text written to stdin, which is then closed
    property int  delay:   0          // ms to wait after the last request before running it
    property string wanted: ""
    property bool   active: false     // false after cancel(): nothing is wanted
    readonly property bool running: proc.running

    signal starting(string request)              // just before its stdin is written (snapshot what it reads)
    signal answered(string request, string text) // only for the request still wanted

    function request(req) {
        root.wanted = req
        root.active = true
        if (root.delay > 0) timer.restart()
        else                root._start()
    }

    function cancel() {
        root.active = false
        timer.stop()
    }

    function _start() {
        if (!root.active || proc.running) return // a running one restarts this when it ends
        proc.req          = root.wanted
        proc.command      = root.command(root.wanted)
        proc.stdinEnabled = root.stdin !== null
        proc.running      = true
    }

    Timer {
        id:          timer
        interval:    root.delay
        onTriggered: root._start()
    }

    Process {
        id: proc
        property string req: ""
        onStarted: {
            root.starting(req)
            if (root.stdin === null) return
            write(root.stdin(req))
            stdinEnabled = false
        }
        stdout: StdioCollector {
            onStreamFinished: if (root.active && proc.req === root.wanted) root.answered(proc.req, text)
        }
        // Deferred so this run's output is handled first.
        onRunningChanged: {
            if (running) return
            Qt.callLater(() => {
                if (root.active && !proc.running && proc.req !== root.wanted && !timer.running) root._start()
            })
        }
    }
}
