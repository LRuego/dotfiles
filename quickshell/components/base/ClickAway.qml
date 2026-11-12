// components/base/ClickAway.qml
import QtQuick
import qs.services.input
import qs.services.ui

// Closes its owner on a mouse press outside it, without grabbing the pointer: the rest of the desktop keeps
// hovering and clicking normally, and that click still lands where it was aimed. Hovering away never closes.
Item {
    id: root

    property bool   active: false
    // Identifies the owner for FocusService.justClickedAway()
    property string key:    ""
    // Anything with a `hovered` property that counts as inside (the owner's HoverHandler, an open context menu)
    property var    inside: []

    signal clickedAway()

    // True right after a click-away, so a press on the owner's own button doesn't reopen it on release.
    function justClosed() {
        return FocusService.justClickedAway(root.key)
    }

    property bool _watching: false

    function _watch(on) {
        if (on === root._watching) return
        root._watching = on
        InputService.watchPointer(on)
    }

    onActiveChanged:         _watch(active)
    Component.onCompleted:   _watch(active)
    Component.onDestruction: _watch(false)

    Connections {
        target:  InputService
        enabled: root._watching
        function onPointerPressed() {
            for (let h of root.inside) if (h && h.hovered) return
            FocusService.markClickAway(root.key)
            root.clickedAway()
        }
    }
}
