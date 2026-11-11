// components/picker/ClipboardMenu.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.launcher
import qs.services.ui

// SUPER+V clipboard picker: text, images (grid) and pinned tabs over cliphist. Created once; opening only shows it.
PickerWindow {
    id: root

    // --- STYLE ---
    readonly property int rowHeight:   44
    readonly property int iconSize:    28
    readonly property int maxRows:     8
    readonly property int listPadding: 6
    readonly property int gridRows:    3
    readonly property int cellHeight:  Math.floor(root.maxRows * root.rowHeight / root.gridRows)
    readonly property int cellWidth:   Math.floor((root.panelWidth - 2 - 12) / ClipboardService.gridColumns)

    open:           ClipboardService.open
    screenName:     ClipboardService.screenName
    layerName:      "quickshell-clipboard"
    panelWidth:     640
    panelMaxHeight: 52 + root.maxRows * root.rowHeight + root.listPadding * 2 + root.footerHeight + 4

    onDismissed: ClipboardService.hide()
    onShown: {
        root.searching = false
        search.focusField()
        root._lastMouse = Qt.point(-1, -1)
    }

    readonly property bool grid: ClipboardService.tab === "images"
    readonly property var  item: ClipboardService.current

    // --- KEYS ---
    // Opens in navigation (hjkl and letter commands); Tab switches to typing a search and back.
    property bool searching: false

    function handleKey(event) {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let alt   = event.modifiers & Qt.AltModifier
        let svc   = ClipboardService
        let key   = event.key
        let atEnd = search.input.cursorPosition === search.input.text.length

        if (ctrl && (key === Qt.Key_Tab || key === Qt.Key_Backtab)) {
            svc.cycleTab(key === Qt.Key_Backtab ? -1 : 1)
        } else if (key === Qt.Key_Tab) {
            root.searching = !root.searching
        } else if (key === Qt.Key_Backtab) {
            root.searching = false
        } else if (alt && key >= Qt.Key_1 && key < Qt.Key_1 + svc.tabs.length) {
            svc.setTab(svc.tabs[key - Qt.Key_1])
        } else if (ctrl && key >= Qt.Key_1 && key <= Qt.Key_9) {
            svc.activate(key - Qt.Key_1, true)
        } else if (ctrl && (key === Qt.Key_J || key === Qt.Key_N)) {
            svc.moveRow(1)
        } else if (ctrl && (key === Qt.Key_K || key === Qt.Key_P)) {
            svc.moveRow(-1)
        } else if (ctrl && key === Qt.Key_S) {
            svc.togglePinSelected()
        } else if ((ctrl && key === Qt.Key_H) || (key === Qt.Key_Delete && (atEnd || !root.searching))) {
            svc.deleteSelected()
        } else if (ctrl && key === Qt.Key_U) {
            svc.query = ""
        } else if (key === Qt.Key_Down) {
            svc.moveRow(1)
        } else if (key === Qt.Key_Up) {
            svc.moveRow(-1)
        } else if ((root.grid || !root.searching) && (key === Qt.Key_Left || key === Qt.Key_Right)) {
            if (root.grid) svc.move(key === Qt.Key_Left ? -1 : 1)
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            svc.activate(svc.selected, !shift) // Enter copies, Shift+Enter pastes
        } else if (key === Qt.Key_Escape) {
            root.searching ? root.searching = false : svc.hide()
        } else if (!root.searching && !ctrl && !alt) {
            // Navigation: letters are commands and never reach the field.
            switch (event.text) {
            case "j": svc.moveRow(1);  break
            case "k": svc.moveRow(-1); break
            case "h": if (root.grid) svc.move(-1); break
            case "l": if (root.grid) svc.move(1);  break
            case "H": svc.cycleTab(-1); break
            case "L": svc.cycleTab(1);  break
            case "g": svc.selected = 0; break
            case "G": svc.selected = Math.max(0, svc.items.length - 1); break
            case "p": svc.togglePinSelected(); break
            case "d": case "x": svc.deleteSelected(); break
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
        if (!first) ClipboardService.selected = index
    }

    // --- FOOTER HINTS ---
    readonly property var hints: {
        let keys  = root.searching ? { pin: "^s", del: "^h", tab: "^tab" } : { pin: "p", del: "d", tab: "⇧h/l" }
        let leave = root.searching ? [["tab", "done"], ["esc", "done"]] : [["tab", "search"], ["esc", "close"]]
        if (!root.item) return [[keys.tab, "tab"]].concat(leave)
        return (root.searching ? [] : [[root.grid ? "hjkl" : "j/k", "move"]])
            .concat([["↵", "copy"]].concat(ClipboardService.targetAddress !== "" ? [["⇧↵", "paste"]] : []),
                    [[keys.pin, ClipboardService.pinFor(root.item) ? "unpin" : "pin"],
                     [keys.del, root.item.key ? "unpin" : "delete"]])
            .concat(leave)
    }

    // --- ROW DATA ---
    function _glyph(text) {
        return /^https?:\/\//.test(text) ? "󰌷" : /^[~\/][^\s]*$/.test(text) ? "" : "󰅍"
    }

    function rowFor(item) {
        if (item.image) return { title: "Image", subtitle: `${item.dims} · ${item.size}`, glyph: "󰋩",
                                 icon: item.key ? item.image : "", pinned: !!ClipboardService.pinFor(item) }
        let text = item.key ? item.preview : item.text
        return { title: text.trim() === "" ? "(whitespace)" : text, glyph: root._glyph(text.trim()),
                 pinned: !!ClipboardService.pinFor(item) }
    }

    readonly property string emptyText: ClipboardService.query !== "" ? "No matches"
        : ({ text: "No text copied yet", images: "No images copied yet", pinned: "Nothing pinned: p on an entry" })[ClipboardService.tab]

    // --- PANEL ---
    PickerSearch {
        id:          search
        glyph:       "󰅇"
        placeholder: !root.searching ? "Tab to search"
                   : ({ text: "Search clipboard", images: "Search images", pinned: "Search pins" })[ClipboardService.tab]
        active:      root.searching
        query:       ClipboardService.query
        currentTab:  ClipboardService.tab
        tabs:        ClipboardService.tabs.map(t => ({ key: t, label: t }))
        onEdited:     (text) => ClipboardService.query = text
        onKeyPressed: (event) => root.handleKey(event)
        onTabClicked: (key) => ClipboardService.setTab(key)
    }

    PickerRule {}

    // --- RESULTS ---
    Item {
        width:  parent.width
        height: (ClipboardService.items.length === 0 ? root.rowHeight
               : root.grid ? Math.min(Math.ceil(ClipboardService.items.length / ClipboardService.gridColumns), root.gridRows) * root.cellHeight
               : Math.min(ClipboardService.items.length, root.maxRows) * root.rowHeight) + root.listPadding * 2

        LauncherRow {
            visible:  ClipboardService.items.length === 0
            y:        root.listPadding
            width:    parent.width
            height:   root.rowHeight
            row:      ({ title: root.emptyText, glyph: "󰅇" })
            iconSize: root.iconSize
        }

        ListView {
            id:      list
            visible: !root.grid && ClipboardService.items.length > 0
            y:       root.listPadding
            width:   parent.width
            height:  Math.min(count, root.maxRows) * root.rowHeight
            clip:    true
            interactive:     count > root.maxRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    ClipboardService.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            model: root.grid ? [] : ClipboardService.items

            delegate: LauncherRow {
                required property var modelData
                required property int index
                width:    ListView.view.width
                height:   root.rowHeight
                row:      root.rowFor(modelData)
                selected: index === ClipboardService.selected
                iconSize: root.iconSize
                onHoveredAt: (pos) => root.hovered(index, pos)
                onClicked:   ClipboardService.activate(index, true)
            }
        }

        GridView {
            id:      gridView
            visible: root.grid && ClipboardService.items.length > 0
            x:       6
            y:       root.listPadding
            width:   parent.width - 12
            height:  Math.min(Math.ceil(count / ClipboardService.gridColumns), root.gridRows) * root.cellHeight
            clip:    true
            cellWidth:  root.cellWidth
            cellHeight: root.cellHeight
            interactive:     count > ClipboardService.gridColumns * root.gridRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    ClipboardService.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)

            model: root.grid ? ClipboardService.items : []

            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                readonly property bool selected: index === ClipboardService.selected
                width:  root.cellWidth
                height: root.cellHeight

                Rectangle {
                    anchors.fill:    parent
                    anchors.margins: 3
                    radius:       Theme.cornerRadius - 2
                    color:        cell.selected ? ThemeState.hover : "transparent"
                    border.color: cell.selected ? ThemeState.accent : "transparent"
                    border.width: 2

                    Image {
                        anchors.fill:    parent
                        anchors.margins: 8
                        source:       ClipboardService.thumbUrl(cell.modelData.id)
                        sourceSize.width:  root.cellWidth * 2
                        fillMode:     Image.PreserveAspectFit
                        asynchronous: true
                    }

                    // Until its thumbnail is made.
                    Text {
                        visible:          !ClipboardService.thumbs[cell.modelData.id]
                        anchors.centerIn: parent
                        text:             "󰋩"
                        color:            Theme.subtext
                        opacity:          0.5
                        font.family:      Theme.fontFamily
                        font.pixelSize:   24
                    }

                    Text {
                        visible:        !!ClipboardService.pinFor(cell.modelData)
                        anchors.right:  parent.right
                        anchors.top:    parent.top
                        anchors.margins: 6
                        text:           "󰐃"
                        color:          ThemeState.accent
                        font.family:    Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onPositionChanged: (mouse) => root.hovered(cell.index, mapToGlobal(mouse.x, mouse.y))
                    onClicked:         ClipboardService.activate(cell.index, true)
                }
            }
        }
    }

    PickerRule {}

    PickerFooter {
        height: root.footerHeight
        hints:  root.hints
    }

    // --- PREVIEW ---
    previewVisible: ClipboardService.previewReady
    previewTitle:   !root.item ? "" : root.item.image ? "Image" : root.item.key ? "Pinned text" : "Text"
    previewInfo:    ClipboardService.previewInfo
    previewBody: [
        // Never drawn bigger than the image itself.
        Image {
            visible:          !!root.item?.image
            anchors.centerIn: parent
            width:            Math.min(parent.width, implicitWidth)
            height:           Math.min(parent.height, implicitHeight)
            source:       !root.item?.image ? ""
                        : root.item.key ? "file://" + root.item.image : ClipboardService.thumbUrl(root.item.id)
            fillMode:     Image.PreserveAspectFit
            asynchronous: true
        },
        Text {
            visible:        !root.item?.image
            anchors.fill:   parent
            clip:           true
            text:           ClipboardService.previewText
            textFormat:     Text.PlainText
            wrapMode:       Text.WrapAnywhere
            color:          ThemeState.text
            opacity:        0.85
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            lineHeight:     1.15
        }
    ]
}
