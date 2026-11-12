// components/picker/EmojiPicker.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.ui

// SUPER+. picker: emoji, Nerd Font glyph and symbol sets, category tabs, a grid, the picked row, the selected name in
// the footer. Created once.
Picker {
    id: root

    // --- STYLE ---
    readonly property int    emojiSize:  30
    readonly property int    glyphSize:  24
    readonly property int    trayHeight: 40
    readonly property string emojiFont:  "Noto Color Emoji"
    readonly property bool   isEmoji:    root.set === "emoji"

    layerName:   "quickshell-emoji"
    columns:     10
    cellHeight:  52
    gridRows:    7
    extraHeight: root.trayHeight + 1

    // --- SETS & TABS ---
    readonly property var setList: [
        { key: "emoji",   label: "󰞅", placeholder: "Search emoji" },
        { key: "glyphs",  label: "󰠲", placeholder: "Search glyphs" },
        { key: "symbols", label: "Ω", placeholder: "Search symbols" }
    ]
    readonly property var setTabs: ({
        emoji: [["recent", "🕘"], ["smileys", "😀"], ["people", "👋"], ["animals", "🐻"], ["food", "🍔"],
                ["travel", "🚗"], ["activities", "⚽"], ["objects", "💡"], ["symbols", "🔣"], ["flags", "🏁"]]
            .map(t => ({ key: t[0], label: t[1], emoji: true })),
        // "other" holds the small glyph sets (seti, fae, custom, powerline, pomicons, ...).
        glyphs: ["recent", "md", "fa", "cod", "dev", "oct", "weather", "linux", "other"]
            .map(k => ({ key: k, label: k === "recent" ? "󰋚" : k })),
        // Symbol chips are drawn with a symbol from their category.
        symbols: [["recent", "󰋚"], ["arrows", "→"], ["math", "±"], ["punct", "§"], ["greek", "α"], ["super", "²"],
                  ["currency", "$"], ["box", "┼"], ["shapes", "■"]].map(t => ({ key: t[0], label: t[1], glyph: true }))
    })

    property string set:      "emoji"
    property var    _lastTab: ({}) // each set's category while the picker is open

    sets:              root.setList
    currentSet:        root.set
    tabs:              root.setTabs[root.set]
    tab:               "smileys"
    glyph:             root.setList.find(s => s.key === root.set)?.label ?? "󰞅"
    searchPlaceholder: root.setList.find(s => s.key === root.set)?.placeholder ?? ""
    // No chip is current while searching, since search covers every category.
    currentTab:        root.query.trim() === "" && !root.toneBase ? root.tab : ""
    emptyText:         root.query.trim() !== "" ? "No matches" : "Nothing used here yet"

    // Recent when the set has any, else its first category.
    function _defaultTab(setKey) {
        return EmojiService.hasRecents(setKey) ? "recent" : root.setTabs[setKey][1].key
    }

    function cycleSet(delta) {
        let i = root.setList.findIndex(s => s.key === root.set)
        root.setSet(root.setList[(i + delta + root.setList.length) % root.setList.length].key)
    }

    function setSet(key) {
        if (key === root.set) return
        let last = Object.assign({}, root._lastTab)
        last[root.set] = root.tab
        root._lastTab = last
        root.toneBase = null
        root.query    = ""
        root.set      = key
        root.tab      = root._lastTab[key] ?? root._defaultTab(key)
        root.selected = 0
    }

    onSetClicked: (key) => root.setSet(key)

    // --- OPENING ---
    onOpening: {
        root.toneBase = null
        root.picked   = []
        root._lastTab = {}
        root.set      = "emoji"
        root.tab      = root._defaultTab("emoji")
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
        function glyphs(): void  { root.show(); root.setSet("glyphs") }
        function symbols(): void { root.show(); root.setSet("symbols") }
        // Opens with the query filled in, e.g. `qs ipc call emoji search "thumbs"`.
        function search(text: string): void {
            root.show()
            root.query = text
        }
    }

    // --- ITEMS ---
    items: root.toneBase ? EmojiService.toneItems(root.toneBase) : EmojiService.itemsFor(root.set, root.tab, root.query)

    onQueryChanged: root.toneBase = null
    onTabChanged:   root.toneBase = null

    // t on an emoji with skin tones lists the base and its five variants.
    property var toneBase: null

    function showTones() {
        let e = root.current
        if (root.toneBase || !e?.tones.length) return
        let tone = EmojiService.tones[e.char]
        root.toneBase = e
        root.selected = tone ? e.tones.indexOf(tone) + 1 : 0
    }

    function hideTones() {
        if (!root.toneBase) return
        let base = root.toneBase
        root.toneBase = null
        root.selected = Math.max(0, root.items.findIndex(e => e.char === base.char))
    }

    function forgetCurrent() {
        if (root.toneBase) return
        EmojiService.forget(root.current)
    }

    // --- PICKING SEVERAL ---
    // Space adds the selected item to a row (from any set); Enter then pastes the whole row.
    property var picked: [] // { text, base }

    function pickCurrent() {
        let e = root.current
        if (e) root.picked = root.picked.concat({ text: EmojiService.display(e), base: e.base ?? e })
    }

    function pickedCount(text) {
        return root.picked.filter(p => p.text === text).length
    }

    // --- ACTIONS ---
    // Enter (and Ctrl+1…9, a click) pastes into the window that had focus; Shift+Enter only copies.
    // Picking from the tone row remembers that tone for the emoji.
    onActivated: (index, shift) => {
        let text
        if (root.picked.length > 0) {
            text = root.picked.map(p => p.text).join("")
            root.picked.forEach(p => EmojiService.record(p.base))
        } else {
            let e = root.items[index]
            if (!e) return
            if (e.base) EmojiService.setTone(e.base, e.tone)
            text = EmojiService.display(e)
            EmojiService.record(e.base ?? e)
        }
        root.copy(EmojiService.copyCommand(text, true), "", !shift)
    }

    // Glyphs: y copies the name (md-clipboard) for configs that take icon names; it stays in cliphist.
    function copyName() {
        let e = root.current
        if (!e || root.set !== "glyphs") return
        EmojiService.record(e)
        root.copy(EmojiService.copyCommand(e.name, false), "", false)
    }

    keyHook: (event, nav) => {
        let ctrl = event.modifiers & Qt.ControlModifier
        let alt  = event.modifiers & Qt.AltModifier
        let key  = event.key

        // Esc steps back out of the tone row, then (in navigation) clears the picked row, before the base's Esc.
        if (key === Qt.Key_Escape) {
            if (root.toneBase)                       root.hideTones()
            else if (nav && root.picked.length > 0)  root.picked = []
            else                                     return false
            return true
        }
        if (ctrl && key === Qt.Key_H) {
            root.forgetCurrent()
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
        case "[": root.cycleSet(-1); break
        case "]": root.cycleSet(1);  break
        case "t": root.toneBase ? root.hideTones() : root.showTones(); break
        case "d": root.forgetCurrent(); break
        case "y": root.copyName(); break
        default: return false
        }
        return true
    }

    // --- FOOTER ---
    footerText:  root.current?.name ?? ""
    footerExtra: root.current?.keywords ?? ""
    hints: {
        let paste = root.targetAddress !== "" ? "paste" : "copy"
        if (root.toneBase) return [["↵", "pick"], ["esc", "back"]]
        if (root.picked.length > 0)
            return [["↵", paste + " " + root.picked.length]]
                .concat(root.searching ? [["tab", "done"]] : [["spc", "add"], ["⌫", "drop"], ["esc", "clear"]])
        if (!root.current) return root.leaveHints
        return [["↵", paste]]
            .concat(root.searching ? [] : root.current.tones.length > 0 ? [["t", "tones"]] : root.set === "glyphs" ? [["y", "name"]] : [])
            .concat(root.searching ? [] : [["[ ]", "set"]])
            .concat(root.leaveHints)
    }

    // --- GRID ---
    gridDelegate: Component {
        Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool   selected: index === root.selected
            readonly property string shown:    EmojiService.display(cell.modelData)
            readonly property int    count:    root.pickedCount(cell.shown)
            width:  root.cellWidth
            height: root.cellHeight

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
                font.family:      root.isEmoji ? root.emojiFont : Theme.fontFamily
                font.pixelSize:   root.isEmoji ? root.emojiSize : root.glyphSize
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
                onPositionChanged: (mouse) => root.hovered(cell.index, mapToGlobal(mouse.x, mouse.y))
                onClicked:         root.activated(cell.index, false)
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
                        readonly property bool isEmoji: EmojiService.emoji.includes(chip.modelData.base)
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
