// services/ui/editor/EditorService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.system
import qs.services.ui

// The image editor's files and finishing (components/editor/): the image files open in editor windows
// (EditorWindows.qml makes one per entry; `qs ipc call editor open FILE` and EditorService.open add them), and what
// an editor's copy, save or discard does with its export: the clipboard, ~/Pictures/Screenshots (or the caller's
// output path), a "Screenshot" notification.
Singleton {
    id: root

    // --- STATE ---
    // { id, path, output, name, temp }: output is where Save writes ("" for a new file in Screenshots); temp: the
    // file is ours (a capture's crop) and goes when its window closes
    property var files: []

    readonly property string tempDir:     Paths.runtime + "/editor"
    readonly property string screenshots: Paths.home + "/Pictures/Screenshots"

    property int _next: 0

    // --- API ---
    function open(path, output, temp) {
        let p = String(path ?? "")
        if (p === "") return
        root.files = root.files.concat([{ id: ++root._next, path: p, output: String(output ?? ""),
                                          name: p.slice(p.lastIndexOf("/") + 1), temp: temp === true }])
    }

    function close(id) {
        let f = root.files.find(f => f.id === id)
        if (f?.temp) root.removeTemp(f.path)
        root.files = root.files.filter(f => f.id !== id)
    }

    // A temporary image of ours: only ever in the runtime folder (a capture's crop, an export)
    function removeTemp(path) {
        let p = String(path ?? "")
        if (p.startsWith(Paths.runtime + "/") && p.endsWith(".png") && !p.includes("/../"))
            Quickshell.execDetached(["rm", "-f", "--", p])
    }

    // An editor finished: "copy" (clipboard), "save" (a file, and the clipboard) or "discard". done() runs once the
    // export is written (or right away for a discard), so the host can close.
    // The notifications match a quick copy's (capture.sh shot): the file's name, its preview and the card's copy/open
    // icons. A copy's export stays in copiesDir for them, a while (prep prunes it).
    function finish(editor, action, output, done) {
        if (action === "discard") return done()
        let name = `${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")}.png`
        let tmp = `${root.copiesDir}/${name}`
        prep.then = () => editor.exportTo(tmp, ok => {
            done()
            if (!ok) return root._notify("Screenshot failed", name, "")
            if (action === "save") root._save(tmp, output, name)
            else CopyService.copy({ file: tmp, type: "image/png" }, () => root._notify("Screenshot copied", name, tmp))
        })
        prep.running = true
    }

    // --- HELPERS ---
    readonly property string copiesDir: root.tempDir + "/copies"

    // The export's folder exists before it's written (saveToFile doesn't make it); copies older than 10 minutes go
    // (their popups are long gone). Only ever that folder.
    Process {
        id: prep
        property var then: null
        command: ["sh", "-c", 'case $1 in */quickshell/editor/copies) mkdir -p -- "$1" && '
                              + 'find "$1" -maxdepth 1 -name "*.png" -mmin +10 -delete ;; esac', "sh", root.copiesDir]
        onExited: if (prep.then) prep.then()
    }

    function _save(tmp, output, name) {
        let out = output !== "" ? output : `${root.screenshots}/${name}`
        CopyService.copy({ file: tmp, type: "image/png" }, () => {
            mover.out = out
            mover.command = ["sh", "-c", 'mkdir -p "${2%/*}" && mv -f -- "$1" "$2"', "sh", tmp, out]
            mover.running = true
        })
    }

    // The notification once the file is in place, so its preview loads
    Process {
        id: mover
        property string out: ""
        onExited: code => code === 0
            ? root._notify("Screenshot saved", mover.out.slice(mover.out.lastIndexOf("/") + 1), mover.out)
            : root._notify("Screenshot failed", mover.out.slice(mover.out.lastIndexOf("/") + 1), "")
    }

    // Popup only (NotificationService's "screenshot" rule gives the icon)
    function _notify(title, body, file) {
        NotificationService.notify({ source: "Screenshot", title: title, body: body, icon: Assets.captureScreenshot,
                                     image: file, file: file, transient: true })
    }
}
