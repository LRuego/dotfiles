// services/ui/BarState.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.services.system

Item {
    id: root

    // --- MODE ---
    // Peek (hold Alt) sits on top of gaming, so releasing it lands back in whatever gamemode says.
    property bool peeking: false

    readonly property string mode: peeking ? "peek" : (GamemodeService.isActive ? "gaming" : "normal")

    // --- DERIVED STATE ---
    readonly property bool peekMode:   mode === "peek"
    readonly property bool gamingMode: mode === "gaming"

    // --- ACTIONS ---
    function setPeekMode(active) {
        root.peeking = active
    }
}
