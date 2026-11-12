// services/ui/FocusService.qml
pragma Singleton
import QtQuick
import Quickshell

Item {
    id: root

    // Only one ContextMenu should ever be open at a time, app-wide.
    property var openContextMenu: null

    function requestContextMenuOpen(menu) {
        if (openContextMenu && openContextMenu !== menu) openContextMenu.open = false
        openContextMenu = menu
    }

    function clearContextMenu(menu) {
        if (openContextMenu === menu) openContextMenu = null
    }

    // Same for bar menus.
    property var openMenu: null

    function requestMenuOpen(menu) {
        if (openMenu && openMenu !== menu) openMenu.open = false
        openMenu = menu
    }

    function clearMenu(menu) {
        if (openMenu === menu) openMenu = null
    }

    // --- CLICK-AWAY MEMORY ---
    // When a click outside closes something (see ClickAway), the press may have been on that thing's own toggle
    // button, whose click then fires on release. Owners ask justClickedAway() before reopening.
    property var _clickAwayAt: ({})

    function markClickAway(key) {
        root._clickAwayAt[key] = Date.now()
    }

    function justClickedAway(key) {
        return Date.now() - (root._clickAwayAt[key] ?? 0) < 400
    }
}
