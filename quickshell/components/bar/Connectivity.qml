// components/bar/Connectivity.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.base
import qs.components.menus
import qs.services.network
import qs.services.ui
import qs.services.system

Module {
    id: root

    // --- SCALE (set by Bar) ---
    property int    iconSize: Theme.iconSize
    property int    textSize: Theme.fontSizeSmall
    property string textFont: Theme.fontFamily

    // --- HELPERS ---
    readonly property string netIcon: {
        if (NetworkService.connection === "ethernet") return Assets.networkWired
        if (NetworkService.connection === "wifi") {
            if (NetworkService.signal >= 75) return Assets.networkWiFiHigh
            if (NetworkService.signal >= 45) return Assets.networkWiFiMed
            return Assets.networkWiFiLow
        }
        return Assets.networkOff
    }

    readonly property color netColor: NetworkService.connection === "none" ? Theme.urgent : ThemeState.accent

    readonly property color btColor: {
        if (!BluetoothService.powered)   return Theme.subtext
        if (BluetoothService.connected)  return ThemeState.accent
        return ThemeState.text
    }

    // Reveals the VNC item while the pointer is anywhere on the module.
    HoverHandler {
        id: moduleHover
    }

    ModuleItem {
        id: tsModule
        onClicked: (button) => {
            if (button === Qt.LeftButton) {
                TailscaleService.toggle()
            } else if (button === Qt.RightButton) {
                tsPopup.open = !tsPopup.open
            }
        }

        MenuSlot {
            id: tsPopup
            TailscaleMenu {
                anchorItem: tsModule
            }
        }

        IconLabel {
            id:       tsIcon
            icon:     TailscaleService.active ? Assets.tailscaleOn : Assets.tailscaleOff
            iconSize: 14

            // Ends at full opacity, not wherever the pulse was when the switch finished.
            SequentialAnimation on opacity {
                running: TailscaleService.transitioning
                loops:   Animation.Infinite
                onRunningChanged: if (!running) tsIcon.opacity = 1.0
                NumberAnimation { from: 1.0; to: 0.4; duration: 800; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 0.4; to: 1.0; duration: 800; easing.type: Easing.InOutQuad }
            }
        }
    }

    ModuleItem {
        id: netItem
        IconLabel {
            labelBold:  true
            icon:       root.netIcon
            iconColor:  root.netColor
            iconSize:   root.iconSize
            colorize:   true
            showText:   parent.hovered || BarState.peekMode
            text:       NetworkService.ssid
            textColor:  root.netColor
            textFont:   root.textFont
            textSize:   root.textSize
        }
    }

    ModuleItem {
        id: btItem
        onClicked: (button) => {
            if (button === Qt.LeftButton) {
                BluetoothService.togglePower()
            } else if (button === Qt.RightButton) {
                btPopup.open = !btPopup.open
            }
        }

        MenuSlot {
            id: btPopup
            BluetoothMenu {
                anchorItem: btItem
            }
        }

        IconLabel {
            labelBold: true
            icon:      BluetoothService.powered ? Assets.bluetooth : Assets.bluetoothOff
            iconColor: root.btColor
            iconSize:  root.iconSize
            colorize:  true
        }
    }

    // wayvnc: hidden until the module is hovered; stays out while someone's watching. Click opens the menu.
    ModuleItem {
        id: vncItem
        isHidden: !(moduleHover.hovered || VncService.clients.length > 0 || VncService.transitioning || BarState.peekMode || vncMenu.open)
        onClicked: vncMenu.open = !vncMenu.open

        MenuSlot {
            id: vncMenu
            VncMenu {
                anchorItem: vncItem
            }
        }

        IconLabel {
            icon:      Assets.vnc
            iconSize:  root.iconSize
            colorize:  true
            iconColor: !VncService.active ? Theme.subtext
                           : (VncService.clients.length > 0 ? ThemeState.accent : ThemeState.text)
        }
    }

    ModuleItem {
        id: usbModule
        isHidden: !(UsbService.storageDevices.length > 0 || BarState.peekMode || usbMenu.open)
        onClicked: usbMenu.open = !usbMenu.open

        MenuSlot {
            id: usbMenu
            UsbMenu {
                anchorItem: usbModule
            }
        }

        IconLabel {
            icon:       Assets.usb
            iconColor:  Theme.subtext
            iconSize:   root.iconSize
            colorize:   true
        }
    }
}
