//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.components.bar
import qs.components.base
import qs.components.capture
import qs.components.editor
import qs.components.notifications
import qs.components.menus
import qs.components.launcher
import qs.components.picker
import qs.components.tower
import qs.services.input
import qs.services.system
import qs.services.ui
import qs.core

ShellRoot {
    id: root

    // Main Windows
    Variants {
        model: Quickshell.screens
        Bar {}
    }

    Variants {
        model: Quickshell.screens
        NotificationPopup {}
    }

    Loader {
        active:          NotificationService.centerVisible
        sourceComponent: NotificationCenter {}
    }

    // The Tower dock beside Waydroid (UserConfig.towerDock) and the one border around dock, game and Rend's group,
    // which grows with the dock's slide.
    TowerDock { id: towerDock }
    Variants {
        model: Quickshell.screens
        TowerFrame { reveal: towerDock.reveal }
    }
    // The dock's labs hover card, above the windows
    Variants {
        model: Quickshell.screens
        LabsOverlay { hovered: towerDock.labsHovered; labsY: towerDock.labsY; now: towerDock.now }
    }
    // The dock's menu, a frosted panel over the game (opened from the dock's emblem)
    Variants {
        model: Quickshell.screens
        DockMenuOverlay {
            open: towerDock.menuOpen
            now:  towerDock.now
            hero: towerDock.heroItem
            onCloseRequested: towerDock.menuOpen = false
        }
    }

    // Always created so SUPER+SPACE only has to show it
    Launcher {}
    ClipboardPicker {}
    EmojiPicker {}

    // The capture overlay (SUPER+SHIFT+S/A/P/R: screenshot, text, color, record); its windows exist only while
    // picking. The recording pill shows while a recording runs.
    CaptureOverlay {}
    CaptureRecordPill {}

    // The image editor's windows, one per open file (`qs ipc call editor open FILE`)
    EditorWindows {}

    // The shared tooltip (TooltipService)
    ToolTip {}

    Component.onCompleted: {
        // --- GLOBAL HOTKEYS ---
        
        // Hold Alt to Peek
        InputService.onHold("KEY_LEFTALT", 500,
            () => { BarState.setPeekMode(true) },
            () => { BarState.setPeekMode(false) }
        )

        // Double-tap Alt for Notification Center
        InputService.onDoubleTap("KEY_LEFTALT", 300, () => {
            NotificationService.centerVisible = !NotificationService.centerVisible
        })

        NotificationService.notify({ source: "Quickshell", title: "Configuration loaded", icon: Assets.quickshell,
                                     timeout: 2500, transient: true });

        GamemodeService
        InputService
        ThemeState
        UsbService
        ServiceNotices
    }

    IpcHandler {
        target: "shell"

        function softReload(): void {
            Quickshell.reload(false)
        }
    }
}
