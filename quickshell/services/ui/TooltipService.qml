// services/ui/TooltipService.qml
pragma Singleton
import QtQuick
import Quickshell

// The shared tooltip's state; components call show/hide, the one ToolTip window in shell.qml draws it.
Singleton {
    id: root

    property var    anchorItem: null
    property string text:       ""
    property bool   shown:      false
    property int    delay:      500

    function show(item, content) {
        if (root.shown && root.anchorItem === item && root.text === content) return
        root.anchorItem = item
        root.text       = content
        delayTimer.restart()
    }

    // hide(null) hides whatever shows; hide(item) only that item's tooltip.
    function hide(item) {
        if (item === null || item === undefined || root.anchorItem === item) {
            delayTimer.stop()
            root.shown = false
        }
    }

    Timer {
        id:          delayTimer
        interval:    root.delay
        onTriggered: root.shown = true
    }
}
