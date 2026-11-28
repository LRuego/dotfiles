//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.components.bar
import qs.components.base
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

    // The Tower dock beside Waydroid (UserConfig.towerDock) and the one border around both
    TowerDock {}
    Variants {
        model: Quickshell.screens
        TowerFrame {}
    }

    // Always created so SUPER+SPACE only has to show it
    Launcher {}
    ClipboardPicker {}
    EmojiPicker {}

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
