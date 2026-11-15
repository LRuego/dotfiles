// services/ui/launcher/RunProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.system

// The launcher's run tab: command lookups, path completion and running.
// Commands run in interactive zsh (`-i` loads ~/.zshrc, ~75 ms) so aliases and functions work. Only the first word is
// looked up (whence: aliases, functions, PATH), so a typo shows "not found" before Enter. One interactive zsh answers
// every lookup while `active` (a new zsh per word cost ~28% of a core while typing); answers are cached until
// resetCache().
Singleton {
    id: root

    // --- LOOKUP ---
    property bool   active:   false // the launcher binds this to "open on the run tab"
    property string whichFor: ""
    property bool   whichOk:  true
    property var    _cache:   ({})
    property string _ask:     ""

    function resetCache() {
        root._cache = {} // aliases or PATH may have changed
    }

    function lookup(word) {
        root._ask = word
        whichDelay.restart()
    }

    Timer {
        id:          whichDelay
        interval:    60
        onTriggered: {
            let word = root._ask
            if (word === "") return
            if (word in root._cache) {
                root.whichFor = word
                root.whichOk  = root._cache[word]
                return
            }
            if (whichShell.ready) whichShell.write(word + "\n")
        }
    }

    // Interactive zsh ignores SIGTERM, so it's stopped by closing its stdin: read hits EOF and the loop ends.
    onActiveChanged: {
        if (root.active) {
            whichShell.stdinEnabled = true
            whichShell.running      = true
        } else {
            whichShell.stdinEnabled = false
        }
    }

    // Lines are "1 word" / "0 word"; anything else (output from ~/.zshrc) is ignored.
    Process {
        id: whichShell
        property bool ready: false
        stdinEnabled: true
        command: ["zsh", "-ic", 'while IFS= read -r w; do if whence -- "$w" >/dev/null 2>&1; then print -r -- "1 $w"; else print -r -- "0 $w"; fi; done']
        onStarted: {
            ready = true
            if (root._ask !== "") write(root._ask + "\n")
            if (!root.active) stdinEnabled = false // closed again before zsh came up
        }
        onRunningChanged: if (!running) ready = false
        stdout: SplitParser {
            onRead: line => {
                if (!/^[01] /.test(line)) return
                let word = line.slice(2)
                let next = Object.assign({}, root._cache)
                next[word] = line[0] === "1"
                root._cache = next
                if (word === root._ask) {
                    root.whichFor = word
                    root.whichOk  = next[word]
                }
            }
        }
    }

    // --- PATHS ---
    // For a word starting with `~` or `/`: what it could complete to, folders ending in /.
    property var    paths:    []
    property string pathsFor: ""

    readonly property string _home: Quickshell.env("HOME")

    function isPathWord(w) {
        return w.startsWith("~") || w.startsWith("/")
    }

    function listPaths(word) {
        if (root.isPathWord(word)) return pathProc.request(word)
        pathProc.cancel()
        root.paths    = []
        root.pathsFor = ""
    }

    // `~` alone lists home; the glob only matches dotfiles once the word's last part starts with `.`.
    LatestProcess {
        id:    pathProc
        delay: 40
        command: word => ["sh", "-c",
            'for f in "$1"*; do [ -e "$f" ] || continue; if [ -d "$f" ]; then printf "%s/\\n" "$f"; else printf "%s\\n" "$f"; fi; done | head -n 40',
            "sh", word === "~" ? root._home + "/" : word.replace(/^~(?=\/)/, root._home)]
        onAnswered: (word, text) => {
            let tilde = word.startsWith("~")
            root.paths = text.split("\n")
                .filter(l => l !== "" && !/\/\.\.?\/?$/.test(l))
                .map(l => tilde && l.startsWith(root._home + "/") ? "~" + l.slice(root._home.length) : l)
            root.pathsFor = word
        }
    }

    // --- RUNNING ---
    // Background runs notify on a failing exit (signals, 128+, are left alone: that's usually a closed app); zsh's no-tty zle warning is dropped.
    readonly property string _wrapper:
        'f=$(mktemp); zsh -ic "$1" </dev/null >/dev/null 2>"$f"; rc=$?; ' +
        'if [ "$rc" -ne 0 ] && [ "$rc" -lt 128 ]; then ' +
        'notify-send -a Launcher -i utilities-terminal "Command failed (exit $rc)" "$(printf \'%s\\n%s\' "$1" "$(grep -v \'option: zle\' "$f" | tail -n 5)")"; fi; rm -f "$f"'

    function run(cmd, term) {
        if (term) Quickshell.execDetached(Array.from(UserConfig.launcherRunTerminal).concat(["zsh", "-ic", cmd]))
        else      Quickshell.execDetached(["sh", "-c", root._wrapper, "sh", cmd])
        AppIndexService.recordCommand(cmd, term)
    }
}
