// components/tower/DockMenuOverlay.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components.base
import qs.services.ui
import qs.services.tower

// The dock's menu (DockMenu), opened from its emblem: a frosted black panel over the game, like the notification
// center, in from the game's sides and clear of its bottom tab bar, sliding in from the dock's side. A layer above the
// windows (`quickshell-tower-menu`, blurred by hyprland.lua's layer rule), one per screen, placed from the game's spot
// (TowerDockService.link) like LabsOverlay; only the panel takes input (mask). Closes on the emblem, a click anywhere
// else, or when the dock parks (the game being dragged). The menu is built on each open.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    property bool open:  false                 // TowerDock.menuOpen (shell.qml binds it)
    property real now:   Date.now() / 1000
    property var  hero:  null                  // the dock's emblem: a click there is its own toggle, not a click away
    signal closeRequested()

    readonly property var  link: TowerDockService.link
    readonly property bool here: link.linked === true && link.monitor === root.modelData.name
    readonly property bool shown: root.open && root.here

    WlrLayershell.layer:     WlrLayer.Top
    WlrLayershell.namespace: "quickshell-tower-menu"
    exclusionMode:           ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color:   "transparent"
    mask:    Region { item: menuLoader }
    visible: root.shown || menuOut.running

    // Inside the game: in from its sides and top, and clear of the game's bottom tab bar (its four tabs and their
    // glow take the bottom 46 px of the 450×1017 game). Centred in what's left; a script page fills it.
    readonly property int side:   14
    readonly property int top:    14
    readonly property int tabBar: 46
    readonly property real availHeight: root.here ? root.link.game.h - root.top - root.tabBar - 12 : 0

    // In from the dock's side: a short slide away from the dock and a fade; back out the same way.
    readonly property real slideFrom: root.link.dockLeft ? -28 : 28
    property real slide: 0

    onShownChanged: {
        if (root.shown) { menuOut.stop(); menuIn.restart() }
        else menuOut.restart()
    }

    ParallelAnimation {
        id: menuIn
        NumberAnimation { target: menuLoader; property: "opacity"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "slide"; from: root.slideFrom; to: 0; duration: 170; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: menuOut
        NumberAnimation { target: menuLoader; property: "opacity"; to: 0; duration: 110; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "slide"; to: root.slideFrom; duration: 110; easing.type: Easing.InCubic }
    }

    // Screen-local, inside the game's rect.
    Loader {
        id: menuLoader
        active:  root.shown || menuOut.running
        x:       (root.here ? root.link.game.x - root.modelData.x + root.side : 0) + root.slide
        y:       root.here ? root.link.game.y - root.modelData.y + root.top + Math.round((root.availHeight - height) / 2) : 0
        width:   root.here ? root.link.game.w - root.side * 2 : 0
        opacity: 0

        sourceComponent: Component {
            DockMenu {
                height:           Math.min(implicitHeight, root.availHeight)
                maxHeight:        root.availHeight
                open:             root.shown
                now:              root.now
                onCloseRequested: root.closeRequested()

                HoverHandler { id: menuHover }

                ClickAway {
                    active:        root.shown
                    key:           "towerdock-menu"
                    inside:        [menuHover, root.hero, FocusService.openContextMenu]
                    onClickedAway: root.closeRequested()
                }
            }
        }
    }
}
