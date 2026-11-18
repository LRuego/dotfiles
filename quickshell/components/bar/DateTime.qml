// components/bar/DateTime.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.base
import qs.components.menus
import qs.services.system
import qs.services.ui

Module {
    id: root

    // --- SCALE (set by Bar) ---
    property int    iconSize: Theme.iconSize
    property int    textSize: Theme.fontSizeSmall
    property string textFont: Theme.fontFamily

    ModuleItem {
        id: timeItem

        onHoveredChanged: {
            if (hovered) {
                TooltipService.show(timeItem, ClockService.utcTime)
            } else {
                TooltipService.hide(timeItem)
            }
        }

        onClicked: (button) => {
            if (button === Qt.RightButton) timeContextMenu.open = !timeContextMenu.open
        }

        ContextMenu {
            id:         timeContextMenu
            anchorItem: timeItem
            model: [
                { text: "Copy Time", action: () => CopyService.copyText(ClockService.time) },
                { text: "Copy Date", action: () => CopyService.copyText(ClockService.fullDate) }
            ]
        }

        IconLabel {
            labelBold: true
            icon:      Assets.clock
            iconSize:  root.iconSize
            colorize:  true
            text:      ClockService.time
            textFont:  root.textFont
            textSize:  root.textSize
        }
    }

    ModuleItem {
        id: calendarItem

        onClicked: (button) => {
            if (button === Qt.LeftButton)
                calendarPopup.open = !calendarPopup.open
        }

        IconLabel {
            labelBold: true
            icon:      Assets.calendar
            iconSize:  root.iconSize
            colorize:  true
            text:      ClockService.date
            textFont:  root.textFont
            textSize:  root.textSize
        }

        MenuSlot {
            id: calendarPopup
            CalendarMenu {
                anchorItem: calendarItem
            }
        }
    }
}
