// services/ui/launcher/FileSearchProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.lib
import qs.services.system

// Files in the home folder for the launcher's files tab: fd finds by the first word (a literal), fzf ranks by the
// whole term. Also checks which recent files are gone.
Singleton {
    id: root

    property var    results:     [] // paths, folders ending in /
    property string answeredFor: ""
    property var    recentMissing: []

    signal answered()

    function search(term) {
        if (term !== "") return proc.request(term)
        proc.cancel()
        root.results     = []
        root.answeredFor = ""
    }

    LatestProcess {
        id:    proc
        delay: 120
        command: term => {
            let excludes = []
            for (let e of UserConfig.launcherFileExcludes) excludes.push("--exclude", e)
            return ["sh", "-c",
                't="$1"; f="$2"; shift 2; fd --fixed-strings --one-file-system --max-results 2000 "$@" -- "$t" "$HOME" 2>/dev/null | fzf --filter "$f" | head -40',
                "sh", term.split(/\s+/)[0], term].concat(excludes)
        }
        onAnswered: (term, text) => {
            root.results     = text.split("\n").filter(l => l !== "")
            root.answeredFor = term
            root.answered()
        }
    }

    // Run each time the files tab shows recents.
    function checkRecent(paths) {
        if (paths.length === 0 || recentProc.running) return
        recentProc.paths   = paths
        recentProc.running = true
    }

    Process {
        id: recentProc
        property var paths: []
        command: ["sh", "-c", 'for p; do [ -e "$p" ] || printf "%s\\n" "$p"; done', "sh"].concat(paths)
        stdout: StdioCollector {
            onStreamFinished: root.recentMissing = text.split("\n").filter(l => l !== "")
        }
    }
}
