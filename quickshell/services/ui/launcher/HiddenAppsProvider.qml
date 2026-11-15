// services/ui/launcher/HiddenAppsProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Apps hidden from every launcher: entries in ~/.local/share/applications with NoDisplay=true, made and undone by
// scripts/hide_app.sh. A hidden app drops out of the index once DesktopEntries rescans.
Singleton {
    id: root

    property var apps: [] // { id, name, icon, ours: a hide_app.sh copy }, by name

    function load() {
        if (!listProc.running) listProc.running = true
    }

    function hide(id) {
        Quickshell.execDetached([Quickshell.shellPath("scripts/hide_app.sh"), id])
    }

    // Unhides queue up while a run is busy, then go out together.
    property var _queue: []

    function unhide(id) {
        if (id && !root._queue.includes(id)) root._queue = root._queue.concat([id])
        if (unhideProc.running || root._queue.length === 0) return
        unhideProc.ids     = root._queue
        root._queue        = []
        unhideProc.running = true
    }

    Process {
        id: listProc
        command: ["sh", "-c",
            'for f in "$HOME"/.local/share/applications/*.desktop; do grep -q "^NoDisplay=true" "$f" || continue; ' +
            'm=$(head -n 1 "$f" | grep -c hide_app.sh); ' +
            'awk -v id="$(basename "$f" .desktop)" -v m="$m" \'/^\\[/ { main = ($0 == "[Desktop Entry]") } ' +
            'main && /^Name=/ && n == "" { n = substr($0, 6) } main && /^Icon=/ && i == "" { i = substr($0, 6) } ' +
            'END { printf "%s\\t%s\\t%s\\t%s\\n", id, n, i, m }\' "$f"; done']
        stdout: StdioCollector {
            onStreamFinished: root.apps = text.split("\n").filter(l => l !== "").map(l => {
                let f = l.split("\t")
                return { id: f[0], name: f[1] || f[0], icon: f[2] ?? "", ours: f[3] === "1" }
            }).sort((a, b) => a.name.localeCompare(b.name))
        }
    }

    Process {
        id: unhideProc
        property var ids: []
        command: [Quickshell.shellPath("scripts/hide_app.sh"), "--unhide"].concat(ids)
        onExited: {
            root.load()
            if (root._queue.length > 0) root.unhide(null)
        }
    }
}
