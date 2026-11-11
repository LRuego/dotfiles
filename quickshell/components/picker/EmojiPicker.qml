// components/picker/EmojiPicker.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.ui

// SUPER+. emoji picker: category tabs, a grid of Noto Color Emoji, the selected name in the footer. Created once.
PickerWindow {
    id: root

    // --- STYLE ---
    readonly property int    gridRows:    7
    readonly property int    cellHeight:  52
    readonly property int    cellWidth:   Math.floor((root.panelWidth - 2 - 12) / EmojiService.gridColumns)
    readonly property int    emojiSize:   30
    readonly property int    listPadding: 6
    readonly property string emojiFont:   "Noto Color Emoji"

    open:           EmojiService.open
    screenName:     EmojiService.screenName
    layerName:      "quickshell-emoji"
    panelWidth:     640
    panelMaxHeight: 52 + root.gridRows * root.cellHeight + root.listPadding * 2 + root.footerHeight + 4

    onDismissed: EmojiService.hide()
    onShown: {
        root.searching = false
        search.focusField()
        root._lastMouse = Qt.point(-1, -1)
    }

    readonly property var item: EmojiService.current

    // --- KEYS ---
    // Opens in navigation (hjkl and letter commands); Tab switches to typing a search and back.
    property bool searching: false

    function handleKey(event) {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let alt   = event.modifiers & Qt.AltModifier
        let svc   = EmojiService
        let key   = event.key

        if (ctrl && (key === Qt.Key_Tab || key === Qt.Key_Backtab)) {
            svc.cycleTab(key === Qt.Key_Backtab ? -1 : 1)
        } else if (key === Qt.Key_Tab) {
            root.searching = !root.searching
        } else if (key === Qt.Key_Backtab) {
            root.searching = false
        } else if (alt && key >= Qt.Key_0 && key <= Qt.Key_9) {
            // Alt+1…9 for the first nine categories, Alt+0 for the tenth (flags).
            let i = key === Qt.Key_0 ? 9 : key - Qt.Key_1
            if (i < svc.tabs.length) svc.setTab(svc.tabs[i].key)
        } else if (ctrl && key >= Qt.Key_1 && key <= Qt.Key_9) {
            svc.activate(key - Qt.Key_1, false)
        } else if (ctrl && (key === Qt.Key_J || key === Qt.Key_N)) {
            svc.moveRow(1)
        } else if (ctrl && (key === Qt.Key_K || key === Qt.Key_P)) {
            svc.moveRow(-1)
        } else if (ctrl && key === Qt.Key_H) {
            svc.forgetSelected()
        } else if (ctrl && key === Qt.Key_U) {
            svc.query = ""
        } else if (key === Qt.Key_Down) {
            svc.moveRow(1)
        } else if (key === Qt.Key_Up) {
            svc.moveRow(-1)
        } else if (key === Qt.Key_Left || key === Qt.Key_Right) {
            svc.move(key === Qt.Key_Left ? -1 : 1)
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            svc.activate(svc.selected, shift)
        } else if (key === Qt.Key_Escape) {
            svc.toneBase ? svc.hideTones() : root.searching ? root.searching = false : svc.hide()
        } else if (!root.searching && !ctrl && !alt) {
            // Navigation: letters are commands and never reach the field.
            switch (event.text) {
            case "j": svc.moveRow(1);  break
            case "k": svc.moveRow(-1); break
            case "h": svc.move(-1);    break
            case "l": svc.move(1);     break
            case "H": svc.cycleTab(-1); break
            case "L": svc.cycleTab(1);  break
            case "g": svc.selected = 0; break
            case "G": svc.selected = Math.max(0, svc.items.length - 1); break
            case "t": svc.toneBase ? svc.hideTones() : svc.showTones(); break
            case "d": svc.forgetSelected(); break
            }
        } else {
            return
        }
        event.accepted = true
    }

    // Hover selects only when the mouse really moved, so the grid doesn't change under a still cursor while typing.
    property point _lastMouse: Qt.point(-1, -1)

    function hovered(index, pos) {
        if (pos.x === root._lastMouse.x && pos.y === root._lastMouse.y) return
        let first = root._lastMouse.x < 0
        root._lastMouse = pos
        if (!first) EmojiService.selected = index
    }

    // --- FOOTER ---
    readonly property var hints: {
        let leave = root.searching ? [["tab", "done"]] : [["tab", "search"], ["esc", "close"]]
        if (!root.item) return leave
        if (EmojiService.toneBase) return [["↵", "pick"], ["esc", "back"]]
        return [["↵", EmojiService.targetAddress !== "" ? "paste" : "copy"]]
            .concat(root.item.tones.length > 0 && !root.searching ? [["t", "tones"]] : [])
            .concat(leave)
    }

    // --- PANEL ---
    PickerSearch {
        id:          search
        glyph:       "󰞅"
        placeholder: root.searching ? "Search emoji" : "Tab to search"
        active:      root.searching
        query:       EmojiService.query
        // No chip is current while searching, since search covers every category.
        currentTab:  EmojiService.query.trim() === "" && !EmojiService.toneBase ? EmojiService.tab : ""
        tabs:        EmojiService.tabs.map(t => ({ key: t.key, label: t.label, emoji: true }))
        onEdited:     (text) => EmojiService.query = text
        onKeyPressed: (event) => root.handleKey(event)
        onTabClicked: (key) => EmojiService.setTab(key)
    }

    PickerRule {}

    // --- GRID ---
    Item {
        width:  parent.width
        height: (EmojiService.items.length === 0 ? root.cellHeight
               : Math.min(Math.ceil(EmojiService.items.length / EmojiService.gridColumns), root.gridRows) * root.cellHeight)
              + root.listPadding * 2

        Text {
            visible: EmojiService.items.length === 0
            x:       20
            y:       root.listPadding
            height:  root.cellHeight
            verticalAlignment: Text.AlignVCenter
            text:    EmojiService.query.trim() !== "" ? "No matches" : "No recent emoji yet"
            color:   Theme.subtext
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }

        GridView {
            id:     grid
            x:      6
            y:      root.listPadding
            width:  parent.width - 12
            height: Math.min(Math.ceil(count / EmojiService.gridColumns), root.gridRows) * root.cellHeight
            clip:   true
            cellWidth:  root.cellWidth
            cellHeight: root.cellHeight
            interactive:     count > EmojiService.gridColumns * root.gridRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    EmojiService.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
            cacheBuffer: root.cellHeight * 4

            model: EmojiService.items

            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                readonly property bool selected: index === EmojiService.selected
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
                    text:             EmojiService.display(cell.modelData)
                    font.family:      root.emojiFont
                    font.pixelSize:   root.emojiSize
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onPositionChanged: (mouse) => root.hovered(cell.index, mapToGlobal(mouse.x, mouse.y))
                    onClicked:         EmojiService.activate(cell.index, false)
                }
            }
        }
    }

    PickerRule {}

    PickerFooter {
        height:    root.footerHeight
        hints:     root.hints
        leftText:  root.item?.name ?? ""
        leftExtra: root.item?.keywords ?? ""
    }
}
