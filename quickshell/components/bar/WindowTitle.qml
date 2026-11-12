// components/bar/WindowTitle.qml
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.core
import qs.components.base

Module {
    id: root

    // --- SCALE (set by Bar) ---
    property int    textSize: Theme.fontSizeSmall
    property string textFont: Theme.fontFamilyAlt
    property var    screen:   null

    // --- PER-MONITOR TITLE ---
    // Each bar follows its own monitor: the focused window there, else the last one activated on its workspace.
    readonly property var _mon: Hyprland.monitorFor(root.screen)
    property var _lastHere: null

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            let t = Hyprland.activeToplevel
            if (t && t.monitor === root._mon) root._lastHere = t
        }
    }

    readonly property var _shown: {
        let ws = root._mon?.activeWorkspace
        if (!ws) return null
        let active = Hyprland.activeToplevel
        if (active && active.workspace === ws) return active
        if (root._lastHere && root._lastHere.workspace === ws) return root._lastHere
        return ws.toplevels.values[0] ?? null
    }

    ModuleItem {
        id: titleItem

        IconLabel {
            labelBold: true
            icon:      Assets.hyprland
            colorize:  true
            text:      root._shown?.title || "Desktop"
            textWidth: 120
            elide:     Text.ElideRight
            textFont:  root.textFont
            size:      root.textSize
        }
    }
}
