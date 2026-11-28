// components/tower/TowerFrame.qml
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.services.tower

// One border around the Tower rail and Waydroid while they sit side by side (the rail never has a border of its own,
// Waydroid's is off then through the "towertile" tag in hyprland.lua). A bottom layer under the windows, so it only
// shows in the gaps: the border ring and the gap between the two, painted in the rail's colour. Never takes clicks.
// When the rail comes back it grows out from the game's edge with TowerRail's slide.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    readonly property var  link:    TowerRailService.link
    readonly property var  monitor: Hyprland.monitorFor(root.modelData)
    readonly property bool shown:   link.linked === true && link.monitor === root.modelData.name
                                    && root.monitor?.activeWorkspace?.id === link.workspace

    // Keep in step with hyprland.lua: general.border_size, decoration.rounding, the border colours.
    readonly property int   borderSize: 2
    readonly property int   rounding:   4
    readonly property color activeA:    "#ee7aa2f7"
    readonly property color activeB:    "#eec0caf5"
    readonly property color inactive:   "#aa595959"
    readonly property color railBg:     TowerPalette.background // TowerRail's bg

    WlrLayershell.layer:     WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-towerframe"
    exclusionMode:           ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color:   "transparent"
    mask:    Region {}
    visible: root.shown

    // reveal 0 → 1 as the rail slides out (TowerRail's timing, keep in step).
    property real reveal: 0
    Component.onCompleted: root.reveal = TowerRailService.shown ? 1 : 0

    Connections {
        target: TowerRailService
        function onShownChanged() {
            revealIn.stop()
            if (TowerRailService.shown) revealIn.restart()
            else root.reveal = 0
        }
    }

    NumberAnimation {
        id:       revealIn
        target:   root
        property: "reveal"
        from:     0
        to:       1
        duration: 280
        easing.type: Easing.OutCubic
    }

    // The union of both windows, screen-local, border included; the rail's share grows with reveal.
    readonly property real extra: ((link.w ?? 0) - (link.game?.w ?? 0)) * root.reveal
    readonly property real fx: (link.railLeft ? (link.game?.x ?? 0) - root.extra : (link.game?.x ?? 0)) - root.modelData.x - root.borderSize
    readonly property real fy: (link.y ?? 0) - root.modelData.y - root.borderSize
    readonly property real fw: (link.game?.w ?? 0) + root.extra + root.borderSize * 2
    readonly property real fh: (link.h ?? 0) + root.borderSize * 2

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

    // Inside the ring: the rail's colour, which shows only in the gap between the two windows.
    Rectangle {
        x: root.fx + root.borderSize; y: root.fy + root.borderSize
        width: root.fw - root.borderSize * 2; height: root.fh - root.borderSize * 2
        radius: root.rounding
        color:  root.railBg
    }
}
