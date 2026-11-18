// components/picker/Picker.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.system
import qs.services.ui

// Base for the pickers (clipboard, emoji) and the launcher: search row, list or grid, footer, selection, every shared key, and
// copy + paste into the window that had focus. A picker sets its items, tabs, delegates and actions; its data
// comes from its service. Like Menu.qml for the bar menus.
PickerWindow {
    id: root

    // --- STYLE ---
    property int columns:     1  // 1: a list of rows (listDelegate); more: a grid (gridDelegate)
    property int rowHeight:   44
    property int maxRows:     8
    property int cellHeight:  52
    property int gridRows:    7
    property int listPadding: 6
    property int extraHeight: 0  // height of what `above` and `below` can add
    // List mode: the list's height; a picker with rows of mixed heights sets its own.
    property int listHeight:  Math.min(root.items.length, root.maxRows) * root.rowHeight
    property int resultsMaxHeight: Math.max(root.maxRows * root.rowHeight, root.gridRows * root.cellHeight)
    readonly property int cellWidth: Math.floor((root.panelWidth - 2 - 12) / root.columns)

    panelWidth:     640
    panelMaxHeight: 52 + root.resultsMaxHeight + root.listPadding * 2 + root.extraHeight + root.footerHeight + 4

    // --- STATE ---
    property var    items:     []
    property var    tabs:      [] // { key, label, emoji, glyph } as PickerSearch draws them
    property string tab:       ""
    property string query:     ""
    property int    selected:  0
    property bool   searching: false // false: navigation, letters are commands; Tab switches
    property bool   navigable: true  // false: always searching, no navigation mode; Tab is left to keyHook
    property string keyProp:   ""    // row property that identifies a row across updates (else the row object)
    property bool   userMoved: false // the selection was moved by keys or hover since the query last changed
    property bool   tabClearsQuery: true
    readonly property var current: root.items[root.selected] ?? null

    // The window that had focus on open; pasting goes there.
    property string targetAddress: ""
    property string targetClass:   ""

    // --- SEARCH ROW ---
    property string glyph:             "󰍉"
    property string searchPlaceholder: ""
    property string navPlaceholder:    "Tab to search" // shown while navigating
    property string currentTab:        root.tab
    property var    sets:              []
    property string currentSet:        ""
    property string emptyText:         "No matches"
    property bool   password:          false // masks the field
    readonly property alias input: search.input
    readonly property alias listView: listView

    // --- FOOTER ---
    readonly property var leaveHints: !root.navigable ? [["esc", "close"]]
                                    : root.searching ? [["tab", "done"]] : [["tab", "search"], ["esc", "close"]]
    property var    hints:       root.leaveHints
    property string footerText:  ""
    property string footerExtra: ""

    // --- SLOTS ---
    property Component listDelegate: null
    property Component gridDelegate: null
    property alias     above:        aboveSlot.data // between the search row and the results (a table header)
    property alias     below:        belowSlot.data // between the results and the footer

    // --- HOOKS ---
    // Gets every key first; return true when it handled it. nav: navigation mode (not searching).
    property var keyHook: null
    // Asked before Esc or a click outside closes the picker; return true to stay open.
    property var closeHook: null

    signal opening()                         // on show, after the target window is recorded
    signal activated(int index, bool shift)  // Enter / Shift+Enter; Ctrl+1…9 and clicks pass shift false
    signal setClicked(string key)

    // --- OPEN / CLOSE ---
    function show() {
        if (root.open) return
        let t = Hyprland.activeToplevel
        root.targetAddress = t?.address ?? ""
        root.targetClass   = t?.wayland?.appId || t?.lastIpcObject?.class || ""
        root.screenName = Hyprland.focusedMonitor?.name ?? ""
        root.query     = ""
        root.selected  = 0
        root.searching = !root.navigable
        root.opening()
        root.open = true
    }

    function hide() {
        root.open = false
    }

    function requestClose() {
        if (!(root.closeHook && root.closeHook())) root.hide()
    }

    function toggle() {
        root.open ? root.requestClose() : root.show()
    }

    onDismissed: root.requestClose()
    onShown: {
        search.focusField()
        root._lastMouse = Qt.point(-1, -1)
        root._hoverQuietUntil = Date.now() + 250
    }

    // --- SELECTION & TABS ---
    onQueryChanged: {
        root.selected  = 0
        root.userMoved = false
    }
    // New rows under an unchanged selection (index 0 for a new query) don't move the view on their own.
    onItemsChanged: {
        root._showItems(root.items)
        root._hoverQuietUntil = Date.now() + 250
        if (root.selected >= root.items.length) root.selected = Math.max(0, root.items.length - 1)
        Qt.callLater(() => {
            listView.positionViewAtIndex(root.selected, ListView.Contain)
            gridView.positionViewAtIndex(root.selected, GridView.Contain)
        })
    }

    // The views' rows; a mostly new list goes through [] first, since ScriptModel's diff of disjoint lists is quadratic.
    property var _shown: root.items
    function _showItems(next) {
        let prev = root._shown ?? []
        if (prev.length > 0 && next.length > 0) {
            let key  = root.keyProp
            let old  = new Set(key ? prev.map(e => e[key]) : prev)
            let kept = 0
            for (let e of next) if (old.has(key ? e[key] : e)) kept++
            if (kept < Math.min(prev.length, next.length) / 2) root._shown = []
        }
        root._shown = next
    }

    function move(delta) {
        if (root.items.length === 0) return
        root.selected  = Math.max(0, Math.min(root.items.length - 1, root.selected + delta))
        root.userMoved = true
    }

    function moveRow(delta) {
        root.move(delta * root.columns)
    }

    function setTab(key) {
        if (root.tabClearsQuery) root.query = ""
        root.tab      = key
        root.selected = 0
    }

    function cycleTab(delta) {
        let i = root.tabs.findIndex(t => t.key === root.tab)
        root.setTab(root.tabs[(i + delta + root.tabs.length) % root.tabs.length].key)
    }

    // --- COPY & PASTE ---
    // Closes, runs the copy command (stdin: text written to it), then pastes into the target window if asked.
    function copy(command, stdin, paste) {
        root.hide()
        copier.paste   = paste && root.targetAddress !== ""
        copier.input   = stdin ?? ""
        copier.command = command
        copier.running = true
    }

    Process {
        id: copier
        property bool   paste: false
        property string input: ""
        stdinEnabled: true
        onStarted: {
            if (input !== "") write(input)
            stdinEnabled = false // closes stdin so wl-copy takes what was written
        }
        onExited: {
            stdinEnabled = true
            if (paste) HyprlandService.pasteInto(root.targetAddress, root.targetClass)
        }
    }

    // --- KEYS ---
    function handleKey(event) {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let alt   = event.modifiers & Qt.AltModifier
        let key   = event.key
        let nav   = !root.searching
        let grid  = root.columns > 1

        if (root.keyHook && root.keyHook(event, nav)) {
            event.accepted = true
            return
        }

        if (ctrl && (key === Qt.Key_Tab || key === Qt.Key_Backtab)) {
            root.cycleTab(key === Qt.Key_Backtab ? -1 : 1)
        } else if (alt && (key === Qt.Key_H || key === Qt.Key_L)) {
            root.cycleTab(key === Qt.Key_H ? -1 : 1)
        } else if (key === Qt.Key_Tab && root.navigable) {
            root.searching = !root.searching
        } else if (key === Qt.Key_Backtab && root.navigable) {
            root.searching = false
        } else if (alt && key >= Qt.Key_0 && key <= Qt.Key_9) {
            // Alt+1…9 for the first nine tabs, Alt+0 for the tenth.
            let i = key === Qt.Key_0 ? 9 : key - Qt.Key_1
            if (i < root.tabs.length) root.setTab(root.tabs[i].key)
        } else if (ctrl && key >= Qt.Key_1 && key <= Qt.Key_9) {
            root.activated(key - Qt.Key_1, false)
        } else if (ctrl && (key === Qt.Key_J || key === Qt.Key_N)) {
            root.moveRow(1)
        } else if (ctrl && (key === Qt.Key_K || key === Qt.Key_P)) {
            root.moveRow(-1)
        } else if (ctrl && key === Qt.Key_U) {
            root.query = ""
        } else if (key === Qt.Key_Down) {
            root.moveRow(1)
        } else if (key === Qt.Key_Up) {
            root.moveRow(-1)
        } else if ((grid || nav) && (key === Qt.Key_Left || key === Qt.Key_Right)) {
            // In a list while searching, they move the text cursor instead.
            if (grid) root.move(key === Qt.Key_Left ? -1 : 1)
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            root.activated(root.selected, shift)
        } else if (key === Qt.Key_Escape) {
            root.searching && root.navigable ? root.searching = false : root.requestClose()
        } else if (nav && !ctrl && !alt) {
            switch (event.text) {
            case "j": root.moveRow(1);  break
            case "k": root.moveRow(-1); break
            case "h": if (grid) root.move(-1); break
            case "l": if (grid) root.move(1);  break
            case "H": root.cycleTab(-1); break
            case "L": root.cycleTab(1);  break
            case "g": root.selected = 0; break
            case "G": root.selected = Math.max(0, root.items.length - 1); break
            default: return
            }
        } else {
            return
        }
        event.accepted = true
    }

    // Hover selects only when the mouse really moved, so items don't change under a still cursor while typing. Rows
    // that appear or shift under a still cursor report it at a new place, so hover is ignored briefly after a change.
    property point _lastMouse: Qt.point(-1, -1)
    property real  _hoverQuietUntil: 0

    function hovered(index, pos) {
        if (pos.x === root._lastMouse.x && pos.y === root._lastMouse.y) return
        let first = root._lastMouse.x < 0
        root._lastMouse = pos
        if (first || Date.now() < root._hoverQuietUntil) return
        root.selected  = index
        root.userMoved = true
    }

    // --- PANEL ---
    PickerSearch {
        id:          search
        glyph:       root.glyph
        placeholder: root.searching ? root.searchPlaceholder : root.navPlaceholder
        active:      root.searching
        query:       root.query
        tabs:        root.tabs
        currentTab:  root.currentTab
        sets:        root.sets
        currentSet:  root.currentSet
        password:    root.password
        onEdited:     (text) => root.query = text
        onKeyPressed: (event) => root.handleKey(event)
        onTabClicked: (key) => root.setTab(key)
        onSetClicked: (key) => root.setClicked(key)
    }

    PickerRule {}

    Column {
        id:    aboveSlot
        width: parent.width
    }

    // --- RESULTS ---
    Item {
        readonly property int count: root.items.length
        width:  parent.width
        height: (count === 0 ? root.rowHeight
               : root.columns > 1 ? Math.min(Math.ceil(count / root.columns), root.gridRows) * root.cellHeight
               : root.listHeight) + root.listPadding * 2

        Text {
            visible: parent.count === 0
            x:       20
            y:       root.listPadding
            height:  root.rowHeight
            verticalAlignment: Text.AlignVCenter
            text:    root.emptyText
            color:   Theme.subtext
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }

        ListView {
            id:      listView
            visible: root.columns === 1 && count > 0
            y:       root.listPadding
            width:   parent.width
            height:  root.listHeight
            clip:    true
            interactive:     contentHeight > height
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    root.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            model:    ScriptModel {
                values:     root.columns === 1 ? root._shown : []
                objectProp: root.keyProp
            }
            delegate: root.listDelegate
        }

        GridView {
            id:      gridView
            visible: root.columns > 1 && count > 0
            x:       6
            y:       root.listPadding
            width:   parent.width - 12
            height:  Math.min(Math.ceil(count / root.columns), root.gridRows) * root.cellHeight
            clip:    true
            cellWidth:  root.cellWidth
            cellHeight: root.cellHeight
            interactive:     count > root.columns * root.gridRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    root.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
            cacheBuffer: root.cellHeight * 4
            model:    ScriptModel { values: root.columns > 1 ? root._shown : [] }
            delegate: root.gridDelegate
        }
    }

    Column {
        id:    belowSlot
        width: parent.width
    }

    PickerRule {}

    PickerFooter {
        height:    root.footerHeight
        hints:     root.hints
        leftText:  root.footerText
        leftExtra: root.footerExtra
    }
}
