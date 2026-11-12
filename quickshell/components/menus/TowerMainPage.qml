// components/menus/TowerMainPage.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.core
import qs.components.base
import qs.services.input
import qs.services.system
import qs.services.ui

// The Tower menu's first page: service header and the script rows.
Column {
    id: page

    required property var menu

    width: parent?.width ?? 0

    MenuHeader {
        // Same as the bar emblem, but the rainbow one once today's Ad Claims hit the daily 60.
        readonly property bool active:   TheTowerService.scriptsEnabled || TheTowerService.launching
        readonly property bool adsMaxed: TheTowerService.count(TheTowerService.gem, "today", "rewards") >= 60
        icon:      adsMaxed ? Assets.towerEmblemRainbow : Assets.towerEmblem
        colorize:  !adsMaxed
        iconColor: active ? ThemeState.accent : Theme.subtext
        iconGlow:  adsMaxed || active ? 10 : 0
        iconScale: adsMaxed ? 1.27 : 1 // the rainbow's canvas is taller for its spikes; this keeps the hexagon the same size
        iconClickable: true
        onIconClicked: TheTowerService.toggleService() // same as clicking the bar module
        pulsing:   TheTowerService.launching

        title:    "The Tower"
        subtitle: {
            if (TheTowerService.launching) return TheTowerService.launchStep + "..."
            if (!TheTowerService.daemonActive) return "Service stopped"
            let on = page.menu.scripts.filter(s => s.part.enabled).length
            return `${on}/${page.menu.scripts.length} on  ·  ${TheTowerService.todayTaps()} taps today`
        }

        // Click: launch (Waydroid closed) or fix the layout. Shift-click / right-click: layout page.
        MenuHeaderButton {
            icon: InputService.shiftHeld ? Assets.settings : (page.menu.waydroidOpen ? Assets.panelLeft : Assets.play)
            onClicked: (button) => {
                if (button === Qt.RightButton || InputService.shiftHeld) page.menu.page = "layout"
                else TheTowerService.launchOrFix()
            }
        }
    }

    Rectangle {
        width:  parent.width
        height: 1
        color:  ThemeState.border
    }

    // --- SCRIPTS ---
    MenuSectionLabel {
        text: "Scripts"
    }

    Repeater {
        model: ScriptModel {
            // Matched by key so status updates refresh rows in place; recreated rows could pick up a stale hover.
            values:     page.menu.scripts
            objectProp: "key"
        }

        delegate: MenuItem {
            id:     scriptItem
            radius: 0
            implicitHeight: 44

            required property var modelData
            readonly property var part:  modelData.part
            readonly property var badge: page.menu.badge(part)

            // Left: toggle. Right / Shift: open its page.
            onClicked: (button) => {
                if (button === Qt.RightButton || InputService.shiftHeld) page.menu.page = modelData.key
                else if (button === Qt.LeftButton) TheTowerService.togglePart(modelData.key)
            }

            RowLayout {
                width:   parent.width
                spacing: 10

                IconLabel {
                    icon:      scriptItem.modelData.icon
                    iconSize:  Math.round(20 * scriptItem.modelData.iconScale)
                    iconWidth: 20
                    colorize:  true
                    // Like Tailscale's online/offline peers: only the icon shows the state.
                    iconColor: scriptItem.part.enabled ? ThemeState.accent : ThemeState.border
                    Layout.alignment: Qt.AlignVCenter
                }

                Column {
                    Layout.fillWidth: true

                    Text {
                        text:           scriptItem.modelData.name
                        color:          ThemeState.text
                        font.family:    Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Text {
                        width:          parent.width
                        elide:          Text.ElideRight
                        text:           page.menu.detail(scriptItem.modelData)
                        color:          scriptItem.part.error ? Theme.urgent : Theme.subtext
                        font.family:    Theme.fontFamilyAlt
                        font.pixelSize: Theme.fontSizeTiny
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text:             scriptItem.badge.text
                    color:            scriptItem.badge.color
                    font.family:      Theme.fontFamilyAlt
                    font.pixelSize:   Theme.fontSizeSmall
                }
            }
        }
    }

    // Not a full-bleed row, so it needs its own bottom gap (script pages end on a footer instead).
    Item { width: parent.width; height: 8 }
}
