// components/picker/PickerWindow.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.components.base
import qs.services.ui

// Overlay window shared by the launcher, clipboard and emoji pickers: centered panel a quarter down the focused
// monitor, keyboard while open, optional preview card on the right. Children go into the panel's column.
PanelWindow {
    id: root

    // --- API ---
    property bool   open:       false
    property string screenName: ""
    property string layerName:  "quickshell-picker"

    // Height the panel can grow to; the surface keeps this size so it never resizes.
    property int panelWidth:     640
    property int panelMaxWidth:  root.panelWidth // the surface's width; a narrower panel is centered in it
    property int panelMaxHeight: 400
    property int previewWidth:   360
    property int previewGap:     10

    // Preview card beside the panel: title on top, previewBody in the middle, info in a footer.
    property bool   previewVisible: false
    property bool   previewFocused: false // its border takes the accent while keys go to it
    property string previewTitle:   ""
    property string previewInfo:    ""
    property int    footerHeight:   30
    default property alias content:     column.data
    property alias         previewBody: previewBodySlot.data

    signal shown()
    signal dismissed()

    // --- WINDOW CONFIG ---
    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.namespace:     root.layerName
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode:               ExclusionMode.Ignore

    screen: Array.from(Quickshell.screens).find(s => s.name === root.screenName) ?? Quickshell.screens[0]

    // Only the top is anchored, so the layer is centered horizontally.
    anchors.top: true
    margins.top: Math.round((root.screen?.height ?? 1080) * 0.25)

    // Room for the preview on both sides keeps the panel centered; the mask passes clicks through the rest.
    implicitWidth:  root.panelMaxWidth + 2 * (root.previewGap + root.previewWidth)
    implicitHeight: root.panelMaxHeight
    mask: Region {
        item: panel
        Region { item: preview.visible ? preview : null }
    }
    color:   "transparent"
    visible: root.open

    // --- CLOSING ---
    // No grab: a click outside closes the picker and still lands where it was aimed.
    ClickAway {
        active: root.visible
        key:    String(root)
        inside: [panelHover, previewHover]
        onClickedAway: root.dismissed()
    }

    onVisibleChanged: {
        if (!visible) return
        root.shown()
        openAnim.restart()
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

        HoverHandler { id: panelHover }
        x:      root.previewGap + root.previewWidth + Math.round((root.panelMaxWidth - root.panelWidth) / 2)
        width:  root.panelWidth
        height: column.implicitHeight + 2
        transformOrigin: Item.Top

        color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.8)
        radius:       Theme.cornerRadius
        border.color: ThemeState.border
        border.width: 1

        Column {
            id:    column
            x:     1
            y:     1
            width: parent.width - 2
        }
    }

    // --- PREVIEW ---
    Rectangle {
        id:      preview

        HoverHandler { id: previewHover }
        visible: root.previewVisible
        x:       panel.x + panel.width + root.previewGap
        width:   root.previewWidth
        height:  Math.max(panel.height, 240)
        opacity: panel.opacity
        clip:    true

        color:        panel.color
        radius:       Theme.cornerRadius
        border.color: root.previewFocused ? ThemeState.accent : ThemeState.border
        border.width: 1

        Text {
            id:     previewHeader
            x:      14
            y:      12
            width:  parent.width - 28
            text:   root.previewTitle
            color:  ThemeState.text
            elide:  Text.ElideMiddle
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.bold:      true
        }

        PickerRule { id: previewRule; y: previewHeader.y + previewHeader.height + 10 }

        Item {
            id:     previewBodySlot
            x:      14
            y:      previewRule.y + 11
            width:  parent.width - 28
            height: previewFooter.y - y - 11
        }

        // Same height and look as the panel's footer.
        PickerRule { y: previewFooter.y - 1 }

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
                text:           root.previewInfo
                color:          Theme.subtext
                elide:          Text.ElideLeft
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny
            }
        }
    }
}
