// components/base/Menu.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services.ui
import qs.core

// A top-layer surface, not a popup: Hyprland draws every layer popup above all layers,
// so a popup menu would cover overlay notifications. As a layer, notifications stay on top.
PanelWindow {
    id: root

    // --- API ---
    property bool open:       false
    property var  anchorItem: null
    // Instead of anchorItem: a point on placeScreen (screen-local) for menus opened from a window, not a layer.
    property var  placeAt:     null
    property var  placeScreen: null
    property int  menuWidth:  250
    // false: rows go edge-to-edge so hover fills the whole line.
    property bool padded:     true
    default property alias content: menuColumn.data

    // Padding inverted from the default: reserves no space (spacing:0) — every child owns its own inset.
    readonly property int _hpad: root.padded ? 12 : 0

    signal dismissed()
    onDismissed: root.open = false

    // --- WINDOW CONFIG ---
    WlrLayershell.layer:     WlrLayer.Top
    WlrLayershell.namespace: "quickshell-menu"
    exclusionMode:           ExclusionMode.Ignore // margins are measured from the screen edge, not below the bar
    // Exclusive on open so Esc works; OnDemand afterwards so a click elsewhere takes the keyboard back.
    WlrLayershell.keyboardFocus: !root.visible ? WlrKeyboardFocus.None
                               : (root._takeKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    screen: root.placeScreen ?? root.anchorItem?.QsWindow.window?.screen ?? null

    anchors {
        top:  true
        left: true
    }

    // Like the old popup placement: left-aligned under the anchor, flipped to right-aligned
    // if that would run off the screen, then clamped as a last resort.
    // Recomputed when the menu opens (the bar doesn't move while it's open).
    property point _origin: Qt.point(0, 0)
    // Shown only once placed, so the window never maps a frame at its previous spot.
    property bool  _placed: false

    onOpenChanged: {
        if (!open) {
            root._placed = false
            FocusService.clearMenu(root)
            return
        }
        // The press that closed it was on its own bar button, whose click is now toggling it back open
        if (clickAway.justClosed()) {
            root.open = false
            return
        }
        FocusService.requestMenuOpen(root)
        root._placeUnderAnchor()
        root._placed = true
    }

    function _placeUnderAnchor() {
        if (root.placeAt) {
            let w = root.screen?.width ?? Infinity
            root._origin = Qt.point(Math.max(4, Math.min(root.placeAt.x, w - root.menuWidth - 4)), root.placeAt.y)
            return
        }
        if (!root.anchorItem) return
        let p = root.anchorItem.mapToItem(null, 0, root.anchorItem.height)
        let screenW = root.screen?.width ?? Infinity
        let x = p.x
        if (x + root.menuWidth > screenW) x = p.x + root.anchorItem.width - root.menuWidth
        x = Math.max(4, Math.min(x, screenW - root.menuWidth - 4))
        root._origin = Qt.point(x, p.y)
    }

    margins {
        left: root._origin.x
        top:  root._origin.y
    }

    // Fixed height so Hyprland never stretches a resize; only menuRect changes, the mask passes clicks through.
    implicitWidth:  root.menuWidth
    implicitHeight: Math.max(1, (root.screen?.height ?? 1080) - root._origin.y)
    mask:           Region { item: menuRect }
    visible:        open && _placed && (anchorItem !== null || placeAt !== null)
    color:          "transparent"

    // --- CLOSING ---
    // No focus grab: the desktop stays usable while a menu is open. A click outside closes it, hovering never does.
    ClickAway {
        id:     clickAway
        active: root.visible
        key:    String(root)
        inside: [menuHover, FocusService.openContextMenu]
        onClickedAway: root.dismissed()
    }

    property bool _takeKeys: false

    Timer {
        id:          releaseKeys
        interval:    150
        onTriggered: root._takeKeys = false
    }

    onVisibleChanged: {
        if (!visible) return
        root._takeKeys = true
        releaseKeys.restart()
        keyScope.forceActiveFocus()
    }

    FocusScope {
        id:    keyScope
        focus: true
        Keys.onEscapePressed: root.dismissed()
    }

    // --- VISUALS ---
    Rectangle {
        id:            menuRect
        anchors.top:   parent.top
        anchors.left:  parent.left
        anchors.right: parent.right
        anchors.topMargin: 5
        height:        menuColumn.implicitHeight + border.width * 2 // menuColumn insets by border.width

        color:        Theme.base
        radius:       Theme.cornerRadius
        border.color: ThemeState.border
        border.width: 1
        clip:         true // doesn't follow radius — round the true last row instead

        HoverHandler { id: menuHover }

        Column {
            id:                  menuColumn
            anchors.fill:        parent
            // border.width inset on every side — content must never paint over the border stroke.
            anchors.topMargin:    menuRect.border.width
            anchors.bottomMargin: menuRect.border.width
            anchors.leftMargin:   root._hpad + menuRect.border.width
            anchors.rightMargin:  root._hpad + menuRect.border.width
            spacing:              0
        }
    }
}
