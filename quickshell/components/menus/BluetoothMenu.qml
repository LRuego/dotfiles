// components/menus/BluetoothMenu.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.core
import qs.components.base
import qs.services.network
import qs.services.ui

Menu {
    id: root

    menuWidth: 300
    padded:    false

    // Scanning is manual only — stop and forget results when the popup closes.
    property bool hasScanned: false

    onVisibleChanged: {
        if (!visible) {
            BluetoothService.stopDiscovery()
            scanTimeout.stop()
            root.hasScanned = false
        }
    }

    function scan() {
        BluetoothService.startDiscovery()
        root.hasScanned = true
        scanTimeout.restart()
    }

    // --- ICON MAPPING ---
    // bluez hints a freedesktop icon name (e.g. "audio-headset") — map it to our own icon set.
    function _deviceIcon(device) {
        let hint = (device && device.icon) ? device.icon : ""
        if (hint.indexOf("headset") !== -1 || hint.indexOf("headphone") !== -1)
            return Assets.headphones
        if (hint.indexOf("audio-card") !== -1 || hint.indexOf("speaker") !== -1)
            return Assets.speaker
        if (hint.indexOf("input-mouse") !== -1)
            return Assets.mouse
        if (hint.indexOf("input-keyboard") !== -1)
            return Assets.keyboard
        if (hint.indexOf("input-gaming") !== -1 || hint.indexOf("joystick") !== -1)
            return Assets.gamepad
        if (hint.indexOf("phone") !== -1)
            return Assets.smartphone
        if (hint.indexOf("computer") !== -1)
            return Assets.desktop
        return Assets.bluetooth
    }

    // A scan runs for a minute; Scan for Devices starts another.
    Timer {
        id:          scanTimeout
        interval:    60000
        onTriggered: BluetoothService.stopDiscovery()
    }

    // "Scanning" cycles 0-3 dots, like a device's "Connecting".
    property int scanDots: 0

    Timer {
        interval: 400
        repeat:   true
        running:  BluetoothService.discovering && root.visible
        onTriggered: root.scanDots = (root.scanDots + 1) % 4
    }

    // --- HEADER ---
    MenuHeader {
        icon:          !BluetoothService.powered
                           ? Assets.bluetoothOff
                           : (BluetoothService.connected ? Assets.bluetoothConnected : Assets.bluetooth)
        colorize:      true
        iconColor:     !BluetoothService.powered
                           ? Theme.subtext
                           : (BluetoothService.connected ? ThemeState.accent : ThemeState.text)
        iconClickable: true
        onIconClicked: BluetoothService.togglePower()

        title:    "Bluetooth"
        subtitle: !BluetoothService.powered ? "Off" : (BluetoothService.connected ? "Connected" : "On")
    }

    // --- DIVIDER ---
    Rectangle {
        width:  parent.width
        height: 1
        color:  ThemeState.border
    }

    // --- MY DEVICES SECTION ---
    // spacing:0 — MenuSectionLabel and the row list own their own breathing room.
    Column {
        width:   parent.width
        spacing: 0
        visible: BluetoothService.powered

        MenuSectionLabel {
            text: "My Devices"
        }

        Text {
            leftPadding:    12
            bottomPadding:  8
            visible:        BluetoothService.savedDevices.length === 0
            text:           "No saved devices"
            color:          Theme.subtext
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        MenuList {
            spacing:    0
            maxVisible: 5
            // Same device objects each update, so they're matched as-is and rows aren't recreated (stale hover).
            model:      ScriptModel { values: BluetoothService.savedDevices }

            delegate: MenuItem {
                id:    deviceItem
                width: ListView.view.width
                implicitHeight: 54
                radius: 0 // full-bleed row, no inset corners to round

                // Connected reads as "always hovered" — one less state for the eye to learn.
                active: modelData.connected

                // "Connecting" cycles 0-3 dots while the PC is still trying to connect.
                readonly property bool connecting: modelData.state === BluetoothDeviceState.Connecting
                property int dots: 0
                onConnectingChanged: dots = 0

                Timer {
                    interval: 400
                    repeat:   true
                    running:  deviceItem.connecting && root.visible
                    onTriggered: deviceItem.dots = (deviceItem.dots + 1) % 4
                }

                onClicked: (button) => {
                    if (button === Qt.LeftButton) {
                        if (modelData.connected) {
                            modelData.disconnect()
                            modelData.blocked = true // stops devices that aggressively self-reconnect
                        } else {
                            modelData.blocked = false
                            modelData.connect()
                        }
                    } else if (button === Qt.RightButton) {
                        // Always (re)shows at the cursor — close first so an open popup remaps cleanly.
                        let mx = deviceItem.mouseX
                        let my = deviceItem.mouseY
                        deviceMenu.open = false
                        Qt.callLater(() => {
                            deviceMenu.anchorX = mx
                            deviceMenu.anchorY = my
                            deviceMenu.open    = true
                        })
                    }
                }

                ContextMenu {
                    id:         deviceMenu
                    anchorItem: deviceItem
                    menuWidth:  170
                    model: [
                        { text: "Auto-Connect",  checked: modelData.trusted, closeOnClick: false,
                        action: () => modelData.trusted = !modelData.trusted },
                        { text: "Forget Device", destructive: true, action: () => modelData.forget() }
                    ]
                }

                RowLayout {
                    width:   parent.width
                    spacing: 10

                    IconLabel {
                        icon:      root._deviceIcon(modelData)
                        iconSize:  20
                        colorize:  true
                        iconColor: deviceItem.active ? ThemeState.accent : Theme.subtext
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            text:    modelData.name || modelData.deviceName
                            color:   deviceItem.active ? ThemeState.accent : ThemeState.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            elide:   Text.ElideRight
                            width:   parent.width
                        }

                        // Absolute positioning, not a joined string — keeps the bullet at a fixed x.
                        Item {
                            width:  parent.width
                            height: statusText.implicitHeight

                            Text {
                                id: statusText
                                anchors.left:           parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text:  deviceItem.active ? "Connected"
                                     : deviceItem.connecting ? "Connecting" + ".".repeat(deviceItem.dots)
                                     : "Not Connected"
                                color: deviceItem.active ? Theme.success
                                     : deviceItem.connecting ? ThemeState.accent : Theme.subtext
                                font.family: Theme.fontFamilyAlt
                                font.pixelSize: Theme.fontSizeSmall
                                elide: Text.ElideRight
                            }

                            Text {
                                id: statusBullet
                                visible:                  modelData.batteryAvailable
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter:   parent.verticalCenter
                                text:  "•"
                                color: ThemeState.border
                                font.family: Theme.fontFamilyAlt
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            Text {
                                visible:                 modelData.batteryAvailable
                                anchors.left:            statusBullet.right
                                anchors.leftMargin:      6
                                anchors.right:           parent.right
                                anchors.verticalCenter:  parent.verticalCenter
                                horizontalAlignment:     Text.AlignHCenter
                                text:  Math.round(modelData.battery * 100) + "%"
                                color: deviceItem.active ? Theme.success : Theme.subtext
                                font.family: Theme.fontFamilyAlt
                                font.pixelSize: Theme.fontSizeSmall
                                elide: Text.ElideRight
                            }
                        }
                    }

                }
            }
        }
    }

    // --- DIVIDER ---
    Rectangle {
        width:   parent.width
        height:  1
        color:   ThemeState.border
        visible: BluetoothService.powered
    }

    // --- AVAILABLE DEVICES SECTION ---
    // Always shown like "My Devices" — the footer indicates scan state.
    Column {
        width:   parent.width
        spacing: 0
        visible: BluetoothService.powered

        MenuSectionLabel {
            visible: root.hasScanned && BluetoothService.availableDevices.length > 0
            text:    "Available Devices"
        }

        MenuList {
            spacing:    0
            maxVisible: 5
            // Same device objects each update, so they're matched as-is and rows aren't recreated (stale hover).
            model:      ScriptModel { values: root.hasScanned ? BluetoothService.availableDevices : [] }

            delegate: MenuItem {
                width: ListView.view.width
                implicitHeight: 46
                hoverColor: ThemeState.hover
                radius: 0 // full-bleed row, no inset corners to round

                RowLayout {
                    width:   parent.width
                    spacing: 10

                    IconLabel {
                        icon:      root._deviceIcon(modelData)
                        iconSize:  20
                        colorize:  true
                        iconColor: Theme.subtext
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text:    modelData.name
                        color:   ThemeState.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide:   Text.ElideRight
                    }

                    Rectangle {
                        visible: !modelData.pairing
                        Layout.preferredWidth:  56
                        Layout.preferredHeight: 26
                        radius:  Theme.cornerRadius
                        color:   pairMouse.containsMouse ? ThemeState.hover : ThemeState.border

                        Text {
                            anchors.centerIn: parent
                            text:  "Pair"
                            color: ThemeState.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeTiny
                            font.bold: true
                        }

                        MouseArea {
                            id: pairMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape:  Qt.PointingHandCursor
                            onClicked:    modelData.pair()
                        }
                    }

                    Text {
                        visible: modelData.pairing
                        text:    "Pairing…"
                        color:   Theme.subtext
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeTiny
                    }
                }
            }
        }
    }

    // --- DIVIDER ---
    // Only when Available Devices has content — avoids a doubled-up line before the footer.
    Rectangle {
        width:   parent.width
        height:  1
        color:   ThemeState.border
        visible: BluetoothService.powered && root.hasScanned && BluetoothService.availableDevices.length > 0
    }

    // --- FOOTER ---
    // Always the true last element — the only thing that needs bottom-corner rounding.
    MenuFooter {
        visible: BluetoothService.powered
        // Live scan state (stops after a minute), not "has scanned ever".
        label:   BluetoothService.discovering ? "Scanning" + ".".repeat(root.scanDots) : "Scan for Devices"
        onActivated: root.scan()
    }
}
