// components/menus/TowerLayoutPage.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import qs.components.base
import qs.services.system
import qs.services.ui

// The Tower menu's layout page: the three apps and where they are.
Column {
    id: page

    required property var menu

    width: parent?.width ?? 0

    readonly property var apps: [
        { name: "Waydroid",     detail: "The Tower",                   icon: Assets.waydroid, address: TheTowerService.waydroidAddress },
        { name: "Project Rend", detail: "Grouped with Helium",         icon: Assets.rendApp,  address: TheTowerService.rendAddress },
        { name: "Helium",       detail: UserConfig.towerHeliumProfile, icon: Assets.helium,   address: TheTowerService.heliumAddress }
    ]

    MenuHeader {
        icon:          Assets.caretLeft
        iconSize:      20
        colorize:      true
        iconColor:     Theme.subtext
        iconClickable: true
        onIconClicked: page.menu.page = "main"
        pulsing:       TheTowerService.launching

        title:    "Layout"
        subtitle: {
            if (TheTowerService.launching) return TheTowerService.launchStep + "..."
            let w = TheTowerService.client(TheTowerService.waydroidAddress)
            return w ? `Workspace ${w.workspace.name}` : "Waydroid closed"
        }

        MenuHeaderButton {
            icon: page.menu.waydroidOpen ? Assets.panelLeft : Assets.play
            onClicked: (button) => {
                if (button === Qt.LeftButton) TheTowerService.launchOrFix()
            }
        }
    }

    Rectangle {
        width:  parent.width
        height: 1
        color:  ThemeState.border
    }

    // --- APPS ---
    MenuSectionLabel {
        text: "Apps"
    }

    Repeater {
        // Keyed so updates refresh rows in place; recreated rows can pick up a stale hover.
        model: ScriptModel { values: page.apps; objectProp: "name" }

        delegate: MenuItem {
            id:     appItem
            radius: 0
            implicitHeight: 44

            required property var modelData
            readonly property var win: TheTowerService.client(modelData.address)

            inactive: !win
            // Running: jump to it. Closed: start it and fix the layout around it.
            onClicked: (button) => {
                if (button !== Qt.LeftButton) return
                if (win) HyprlandService.focusWindow(modelData.address)
                else TheTowerService.fixLayout()
            }

            RowLayout {
                width:   parent.width
                spacing: 10

                // App logos stay in full colour; MenuItem's `inactive` dims them when the app isn't running.
                IconLabel {
                    icon:      appItem.modelData.icon
                    iconSize:  20
                    iconWidth: 20
                    Layout.alignment: Qt.AlignVCenter
                }

                Column {
                    Layout.fillWidth: true

                    Text {
                        text:           appItem.modelData.name
                        color:          ThemeState.text
                        font.family:    Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Text {
                        text:           appItem.modelData.detail
                        color:          Theme.subtext
                        font.family:    Theme.fontFamilyAlt
                        font.pixelSize: Theme.fontSizeTiny
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text:             appItem.win ? `Workspace ${appItem.win.workspace.name}` : "Not running"
                    color:            appItem.win ? Theme.success : Theme.subtext
                    font.family:      Theme.fontFamilyAlt
                    font.pixelSize:   Theme.fontSizeSmall
                }
            }
        }
    }

    // Not a full-bleed row, so it needs its own bottom gap (script pages end on a footer instead).
    Item { width: parent.width; height: 8 }
}
