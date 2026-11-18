// components/picker/EmojiPicker.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.ui

// SUPER+. picker: emoji, symbol and Nerd Font glyph sets as tabs; each set is one scrolling grid with a header per
// category, and a strip of the categories that follows the scroll and jumps on click. Created once.
Picker {
    id: root

    // --- STYLE ---
    readonly property int    emojiSize:  30
    readonly property int    glyphSize:  24
    readonly property int    trayHeight: 40
    readonly property int    stripHeight: 36
    readonly property int    headHeight: 28
    readonly property int    gridCols:   10
    readonly property int    cellW:      Math.floor((root.panelWidth - 2 - 12) / root.gridCols)
    readonly property string emojiFont:  "Noto Color Emoji"
    readonly property bool   isEmoji:    root.set === "emoji"

    layerName:   "quickshell-emoji"
    rowHeight:   52
    maxRows:     7
    extraHeight: root.stripHeight + 1 + root.trayHeight + 1
    listHeight:  Math.min(root.layout.height, root.maxRows * root.rowHeight)

    // --- SETS & SECTIONS ---
    // The sets are the tabs; a set's categories are sections of its grid, not filters.
    readonly property var setList: [
        { key: "emoji",   label: "󰞅", glyph: true, tip: "emoji",   placeholder: "Search emoji" },
        { key: "symbols", label: "❖", glyph: true, tip: "symbols", placeholder: "Search symbols" },
        { key: "glyphs",  label: "󰠲", glyph: true, tip: "glyphs",  placeholder: "Search glyphs" }
    ]
    readonly property var sectionIcons: ({
        emoji:   { recent: "🕘", smileys: "😀", people: "👋", animals: "🐻", food: "🍔", travel: "🚗", activities: "⚽",
                   objects: "💡", symbols: "🔣", flags: "🏁" },
        symbols: { recent: "󰋚", arrows: "→", math: "±", punct: "§", greek: "α", super: "²", currency: "$", box: "┼",
                   shapes: "■" },
        glyphs:  { recent: "󰋚" } // the rest are named (md, fa, …)
    })
    readonly property var sectionNames: ({
        recent: "Recent", tones: "Skin tones", results: "Results",
        smileys: "Smileys", people: "People", animals: "Animals & nature", food: "Food & drink", travel: "Travel & places",
        activities: "Activities", objects: "Objects", symbols: "Symbols", flags: "Flags",
        arrows: "Arrows", math: "Math", punct: "Punctuation", greek: "Greek", super: "Super & subscript",
        currency: "Currency", box: "Box drawing", shapes: "Shapes",
        md: "Material Design", fa: "Font Awesome", cod: "Codicons", dev: "Devicons", oct: "Octicons", weather: "Weather",
        linux: "Distro logos", other: "Other sets"
    })

    readonly property string set: root.tab
    readonly property var    setInfo: root.setList.find(s => s.key === root.set) ?? root.setList[0]

    tabs:              root.setList
    tab:               "emoji"
    tabClearsQuery:    false // a query carries over to the next set
    glyph:             root.setInfo.label
    searchPlaceholder: root.setInfo.placeholder
    emptyText:         root.query.trim() !== "" ? "No matches" : "Nothing here"

    // The strip's chips: recent (when the set has any) and the set's categories.
    readonly property var stripKeys: root._browse(root.set).rows.filter(r => r.head).map(r => r.section)

    // --- LAYOUT ---
    // Rows of the list: { head, section, count } headers and { items, start, section } rows of up to 10 cells.
    // cells: every item in order; cellRow: each cell's row; heads: section -> header row.
    readonly property var layout: {
        root._version
        if (root.toneBase) return root._build([{ key: "tones", items: EmojiService.toneItems(root.toneBase) }])
        if (root.query.trim() !== "") return root._build(root._grouped(EmojiService.search(root.set, root.query)))
        return root._browse(root.set)
    }
    readonly property var cells: root.layout.cells

    items: root.layout.rows

    // Bumped when recents or a table change, so the cached browse layouts are rebuilt.
    property int _version: 0
    property var _browseCache: ({})

    Connections {
        target: EmojiService
        function onUsageChanged()   { root._invalidate() }
        function onEmojiChanged()   { root._invalidate() }
        function onSymbolsChanged() { root._invalidate() }
        function onGlyphsChanged()  { root._invalidate() }
    }

    function _invalidate() {
        root._browseCache = {}
        root._version++
    }

    function _browse(set) {
        if (!root._browseCache[set]) root._browseCache[set] = root._build(EmojiService.sectionsFor(set))
        return root._browseCache[set]
    }

    // Search hits in their categories; a category comes where its best hit ranks, so the best match is first.
    function _grouped(hits) {
        let order = [], by = {}
        for (let e of hits) {
            let k = e.section
            if (!by[k]) { by[k] = []; order.push(k) }
            by[k].push(e)
        }
        return order.map(k => ({ key: k, items: by[k] }))
    }

    function _build(sections) {
        let rows = [], cells = [], cellRow = [], heads = {}, height = 0
        for (let s of sections) {
            if (s.items.length === 0) continue
            heads[s.key] = rows.length
            rows.push({ head: true, section: s.key, count: s.items.length })
            height += root.headHeight
            for (let i = 0; i < s.items.length; i += root.gridCols) {
                let r = { head: false, section: s.key, items: s.items.slice(i, i + root.gridCols), start: cells.length }
                for (let e of r.items) { cells.push(e); cellRow.push(rows.length) }
                rows.push(r)
                height += root.rowHeight
            }
        }
        return { rows: rows, cells: cells, cellRow: cellRow, heads: heads, height: height }
    }

    // --- CURSOR ---
    // The selected cell; the base's `selected` follows it as the cell's row, so the list scrolls to it.
    property int cursor: 0
    readonly property var currentCell: root.cells[root.cursor] ?? null
    readonly property string cursorSection: root.layout.rows[root.layout.cellRow[root.cursor]]?.section ?? ""

    function setCursor(i, scroll) {
        if (root.cells.length === 0) return
        root.cursor    = Math.max(0, Math.min(root.cells.length - 1, i))
        root.selected  = root.layout.cellRow[root.cursor]
        root.userMoved = true
        if (scroll) Qt.callLater(root._reveal)
    }

    // Shows the cursor's row, and its header with it when it's a section's first row.
    function _reveal() {
        let row = root.layout.cellRow[root.cursor]
        if (row === undefined) return
        if (root.layout.rows[row - 1]?.head) root.listView.positionViewAtIndex(row - 1, ListView.Contain)
        root.listView.positionViewAtIndex(row, ListView.Contain)
    }

    // j/k: the same column in the next or previous row, across headers.
    function moveRow(delta) {
        let rows = root.layout.rows
        let r    = root.layout.cellRow[root.cursor]
        if (r === undefined) return
        let col  = root.cursor - rows[r].start
        let next = r + delta
        while (next >= 0 && next < rows.length && rows[next].head) next += delta
        if (next < 0 || next >= rows.length) return
        root.setCursor(rows[next].start + Math.min(col, rows[next].items.length - 1), true)
    }

    // H/L: the previous or next section; it moves to the top of the list.
    function jumpSection(key) {
        let row = root.layout.heads[key]
        if (row === undefined) return
        root.setCursor(root.layout.rows[row + 1].start, false)
        root.listView.positionViewAtIndex(row, ListView.Beginning)
    }

    function cycleSection(delta) {
        let keys = root.layout.rows.filter(r => r.head).map(r => r.section)
        if (keys.length === 0) return
        let i = keys.indexOf(root.cursorSection)
        root.jumpSection(keys[(i + delta + keys.length) % keys.length])
    }

    // A strip chip: clears the query, then jumps.
    function stripClicked(key) {
        root.query    = ""
        root.toneBase = null
        root.jumpSection(key)
    }

    // The section at the top of the list, lit on the strip while browsing and pinned above the list. The next header
    // pushes the pinned one up as it arrives.
    property string topSection: ""
    property real   _pinOffset: 0

    function _spy() {
        let lv   = root.listView
        let rows = root.layout.rows
        let row  = Math.max(0, lv.indexAt(10, lv.contentY + 2))
        root.topSection = rows[row]?.section ?? ""
        let next = -1
        for (let i = row + 1; i < rows.length && next < 0; i++) if (rows[i].head) next = i
        let item = next >= 0 ? lv.itemAtIndex(next) : null
        root._pinOffset = item ? Math.min(0, item.y - lv.contentY - root.headHeight) : 0
    }

    // Created as a property, not a child, so the panel's column doesn't lay it out; it sits on the list, not in it.
    property Item _pinnedHead: Rectangle {
        parent:  root.listView
        z:       2
        visible: root.topSection !== "" && root.cells.length > 0
        y:       root._pinOffset
        width:   root.listView.width
        height:  root.headHeight
        clip:    true
        color:   Theme.base

        EmojiSectionHead {
            width: parent.width
            label: root.sectionNames[root.topSection] ?? root.topSection
            count: root.layout.rows[root.layout.heads[root.topSection]]?.count ?? 0
        }
    }

    Connections {
        target: root.listView
        function onContentYChanged() { root._spy() }
    }

    onLayoutChanged: {
        if (root.cursor >= root.cells.length) root.cursor = Math.max(0, root.cells.length - 1)
        root.selected = root.layout.cellRow[root.cursor] ?? 0
        Qt.callLater(root._spy)
    }

    onQueryChanged: {
        root.toneBase = null
        root.cursor   = 0
        root.selected = root.layout.cellRow[0] ?? 0
        Qt.callLater(() => root.listView.positionViewAtBeginning())
    }

    // Each set keeps its place while the picker is open.
    property var _lastCursor: ({})
    property string _prevSet: "emoji"

    onSetChanged: {
        let last = Object.assign({}, root._lastCursor)
        last[root._prevSet] = root.cursor
        root._lastCursor = last
        root._prevSet    = root.set
        root.toneBase    = null
        root.cursor      = root.query.trim() !== "" ? 0 : (root._lastCursor[root.set] ?? 0)
        root.selected    = root.layout.cellRow[root.cursor] ?? 0
        Qt.callLater(() => {
            if (root.cursor === 0) root.listView.positionViewAtBeginning()
            else root._reveal()
        })
    }

    // Hover selects as in the base: only when the mouse really moved, not right after a change.
    function cellHovered(i, pos) {
        if (pos.x === root._lastMouse.x && pos.y === root._lastMouse.y) return
        let first = root._lastMouse.x < 0
        root._lastMouse = pos
        if (first || Date.now() < root._hoverQuietUntil) return
        root.setCursor(i, false)
    }

    // --- OPENING ---
    onOpening: {
        root.toneBase    = null
        root.picked      = []
        root._lastCursor = {}
        root.tab         = "emoji"
        root.cursor      = 0
        root.selected    = root.layout.cellRow[0] ?? 0
        Qt.callLater(() => root.listView.positionViewAtBeginning())
    }

    onOpenChanged: if (!root.open) {
        root.toneBase = null
        root.picked   = []
    }

    GlobalShortcut {
        name:        "emoji"
        description: "Toggle the emoji picker"
        onPressed:   root.toggle()
    }

    IpcHandler {
        target: "emoji"
        function toggle(): void  { root.toggle() }
        function open(): void    { root.show() }
        function close(): void   { root.hide() }
        function glyphs(): void  { root.show(); root.setTab("glyphs") }
        function symbols(): void { root.show(); root.setTab("symbols") }
        // Opens with the query filled in, e.g. `qs ipc call emoji search "thumbs"`.
        function search(text: string): void {
            root.show()
            root.query = text
        }
    }

    // --- SKIN TONES ---
    // t on an emoji with skin tones lists the base and its five variants.
    property var toneBase: null

    function showTones() {
        let e = root.currentCell
        if (root.toneBase || !e?.tones.length) return
        let tone = EmojiService.tones[e.char]
        root.toneBase = e
        root.setCursor(tone ? e.tones.indexOf(tone) + 1 : 0, true)
    }

    function hideTones() {
        if (!root.toneBase) return
        let base = root.toneBase
        root.toneBase = null
        root.setCursor(Math.max(0, root.cells.findIndex(e => e.char === base.char)), true)
    }

    function forgetCurrent() {
        if (root.toneBase) return
        EmojiService.forget(root.currentCell)
    }

    // --- PICKING SEVERAL ---
    // Space adds the selected item to a row (from any set); Enter then pastes the whole row.
    property var picked: [] // { text, base }

    function pickCurrent() {
        let e = root.currentCell
        if (e) root.picked = root.picked.concat({ text: EmojiService.display(e), base: e.base ?? e })
    }

    function pickedCount(text) {
        return root.picked.filter(p => p.text === text).length
    }

    // --- ACTIONS ---
    // Enter (and Ctrl+1…9, a click) pastes into the window that had focus; Shift+Enter only copies.
    // Picking from the tone row remembers that tone for the emoji.
    function pickAt(index, shift) {
        let text
        if (root.picked.length > 0) {
            text = root.picked.map(p => p.text).join("")
            root.picked.forEach(p => EmojiService.record(p.base))
        } else {
            let e = root.cells[index]
            if (!e) return
            if (e.base) EmojiService.setTone(e.base, e.tone)
            text = EmojiService.display(e)
            EmojiService.record(e.base ?? e)
        }
        root.copy({ text: text, sensitive: true }, !shift) // sensitive: cliphist skips it, picks stay out of history
    }

    // Glyphs: y copies the name (md-clipboard) for configs that take icon names; it stays in cliphist.
    function copyName() {
        let e = root.currentCell
        if (!e || root.set !== "glyphs") return
        EmojiService.record(e)
        root.copy({ text: e.name }, false)
    }

    // Movement, Enter and sections are the picker's own (cells, not the base's rows); sets are the base's tabs.
    keyHook: (event, nav) => {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let alt   = event.modifiers & Qt.AltModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let key   = event.key

        // Esc steps back out of the tone row, then (in navigation) clears the picked row, before the base's Esc.
        if (key === Qt.Key_Escape) {
            if (root.toneBase)                       root.hideTones()
            else if (nav && root.picked.length > 0)  root.picked = []
            else                                     return false
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) { root.pickAt(root.cursor, shift); return true }
        if (ctrl && key >= Qt.Key_1 && key <= Qt.Key_9)    { root.pickAt(key - Qt.Key_1, false); return true }
        if (ctrl && key === Qt.Key_H) { root.forgetCurrent(); return true }
        if (ctrl && (key === Qt.Key_J || key === Qt.Key_N) || key === Qt.Key_Down) { root.moveRow(1);  return true }
        if (ctrl && (key === Qt.Key_K || key === Qt.Key_P) || key === Qt.Key_Up)   { root.moveRow(-1); return true }
        if (key === Qt.Key_Left || key === Qt.Key_Right) {
            if (!nav) return false // the text cursor
            root.setCursor(root.cursor + (key === Qt.Key_Left ? -1 : 1), true)
            return true
        }
        if (alt && (key === Qt.Key_H || key === Qt.Key_L)) { root.cycleSection(key === Qt.Key_H ? -1 : 1); return true }
        if (ctrl && (key === Qt.Key_Tab || key === Qt.Key_Backtab)) {
            root.cycleSection(key === Qt.Key_Backtab ? -1 : 1)
            return true
        }
        if (!nav || ctrl || alt) return false
        if (key === Qt.Key_Space) {
            root.pickCurrent()
            return true
        }
        if (key === Qt.Key_Backspace) {
            root.picked = root.picked.slice(0, -1)
            return true
        }
        switch (event.text) {
        case "j": root.moveRow(1);  break
        case "k": root.moveRow(-1); break
        case "h": root.setCursor(root.cursor - 1, true); break
        case "l": root.setCursor(root.cursor + 1, true); break
        case "g": root.setCursor(0, false); root.listView.positionViewAtBeginning(); break
        case "G": root.setCursor(root.cells.length - 1, true); break
        case "H": root.cycleSection(-1); break
        case "L": root.cycleSection(1);  break
        case "[": root.cycleTab(-1); break
        case "]": root.cycleTab(1);  break
        case "t": root.toneBase ? root.hideTones() : root.showTones(); break
        case "d": root.forgetCurrent(); break
        case "y": root.copyName(); break
        default: return false
        }
        return true
    }

    // --- FOOTER ---
    footerText:  root.currentCell?.name ?? ""
    footerExtra: root.currentCell?.keywords ?? ""
    hints: {
        let paste = root.targetAddress !== "" ? "paste" : "copy"
        if (root.toneBase) return [["↵", "pick"], ["esc", "back"]]
        if (root.picked.length > 0)
            return [["↵", paste + " " + root.picked.length]]
                .concat(root.searching ? [["tab", "done"]] : [["spc", "add"], ["⌫", "drop"], ["esc", "clear"]])
        if (!root.currentCell) return root.leaveHints
        return [["↵", paste]]
            .concat(root.searching ? [] : root.currentCell.tones.length > 0 ? [["t", "tones"]] : root.set === "glyphs" ? [["y", "name"]] : [])
            .concat(root.searching ? [] : [["H L", "section"], ["[ ]", "set"]])
            .concat(root.leaveHints)
    }

    // --- CATEGORY STRIP ---
    // Lights the section at the top of the list while browsing; a click jumps there.
    above: [
        Item {
            width:  parent.width
            height: root.stripHeight

            Row {
                x:       14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Repeater {
                    model: root.stripKeys

                    Rectangle {
                        id: stripChip
                        required property string modelData
                        readonly property bool   current: root.query.trim() === "" && !root.toneBase && root.topSection === modelData
                        readonly property string icon:    root.sectionIcons[root.set][modelData] ?? ""
                        width:  stripText.implicitWidth + (stripChip.icon !== "" ? 12 : 16)
                        height: 24
                        radius: 12
                        color:  stripChip.current ? ThemeState.hover : "transparent"

                        Text {
                            id:               stripText
                            anchors.centerIn: parent
                            text:             stripChip.icon !== "" ? stripChip.icon : stripChip.modelData
                            color:            stripChip.current ? ThemeState.accent : Theme.subtext
                            opacity:          stripChip.current ? 1 : 0.6
                            font.family:      root.isEmoji ? root.emojiFont : Theme.fontFamily
                            font.pixelSize:   stripChip.icon !== "" ? 14 : Theme.fontSizeTiny
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onEntered:    TooltipService.show(stripChip, root.sectionNames[stripChip.modelData] ?? stripChip.modelData)
                            onExited:     TooltipService.hide(stripChip)
                            onClicked:    root.stripClicked(stripChip.modelData)
                        }
                    }
                }
            }
        },
        PickerRule {}
    ]

    // --- GRID ---
    // A list of section headers and rows of cells.
    listDelegate: Component {
        Item {
            id: row
            required property var modelData
            width:  root.panelWidth - 2
            height: row.modelData.head ? root.headHeight : root.rowHeight

            EmojiSectionHead {
                visible: row.modelData.head
                width:   parent.width
                label:   root.sectionNames[row.modelData.section] ?? row.modelData.section
                count:   row.modelData.count ?? 0
            }

            Row {
                visible: !row.modelData.head
                x:       6

                Repeater {
                    model: row.modelData.head ? [] : row.modelData.items

                    Item {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property int    cellIndex: row.modelData.start + cell.index
                        readonly property bool   selected:  cell.cellIndex === root.cursor
                        readonly property string shown:     EmojiService.display(cell.modelData)
                        readonly property int    count:     root.pickedCount(cell.shown)
                        width:  root.cellW
                        height: root.rowHeight

                        Rectangle {
                            anchors.fill:    parent
                            anchors.margins: 2
                            radius: Theme.cornerRadius - 2
                            color:  cell.selected ? ThemeState.hover : "transparent"

                            Rectangle {
                                visible: cell.selected
                                width:   parent.width - 20
                                height:  2
                                radius:  1
                                color:   ThemeState.accent
                                anchors.bottom:           parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text:             cell.shown
                            color:            cell.selected ? ThemeState.accent : ThemeState.text
                            font.family:      cell.modelData.set === "emoji" ? root.emojiFont : Theme.fontFamily
                            font.pixelSize:   cell.modelData.set === "emoji" ? root.emojiSize : root.glyphSize
                        }

                        // How many times it is in the picked row.
                        Text {
                            visible:         cell.count > 0
                            anchors.top:     parent.top
                            anchors.right:   parent.right
                            anchors.margins: 4
                            text:            cell.count
                            color:           Theme.success
                            font.family:     Theme.fontFamily
                            font.pixelSize:  Theme.fontSizeTiny - 1
                            font.bold:       true
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onPositionChanged: (mouse) => root.cellHovered(cell.cellIndex, mapToGlobal(mouse.x, mouse.y))
                            onClicked:         root.pickAt(cell.cellIndex, false)
                        }
                    }
                }
            }
        }
    }

    // --- PICKED ROW ---
    below: [
        PickerRule { visible: root.picked.length > 0 },
        Item {
            visible: root.picked.length > 0
            width:   parent.width
            height:  root.trayHeight

            Text {
                id:     pickedLabel
                x:      20
                anchors.verticalCenter: parent.verticalCenter
                text:   "picked"
                color:  Theme.subtext
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny
            }

            Row {
                anchors.left:           pickedLabel.right
                anchors.leftMargin:     10
                anchors.right:          parent.right
                anchors.rightMargin:    20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                clip:    true

                Repeater {
                    model: root.picked

                    Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool isEmoji: chip.modelData.base?.set === "emoji"
                        width:  pickedText.implicitWidth + 10
                        height: 28
                        radius: Theme.cornerRadius - 2
                        color:  Qt.rgba(Theme.overlay.r, Theme.overlay.g, Theme.overlay.b, 0.45)

                        Text {
                            id: pickedText
                            anchors.centerIn: parent
                            text:             chip.modelData.text
                            color:            ThemeState.text
                            font.family:      chip.isEmoji ? root.emojiFont : Theme.fontFamily
                            font.pixelSize:   18
                        }
                    }
                }
            }
        }
    ]
}
