// components/picker/Picker.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.system
import qs.services.ui

// Base for the pickers (clipboard, emoji): search row, list or grid, footer, selection, every shared key, and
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
    property int extraHeight: 0  // height of what `below` can add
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
    property bool   tabClearsQuery: true
    readonly property var current: root.items[root.selected] ?? null

    // The window that had focus on open; pasting goes there.
    property string targetAddress: ""
    property string targetClass:   ""

    // --- SEARCH ROW ---
    property string glyph:             "󰍉"
    property string searchPlaceholder: ""
    property string currentTab:        root.tab
    property var    sets:              []
    property string currentSet:        ""
    property string emptyText:         "No matches"
    readonly property alias input: search.input

    // --- FOOTER ---
    property var    actionHints: []
    readonly property var leaveHints: root.searching ? [["tab", "done"]] : [["tab", "search"], ["esc", "close"]]
    property var    hints:       root.actionHints.concat(root.leaveHints)
    property string footerText:  ""
    property string footerExtra: ""

    // --- SLOTS ---
    property Component listDelegate: null
    property Component gridDelegate: null
    property alias     below:        belowSlot.data // between the results and the footer

    // --- HOOKS ---
    // Gets every key first; return true when it handled it. nav: navigation mode (not searching).
    property var keyHook: null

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
        root.searching = false
        root.opening()
        root.open = true
    }

    function hide() {
        root.open = false
    }

    function toggle() {
        root.open ? root.hide() : root.show()
    }

    onDismissed: root.hide()
    onShown: {
        search.focusField()
        root._lastMouse = Qt.point(-1, -1)
    }

    // --- SELECTION & TABS ---
    onQueryChanged: root.selected = 0
    onItemsChanged: if (root.selected >= root.items.length) root.selected = Math.max(0, root.items.length - 1)

    function move(delta) {
        if (root.items.length === 0) return
        root.selected = Math.max(0, Math.min(root.items.length - 1, root.selected + delta))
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
        } else if (key === Qt.Key_Tab) {
            root.searching = !root.searching
        } else if (key === Qt.Key_Backtab) {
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
            root.searching ? root.searching = false : root.hide()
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

    // Hover selects only when the mouse really moved, so items don't change under a still cursor while typing.
    property point _lastMouse: Qt.point(-1, -1)

    function hovered(index, pos) {
        if (pos.x === root._lastMouse.x && pos.y === root._lastMouse.y) return
        let first = root._lastMouse.x < 0
        root._lastMouse = pos
        if (!first) root.selected = index
    }

    // --- PANEL ---
    PickerSearch {
        id:          search
        glyph:       root.glyph
        placeholder: root.searching ? root.searchPlaceholder : "Tab to search"
        active:      root.searching
        query:       root.query
        tabs:        root.tabs
        currentTab:  root.currentTab
        sets:        root.sets
        currentSet:  root.currentSet
        onEdited:     (text) => root.query = text
        onKeyPressed: (event) => root.handleKey(event)
        onTabClicked: (key) => root.setTab(key)
        onSetClicked: (key) => root.setClicked(key)
    }

    PickerRule {}

    // --- RESULTS ---
    Item {
        readonly property int count: root.items.length
        width:  parent.width
        height: (count === 0 ? root.rowHeight
               : root.columns > 1 ? Math.min(Math.ceil(count / root.columns), root.gridRows) * root.cellHeight
               : Math.min(count, root.maxRows) * root.rowHeight) + root.listPadding * 2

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
            visible: root.columns === 1 && count > 0
            y:       root.listPadding
            width:   parent.width
            height:  Math.min(count, root.maxRows) * root.rowHeight
            clip:    true
            interactive:     count > root.maxRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    root.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            model:    root.columns === 1 ? root.items : []
            delegate: root.listDelegate
        }

        GridView {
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
            model:    root.columns > 1 ? root.items : []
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
