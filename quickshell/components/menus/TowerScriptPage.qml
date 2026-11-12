// components/menus/TowerScriptPage.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.base
import qs.services.input
import qs.services.system
import qs.services.ui

// An Auto-Run / Auto-Gem page: header, today/all counts, the live log and an "Open log" footer.
Column {
    id: page

    required property var menu
    readonly property var current: page.menu.current

    width: parent?.width ?? 0

    // Icon click goes back to the main page.
    MenuHeader {
        icon:          page.current.icon
        iconSize:      Math.round(28 * page.current.iconScale)
        colorize:      true
        iconColor:     page.current.part.enabled ? ThemeState.accent : Theme.subtext
        iconClickable: true
        onIconClicked: page.menu.page = "main"
        pulsing:       page.current.part.state === "busy"

        title:         page.current.name
        subtitle:      page.menu.pageSubtitle(page.current)
        subtitleColor: page.current.part.error ? Theme.urgent : Theme.subtext

        // Run once now (even while off). Shift-click / right-click: dry run, detects and logs without tapping.
        MenuHeaderButton {
            icon: InputService.shiftHeld ? Assets.flask : Assets.play
            onClicked: (button) => TheTowerService.runOnce(page.menu.page, button === Qt.RightButton || InputService.shiftHeld)
        }
    }

    Rectangle {
        width:  parent.width
        height: 1
        color:  ThemeState.border
    }

    // --- STATS (one line per counter: Today / All) ---
    // Full-bleed rows with alternating backgrounds, like the log table.
    Column {
        width: parent.width

        Repeater {
            model: page.current.counters

            delegate: Rectangle {
                id:     statRow
                width:  parent.width
                height: statCells.implicitHeight + 8
                color:  index % 2 === 1 ? Theme.mantle : "transparent"

                required property var modelData
                required property int index
                readonly property bool labelled: page.current.counters.length > 1

                Row {
                    id:                     statCells
                    x:                      12
                    width:                  parent.width - 24
                    anchors.verticalCenter: parent.verticalCenter

                    // Label column only when there's more than one counter (Auto-Gem).
                    Text {
                        visible:        statRow.labelled
                        width:          visible ? 70 : 0
                        text:           statRow.modelData.label
                        color:          Theme.subtext
                        font.family:    Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Repeater {
                        model: [["Today", "today"], ["All", "lifetime"]]

                        delegate: Row {
                            required property var modelData
                            width:   (statCells.width - (statRow.labelled ? 70 : 0)) / 2
                            spacing: 6

                            Text {
                                text:           modelData[0]
                                color:          Theme.subtext
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            Text {
                                text:           TheTowerService.count(page.current.part, modelData[1], statRow.modelData.name)
                                color:          ThemeState.text
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold:      true
                            }
                        }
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

    TowerLogTable {
        width: parent.width
    }

    Rectangle {
        width:  parent.width
        height: 1
        color:  ThemeState.border
    }

    MenuFooter {
        label: "Open log"
        onActivated: {
            TheTowerService.openLog(page.menu.page)
            page.menu.open = false
        }
    }
}
