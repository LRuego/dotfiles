// services/ui/capture/RecordService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.ui

// Screen recordings for the capture overlay's record mode (CaptureService; the pill in
// components/capture/CaptureRecordPill.qml). scripts/record.sh runs in its own user unit, so a Quickshell reload or
// crash can't stop a recording; what it's doing is read back from its state file, so it shows again after a reload.
Singleton {
    id: root

    // --- STATE ---
    property bool   starting:  false // asked to start, the state file not there yet
    property bool   recording: false // the state file exists: recording or making the GIF
    property string phase:     ""    // "recording" or "converting" (the GIF)
    property real   started:   0     // ms since the epoch
    property string target:    ""    // a monitor name, or "region"
    property var    region:    null  // { x, y, w, h } in global logical coordinates, for a region
    property bool   gif:       false
    property bool   audio:     false
    property bool   mic:       false
    readonly property bool busy: root.starting || root.recording

    property real _now: Date.now()
    readonly property int elapsed: root.recording && root.started > 0
                                   ? Math.max(0, Math.floor((root._now - root.started) / 1000)) : 0

    readonly property string statePath: Paths.runtime + "/capture/record.json"
    readonly property string _unit: "qs-record" // keep in step with scripts/record.sh's header

    // --- API ---
    // target: a monitor name, or "region" with region { x, y, w, h } (global logical). opts: { gif, audio, mic }.
    // Starts a moment later, so the overlay that picked it is gone from the first frame.
    function start(target, region, opts) {
        if (root.busy) return
        let args = [Quickshell.shellPath("scripts/record.sh"), "run", root.statePath, target]
        if (target === "region")
            args.push("--region", `${Math.round(region.w)}x${Math.round(region.h)}+${Math.round(region.x)}+${Math.round(region.y)}`)
        if (opts.gif) args.push("--gif")
        if (opts.audio) args.push("--audio")
        if (opts.mic) args.push("--mic")
        launch.command = ["systemd-run", "--user", "--collect", "--quiet", "--unit=" + root._unit,
                          "--working-directory=" + Paths.home, "--"].concat(args)
        root.starting = true
        startDelay.restart()
    }

    // gpu-screen-recorder saves on SIGINT; only the script gets it and passes it on once.
    function stop() {
        if (!root.recording || root.phase !== "recording") return
        stopProc.running = true
    }

    function toggle() {
        if (root.recording) root.stop()
    }

    // --- PROCESSES ---
    Timer {
        id: startDelay
        interval: 180
        onTriggered: launch.running = true
    }

    Process {
        id: launch
        stderr: StdioCollector { id: launchErr }
        onExited: code => {
            if (code === 0) return stateFile.reload()
            root.starting = false
            NotificationService.notify({ source: "Screen recording", title: "Recording didn't start",
                                         body: launchErr.text.trim() || `systemd-run exited ${code}`, transient: true })
        }
    }

    Process {
        id: stopProc
        command: ["systemctl", "--user", "kill", "--kill-whom=main", "-s", "INT", root._unit]
    }

    // --- STATE FILE ---
    FileView {
        id: stateFile
        path:         root.statePath
        printErrors:  false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let s
            try { s = JSON.parse(text()) } catch (e) { return }
            let m = String(s.region ?? "").match(/^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$/)
            if (s.phase === "done" || s.phase === "failed") return root._finished(s)
            root.phase     = s.phase ?? "recording"
            root.started   = s.started ?? 0
            root.target    = s.target ?? ""
            root.region    = m ? { x: +m[3], y: +m[4], w: +m[1], h: +m[2] } : null
            root.gif       = !!s.gif
            root.audio     = !!s.audio
            root.mic       = !!s.mic
            root.recording = true
            root.starting  = false
        }
        onLoadFailed: {
            root.recording = false
            root.phase = ""
        }
    }

    // --- RESULT ---
    // record.sh leaves its last state ("done" or "failed") for this: the notification is posted once (by when the
    // recording started), then the file is removed. One left from before a restart is posted then.
    property real _announced: 0

    function _finished(s) {
        root.recording = false
        root.starting = false
        root.phase = ""
        removeState.running = true
        if (s.started === root._announced) return
        root._announced = s.started

        if (s.phase === "failed" || !s.result) {
            NotificationService.notify({ source: "Screen recording", title: "Recording failed",
                                         body: s.error || "Nothing was saved.", icon: Assets.captureRecord })
            return
        }
        let file = String(s.result), name = file.slice(file.lastIndexOf("/") + 1)
        let t = Number(s.seconds) || 0
        let length = t >= 60 ? `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}` : `${t} s`
        let gif = file.endsWith(".gif")
        let note = s.error ? ` · ${s.error}` : " · copied, paste it to share"
        NotificationService.notify({
            source:  "Screen recording",
            title:   gif ? "GIF saved" : "Recording saved",
            body:    `${name} · ${length}${note}`,
            icon:    Assets.captureRecord,
            image:   String(s.thumb ?? ""),
            file:    file,
            onClick: () => Quickshell.execDetached(["xdg-open", file])
        })
    }

    Process {
        id: removeState
        command: ["rm", "-f", "--", root.statePath]
    }

    // Ticks the timer, and re-reads the state file: watching a file that doesn't exist yet catches nothing.
    Timer {
        interval: 1000
        repeat:   true
        running:  root.busy
        onTriggered: {
            root._now = Date.now()
            stateFile.reload()
        }
    }

    // Gives up on a start the script never confirmed
    Timer {
        interval: 6000
        running:  root.starting
        onTriggered: root.starting = false
    }

    Component.onCompleted: stateFile.reload()
}
