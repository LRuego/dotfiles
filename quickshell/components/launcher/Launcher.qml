// components/launcher/Launcher.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.services.ui

// Created once at shell start; opening only shows it, so nothing is built on SUPER+SPACE.
PanelWindow {
    id: root

    // --- STYLE ---
    readonly property int panelWidth:   640
    readonly property int searchHeight: 52
    readonly property int rowHeight:    44
    readonly property int iconSize:     28
    readonly property int textSize:     Theme.fontSize
    readonly property int maxRows:      8
    readonly property int listPadding:  6
    readonly property int footerHeight: 30
    readonly property int previewWidth: 360
    readonly property int previewGap:   10

    // --- WINDOW CONFIG ---
    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.namespace:     "quickshell-launcher"
    WlrLayershell.keyboardFocus: LauncherService.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode:               ExclusionMode.Ignore

    screen: Array.from(Quickshell.screens).find(s => s.name === LauncherService.screenName) ?? Quickshell.screens[0]

    // Only the top is anchored, so the layer is centered horizontally.
    anchors.top: true
    margins.top: Math.round((root.screen?.height ?? 1080) * 0.25)

    // Fixed size so the surface never resizes; the panel grows downward inside it and the mask passes clicks through.
    // Room for the preview on both sides keeps the panel centered.
    readonly property int panelMaxHeight: root.searchHeight + root.maxRows * root.rowHeight + root.listPadding * 2 + root.footerHeight + 4
    implicitWidth:  root.panelWidth + 2 * (root.previewGap + root.previewWidth)
    implicitHeight: root.panelMaxHeight
    mask: Region {
        item: panel
        Region { item: preview.visible ? preview : null }
    }
    color:          "transparent"
    visible:        LauncherService.open

    // --- FOCUS ---
    signal dismissed()
    onDismissed: LauncherService.hide()

    Timer {
        id:          focusDelay
        interval:    50
        onTriggered: FocusService.registerMenu(root)
    }

    onVisibleChanged: {
        if (visible) {
            input.text = ""
            input.forceActiveFocus()
            root._lastMouse = Qt.point(-1, -1)
            openAnim.restart()
            focusDelay.start()
        } else {
            focusDelay.stop()
            FocusService.unregisterMenu(root)
        }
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
            input.text = ""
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

    // --- OPEN ANIMATION ---
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: panel; property: "opacity"; from: 0;    to: 1; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { target: panel; property: "scale";   from: 0.97; to: 1; duration: 110; easing.type: Easing.OutCubic }
    }

    // --- PANEL ---
    Rectangle {
        id:     panel
        x:      root.previewGap + root.previewWidth
        width:  root.panelWidth
        height: content.implicitHeight + 2
        transformOrigin: Item.Top

        color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.8)
        radius:       Theme.cornerRadius
        border.color: ThemeState.border
        border.width: 1

        Column {
            id: content
            x:     1
            y:     1
            width: parent.width - 2

            // --- SEARCH ---
            Item {
                width:  parent.width
                height: root.searchHeight

                Text {
                    id:             searchGlyph
                    x:              20
                    anchors.verticalCenter: parent.verticalCenter
                    text:           "󰍉"
                    color:          ThemeState.accent
                    font.family:    Theme.fontFamily
                    font.pixelSize: 20
                }

                TextInput {
                    id: input
                    anchors.left:           searchGlyph.right
                    anchors.leftMargin:     14
                    anchors.right:          tabStrip.left
                    anchors.rightMargin:    12
                    anchors.verticalCenter: parent.verticalCenter
                    clip:           true
                    color:          ThemeState.text
                    selectionColor: ThemeState.hover
                    selectedTextColor: ThemeState.text
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLarge

                    onTextChanged:   if (LauncherService.query !== text) LauncherService.query = text
                    Keys.onPressed: (event) => root.handleKey(event)

                    Text {
                        visible:        input.text === ""
                        text:           ({ apps: "Search apps", run: "Run a command", files: "Search files" })[LauncherService.tab]
                        color:          Theme.subtext
                        opacity:        0.6
                        font:           input.font
                    }
                }

                // The query is also changed from the service (choosing a bang), so mirror it back.
                Connections {
                    target: LauncherService
                    function onQueryChanged() {
                        if (input.text === LauncherService.query) return
                        input.text           = LauncherService.query
                        input.cursorPosition = input.text.length
                    }
                }

                // Ctrl+Tab cycles these; inside apps the current one names what the query turned into (calc, web).
                Row {
                    id:      tabStrip
                    anchors.right:          parent.right
                    anchors.rightMargin:    14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: LauncherService.tabs

                        Rectangle {
                            id: tabChip
                            required property string modelData
                            readonly property bool current: modelData === LauncherService.tab
                            width:  tabText.implicitWidth + 16
                            height: 20
                            radius: 10
                            color:  current ? ThemeState.hover : "transparent"

                            Text {
                                id:               tabText
                                anchors.centerIn: parent
                                text: tabChip.current && ["calc", "web", "hidden", "bangs"].includes(LauncherService.mode) ? LauncherService.mode : tabChip.modelData
                                color:            tabChip.current ? ThemeState.accent : Theme.subtext
                                opacity:          tabChip.current ? 1 : 0.6
                                font.family:      Theme.fontFamily
                                font.pixelSize:   Theme.fontSizeTiny
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked:    LauncherService.setTab(tabChip.modelData)
                            }
                        }
                    }
                }
            }

            Rectangle {
                width:  parent.width
                height: 1
                color:  ThemeState.border
            }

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

            Rectangle {
                width:  parent.width
                height: 1
                color:  ThemeState.border
            }

            // --- FOOTER ---
            Item {
                width:  parent.width
                height: root.footerHeight

                Row {
                    anchors.right:          parent.right
                    anchors.rightMargin:    20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 16

                    Repeater {
                        model: root.hints

                        Row {
                            required property var modelData
                            spacing: 5

                            Text {
                                text:           modelData[0]
                                color:          ThemeState.text
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeTiny
                                font.bold:      true
                            }

                            Text {
                                text:           modelData[1]
                                color:          Theme.subtext
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeTiny
                            }
                        }
                    }
                }
            }
        }
    }

    // --- PREVIEW ---
    // Beside the panel while a file row is selected: image, first lines of text, or a folder listing.
    Rectangle {
        id:      preview
        visible: LauncherService.previewPath !== "" && LauncherService._previewTarget === LauncherService.previewPath
        x:       panel.x + panel.width + root.previewGap
        width:   root.previewWidth
        height:  Math.max(panel.height, 240)
        opacity: panel.opacity
        clip:    true

        color:        panel.color
        radius:       Theme.cornerRadius
        border.color: ThemeState.border
        border.width: 1

        Column {
            id:      previewHeader
            x:       14
            y:       12
            width:   parent.width - 28
            spacing: 3

            Text {
                width:          parent.width
                text:           LauncherService.previewPath.slice(LauncherService.previewPath.lastIndexOf("/") + 1)
                color:          ThemeState.text
                elide:          Text.ElideMiddle
                font.family:    Theme.fontFamily
                font.pixelSize: root.textSize
                font.bold:      true
            }

        }

        Rectangle {
            id:     previewRule
            y:      previewHeader.y + previewHeader.height + 10
            width:  parent.width
            height: 1
            color:  ThemeState.border
        }

        Item {
            x:      14
            y:      previewRule.y + 11
            width:  parent.width - 28
            height: previewFooter.y - y - 11

            Image {
                visible:      LauncherService.previewImage
                anchors.fill: parent
                source:       LauncherService.previewImage ? LauncherService.previewSource : ""
                sourceSize.width:  root.previewWidth * 2
                sourceSize.height: root.panelMaxHeight * 2
                fillMode:     Image.PreserveAspectFit
                asynchronous: true
                cache:        false
            }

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
        }

        // Same height and look as the panel's footer.
        Rectangle {
            y:      previewFooter.y - 1
            width:  parent.width
            height: 1
            color:  ThemeState.border
        }

        Item {
            id:     previewFooter
            y:      parent.height - root.footerHeight - 1
            width:  parent.width
            height: root.footerHeight

            Text {
                anchors.right:          parent.right
                anchors.rightMargin:    20
                anchors.left:           parent.left
                anchors.leftMargin:     20
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment:    Text.AlignRight
                text:           LauncherService.previewInfo
                color:          Theme.subtext
                elide:          Text.ElideLeft
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny
            }
        }
    }
}
