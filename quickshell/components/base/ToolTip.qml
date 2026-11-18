// components/base/ToolTip.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.ui

PopupWindow {
    id: root

    // Draws TooltipService's state; components call TooltipService.show(item, text) / hide(item).
    readonly property var    anchorItem: TooltipService.anchorItem
    readonly property string text:       TooltipService.text

    // --- WINDOW CONFIG ---
    // Empty mask so tooltip never steals focus or intercepts clicks
    mask: Region { item: null }

    anchor {
        item:       root.anchorItem ?? null
        edges:      Edges.Top
        gravity:    Edges.Top
        adjustment: PopupAdjustment.All

        rect: {
            if (!anchorItem) return Qt.rect(0, 0, 0, 0)
            return Qt.rect(
                (anchorItem.width / 2) - (root.implicitWidth / 2),
                0,
                root.implicitWidth,
                anchorItem.height
            )
        }

        margins.bottom: 6
    }

    // Long text wraps instead of growing past this width
    readonly property int maxTextWidth: 320

    implicitWidth:  Math.max(40, textItem.contentWidth + 16)
    implicitHeight: Math.max(20, textItem.contentHeight + 10)

    visible: TooltipService.shown && root.anchorItem !== null
    color:   "transparent"

    // --- VISUALS ---
    Rectangle {
        anchors.fill:  parent
        color:         Theme.base
        radius:        Theme.cornerRadius
        border.color:  ThemeState.border
        border.width:  1

        Text {
            id:                  textItem
            anchors.centerIn:    parent
            width:               Math.min(implicitWidth, root.maxTextWidth)
            wrapMode:            Text.Wrap
            text:                root.text
            color:               ThemeState.text
            font.family:         Theme.fontFamily
            font.pixelSize:      Theme.fontSizeTiny
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment:   Text.AlignVCenter
        }
    }
}
