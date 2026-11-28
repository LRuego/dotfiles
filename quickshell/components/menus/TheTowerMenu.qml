// components/menus/TheTowerMenu.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.base
import qs.services.input
import qs.services.ui
import qs.services.tower
import "../../lib/towerScripts.js" as TowerScripts

// Page state and the row wording the pages share; each page is its own file, built only while it shows.
Menu {
    id: root

    // One fixed width (the old Tower menu's) for every page, so switching pages doesn't resize the menu.
    menuWidth: 450
    padded:    false

    // "main" | "layout" | "run" | "gem"; always reopens on main.
    property string page: "main"
    readonly property bool scriptPage: root.page === "run" || root.page === "gem"

    onOpenChanged: {
        if (!open) TooltipService.hide(null)
        else {
            root.page = "main"
            TowerService.refresh()
        }
        root._syncLog()
    }
    onPageChanged: root._syncLog()

    // A script's log is followed only while its page shows, and this menu owns it then.
    // Reads `page` itself: in onPageChanged the scriptPage binding still holds the previous page's value.
    function _syncLog() {
        let script = root.page === "run" || root.page === "gem"
        TowerService.requestLog(root, root.open && script ? root.page : "")
    }

    Component.onDestruction: TowerService.requestLog(root, "")

    // counters: what each script counts (page stats rows and the main-menu row); names match TowerService.counterNames.
    readonly property var scripts: [
        // iconScale evens out how heavy each icon looks (the gem's outline reads bigger than the auto-restart arc).
        { key: "run", name: "Auto-Run", part: TowerService.run, icon: Assets.towerAutoRestart, iconScale: 1.0,
          about: "Clicks retry when a run ends",
          counters: [{ name: "triggers", label: "Triggers" }] },
        { key: "gem", name: "Auto-Gem", part: TowerService.gem, icon: Assets.towerGem, iconScale: 0.9,
          about: "Taps Bob and Ad Claim gems",
          // Bob = the orbiting gem box (YOLO), Ad Claim = the static gem button.
          counters: [{ name: "gems", label: "Bob" }, { name: "rewards", label: "Ad Claim" }] }
    ]

    readonly property var  current:      root.scripts.find(s => s.key === root.page) ?? root.scripts[0]
    readonly property bool waydroidOpen: TowerService.waydroidAddress !== ""

    // The wording is shared with the dock's menu (lib/towerScripts.js).
    function countsLine(s, scope) { return TowerScripts.countsLine(s, scope) }
    function detail(s)            { return TowerScripts.detail(s, TowerService.daemonActive) }
    function pageSubtitle(s)      { return TowerScripts.subtitle(s.part) }

    function badge(p) {
        let b = TowerScripts.badge(p, InputService.shiftHeld)
        return { text: b.text, color: b.kind === "error" ? Theme.urgent : b.kind === "warning" ? Theme.warning : Theme.subtext }
    }

    // --- PAGES ---
    Loader {
        width:   parent.width
        active:  root.page === "main"
        visible: active
        sourceComponent: Component { TowerMainPage { menu: root } }
    }

    Loader {
        width:   parent.width
        active:  root.page === "layout"
        visible: active
        sourceComponent: Component { TowerLayoutPage { menu: root } }
    }

    Loader {
        width:   parent.width
        active:  root.scriptPage
        visible: active
        sourceComponent: Component { TowerScriptPage { menu: root } }
    }
}
