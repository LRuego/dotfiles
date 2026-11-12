// components/picker/ClipboardPicker.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.components.launcher
import qs.services.ui

// SUPER+V clipboard picker: text, images (grid) and pinned tabs over cliphist. Created once; opening only shows it.
Picker {
    id: root

    layerName:      "quickshell-clipboard"
    columns:        root.tab === "images" ? 4 : 1
    gridRows:       3
    cellHeight:     Math.floor(root.maxRows * root.rowHeight / root.gridRows)
    tabClearsQuery: false

    tabs: ["text", "images", "pinned"].map(t => ({ key: t, label: t }))
    tab:  "text"

    glyph:             "󰅇"
    searchPlaceholder: ({ text: "Search clipboard", images: "Search images", pinned: "Search pins" })[root.tab]
    emptyText: root.query !== "" ? "No matches"
             : ({ text: "No text copied yet", images: "No images copied yet", pinned: "Nothing pinned: p on an entry" })[root.tab]

    items: ClipboardService.itemsFor(root.tab, root.query)

    // --- OPENING ---
    // SUPER+V and SUPER+SHIFT+V: Hyprland's `global` dispatcher, no process spawn.
    function showOn(tab) {
        if (root.open) return
        root.tab = tab
        root.show()
        ClipboardService.refresh()
    }

    function toggleOn(tab) {
        root.open ? root.hide() : root.showOn(tab)
    }

    GlobalShortcut {
        name:        "clipboard"
        description: "Toggle the clipboard picker"
        onPressed:   root.toggleOn("text")
    }

    GlobalShortcut {
        name:        "clipboardImages"
        description: "Toggle the clipboard picker on its images tab"
        onPressed:   root.toggleOn("images")
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.toggleOn("text") }
        function open(): void   { root.showOn("text") }
        function images(): void { root.showOn("images") }
        function close(): void  { root.hide() }
    }

    // --- ACTIONS ---
    // Enter (and Ctrl+1…9, a click) only copies; Shift+Enter pastes.
    onActivated: (index, shift) => {
        let item = root.items[index]
        if (!item) return
        let c = ClipboardService.copyCommand(item)
        root.copy(c.command, c.input, shift)
    }

    // Space (^o) opens the image in feh, e (^e) in satty, s saves it; viewing and editing close the picker.
    function imageAction(action) {
        let item = root.current
        if (!item?.image) return
        if (action !== "save") root.hide()
        Quickshell.execDetached(ClipboardService.imageCommand(item, action))
    }

    keyHook: (event, nav) => {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let alt   = event.modifiers & Qt.AltModifier
        let key   = event.key
        let atEnd = root.input.cursorPosition === root.input.text.length
        let cmd   = nav && !ctrl && !alt ? event.text : ""

        if (root.current?.image && ((ctrl && key === Qt.Key_O) || (nav && !ctrl && !alt && key === Qt.Key_Space))) {
            root.imageAction("view")
        } else if (root.current?.image && ((ctrl && key === Qt.Key_E) || cmd === "e")) {
            root.imageAction("edit")
        } else if (root.current?.image && cmd === "s") {
            root.imageAction("save")
        } else if ((ctrl && key === Qt.Key_S) || cmd === "p") {
            ClipboardService.togglePin(root.current)
        } else if ((ctrl && key === Qt.Key_H) || (key === Qt.Key_Delete && (atEnd || nav)) || cmd === "d" || cmd === "x") {
            ClipboardService.remove(root.current)
        } else {
            return false
        }
        return true
    }

    // --- FOOTER ---
    hints: {
        let keys = root.searching ? { pin: "^s", del: "^h", tab: "^tab" } : { pin: "p", del: "d", tab: "⇧h/l" }
        let item = root.current
        if (!item) return [[keys.tab, "tab"]].concat(root.leaveHints)
        // Images trade the move hint for their actions.
        let image = !item.image ? [] : root.searching ? [["^o", "view"], ["^e", "edit"]]
                  : [["spc", "view"], ["e", "edit"], ["s", "save"]]
        return (root.searching || item.image ? [] : [[root.columns > 1 ? "hjkl" : "j/k", "move"]])
            .concat([["↵", "copy"]].concat(root.targetAddress !== "" ? [["⇧↵", "paste"]] : []), image,
                    [[keys.pin, ClipboardService.pinFor(item) ? "unpin" : "pin"],
                     [keys.del, item.key ? "unpin" : "delete"]])
            .concat(root.leaveHints)
    }

    // --- ROWS ---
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

    listDelegate: Component {
        LauncherRow {
            required property var modelData
            required property int index
            width:    ListView.view.width
            height:   root.rowHeight
            row:      root.rowFor(modelData)
            selected: index === root.selected
            iconSize: 28
            onHoveredAt: (pos) => root.hovered(index, pos)
            onClicked:   root.activated(index, false)
        }
    }

    gridDelegate: Component {
        Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool selected: index === root.selected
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
                onClicked:         root.activated(cell.index, false)
            }
        }
    }

    // --- PREVIEW ---
    onCurrentChanged: ClipboardService.loadPreview(root.open ? root.current : null)
    onOpenChanged:    ClipboardService.loadPreview(root.open ? root.current : null)

    previewVisible: root.open && ClipboardService.previewReady(root.current)
    previewTitle:   !root.current ? "" : root.current.image ? "Image" : root.current.key ? "Pinned text" : "Text"
    previewInfo:    ClipboardService.previewInfo
    previewBody: [
        // Never drawn bigger than the image itself.
        Image {
            visible:          !!root.current?.image
            anchors.centerIn: parent
            width:            Math.min(parent.width, implicitWidth)
            height:           Math.min(parent.height, implicitHeight)
            source:       !root.current?.image ? ""
                        : root.current.key ? "file://" + root.current.image : ClipboardService.thumbUrl(root.current.id)
            fillMode:     Image.PreserveAspectFit
            asynchronous: true
            // Pins point at the full image (often a 4K screenshot); decode it at the thumbnails' size.
            sourceSize:   Qt.size(480, 480)
        },
        Text {
            visible:        !root.current?.image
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
