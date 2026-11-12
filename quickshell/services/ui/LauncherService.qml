// services/ui/LauncherService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.system

// Launcher state: visibility, tab (apps, run, files), query, provider results and activation.
Item {
    id: root

    // --- VISIBILITY ---
    property bool   open:       false
    property string screenName: ""

    function show() {
        if (root.open) return
        Hyprland.refreshToplevels() // fills focusHistoryID, used to pick an app's latest window
        root.screenName = Hyprland.focusedMonitor?.name ?? ""
        root.actionsApp     = null
        root.fileActionsRow = null
        root._whichCache    = {} // aliases or PATH may have changed since last time
        root.tab        = "apps"
        root.query      = ""
        root.selected   = 0
        root.open       = true
    }

    function hide() {
        root.open           = false
        root.actionsApp     = null
        root.fileActionsRow = null
    }

    function toggle() {
        root.open ? root.hide() : root.show()
    }

    // SUPER+SPACE: Hyprland's `global` dispatcher with "quickshell:launcher", no process spawn.
    GlobalShortcut {
        name:        "launcher"
        description: "Toggle the app launcher"
        onPressed:   root.toggle()
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { root.toggle() }
        function open(): void   { root.show() }
        function close(): void  { root.hide() }
        // Opens with the query filled in, e.g. `qs ipc call launcher search "!aw hyprland"`.
        function search(text: string): void {
            root.show()
            root.setTab("apps")
            root.query = text
        }
    }

    // --- TABS ---
    // Ctrl+Tab cycles them; the query is kept, so the same text searches the next tab.
    readonly property var tabs: ["apps", "run", "files"]
    property string tab: "apps"

    function cycleTab(delta) {
        let i = root.tabs.indexOf(root.tab)
        root.setTab(root.tabs[(i + delta + root.tabs.length) % root.tabs.length])
    }

    function setTab(name) {
        root.actionsApp     = null
        root.fileActionsRow = null
        root.tab        = name
        root.selected   = 0
    }

    // --- QUERY ---
    property string query:    ""
    property int    selected: 0

    readonly property string mode: root.actionsApp ? "actions" : root.fileActionsRow ? "fileactions" : root._modeFor(root.tab, root.query)

    // Called directly from the change handlers too: `mode` may not have updated yet when they run.
    function _modeFor(tab, q) {
        if (tab !== "apps")                       return tab
        let bang = root._bangParts(q)
        if (bang?.bang === "hidden")              return "hidden"
        if (bang?.bang === "bangs")               return "bangs"
        if (bang)                                 return "web"
        if (root._isMath(q) || /^\s*=/.test(q))  return "calc"
        return "apps"
    }

    // A bang leads (`!aw hyprland`) or trails (`hyprland !aw`); null if neither.
    function _bangParts(q) {
        let pre = q.match(/^!(\S*)\s*(.*)$/)
        if (pre) return { bang: pre[1].toLowerCase(), text: pre[2], suffix: false }
        let suf = q.replace(/\s+$/, "").match(/^(.*\S)\s+!(\S*)$/)
        if (suf) return { bang: suf[2].toLowerCase(), text: suf[1].trim(), suffix: true }
        return null
    }

    // qalc reads plain words as units ("firefox" is 0 bytes), so only number-like input counts.
    function _isMath(q) {
        return /^\s*([\d.(]|-\s*[\d.(])/.test(q)
    }

    onQueryChanged: root._refresh()
    onTabChanged:   root._refresh()

    function _refresh() {
        root.selected = 0
        root._moved   = false
        root._pendingActivate = null
        let q    = root.query.trim()
        let mode = root._modeFor(root.tab, root.query)
        if (mode === "hidden")    root._loadHidden()
        else if (mode === "files") filesDelay.restart()
        else if (mode === "run") {
            whichDelay.restart()
            pathDelay.restart()
        } else {
            if (q !== "" && mode === "apps" || mode === "calc" && root._isMath(q)) AppIndexService.search(q)
            // After `=` only math goes to qalc: words are history filters (qalc reads them as units).
            if (mode === "calc" && root._isMath(root._calcExpr(q))) calcDelay.restart()
        }
    }

    // --- APPS ---
    property var    appResults: []
    property string appQuery:   ""

    Connections {
        target: AppIndexService
        function onSearched(query, results) {
            if (query !== root.query.trim()) return
            root.appQuery   = query
            root.appResults = results.slice(0, 30)
            if (!root._moved) root.selected = 0
            root._runPending()
        }
    }

    // Shows an app's desktop actions ("New Window", ...) in place of the results.
    property var actionsApp: null

    function showActions() {
        let row = root.rows[root.selected]
        if (row?.kind !== "app" || row.app.actions.length === 0) return
        root.actionsApp = row.app
        root.selected   = 0
    }

    function hideActions() {
        root.actionsApp     = null
        root.fileActionsRow = null
        root.selected       = 0
    }

    // --- FILE ACTIONS ---
    // Tab on a file: copy its path or the file itself, show it in yazi, open a terminal there, or open it with any app
    // registered for its type (gio mime; the default first), launched with gtk-launch. Browsers collapse into one row for
    // the default browser (xdg-settings), opened like web results through launcherBrowser.
    property var    fileActionsRow: null
    property var    openWith:       [] // desktop ids
    property string defaultBrowser: "" // desktop id
    property string openWithFor:    ""

    function showFileActions() {
        let row = root.rows[root.selected]
        if (row?.kind !== "file") return
        root.openWith       = []
        root.openWithFor    = ""
        root.fileActionsRow = row
        root.selected       = 0
        mimeProc.path       = row.path
        mimeProc.running    = true
    }

    // Line 1: the mime type; then gio's "Default application for ...: id" and "Registered applications:" list.
    Process {
        id: mimeProc
        property string path: ""
        command: ["sh", "-c", 'xdg-settings get default-web-browser 2>/dev/null | sed "s/^/Browser: /"; ' +
                              'm=$(xdg-mime query filetype "$1" 2>/dev/null); [ -d "$1" ] && m=inode/directory; echo "$m"; gio mime "$m" 2>/dev/null',
                  "sh", path]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.split("\n")
                let def   = (lines.find(l => l.startsWith("Default application")) ?? "").split(": ")[1] ?? ""
                let reg   = []
                let inReg = false
                for (let l of lines) {
                    if (/^\S/.test(l)) inReg = l.startsWith("Registered applications")
                    else if (inReg && l.trim() !== "") reg.push(l.trim())
                }
                let ids = (def !== "" ? [def] : []).concat(reg.filter(id => id !== def))
                root.defaultBrowser = ((lines.find(l => l.startsWith("Browser: ")) ?? "").slice(9)).replace(/\.desktop$/, "")
                root.openWith    = ids.map(id => id.replace(/\.desktop$/, ""))
                root.openWithFor = mimeProc.path
            }
        }
    }

    function _fileActionRows() {
        let f    = root.fileActionsRow
        let rows = [
            { key: "fa:path",  kind: "fileaction", act: "path",  title: "Copy path",  subtitle: f.path, glyph: "󰆏" },
            { key: "fa:file",  kind: "fileaction", act: "file",  title: "Copy file",  subtitle: "paste into a file manager or browser", glyph: "󰈡" },
            { key: "fa:yazi",  kind: "fileaction", act: "yazi",  title: f.isDir ? "Open in yazi" : "Show in yazi", subtitle: "", glyph: "󰉖" },
            { key: "fa:term",  kind: "fileaction", act: "term",  title: "Terminal here", subtitle: f.dir, glyph: "" }
        ]
        if (root.openWithFor !== f.path) return rows
        let ids = []
        for (let id of root.openWith) {
            let browser = Array.from(DesktopEntries.byId(id)?.categories ?? []).includes("WebBrowser")
            let use     = browser && root.defaultBrowser !== "" ? root.defaultBrowser : id
            if (!ids.some(x => x.id === use)) ids.push({ id: use, browser: browser })
        }
        return rows.concat(ids.map((x, i) => {
            let entry = DesktopEntries.byId(x.id)
            return { key: "fa:with:" + x.id, kind: "fileaction", act: "with", appId: x.id, browser: x.browser,
                     title: `Open with ${entry?.name ?? x.id}`, subtitle: i === 0 ? "default" : x.browser ? "default browser" : "",
                     icon: entry?.icon ?? "", glyph: "󰈡" }
        }))
    }

    function _fileAction(row) {
        let f = root.fileActionsRow
        switch (row.act) {
        case "path": UtilService.copyToClipboard(f.path); break
        case "file":
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | wl-copy --type text/uri-list', "sh", root._fileUrl(f.path)])
            break
        case "yazi": Quickshell.execDetached(Array.from(UserConfig.launcherTerminal).concat(["yazi", f.path])); break
        case "term": {
            let term = Array.from(UserConfig.launcherTerminal)
            // ghostty takes the folder as a flag; any other terminal starts from a shell already in it.
            if (term[0].endsWith("ghostty")) Quickshell.execDetached([term[0], "--working-directory=" + f.dir])
            else Quickshell.execDetached(["sh", "-c", 'cd "$1" && shift && exec "$@"', "sh", f.dir, term[0]])
            break
        }
        case "with": {
            let browser = Array.from(UserConfig.launcherBrowser)
            if (row.browser && browser.length > 0) Quickshell.execDetached(browser.concat([root._fileUrl(f.path)]))
            else                                   Quickshell.execDetached(["gtk-launch", row.appId, f.path])
            break
        }
        }
        if (["yazi", "with"].includes(row.act)) AppIndexService.recordFile(f.path, f.isDir)
    }

    function togglePinSelected() {
        let row = root.rows[root.selected]
        if (row?.kind === "app") AppIndexService.togglePin(row.app.id)
    }

    // Ctrl+Shift+J/K: reorders pins; the selection follows the row (pins lead the empty view in pin order).
    function movePinSelected(delta) {
        let row = root.rows[root.selected]
        if (row?.kind !== "app" || !row.pinned) return
        if (AppIndexService.movePin(row.app.id, delta) && root.query.trim() === "") root.selected += delta
    }

    // Hides the app from every launcher (NoDisplay entry in ~/.local/share/applications); the row drops out once DesktopEntries rescans. `!hidden` undoes it.
    function hideSelected() {
        let row = root.rows[root.selected]
        if (row?.kind !== "app") return
        Quickshell.execDetached([Quickshell.shellPath("scripts/hide_app.sh"), row.app.id])
    }

    // --- CALCULATOR ---
    // Each answer is { result, sign: "=" or "≈", reading: how qalc read the input }. qalc reads a bare c as the speed of light
    // and f as femto, so c/f after a number or after to/in also get a temperature reading (°C/°F); it's shown, first,
    // only when its result really is a temperature.
    property var    calcMain: null
    property var    calcTemp: null
    property string calcFor:  ""

    // A leading `=` lists up to 50 past results; a math expression after it is also calculated, so the `=` is dropped first.
    function _calcExpr(q) {
        return q.trim().replace(/^=\s*/, "")
    }

    function _tempExpr(expr) {
        let t = expr.replace(/(\d\s*|\b(?:to|in)\s+)([cf])\b/gi, (m, pre, u) => pre + "°" + u.toUpperCase())
        return t !== expr ? t : ""
    }

    // qalc's last line: "<reading> = <result>" (or ≈); a bare echo of the input means it found nothing to do.
    function _parseCalc(line, expr) {
        line = (line ?? "").trim()
        let m = line.match(/^(.*?)\s(=|≈)\s(.*)$/)
        if (!m) return line === "" || line === expr ? null : { result: line, sign: "=", reading: expr }
        if (m[3] === expr || m[3] === m[1]) return null
        return { result: m[3], sign: m[2], reading: m[1] }
    }

    Timer {
        id:          calcDelay
        interval:    60
        onTriggered: {
            let expr = root._calcExpr(root.query)
            if (expr === "" || calcProc.running) return
            calcProc.expr    = expr
            calcProc.running = true
        }
    }

    // One line per reading: the input, then (if any) its temperature version.
    Process {
        id: calcProc
        property string expr: ""
        // printf keeps one line per reading even when qalc prints nothing, so line 1 is always the temperature one.
        command: ["sh", "-c", 'printf "%s\\n" "$(qalc -- "$1" 2>/dev/null | tail -n 1)"; [ -n "$2" ] && printf "%s\\n" "$(qalc -- "$2" 2>/dev/null | tail -n 1)"',
                  "sh", expr, root._tempExpr(expr)]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.split("\n")
                let temp  = root._tempExpr(calcProc.expr)
                let alt   = temp !== "" ? root._parseCalc(lines[1], temp) : null
                root.calcMain = root._parseCalc(lines[0], calcProc.expr)
                root.calcTemp = alt && alt.result.includes("°") ? Object.assign(alt, { expr: temp }) : null
                root.calcFor  = calcProc.expr
                // The query moved on while qalc ran.
                if (root.mode === "calc" && root._calcExpr(root.query) !== calcProc.expr) calcDelay.restart()
                root._runPending()
            }
        }
    }

    // --- FILES ---
    property var    fileResults: []
    property string filesFor:    ""

    function _filesTerm(q) {
        return q.trim()
    }

    Timer {
        id:          filesDelay
        interval:    120
        onTriggered: root._runFiles()
    }

    function _runFiles() {
        let term = root._filesTerm(root.query)
        if (term === "") {
            root.fileResults = []
            root.filesFor    = ""
            root._checkRecent()
            return
        }
        if (filesProc.running) return // its exit handler starts the next run
        filesProc.term    = term
        filesProc.running = true
    }

    // fd finds by the first word (a literal), fzf ranks by the whole term.
    Process {
        id: filesProc
        property string term: ""
        command: {
            let excludes = []
            for (let e of UserConfig.launcherFileExcludes) excludes.push("--exclude", e)
            return ["sh", "-c",
                't="$1"; f="$2"; shift 2; fd --fixed-strings --one-file-system --max-results 2000 "$@" -- "$t" "$HOME" 2>/dev/null | fzf --filter "$f" | head -40',
                "sh", term.split(/\s+/)[0], term].concat(excludes)
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (filesProc.term !== root._filesTerm(root.query)) return
                root.filesFor    = filesProc.term
                root.fileResults = text.split("\n").filter(l => l !== "")
                if (!root._moved) root.selected = 0
                root._runPending()
            }
        }
        onRunningChanged: {
            if (running) return
            Qt.callLater(() => {
                if (!filesProc.running && root.mode === "files" && filesProc.term !== root._filesTerm(root.query)) root._runFiles()
            })
        }
    }

    // Recent files that were gone at the last check (run each time the files tab shows recents).
    property var recentMissing: []

    function _checkRecent() {
        let paths = AppIndexService.fileList(30).map(f => f.path)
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

    function _recentRows() {
        return AppIndexService.fileList(30)
            .filter(f => !root.recentMissing.includes(f.path))
            .map(f => Object.assign(root._fileRow(f.dir ? f.path + "/" : f.path), { key: "recent:" + f.path, recent: true }))
    }

    // --- FILE PREVIEW ---
    // The selected file's type, size and date, plus its first lines (text), a listing (folder) or a picture: images draw
    // from the file itself, videos and PDFs from a thumbnail.
    property string previewPath:  ""
    property string previewType:  ""
    property string previewInfo:  ""
    property string previewText:  ""
    property string previewThumb: ""
    readonly property bool   previewImage:  root.previewType.startsWith("image/") || root.previewThumb !== ""
    readonly property string previewSource: root.previewPath === "" ? ""
                                          : root._fileUrl(root.previewThumb !== "" ? root.previewThumb : root.previewPath)

    // Per segment, so names with # or % still load.
    function _fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    // Thumbnails: the shared freedesktop cache (named by the md5 of the file's URI) when another app made one, else the
    // launcher's own cache, regenerated when the file is newer.
    // GLib's URI escaping: everything but unreserved characters, sub-delims, ":", "@" and "/" (encodeURI leaves # and ?).
    function _thumbName(path) {
        let uri = path.replace(/[^A-Za-z0-9\-._~!$&'()*+,;=:@\/]/g, c => encodeURIComponent(c))
        return Qt.md5("file://" + uri) + ".png"
    }

    readonly property string _previewTarget: {
        let row = root.rows[root.selected]
        if (root.open !== true) return "" // strict: open reads undefined during reload
        if (root.fileActionsRow) return root.fileActionsRow.path // keep the preview while choosing an action
        return row?.kind === "file" ? row.path : ""
    }

    on_PreviewTargetChanged: previewDelay.restart()

    Timer {
        id:          previewDelay
        interval:    60
        onTriggered: root._runPreview()
    }

    function _runPreview() {
        if (root._previewTarget === "") {
            root.previewPath = ""
            return
        }
        if (previewProc.running) return // its exit handler starts the next run
        previewProc.path    = root._previewTarget
        previewProc.running = true
    }

    // Lines: type, size, modified, thumbnail (videos, PDFs), then the body after "---". Binary files get no body.
    Process {
        id: previewProc
        property string path: ""
        // Under timeout, and the body is read from regular files only, so a FIFO or a stuck mount can't hold previews up.
        command: ["timeout", "8", "sh", "-c",
            'p="$1"; shared="$2"; own="$3"; d=$(date -r "$p" "+%Y-%m-%d %H:%M" 2>/dev/null); ' +
            'if [ -d "$p" ]; then echo folder; echo "$(ls -A -- "$p" 2>/dev/null | wc -l) items"; echo "$d"; echo; echo ---; ' +
            'ls -A -p --group-directories-first -- "$p" 2>/dev/null | head -n 40; exit; fi; ' +
            'm=$(file -b --mime -- "$p"); t=""; ' +
            'case "$m" in video/*|application/pdf*) ' +
                'if [ -s "$shared" ]; then t="$shared"; ' +
                'elif [ -s "$own" ] && [ "$own" -nt "$p" ]; then t="$own"; ' +
                'else mkdir -p "${own%/*}"; case "$m" in ' +
                    'video/*) timeout 5 ffmpegthumbnailer -i "$p" -o "$own" -s 512 -q 8 >/dev/null 2>&1;; ' +
                    '*) timeout 5 pdftoppm -png -singlefile -scale-to 512 -f 1 -l 1 -- "$p" "${own%.png}" >/dev/null 2>&1;; esac; ' +
                    '[ -s "$own" ] && t="$own"; fi;; esac; ' +
            'echo "${m%%;*}"; du -h --apparent-size -- "$p" | cut -f1; echo "$d"; echo "$t"; echo ---; ' +
            '[ -f "$p" ] || exit 0; case "$m" in *charset=binary*) ;; *) head -c 4000 -- "$p" | head -n 40;; esac',
            "sh", path, root._home + "/.cache/thumbnails/large/" + root._thumbName(path),
            root._home + "/.cache/quickshell/launcher-thumbs/" + root._thumbName(path)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (previewProc.path !== root._previewTarget) return
                let lines = text.split("\n")
                let cut   = lines.indexOf("---")
                let head  = cut >= 0 ? lines.slice(0, cut) : lines
                root.previewType  = head[0] ?? ""
                root.previewInfo  = head.slice(0, 3).filter(l => l !== "").join("  ·  ")
                root.previewThumb = head[3] ?? ""
                root.previewText = cut >= 0 ? lines.slice(cut + 1).join("\n").replace(/\s+$/, "") : ""
                root.previewPath = previewProc.path
            }
        }
        onRunningChanged: {
            if (running) return
            Qt.callLater(() => {
                if (!previewProc.running && previewProc.path !== root._previewTarget) root._runPreview()
            })
        }
    }

    // --- RUN ---
    // Commands run in interactive zsh (`-i` loads ~/.zshrc, ~75 ms) so aliases and functions work.
    // Only the first word is looked up (whence: aliases, functions, PATH), so a typo shows "not found" before Enter.
    // One interactive zsh answers every lookup while the run tab is open (a new zsh per word cost ~28% of a core while
    // typing); answers are cached until the launcher closes.
    property string whichFor:    ""
    property bool   whichOk:     true
    property var    _whichCache: ({})
    property string _whichAsk:   ""

    function _firstWord(q) {
        return q.trim().split(/\s+/)[0]
    }

    Timer {
        id:          whichDelay
        interval:    60
        onTriggered: {
            let word = root._firstWord(root.query)
            if (word === "") return
            if (word in root._whichCache) {
                root.whichFor = word
                root.whichOk  = root._whichCache[word]
                return
            }
            root._whichAsk = word
            if (whichShell.ready) whichShell.write(word + "\n")
        }
    }

    // Interactive zsh ignores SIGTERM, so it's stopped by closing its stdin: read hits EOF and the loop ends.
    readonly property bool _wantWhich: root.open === true && root.tab === "run"
    on_WantWhichChanged: {
        if (root._wantWhich) {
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
            if (root._whichAsk !== "") write(root._whichAsk + "\n")
            if (!root._wantWhich) stdinEnabled = false // closed again before zsh came up
        }
        onRunningChanged: if (!running) ready = false
        stdout: SplitParser {
            onRead: line => {
                if (!/^[01] /.test(line)) return
                let word = line.slice(2)
                let next = Object.assign({}, root._whichCache)
                next[word] = line[0] === "1"
                root._whichCache = next
                if (word === root._firstWord(root.query)) {
                    root.whichFor = word
                    root.whichOk  = next[word]
                }
            }
        }
    }

    // Background runs notify on a failing exit (signals, 128+, are left alone: that's usually a closed app); zsh's no-tty zle warning is dropped.
    readonly property string _runWrapper:
        'f=$(mktemp); zsh -ic "$1" </dev/null >/dev/null 2>"$f"; rc=$?; ' +
        'if [ "$rc" -ne 0 ] && [ "$rc" -lt 128 ]; then ' +
        'notify-send -a Launcher -i utilities-terminal "Command failed (exit $rc)" "$(printf \'%s\\n%s\' "$1" "$(grep -v \'option: zle\' "$f" | tail -n 5)")"; fi; rm -f "$f"'

    function _run(cmd, term) {
        if (term) Quickshell.execDetached(Array.from(UserConfig.launcherRunTerminal).concat(["zsh", "-ic", cmd]))
        else      Quickshell.execDetached(["sh", "-c", root._runWrapper, "sh", cmd])
        AppIndexService.recordCommand(cmd, term)
    }

    // Forgets a past command (run tab), a recent file (files tab), a past calculation or a bang (`!bangs`).
    function forgetSelected() {
        let row = root.rows[root.selected]
        if (row?.kind === "run" && row.history) AppIndexService.forgetCommand(row.cmd)
        if (row?.kind === "file" && row.recent)  AppIndexService.forgetFile(row.path)
        if (row?.kind === "calc" && row.history) AppIndexService.forgetCalc(row.expr)
        if (row?.kind === "bangedit")            AppIndexService.removeBang(row.bangKey, UserConfig.launcherBangs)
    }

    // --- RUN: COMPLETION ---
    // Tab fills the field: a history row's command, a path row's path, or on the typed row the paths' common prefix (else the top history row).
    // Paths complete for a last word starting with `~` or `/`; a trailing space starts a new word.
    property var    pathResults: []
    property string pathsFor:    ""

    readonly property string _home: Quickshell.env("HOME")

    function _lastWord(q) {
        return q.match(/(\S*)$/)[1]
    }

    function _isPathWord(w) {
        return w.startsWith("~") || w.startsWith("/")
    }

    function _withLastWord(text) {
        return root.query.replace(/\S*$/, () => text)
    }

    Timer {
        id:          pathDelay
        interval:    40
        onTriggered: root._runPaths()
    }

    function _runPaths() {
        let word = root._lastWord(root.query)
        if (!root._isPathWord(word)) {
            root.pathResults = []
            root.pathsFor    = ""
            return
        }
        if (pathProc.running) return // its exit handler starts the next run
        pathProc.word    = word
        pathProc.running = true
    }

    // `~` alone lists home; the glob only matches dotfiles once the word's last part starts with `.`.
    Process {
        id: pathProc
        property string word: ""
        command: ["sh", "-c",
            'for f in "$1"*; do [ -e "$f" ] || continue; if [ -d "$f" ]; then printf "%s/\\n" "$f"; else printf "%s\\n" "$f"; fi; done | head -n 40',
            "sh", word === "~" ? root._home + "/" : word.replace(/^~(?=\/)/, root._home)]
        stdout: StdioCollector {
            onStreamFinished: {
                let tilde = pathProc.word.startsWith("~")
                root.pathResults = text.split("\n")
                    .filter(l => l !== "" && !/\/\.\.?\/?$/.test(l))
                    .map(l => tilde && l.startsWith(root._home + "/") ? "~" + l.slice(root._home.length) : l)
                root.pathsFor = pathProc.word
            }
        }
        onRunningChanged: {
            if (running) return
            Qt.callLater(() => {
                if (!pathProc.running && root.mode === "run" && pathProc.word !== root._lastWord(root.query)) root._runPaths()
            })
        }
    }

    function _commonPrefix(list) {
        let p = list[0]
        for (let s of list) while (!s.startsWith(p)) p = p.slice(0, -1)
        return p
    }

    // A folder keeps the cursor inside it; a file gets a space so the next word can follow.
    function _completePath(path) {
        root.query = root._withLastWord(path.endsWith("/") ? path : path + " ")
    }

    function complete() {
        let row = root.rows[root.selected]
        if (!row) return
        if (row.kind === "path") return root._completePath(row.path)
        if (row.kind !== "run") return
        if (row.key !== "run") {
            root.query = row.cmd
            return
        }
        let word  = root._lastWord(root.query)
        let paths = root._isPathWord(word) && root.pathsFor === word ? root.pathResults : []
        if (paths.length === 1) return root._completePath(paths[0])
        if (paths.length > 1) {
            let common = root._commonPrefix(paths)
            if (common.length > word.length) root.query = root._withLastWord(common)
            return
        }
        let first = root.rows.find(r => r.kind === "run" && r.key !== "run")
        if (first) root.query = first.cmd
    }

    function _runRows(q) {
        let past = AppIndexService.commandList(q, 30)
        let rows = past.filter(p => p.cmd !== q).map(p => ({
            key: "cmd:" + p.cmd, kind: "run", title: p.cmd, subtitle: p.term ? "terminal" : "",
            glyph: "", cmd: p.cmd, term: p.term, history: true
        }))
        if (q === "") return rows.length > 0 ? rows : [root._hint("Type a command to run", "shift+enter runs it in a terminal")]
        let same    = past.find(p => p.cmd === q)
        let missing = root.whichFor === root._firstWord(q) && !root.whichOk
        let word    = root._lastWord(root.query)
        let paths   = root._isPathWord(word) && root.pathsFor === word ? root.pathResults : []
        let pathRows = paths.slice(0, 20).map(p => {
            let dir  = p.endsWith("/")
            let name = dir ? p.slice(0, -1) : p
            let cut  = name.lastIndexOf("/")
            return { key: "path:" + p, kind: "path", title: name.slice(cut + 1) + (dir ? "/" : ""),
                     subtitle: name.slice(0, cut + 1), glyph: dir ? "󰉋" : "󰈔", path: p,
                     cmd: root._withLastWord(p).trim() }
        })
        return [{ key: "run", kind: "run", title: q, subtitle: missing ? "not found" : same?.term ? "terminal" : "",
                  warn: missing, glyph: "", cmd: q, term: same?.term ?? false, history: !!same }].concat(pathRows, rows)
    }

    // --- HIDDEN APPS ---
    // `!hidden` lists entries in ~/.local/share/applications with NoDisplay=true; Enter unhides with hide_app.sh.
    property var hiddenApps: [] // { id, name, icon, ours: a hide_app.sh copy }

    function _loadHidden() {
        if (!hiddenProc.running) hiddenProc.running = true
    }

    Process {
        id: hiddenProc
        command: ["sh", "-c",
            'for f in "$HOME"/.local/share/applications/*.desktop; do grep -q "^NoDisplay=true" "$f" || continue; ' +
            'm=$(head -n 1 "$f" | grep -c hide_app.sh); ' +
            'awk -v id="$(basename "$f" .desktop)" -v m="$m" \'/^\\[/ { main = ($0 == "[Desktop Entry]") } ' +
            'main && /^Name=/ && n == "" { n = substr($0, 6) } main && /^Icon=/ && i == "" { i = substr($0, 6) } ' +
            'END { printf "%s\\t%s\\t%s\\t%s\\n", id, n, i, m }\' "$f"; done']
        stdout: StdioCollector {
            onStreamFinished: root.hiddenApps = text.split("\n").filter(l => l !== "").map(l => {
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
            root._loadHidden()
            if (root._unhideQueue.length > 0) root._unhide(null)
        }
    }

    // Unhides queue up while a run is busy, then go out together.
    property var _unhideQueue: []

    function _unhide(id) {
        if (id && !root._unhideQueue.includes(id)) root._unhideQueue = root._unhideQueue.concat([id])
        if (unhideProc.running || root._unhideQueue.length === 0) return
        unhideProc.ids     = root._unhideQueue
        root._unhideQueue  = []
        unhideProc.running = true
    }

    function _hiddenRows() {
        let text = root._bangParts(root.query).text.toLowerCase()
        let rows = root.hiddenApps
            .filter(a => text === "" || a.name.toLowerCase().includes(text) || a.id.toLowerCase().includes(text))
            .map(a => ({ key: "hidden:" + a.id, kind: "hidden", title: a.name,
                         subtitle: a.ours ? a.id : `${a.id} · your own entry`, icon: a.icon, glyph: "󰈉", id: a.id }))
        return rows.length > 0 ? rows : [root._hint(root.hiddenApps.length > 0 ? "No hidden app matches" : "No hidden apps", "!hidden")]
    }

    // --- BANG EDITING ---
    // The bangs in use: UserConfig's defaults with `!bangs` edits on top (a null edit removes a default).
    readonly property var bangs: {
        let out = Object.assign({}, UserConfig.launcherBangs)
        let edits = AppIndexService.bangEdits
        for (let k in edits) {
            if (edits[k] === null) delete out[k]
            else                   out[k] = edits[k]
        }
        return out
    }

    readonly property var _reservedBangs: ["hidden", "bangs"]

    // `!bangs key name url` adds or replaces; anything shorter filters the list.
    function _bangsRows() {
        let text = root._bangParts(root.query).text
        let add  = text.match(/^(\S+)\s+(.+?)\s+(\S+)$/)
        let rows = []
        if (add) {
            let key = add[1].replace(/^!/, "").toLowerCase()
            if (root._reservedBangs.includes(key))  rows.push(root._hint(`!${key} is taken by the launcher`, "pick another key"))
            else if (!add[3].includes("%s"))        rows.push(root._hint("The URL needs %s where the search text goes", add[3]))
            else rows.push({ key: "bangsave", kind: "bangsave", glyph: "󰐕",
                             title: `${root.bangs[key] ? "Update" : "Add"} !${key}: ${add[2]}`, subtitle: add[3],
                             bangKey: key, bangName: add[2], bangUrl: add[3] })
        }
        let low = add ? add[1].replace(/^!/, "").toLowerCase() : text.toLowerCase()
        // Exact key, then key prefix, then name match.
        let rank = k => low === "" || k === low ? 0 : k.startsWith(low) ? 1 : root.bangs[k].name.toLowerCase().includes(low) ? 2 : -1
        let list = Object.keys(root.bangs).filter(k => rank(k) >= 0).sort((a, b) => rank(a) - rank(b) || a.localeCompare(b))
            .map(k => ({ key: "bangedit:" + k, kind: "bangedit", title: `${root.bangs[k].name}  !${k}`,
                         subtitle: root.bangs[k].url, glyph: "󰖟", bangKey: k }))
        rows = rows.concat(list)
        if (rows.length === 0) rows.push(root._hint("No bang matches", "!bangs key name url-with-%s adds one"))
        return rows
    }

    // --- WEB ---
    function _fill(url, text) {
        return url.replace("%s", encodeURIComponent(text))
    }

    function _webRows(q) {
        let parts = root._bangParts(root.query)
        let bang  = parts.bang
        let text  = parts.text
        let site  = root.bangs[bang]
        if (site && (text !== "" || /\s$/.test(root.query))) {
            if (text === "") return [root._hint(`Type to search ${site.name}`, `!${bang}`)]
            return [{ key: "web:" + bang, kind: "web", title: `Search ${site.name} for "${text}"`,
                      subtitle: `!${bang}`, glyph: "󰖟", url: root._fill(site.url, text) }]
        }
        let fill    = k => parts.suffix ? `${text} !${k}` : `!${k} ${text}`
        let matches = Object.keys(root.bangs).filter(k => k.startsWith(bang))
        let rows    = matches.map(k => ({ key: "bang:" + k, kind: "bang", title: root.bangs[k].name,
                                          subtitle: `!${k}`, glyph: "󰖟", bang: k, fill: fill(k) }))
        if ("hidden".startsWith(bang)) rows.push({ key: "bang:hidden", kind: "bang", title: "Hidden apps", subtitle: "!hidden",
                                                   glyph: "󰈉", bang: "hidden", fill: fill("hidden") })
        if ("bangs".startsWith(bang))  rows.push({ key: "bang:bangs", kind: "bang", title: "Edit bangs", subtitle: "!bangs",
                                                   glyph: "󰒓", bang: "bangs", fill: "!bangs " })
        return rows.length > 0 ? rows : [root._hint("No such bang", `!${bang}`)]
    }

    // --- ROWS ---
    function _hint(title, subtitle) {
        return { key: "hint:" + title, kind: "hint", title: title, subtitle: subtitle, glyph: "󰍉" }
    }

    function _appRow(app) {
        return {
            key:      "app:" + app.id,
            kind:     "app",
            title:    app.name,
            subtitle: app.genericName || app.comment,
            icon:     app.icon,
            running:  AppIndexService.isRunning(app),
            pinned:   AppIndexService.isPinned(app.id),
            app:      app
        }
    }

    function _fileRow(path) {
        let isDir = path.endsWith("/")
        let clean = isDir ? path.slice(0, -1) : path
        let cut   = clean.lastIndexOf("/")
        let dir   = clean.slice(0, cut)
        let home  = Quickshell.env("HOME")
        return {
            key:      "file:" + clean,
            kind:     "file",
            title:    clean.slice(cut + 1),
            subtitle: dir.startsWith(home) ? "~" + dir.slice(home.length) : dir,
            glyph:    isDir ? "󰉋" : "󰈔",
            path:     clean,
            dir:      isDir ? clean : dir,
            isDir:    isDir
        }
    }

    // Under its app a window only needs the workspace; a title match on its own also names the app.
    function _windowRow(t, underApp) {
        let app = AppIndexService.appForWindow(t)
        let ws  = (t.workspace?.name ?? t.lastIpcObject?.workspace?.name ?? "?").replace(/^special:/, "special ")
        let who = app?.name ?? t.lastIpcObject?.class ?? ""
        return { key: "win:" + t.address, kind: "window", title: t.title || who || "Window",
                 subtitle: underApp ? `workspace ${ws}` : `${who} · workspace ${ws}`, icon: app?.icon ?? "",
                 glyph: "󰖰", indent: underApp, address: t.address, app: app }
    }

    // An app whose name starts with the query or has a word that does (fzf's looser hits don't count).
    function _nameMatches(app, q) {
        let name = app.name.toLowerCase()
        return name.startsWith(q) || name.split(/[\s\-_.]+/).some(w => w.startsWith(q))
    }

    // Apps, each of the first six with 2+ windows followed by them; windows whose title contains the query go after the
    // apps whose name matches and before fzf's looser hits.
    function _appAndWindowRows(q) {
        let named = []
        let loose = []
        let seen  = {}
        let low   = q.trim().toLowerCase()
        root.appResults.forEach((app, i) => {
            let rows = [root._appRow(app)]
            if (i < 6) {
                let wins = AppIndexService.windowsFor(app)
                for (let t of wins) seen[t.address] = true
                if (wins.length >= 2) rows = rows.concat(wins.slice(0, 6).map(t => root._windowRow(t, true)))
            }
            if (root._nameMatches(app, low)) named = named.concat(rows)
            else                             loose = loose.concat(rows)
        })
        let titled = root.mode !== "apps" ? []
                   : AppIndexService.windowsMatching(q).filter(t => !seen[t.address]).slice(0, 6).map(t => root._windowRow(t, false))
        return named.concat(titled, loose)
    }

    readonly property var rows: {
        // Closed: nothing to build (window titles and frecency would otherwise rebuild rows in the background).
        if (root.open !== true) return []
        let q = root.query.trim()

        if (root.mode === "fileactions") return root._fileActionRows()

        if (root.mode === "actions") {
            let app = root.actionsApp
            return Array.from(app.actions).map((a, i) => ({ key: "action:" + i, kind: "action", title: a.name,
                                                subtitle: app.name, icon: a.icon || app.icon, action: a }))
        }

        if (root.mode === "files") {
            let term = root._filesTerm(q)
            if (term === "") {
                let recent = root._recentRows()
                return recent.length > 0 ? recent : [root._hint("Type to search files in your home folder", "no hidden folders")]
            }
            if (root.filesFor !== term)  return root.fileResults.map(root._fileRow) // keeps the old list until fd answers
            if (root.fileResults.length === 0) return [root._hint("No files found", term)]
            return root.fileResults.map(root._fileRow)
        }

        if (root.mode === "run") return root._runRows(q)

        if (root.mode === "web") return root._webRows(q)

        if (root.mode === "hidden") return root._hiddenRows()

        if (root.mode === "bangs") return root._bangsRows()

        if (q === "") {
            let home = AppIndexService.homeList(8).map(root._appRow)
            return home.length > 0 ? home : [root._hint("Type to search apps", "numbers calculate   = past results   !bang searches the web")]
        }

        let out = []
        if (root.mode === "calc") {
            let expr = root._calcExpr(q)
            let fresh = root.calcFor === expr
            let live  = fresh && root.calcMain !== null
            if (fresh && root.calcTemp) out.push({ key: "calc:temp", kind: "calc", title: root.calcTemp.result, glyph: "󰔏",
                                                   subtitle: `${root.calcTemp.sign} ${root.calcTemp.reading}`, expr: root.calcTemp.expr })
            if (live) out.push({ key: "calc", kind: "calc", title: root.calcMain.result, glyph: "󰃬",
                                 subtitle: `${root.calcMain.sign} ${root.calcMain.reading}`, expr: expr })
            let past = AppIndexService.calcList(expr, q.startsWith("=") ? 50 : 5).filter(c => !live || c.expr !== expr)
            out = out.concat(past.map(c => ({ key: "calchist:" + c.expr, kind: "calc", title: c.result, subtitle: "= " + c.expr,
                                              expr: c.expr, glyph: "󰋚", history: true })))
            if (q.startsWith("=")) return out.length > 0 ? out : [root._hint("No calculator history yet", "enter on a result copies and saves it")]
        }
        out = out.concat(root._appAndWindowRows(q))
        if (root.mode === "apps") {
            out.push({ key: "web:search", kind: "web", title: `Search the web for "${q}"`, subtitle: "web",
                       glyph: "󰖟", url: root._fill(UserConfig.launcherSearchUrl, q) })
        }
        return out
    }

    onRowsChanged: if (root.selected >= root.rows.length) root.selected = Math.max(0, root.rows.length - 1)

    function move(delta) {
        root.select(root.selected + delta)
    }

    // User moves (keys, hover) survive results landing for the same query.
    property bool _moved: false

    function select(index) {
        root.selected = Math.max(0, Math.min(root.rows.length - 1, index))
        root._moved   = true
    }

    // --- ENTER BEFORE RESULTS ---
    // Results come from separate processes, so for a moment the rows can belong to the previous query. Enter then
    // waits for the current query's results and acts on them; changing the query drops it.
    property var _pendingActivate: null

    function _stale() {
        let q = root.query.trim()
        switch (root.mode) {
        case "apps":  return q !== "" && root.appQuery !== q
        case "calc": {
            let expr = root._calcExpr(q)
            return (root._isMath(expr) && root.calcFor !== expr) || (root._isMath(q) && root.appQuery !== q)
        }
        case "files": {
            let term = root._filesTerm(root.query)
            return term !== "" && root.filesFor !== term
        }
        default:      return false
        }
    }

    function activateSelected(alt) {
        if (root._stale()) {
            root._pendingActivate = { alt: alt }
            return
        }
        root.activate(root.selected, alt)
    }

    function _runPending() {
        if (!root._pendingActivate || root._stale()) return
        let alt = root._pendingActivate.alt
        root._pendingActivate = null
        Qt.callLater(() => root.activate(root.selected, alt))
    }

    // --- ACTIVATION ---
    // alt: Shift+Enter (new instance) for apps, Ctrl+Enter (open folder) for files, Shift+Enter (terminal) for commands.
    function activate(index, alt) {
        let row = root.rows[index]
        if (!row) return

        switch (row.kind) {
        case "app": {
            let win = alt ? null : AppIndexService.windowFor(row.app)
            if (win) {
                root._focusAfterHide(win.address)
            } else {
                root._launch(row.app.command, row.app.runInTerminal, () => row.app.execute())
            }
            AppIndexService.recordLaunch(row.app.id)
            break
        }
        case "action":
            root._launch(row.action.command, row.action.runInTerminal, () => row.action.execute())
            AppIndexService.recordLaunch(root.actionsApp.id)
            break
        case "calc":
            UtilService.copyToClipboard(row.title)
            AppIndexService.recordCalc(row.expr, row.title)
            break
        case "fileaction":
            root._fileAction(row)
            break
        case "window":
            root._focusAfterHide(row.address)
            if (row.app) AppIndexService.recordLaunch(row.app.id)
            break
        case "web": {
            let browser = Array.from(UserConfig.launcherBrowser)
            if (browser.length > 0) Quickshell.execDetached(browser.concat([row.url]))
            else                    Qt.openUrlExternally(row.url)
            break
        }
        case "bang":
            root.query = row.fill
            return
        case "bangedit": {
            let b = root.bangs[row.bangKey]
            root.query = `!bangs ${row.bangKey} ${b.name} ${b.url}`
            return
        }
        case "bangsave":
            AppIndexService.setBang(row.bangKey, row.bangName, row.bangUrl, UserConfig.launcherBangs)
            root.query = "!bangs "
            return
        case "hidden":
            root._unhide(row.id)
            return
        case "file":
            Quickshell.execDetached(["xdg-open", alt ? row.dir : row.path])
            AppIndexService.recordFile(alt ? row.dir : row.path, alt || row.isDir)
            break
        case "path":
            root._run(row.cmd, alt)
            break
        case "run":
            root._run(row.cmd, alt || row.term)
            break
        default:
            return
        }
        root.hide()
    }

    // Focusing while the launcher still holds the keyboard is undone when it closes (Hyprland refocuses the
    // previous window), so the focus waits until the layer is gone.
    property string _pendingFocus: ""

    function _focusAfterHide(address) {
        root._pendingFocus = address.startsWith("0x") ? address : "0x" + address
        focusDelay.restart()
    }

    Timer {
        id:          focusDelay
        interval:    80
        onTriggered: HyprlandService.focusWindow(root._pendingFocus)
    }

    function _launch(command, inTerminal, execute) {
        if (inTerminal) Quickshell.execDetached(Array.from(UserConfig.launcherTerminal).concat(Array.from(command)))
        else            execute()
    }
}
