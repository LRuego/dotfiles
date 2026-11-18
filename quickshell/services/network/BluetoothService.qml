// services/network/BluetoothService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

QtObject {
    id: root

    // --- CONFIG ---
    property bool debug: false

    // --- ADAPTER RESOLUTION ---
    readonly property var _adapters: Bluetooth.adapters.values
    readonly property var adapter: Bluetooth.defaultAdapter ?? (_adapters.length > 0 ? _adapters[0] : null)

    // --- STATE ---
    readonly property bool powered: adapter ? adapter.enabled : false
    readonly property bool discovering: adapter ? adapter.discovering : false

    readonly property var devices: adapter ? adapter.devices.values : []

    // Bonded devices persist via bluez's own pairing store — that's the "saved devices" list.
    readonly property var savedDevices: devices.filter(d => d.bonded)

    // Discovered but not paired yet — candidates for "connect a new device".
    readonly property var availableDevices: devices.filter(d => !d.bonded && d.name && d.name !== "")

    readonly property bool connected: {
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].connected) return true
        }
        return false
    }

    // --- ACTIONS ---
    function togglePower() {
        if (adapter) adapter.enabled = !adapter.enabled
    }

    function startDiscovery() {
        if (adapter && adapter.enabled) adapter.discovering = true
    }

    function stopDiscovery() {
        if (adapter) adapter.discovering = false
    }
}
