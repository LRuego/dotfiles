// components/tower/TowerFrame.qml
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.services.tower

// One border around the Tower dock, Waydroid and Rend's group while they sit side by side (the dock never has a border
// of its own; Waydroid's is transparent through the "tower-tile" tag, the group has no decorations through "tower-group",
// both rules in hyprland.lua). A bottom layer under the windows, so it only shows in the gaps: the ring and the gaps
// between the windows, painted in the dock's colour. Never takes clicks. When the dock comes back it grows out from
// the game's edge with TowerDock's slide.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    readonly property var  link:    TowerDockService.link
    readonly property var  monitor: Hyprland.monitorFor(root.modelData)
    readonly property bool shown:   link.linked === true && link.monitor === root.modelData.name
                                    && root.monitor?.activeWorkspace?.id === link.workspace

    // Keep in step with hyprland.lua: general.border_size, decoration.rounding, the border colours.
    readonly property int   borderSize: 2
    readonly property int   rounding:   4
    readonly property color activeA:    "#ee7aa2f7"
    readonly property color activeB:    "#eec0caf5"
    readonly property color inactive:   "#aa595959"
    readonly property color dockBg:     TowerPalette.background // TowerDock's bg

    WlrLayershell.layer:     WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-tower-frame"
    exclusionMode:           ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color:   "transparent"
    mask:    Region {}
    visible: root.shown

    // reveal 0 → 1 as the dock slides out (TowerDock's timing, keep in step).
    property real reveal: 0
    Component.onCompleted: root.reveal = TowerDockService.shown ? 1 : 0

    Connections {
        target: TowerDockService
        function onShownChanged() {
            revealIn.stop()
            if (TowerDockService.shown) revealIn.restart()
            else root.reveal = 0
        }
    }

    NumberAnimation {
        id:       revealIn
        target:   root
        property: "reveal"
        from:     0
        to:       1
        duration: 180 // TowerDock's slideMs
        easing.type: Easing.OutCubic
    }

    // The union of the three tiles' boxes (the game's border included, Rend's group has no decorations), screen-local;
    // the ring goes round it. The dock's share grows out from the game's edge with reveal.
    readonly property real dockReach: !link.game ? 0 : (link.dockLeft ? link.game.x - link.dock.x
                                                                       : link.dock.x + link.dock.w - link.game.x - link.game.w) * root.reveal
    readonly property var box: {
        let g = link.game
        if (!g) return { x: 0, y: 0, w: 0, h: 0 }
        let b = root.borderSize
        let x0 = g.x - b, y0 = g.y - b, x1 = g.x + g.w + b, y1 = g.y + g.h + b
        if (link.dockLeft) x0 = Math.min(x0, g.x - root.dockReach)
        else               x1 = Math.max(x1, g.x + g.w + root.dockReach)
        let gr = link.group
        if (gr) {
            x0 = Math.min(x0, gr.x); x1 = Math.max(x1, gr.x + gr.w)
            y0 = Math.min(y0, gr.y); y1 = Math.max(y1, gr.y + gr.h)
        }
        return { x: x0 - root.modelData.x, y: y0 - root.modelData.y, w: x1 - x0, h: y1 - y0 }
    }
    readonly property real fx: root.box.x - root.borderSize
    readonly property real fy: root.box.y - root.borderSize
    readonly property real fw: root.box.w + root.borderSize * 2
    readonly property real fh: root.box.h + root.borderSize * 2

    Shape {
        x: root.fx; y: root.fy; width: root.fw; height: root.fh
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0
                x2: root.fw; y2: root.fw   // 45°, like hyprland.lua's accent gradient
                GradientStop { position: 0; color: root.link.focused ? root.activeA : root.inactive }
                GradientStop { position: 1; color: root.link.focused ? root.activeB : root.inactive }
            }
            PathRectangle { x: 0; y: 0; width: root.fw; height: root.fh; radius: root.rounding + root.borderSize }
        }
    }

    // Inside the ring: the dock's colour, which shows only in the gap between the two windows.
    Rectangle {
        x: root.fx + root.borderSize; y: root.fy + root.borderSize
        width: root.fw - root.borderSize * 2; height: root.fh - root.borderSize * 2
        radius: root.rounding
        color:  root.dockBg
    }
}
