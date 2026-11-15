// components/launcher/Launcher.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.components.picker
import qs.services.system
import qs.services.ui
import qs.services.ui.launcher

// SUPER+SPACE launcher on Picker: apps (calc, web bangs, hidden apps and bang editing inside), run, files and packages
// tabs. State, keys and activation live here, the rows in LauncherRows (the packages tab in LauncherPackages), the data
// in services/ui/launcher and UpdateService. Created once at shell start; opening only shows it.
Picker {
    id: root

    layerName:        "quickshell-launcher"
    // The packages tab navigates like the pickers (letters are commands, Tab searches); the others always search.
    navigable:        root.tab === "packages"
    keyProp:          "key"
    tabClearsQuery:   false
    resultsMaxHeight: 8 * 44
    extraHeight:      60 // the packages table's filter row and header

    // The packages tab is a wider table with shorter rows; the window keeps the widest size, so it never resizes.
    readonly property bool tableMode: root.tab === "packages" && packages.tableMode
    panelMaxWidth: 820
    panelWidth:    root.tab === "packages" ? 820 : 640
    rowHeight:     root.tableMode ? 32 : 44
    maxRows:       root.tableMode ? 11 : 8

    // --- OPEN / CLOSE ---
    onOpening: {
        Hyprland.refreshToplevels() // fills focusHistoryID, used to pick an app's latest window
        root.actionsApp     = null
        root.fileActionsRow = null
        RunProvider.resetCache()
        root.tab = "apps"
    }

    onOpenChanged: {
        if (root.open) return
        root.actionsApp     = null
        root.fileActionsRow = null
        packages.onClosed()
    }

    // Esc, a click outside or SUPER+SPACE while an update waits on you asks first.
    closeHook: () => {
        if (!packages.needsYou) return false
        if (packages.step !== "leave") root.setTab("packages")
        return packages.holdClose() || packages.step === "leave"
    }

    function showPackages() {
        root.show()
        root.setTab("packages")
    }

    Connections {
        target: UpdateService
        function onOpenRequested() { root.showPackages() }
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
        function packages(): void { root.showPackages() }
        // Opens with the query filled in, e.g. `qs ipc call launcher search "!aw hyprland"`.
        function search(text: string): void {
            root.show()
            root.setTab("apps")
            root.query = text
        }
    }

    // --- TABS ---
    // Ctrl+Tab cycles them; the query is kept, so the same text searches the next tab.
    readonly property var tabNames: ["apps", "run", "files", "packages"]
    tab: "apps"
    // SVG icons, named on hover. Inside apps the current tab shows what the query turned into (calc, web, ...).
    readonly property var _tabIcons: ({ apps: Assets.appsIcon, run: Assets.terminalIcon, files: Assets.folderIcon,
                                        packages: Assets.packageIcon, calc: Assets.calculatorIcon, web: Assets.globeIcon,
                                        hidden: Assets.eyeSlashIcon, bangs: Assets.bangIcon })
    tabs: root.tabNames.map(t => {
        let shown = t === root.tab && ["calc", "web", "hidden", "bangs"].includes(root.mode) ? root.mode : t
        return { key: t, label: shown, icon: root._tabIcons[shown], tip: shown }
    })
    searchPlaceholder: root.tab === "packages" ? packages.placeholder
                     : ({ apps: "Search apps", run: "Run a command", files: "Search files" })[root.tab] ?? ""
    password: root.tab === "packages" && packages.password
    navPlaceholder: root.tab === "packages" ? packages.navPlaceholder : "Tab to search"
    footerText: root.tab === "packages" ? packages.footerText : ""
    glyph:    root.password ? "󰌾" : "󰍉"

    onTabChanged: {
        if (packages.password) root.query = "" // the password never shows in another tab
        root.searching = root.tab !== "packages" || packages.password
        if (root.tab === "packages") packages.opened()
        root.actionsApp     = null
        root.fileActionsRow = null
        root.userMoved      = false
        root._refresh()
    }

    // --- QUERY ---
    readonly property string mode: root.actionsApp ? "actions" : root.fileActionsRow ? "fileactions" : root._modeFor(root.tab, root.query)

    // Called directly from the change handlers too: `mode` may not have updated yet when they run.
    function _modeFor(tab, q) {
        if (tab !== "apps")                       return tab
        let bang = root.bangParts(q)
        if (bang?.bang === "hidden")              return "hidden"
        if (bang?.bang === "bangs")               return "bangs"
        if (bang)                                 return "web"
        if (CalcProvider.isMath(q) || /^\s*=/.test(q)) return "calc"
        return "apps"
    }

    // A bang leads (`!aw hyprland`) or trails (`hyprland !aw`); null if neither.
    function bangParts(q) {
        let pre = q.match(/^!(\S*)\s*(.*)$/)
        if (pre) return { bang: pre[1].toLowerCase(), text: pre[2], suffix: false }
        let suf = q.replace(/\s+$/, "").match(/^(.*\S)\s+!(\S*)$/)
        if (suf) return { bang: suf[2].toLowerCase(), text: suf[1].trim(), suffix: true }
        return null
    }

    // A leading `=` lists up to 50 past results; a math expression after it is also calculated, so the `=` is dropped first.
    function calcExpr(q) {
        return q.trim().replace(/^=\s*/, "")
    }

    function firstWord(q) {
        return q.trim().split(/\s+/)[0]
    }

    function _lastWord(q) {
        return q.match(/(\S*)$/)[1]
    }

    function withLastWord(text) {
        return root.query.replace(/\S*$/, () => text)
    }

    onQueryChanged: root._refresh()

    function _refresh() {
        root._pendingActivate = null
        let q    = root.query.trim()
        let mode = root._modeFor(root.tab, root.query)
        if (mode === "packages") {
            packages.refresh(q)
        } else if (mode === "hidden") {
            HiddenAppsProvider.load()
        } else if (mode === "files") {
            FileSearchProvider.search(q)
            if (q === "") FileSearchProvider.checkRecent(AppIndexService.fileList(30).map(f => f.path))
        } else if (mode === "run") {
            RunProvider.lookup(root.firstWord(root.query))
            RunProvider.listPaths(root._lastWord(root.query))
        } else {
            if (q !== "" && mode === "apps" || mode === "calc" && CalcProvider.isMath(q)) AppIndexService.search(q)
            // After `=` only math goes to qalc: words are history filters (qalc reads them as units).
            if (mode === "calc" && CalcProvider.isMath(root.calcExpr(q))) CalcProvider.calculate(root.calcExpr(q))
        }
    }

    // One interactive zsh answers lookups while the run tab is open.
    Binding {
        target:   RunProvider
        property: "active"
        value:    root.open === true && root.tab === "run"
    }

    // --- RESULTS ---
    property var    appResults: []
    property string appQuery:   ""

    Connections {
        target: AppIndexService
        function onSearched(query, results) {
            if (query !== root.query.trim()) return
            root.appQuery   = query
            root.appResults = results.slice(0, 30)
            if (!root.userMoved) root.selected = 0
            root._runPending()
        }
    }

    Connections {
        target: CalcProvider
        function onAnswered() { root._runPending() }
    }

    Connections {
        target: FileSearchProvider
        function onAnswered() {
            if (!root.userMoved) root.selected = 0
            root._runPending()
        }
    }

    LauncherRows {
        id:       rowList
        launcher: root
    }

    LauncherPackages {
        id:       packages
        launcher: root
    }

    items: root.tab === "packages" ? packages.rows : rowList.rows
    hints: root.tab === "packages" ? packages.hints : rowList.hints

    // Questions (the packages tab's confirm and leave) get buttons; everything else is a PickerRow.
    listDelegate: Component {
        Loader {
            id: slot
            required property var modelData
            required property int index
            width:  ListView.view.width
            height: root.rowHeight
            sourceComponent: modelData.kind === "upconfirm" ? confirmRow
                           : ["pkg", "pending"].includes(modelData.kind) ? tableRow : pickerRow

            Component {
                id: pickerRow
                PickerRow {
                    row:      slot.modelData
                    selected: slot.index === root.selected
                    iconSize: root.tableMode ? 20 : 28
                    textSize: Theme.fontSize
                    onHoveredAt: (pos) => root.hovered(slot.index, pos)
                    onClicked:   root.activate(slot.index, false)
                }
            }

            Component {
                id: tableRow
                PackageTableRow {
                    row:      slot.modelData
                    columns:  packages.columns
                    selected: slot.index === root.selected
                    marked:   !!packages.marked[slot.modelData.key]
                    onHoveredAt: (pos) => root.hovered(slot.index, pos)
                    onClicked:   root.activate(slot.index, false)
                }
            }

            Component {
                id: confirmRow
                LauncherConfirmRow {
                    row: slot.modelData
                    onAnswered: (yes) => packages.answer(yes)
                }
            }
        }
    }

    above: [
        PackageFilters {
            visible:   root.tableMode
            width:     parent?.width ?? 0
            height:    visible ? 34 : 0
            filters:   packages.filters
            current:   packages.filter
            sortLabel: packages.sortLabel
            onPicked:  (key) => packages.setFilter(key)
        },
        PackageTableHeader {
            visible: root.tableMode && packages.found > 0
            width:   parent?.width ?? 0
            height:  visible ? 26 : 0
            columns: packages.columns
            sortKey: packages.sortKey
        }
    ]

    // A job's live log fills the rows under its status row.
    below: [
        UpdateLogView {
            visible:  root.tab === "packages" && packages.showingJob
            width:    parent?.width ?? 0
            height:   visible ? (root.maxRows - 1) * root.rowHeight : 0
            lines:    UpdateService.jobLog
            fraction: UpdateService.jobFraction
            running:  packages.jobRunning
        }
    ]

    // --- SUB-MODES ---
    // An app's desktop actions ("New Window", ...) or a file's actions, in place of the results.
    property var actionsApp:     null
    property var fileActionsRow: null

    function showActions() {
        let row = root.current
        if (row?.kind !== "app" || row.app.actions.length === 0) return
        root.actionsApp = row.app
        root.selected   = 0
    }

    function showFileActions() {
        let row = root.current
        if (row?.kind !== "file") return
        root.fileActionsRow = row
        root.selected       = 0
        FileActionsProvider.load(row.path)
    }

    function hideActions() {
        root.actionsApp     = null
        root.fileActionsRow = null
        root.selected       = 0
    }

    readonly property bool _inActions: ["actions", "fileactions"].includes(root.mode)

    // --- ROW COMMANDS ---
    function togglePinSelected() {
        let row = root.current
        if (row?.kind === "app") AppIndexService.togglePin(row.app.id)
    }

    // Ctrl+Shift+J/K: reorders pins; the selection follows the row (pins lead the empty view in pin order).
    function movePinSelected(delta) {
        let row = root.current
        if (row?.kind !== "app" || !row.pinned) return
        if (AppIndexService.movePin(row.app.id, delta) && root.query.trim() === "") root.selected += delta
    }

    // Ctrl+H: hides an app from every launcher (`!hidden` undoes it); otherwise forgets a past command (run tab), a
    // recent file (files tab), a past calculation or a bang (`!bangs`).
    function hideOrForgetSelected() {
        let row = root.current
        if (row?.kind === "app")                 HiddenAppsProvider.hide(row.app.id)
        if (row?.kind === "run" && row.history)  AppIndexService.forgetCommand(row.cmd)
        if (row?.kind === "file" && row.recent)  AppIndexService.forgetFile(row.path)
        if (row?.kind === "calc" && row.history) AppIndexService.forgetCalc(row.expr)
        if (row?.kind === "bangedit")            AppIndexService.removeBang(row.bangKey, UserConfig.launcherBangs)
    }

    // --- RUN: COMPLETION ---
    // Tab fills the field: a history row's command, a path row's path, or on the typed row the paths' common prefix (else the top history row).
    // Paths complete for a last word starting with `~` or `/`; a trailing space starts a new word.
    function completions() {
        let word = root._lastWord(root.query)
        return RunProvider.isPathWord(word) && RunProvider.pathsFor === word ? RunProvider.paths : []
    }

    function _commonPrefix(list) {
        let p = list[0]
        for (let s of list) while (!s.startsWith(p)) p = p.slice(0, -1)
        return p
    }

    // A folder keeps the cursor inside it; a file gets a space so the next word can follow.
    function _completePath(path) {
        root.query = root.withLastWord(path.endsWith("/") ? path : path + " ")
    }

    function complete() {
        let row = root.current
        if (!row) return
        if (row.kind === "path") return root._completePath(row.path)
        if (row.kind !== "run") return
        if (row.key !== "run") {
            root.query = row.cmd
            return
        }
        let word  = root._lastWord(root.query)
        let paths = root.completions()
        if (paths.length === 1) return root._completePath(paths[0])
        if (paths.length > 1) {
            let common = root._commonPrefix(paths)
            if (common.length > word.length) root.query = root.withLastWord(common)
            return
        }
        let first = root.items.find(r => r.kind === "run" && r.key !== "run")
        if (first) root.query = first.cmd
    }

    // --- KEYS ---
    // Picker handles the rest: Ctrl+Tab and Alt+1…9 (tabs), Ctrl+1…9, arrows and Ctrl+J/K/N/P, Ctrl+U, Esc.
    keyHook: (event, nav) => {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let key   = event.key

        if (root.tab === "packages") return packages.handleKey(event)

        if (ctrl && shift && (key === Qt.Key_J || key === Qt.Key_K)) {
            root.movePinSelected(key === Qt.Key_J ? 1 : -1)
        } else if (ctrl && key === Qt.Key_S) {
            root.togglePinSelected()
        } else if (ctrl && key === Qt.Key_H) {
            root.hideOrForgetSelected()
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            root.activateSelected(shift || ctrl)
        } else if (key === Qt.Key_Tab && !ctrl) {
            if (root.mode === "run")        root.complete()
            else if (root._inActions)       root.hideActions()
            else if (root.mode === "files") root.showFileActions()
            else                            root.showActions()
        } else if (key === Qt.Key_Backtab && !ctrl) {
            root.hideActions()
        } else if (key === Qt.Key_Escape && root._inActions) {
            root.hideActions()
        } else {
            return false
        }
        return true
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
            let expr = root.calcExpr(q)
            return (CalcProvider.isMath(expr) && CalcProvider.answeredFor !== expr) || (CalcProvider.isMath(q) && root.appQuery !== q)
        }
        case "files": return q !== "" && FileSearchProvider.answeredFor !== q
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
    onActivated: (index, shift) => root.activate(index, shift)

    function activate(index, alt) {
        let row = root.items[index]
        if (!row) return
        if (root.tab === "packages") return packages.activate(row)

        switch (row.kind) {
        case "app": {
            let win = alt ? null : AppIndexService.windowFor(row.app)
            if (win) root._focusAfterHide(win.address)
            else     root._launch(row.app.command, row.app.runInTerminal, () => row.app.execute())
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
        case "web":
            root._openUrl(row.url)
            break
        case "bang":
            root.query = row.fill
            return
        case "bangedit": {
            let b = rowList.bangs[row.bangKey]
            root.query = `!bangs ${row.bangKey} ${b.name} ${b.url}`
            return
        }
        case "bangsave":
            AppIndexService.setBang(row.bangKey, row.bangName, row.bangUrl, UserConfig.launcherBangs)
            root.query = "!bangs "
            return
        case "hidden":
            HiddenAppsProvider.unhide(row.id)
            return
        case "file":
            Quickshell.execDetached(["xdg-open", alt ? row.dir : row.path])
            AppIndexService.recordFile(alt ? row.dir : row.path, alt || row.isDir)
            break
        case "path":
            RunProvider.run(row.cmd, alt)
            break
        case "run":
            RunProvider.run(row.cmd, alt || row.term)
            break
        default:
            return
        }
        root.hide()
    }

    function _fileAction(row) {
        let f = root.fileActionsRow
        switch (row.act) {
        case "path": FileActionsProvider.copyPath(f.path);       break
        case "file": FileActionsProvider.copyFile(f.path);       break
        case "yazi": FileActionsProvider.showInYazi(f.path);     break
        case "term": FileActionsProvider.terminalAt(f.dir);      break
        case "with": FileActionsProvider.openWith(row.app, f.path); break
        }
        if (["yazi", "with"].includes(row.act)) AppIndexService.recordFile(f.path, f.isDir)
    }

    function _openUrl(url) {
        let browser = Array.from(UserConfig.launcherBrowser)
        if (browser.length > 0) Quickshell.execDetached(browser.concat([url]))
        else                    Qt.openUrlExternally(url)
    }

    function _launch(command, inTerminal, execute) {
        if (inTerminal) Quickshell.execDetached(Array.from(UserConfig.launcherTerminal).concat(Array.from(command)))
        else            execute()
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

    // --- PREVIEW ---
    // Beside the panel while a file row is selected (or its actions are open): image, first lines of text, or a folder listing.
    readonly property string _previewTarget: {
        if (root.open !== true) return "" // strict: open reads undefined during reload
        if (root.fileActionsRow) return root.fileActionsRow.path
        return root.current?.kind === "file" ? root.current.path : ""
    }

    on_PreviewTargetChanged: FilePreviewProvider.preview(root._previewTarget)

    // "file", "details" (a package), "diff" (an AUR package in review), or "".
    readonly property string previewKind: root.tab === "packages" ? packages.previewKind
                                        : FilePreviewProvider.path !== "" && root._previewTarget === FilePreviewProvider.path ? "file" : ""

    previewVisible: root.previewKind !== ""
    previewTitle:   root.previewKind === "file" ? FilePreviewProvider.path.slice(FilePreviewProvider.path.lastIndexOf("/") + 1) : packages.previewTitle
    previewInfo:    root.previewKind === "file" ? FilePreviewProvider.info : packages.previewInfo
    previewBody: [
        UpdateDiffView {
            visible:      root.previewKind === "diff"
            anchors.fill: parent
            files:        packages.reviewItem?.files ?? []
            devel:        /-(git|hg|svn|bzr|fossil)$/.test(packages.reviewItem?.name ?? "")
        },
        Text {
            visible:        root.previewKind === "details"
            anchors.fill:   parent
            clip:           true
            text:           UpdateService.detailsText
            textFormat:     Text.PlainText
            wrapMode:       Text.Wrap
            color:          ThemeState.text
            opacity:        0.85
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            lineHeight:     1.2
        },
        Image {
            visible:      root.previewKind === "file" && FilePreviewProvider.image
            anchors.fill: parent
            source:       FilePreviewProvider.image ? FilePreviewProvider.source : ""
            sourceSize.width:  root.previewWidth * 2
            sourceSize.height: root.panelMaxHeight * 2
            fillMode:     Image.PreserveAspectFit
            asynchronous: true
            cache:        false
        },
        Text {
            readonly property bool has: FilePreviewProvider.text !== ""
            visible:        root.previewKind === "file" && !FilePreviewProvider.image
            anchors.fill:   parent
            clip:           true
            text:           has ? FilePreviewProvider.text : "No preview"
            textFormat:     Text.PlainText
            color:          has ? ThemeState.text : Theme.subtext
            opacity:        has ? 0.85 : 0.6
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            lineHeight:     1.15
        }
    ]
}
