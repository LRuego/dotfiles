// components/base/MenuSlot.qml
import QtQuick
import Quickshell

// Builds its menu on the first open and keeps it afterwards, so a menu never opened on a monitor costs nothing.
// `open` mirrors the menu's own both ways: callers read and toggle the slot exactly like the menu.
LazyLoader {
    id: root

    property bool open: false

    onOpenChanged: {
        if (open) root.active = true
        if (root.item && root.item.open !== open) root.item.open = open
    }

    onItemChanged: {
        let menu = root.item
        if (!menu) return
        menu.open = root.open
        menu.openChanged.connect(() => { if (root.open !== menu.open) root.open = menu.open })
    }
}
