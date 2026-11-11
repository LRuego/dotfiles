// components/launcher/Launcher.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.picker
import qs.services.ui

// Created once at shell start; opening only shows it, so nothing is built on SUPER+SPACE.
PickerWindow {
    id: root

    // --- STYLE ---
    readonly property int rowHeight:   44
    readonly property int iconSize:    28
    readonly property int textSize:    Theme.fontSize
    readonly property int maxRows:     8
    readonly property int listPadding: 6

    open:           LauncherService.open
    screenName:     LauncherService.screenName
    layerName:      "quickshell-launcher"
    panelWidth:     640
    panelMaxHeight: 52 + root.maxRows * root.rowHeight + root.listPadding * 2 + root.footerHeight + 4

    onDismissed: LauncherService.hide()
    onShown: {
        search.focusField()
        root._lastMouse = Qt.point(-1, -1)
    }

    // --- KEYS ---
    function handleKey(event) {
        let ctrl  = event.modifiers & Qt.ControlModifier
        let shift = event.modifiers & Qt.ShiftModifier
        let alt   = event.modifiers & Qt.AltModifier
        let svc   = LauncherService

        if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            svc.cycleTab(event.key === Qt.Key_Backtab ? -1 : 1)
        } else if (alt && event.key >= Qt.Key_1 && event.key < Qt.Key_1 + svc.tabs.length) {
            svc.setTab(svc.tabs[event.key - Qt.Key_1])
        } else if (ctrl && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            svc.activate(event.key - Qt.Key_1, false)
        } else if (ctrl && shift && (event.key === Qt.Key_J || event.key === Qt.Key_K)) {
            svc.movePinSelected(event.key === Qt.Key_J ? 1 : -1)
        } else if (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N)) {
            svc.move(1)
        } else if (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)) {
            svc.move(-1)
        } else if (ctrl && event.key === Qt.Key_S) {
            svc.togglePinSelected()
        } else if (ctrl && event.key === Qt.Key_H) {
            svc.rows[svc.selected]?.kind === "app" ? svc.hideSelected() : svc.forgetSelected()
        } else if (ctrl && event.key === Qt.Key_U) {
            LauncherService.query = ""
        } else if (event.key === Qt.Key_Down) {
            svc.move(1)
        } else if (event.key === Qt.Key_Up) {
            svc.move(-1)
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            svc.activate(svc.selected, shift || ctrl)
        } else if (event.key === Qt.Key_Tab) {
            if (svc.mode === "run")                                 svc.complete()
            else if (["actions", "fileactions"].includes(svc.mode)) svc.hideActions()
            else if (svc.mode === "files")                          svc.showFileActions()
            else                                                    svc.showActions()
        } else if (event.key === Qt.Key_Backtab) {
            svc.hideActions()
        } else if (event.key === Qt.Key_Escape) {
            ["actions", "fileactions"].includes(svc.mode) ? svc.hideActions() : svc.hide()
        } else {
            return
        }
        event.accepted = true
    }

    // Hover selects only when the mouse really moved, so rows don't change under a still cursor while typing.
    property point _lastMouse: Qt.point(-1, -1)

    function rowHovered(index, pos) {
        if (pos.x === root._lastMouse.x && pos.y === root._lastMouse.y) return
        let first = root._lastMouse.x < 0
        root._lastMouse = pos
        if (!first) LauncherService.selected = index
    }

    // --- FOOTER HINTS ---
    readonly property var hints: {
        let row = LauncherService.rows[LauncherService.selected]
        switch (row?.kind) {
        case "app":
            return [["↵", row.running ? "focus" : "open"], ["⇧↵", "new"]]
                .concat(row.app.actions.length > 0 ? [["tab", "actions"]] : [])
                .concat([["^s", row.pinned ? "unpin" : "pin"]]).concat(row.pinned ? [["^⇧j/k", "move"]] : [])
                .concat([["^h", "hide"], ["esc", "close"]])
        case "action": return [["↵", "run"], ["esc", "back"]]
        case "fileaction": return [["↵", "run"], ["esc", "back"]]
        case "calc":   return [["↵", "copy"]].concat(row.history ? [["^h", "forget"]] : []).concat([["esc", "close"]])
        case "window": return [["↵", "focus"], ["esc", "close"]]
        case "web":    return [["↵", "open in browser"], ["esc", "close"]]
        case "bang":   return [["↵", "choose"], ["esc", "close"]]
        case "hidden": return [["↵", "unhide"], ["esc", "close"]]
        case "bangedit": return [["↵", "edit"], ["^h", "delete"], ["esc", "close"]]
        case "bangsave": return [["↵", "save"], ["esc", "close"]]
        case "file":
            return [["↵", "open"], ["^↵", "open folder"], ["tab", "actions"]].concat(row.recent ? [["^h", "forget"]] : [])
                .concat([["^tab", "mode"], ["esc", "close"]])
        case "path":   return [["tab", "complete"], ["↵", "run with it"], ["⇧↵", "in terminal"], ["esc", "close"]]
        case "run":
            return [["↵", row.term ? "run in terminal" : "run"]].concat(row.term ? [] : [["⇧↵", "in terminal"]])
                .concat(LauncherService.rows.length > 1 ? [["tab", "complete"]] : [])
                .concat(row.history ? [["^h", "forget"]] : []).concat([["^tab", "mode"], ["esc", "close"]])
        default:       return [["^tab", "mode"], ["esc", "close"]]
        }
    }

    // --- PANEL ---
    PickerSearch {
        id:          search
        placeholder: ({ apps: "Search apps", run: "Run a command", files: "Search files" })[LauncherService.tab]
        query:       LauncherService.query
        currentTab:  LauncherService.tab
        // Inside apps the current tab names what the query turned into (calc, web).
        tabs: LauncherService.tabs.map(t => ({
            key:   t,
            label: t === LauncherService.tab && ["calc", "web", "hidden", "bangs"].includes(LauncherService.mode) ? LauncherService.mode : t
        }))
        onEdited:     (text) => LauncherService.query = text
        onKeyPressed: (event) => root.handleKey(event)
        onTabClicked: (key) => LauncherService.setTab(key)
    }

    PickerRule {}

    // --- RESULTS ---
    Item {
        width:  parent.width
        height: list.height + root.listPadding * 2

        ListView {
            id:     list
            y:      root.listPadding
            width:  parent.width
            height: Math.min(count, root.maxRows) * root.rowHeight
            clip:   true
            interactive:     count > root.maxRows
            boundsBehavior:  Flickable.StopAtBounds
            currentIndex:    LauncherService.selected
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            model: ScriptModel {
                values:     LauncherService.rows
                objectProp: "key"
            }

            delegate: LauncherRow {
                required property var modelData
                required property int index
                width:    ListView.view.width
                height:   root.rowHeight
                row:      modelData
                selected: index === LauncherService.selected
                iconSize: root.iconSize
                textSize: root.textSize
                onHoveredAt: (pos) => root.rowHovered(index, pos)
                onClicked:   LauncherService.activate(index, false)
            }
        }
    }

    PickerRule {}

    PickerFooter {
        height: root.footerHeight
        hints:  root.hints
    }

    // --- PREVIEW ---
    // Beside the panel while a file row is selected: image, first lines of text, or a folder listing.
    previewVisible: LauncherService.previewPath !== "" && LauncherService._previewTarget === LauncherService.previewPath
    previewTitle:   LauncherService.previewPath.slice(LauncherService.previewPath.lastIndexOf("/") + 1)
    previewInfo:    LauncherService.previewInfo
    previewBody: [
        Image {
            visible:      LauncherService.previewImage
            anchors.fill: parent
            source:       LauncherService.previewImage ? LauncherService.previewSource : ""
            sourceSize.width:  root.previewWidth * 2
            sourceSize.height: root.panelMaxHeight * 2
            fillMode:     Image.PreserveAspectFit
            asynchronous: true
            cache:        false
        },
        Text {
            visible:        !LauncherService.previewImage
            anchors.fill:   parent
            clip:           true
            text:           LauncherService.previewText !== "" ? LauncherService.previewText : "No preview"
            textFormat:     Text.PlainText
            color:          LauncherService.previewText !== "" ? ThemeState.text : Theme.subtext
            opacity:        LauncherService.previewText !== "" ? 0.85 : 0.6
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            lineHeight:     1.15
        }
    ]
}
