// components/picker/ClipboardPicker.qml
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.ui

// SUPER+V clipboard picker: text, images (grid) and pinned tabs over cliphist. Created once; opening only shows it.
Picker {
    id: root

    layerName:      "quickshell-clipboard"
    columns:        root.tab === "images" ? 4 : 1
    gridRows:       3
    cellHeight:     Math.floor(root.maxRows * root.rowHeight / root.gridRows)
    tabClearsQuery: false

    readonly property var _tabIcons: ({ text: Assets.textIcon, images: Assets.imageIcon, pinned: Assets.pinIcon })
    tabs: ["text", "images", "pinned"].map(t => ({ key: t, label: t, icon: root._tabIcons[t], tip: t }))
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
        root.copy(ClipboardService.copySpec(item), shift)
    }

    // Space (^o) opens the image in feh, e (^e) in the image editor, t (^t) copies its text or QR code, s saves it; all but saving
    // close the picker.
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

        if (root.previewFocused && nav && !ctrl && !alt && root.scrollKey(event)) {
            // scrolled the focused preview
        } else if (nav && !ctrl && !alt && root.columns === 1 && (cmd === "l" || cmd === "h")) {
            root.previewFocused = cmd === "l" && root.previewVisible
        } else if (!root.current?.image && root._openTarget !== "" && ((ctrl && key === Qt.Key_O) || cmd === "o")) {
            root.openText()
        } else if (root.current?.image && ((ctrl && key === Qt.Key_O) || (nav && !ctrl && !alt && key === Qt.Key_Space))) {
            root.imageAction("view")
        } else if (root.current?.image && ((ctrl && key === Qt.Key_E) || cmd === "e")) {
            root.imageAction("edit")
        } else if (root.current?.image && ((ctrl && key === Qt.Key_T) || cmd === "t")) {
            root.imageAction("text")
        } else if (root.current?.image && cmd === "s") {
            root.imageAction("save")
        } else if (root._markdown && ((ctrl && key === Qt.Key_M) || cmd === "m")) {
            root.rawPreview = !root.rawPreview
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
        let image = !item.image ? [] : root.searching ? [["^o", "view"], ["^e", "edit"], ["^t", "text"]]
                  : [["spc", "view"], ["e", "edit"], ["t", "text"], ["s", "save"]]
        let open  = item.image || root._openTarget === "" ? []
                  : [[root.searching ? "^o" : "o", /^https?:\/\//.test(root._openTarget) ? "open link" : "open"]]
        let focus = root.searching || item.image || !root.previewVisible ? []
                  : [[root.previewFocused ? "h" : "l", root.previewFocused ? "list" : "preview"]]
        return (root.searching || item.image ? [] : [[root.columns > 1 ? "hjkl" : "j/k", root.previewFocused ? "scroll" : "move"]])
            .concat(focus, [["↵", "copy"]].concat(root.targetAddress !== "" ? [["⇧↵", "paste"]] : []), image, open,
                    !root._markdown ? []
                    : [[root.searching ? "^m" : "m", root.rawPreview ? "rendered" : "raw"]],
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
        PickerRow {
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
    // Markdown entries render unless m (^m) switched them to raw; each entry starts rendered.
    property bool rawPreview: false
    readonly property bool _markdown:       ClipboardService.previewMarkdown && ClipboardService.previewReady(root.current)
    readonly property bool _renderMarkdown: root._markdown && !root.rawPreview

    onCurrentChanged: {
        root.rawPreview       = false
        previewFlick.contentY = 0
        ClipboardService.loadPreview(root.open ? root.current : null)
    }
    onOpenChanged: {
        root.previewFocused = false
        ClipboardService.loadPreview(root.open ? root.current : null)
    }
    onSearchingChanged: if (root.searching) root.previewFocused = false
    onTabChanged:       root.previewFocused = false
    onPreviewVisibleChanged: if (!root.previewVisible) root.previewFocused = false

    // l focuses the preview, h goes back to the list; while focused j/k (arrows) scroll and g/G jump to its ends.
    function scrollKey(event) {
        let t    = event.text
        let k    = event.key
        let step = Theme.fontSizeTiny * 3
        let end  = Math.max(0, previewFlick.contentHeight - previewFlick.height)
        let y
        if (t === "j" || k === Qt.Key_Down)    y = previewFlick.contentY + step
        else if (t === "k" || k === Qt.Key_Up) y = previewFlick.contentY - step
        else if (t === "g")                    y = 0
        else if (t === "G")                    y = end
        else return false
        previewFlick.contentY = Math.max(0, Math.min(end, y))
        return true
    }

    // o (^o) opens a link in the browser and a path with its default app; text with links opens the first one.
    readonly property string _openTarget: {
        let item = root.current
        if (!item || item.image) return ""
        let text = (ClipboardService.previewReady(item) ? ClipboardService.previewText : item.key ? item.preview : item.text).trim()
        if (/^[~\/][^\s]*$/.test(text)) return text
        let url = /^https?:\/\/\S+$/.test(text) ? text : (text.match(/https?:\/\/[^\s<>()\[\]"'`]+/) ?? [""])[0]
        return url.replace(/[.,;:!?]+$/, "") // sentence punctuation after a link isn't part of it
    }

    function openText() {
        let target = root._openTarget
        root.hide()
        if (/^https?:\/\//.test(target)) root.openUrl(target)
        else Quickshell.execDetached(["xdg-open", target.replace(/^~(?=\/|$)/, Paths.home)])
    }

    function openUrl(url) {
        let browser = Array.from(UserConfig.launcherBrowser)
        if (browser.length > 0) Quickshell.execDetached(browser.concat([url]))
        else                    Qt.openUrlExternally(url)
    }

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
        Flickable {
            id:             previewFlick
            visible:        !root.current?.image
            anchors.fill:   parent
            clip:           true
            contentWidth:   width
            contentHeight:  previewText.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Connections {
                target: ClipboardService
                function onPreviewTextChanged() { previewFlick.contentY = 0 }
            }

            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Text {
                id:             previewText
                width:          previewFlick.width - 8
                text:           root._renderMarkdown ? ClipboardService.previewRendered : ClipboardService.previewText
                textFormat:     root._renderMarkdown ? Text.MarkdownText : Text.PlainText
                wrapMode:       root._renderMarkdown ? Text.Wrap : Text.WrapAnywhere
                linkColor:      ThemeState.accent
                onLinkActivated: (link) => {
                    root.hide()
                    if (/^https?:/.test(link)) root.openUrl(link)
                    else Qt.openUrlExternally(link)
                }
                HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                color:          ThemeState.text
                opacity:        0.85
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny
                lineHeight:     1.15
            }
        }
    ]
}
