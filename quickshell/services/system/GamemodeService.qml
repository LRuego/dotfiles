// services/system/GamemodeService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Item {
    id: root

    // --- STATE ---
    property bool isActive: false
    property bool _known:   false

    // --- HYPRLAND COLORS ---
    // Lua values for hl.config; the normal set mirrors hypr/hyprland.lua.
    readonly property string activeBorderGaming:     '{ colors = { "rgba(bb9af7ee)", "rgba(e0d4ffee)" }, angle = 45 }'
    readonly property string activeBorderNormal:     '{ colors = { "rgba(7aa2f7ee)", "rgba(c0caf5ee)" }, angle = 45 }'
    readonly property string inactiveBorderGaming:   '"rgba(bb9af7aa)"'
    readonly property string inactiveBorderNormal:   '"rgba(595959aa)"'
    readonly property string groupBarActiveGaming:   '"rgba(bb9af7ff)"'
    readonly property string groupBarActiveNormal:   '"rgba(7aa2f7ff)"'
    readonly property string groupBarInactive:       '"rgba(24283b88)"'

    // --- GAMEMODE STATE (D-Bus) ---
    // gamemoded's ClientCount changes are signalled on D-Bus; any signal triggers one property read.
    Process {
        id: dbusMonitor
        running: true
        command: ["gdbus", "monitor", "--session", "--dest", "com.feralinteractive.GameMode",
                  "--object-path", "/com/feralinteractive/GameMode"]
        stdout: SplitParser {
            onRead: line => readDebounce.restart()
        }
        onExited: monitorRestart.start()
    }

    Timer {
        id: monitorRestart
        interval: 3000
        onTriggered: dbusMonitor.running = true
    }

    Timer {
        id: readDebounce
        interval: 100
        onTriggered: countProc.running = true
    }

    Process {
        id: countProc
        command: ["busctl", "--user", "get-property", "com.feralinteractive.GameMode",
                  "/com/feralinteractive/GameMode", "com.feralinteractive.GameMode", "ClientCount"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Output looks like "i 2"; no output means gamemoded isn't running.
                let active = parseInt(text.trim().split(" ")[1] ?? "0") > 0
                if (!root._known || active !== root.isActive) {
                    root._known   = true
                    root.isActive = active
                    root.applyHyprlandColors(active)
                }
            }
        }
    }

    // A config reload resets the borders to normal, so put the gaming colors back.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded" && root.isActive) root.applyHyprlandColors(true)
        }
    }

    // --- APPLY COLORS ---
    // A change that lands while one is applying runs right after it, so the last state always wins.
    Process {
        id: applyProc
        property var pending: null
        onExited: {
            if (pending === null) return
            let next = pending
            pending = null
            root.applyHyprlandColors(next)
        }
    }

    function applyHyprlandColors(gaming) {
        if (applyProc.running) {
            applyProc.pending = gaming
            return
        }
        let active   = gaming ? activeBorderGaming   : activeBorderNormal
        let inactive = gaming ? inactiveBorderGaming : inactiveBorderNormal
        let barActive = gaming ? groupBarActiveGaming : groupBarActiveNormal

        let lua = `hl.config({
            general = { col = {
                active_border = ${active}, inactive_border = ${inactive},
                nogroup_border_active = ${active}, nogroup_border = ${inactive},
            } },
            group = {
                col = {
                    border_active = ${active}, border_inactive = ${inactive},
                    border_locked_active = ${active}, border_locked_inactive = ${inactive},
                },
                groupbar = { col = {
                    active = ${barActive}, inactive = ${groupBarInactive},
                    locked_active = ${barActive}, locked_inactive = ${groupBarInactive},
                } },
            },
        })`
        applyProc.command = ["hyprctl", "eval", lua]
        applyProc.running = true
    }

    Component.onCompleted: countProc.running = true
}
