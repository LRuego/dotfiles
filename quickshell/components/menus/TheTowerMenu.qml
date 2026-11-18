// components/menus/TheTowerMenu.qml
import QtQuick
import Quickshell
import qs.core
import qs.components.base
import qs.services.input
import qs.services.system
import qs.services.ui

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
            TheTowerService.refresh()
        }
        root._syncLog()
    }
    onPageChanged: root._syncLog()

    // A script's log is followed only while its page shows, and this menu owns it then.
    // Reads `page` itself: in onPageChanged the scriptPage binding still holds the previous page's value.
    function _syncLog() {
        let script = root.page === "run" || root.page === "gem"
        TheTowerService.requestLog(root, root.open && script ? root.page : "")
    }

    Component.onDestruction: TheTowerService.requestLog(root, "")

    // counters: what each script counts (page stats rows and the main-menu row); names match TheTowerService.counterNames.
    readonly property var scripts: [
        // iconScale evens out how heavy each icon looks (the gem's outline reads bigger than the auto-restart arc).
        { key: "run", name: "Auto-Run", part: TheTowerService.run, icon: Assets.towerAutoRestart, iconScale: 1.0,
          about: "Clicks retry when a run ends",
          counters: [{ name: "triggers", label: "Triggers" }] },
        { key: "gem", name: "Auto-Gem", part: TheTowerService.gem, icon: Assets.towerGem, iconScale: 0.9,
          about: "Taps Bob and Ad Claim gems",
          // Bob = the orbiting gem box (YOLO), Ad Claim = the static gem button.
          counters: [{ name: "gems", label: "Bob" }, { name: "rewards", label: "Ad Claim" }] }
    ]

    readonly property var  current:      root.scripts.find(s => s.key === root.page) ?? root.scripts[0]
    readonly property bool waydroidOpen: TheTowerService.waydroidAddress !== ""

    // "Bob 2  |  Ad Claim 1" for one scope (today / lifetime).
    function countsLine(s, scope) {
        return s.counters.map(c => `${c.label} ${TheTowerService.count(s.part, scope, c.name)}`).join("  |  ")
    }

    // Row detail: never repeats the badge.
    function detail(s) {
        let p = s.part
        if (p.error) return p.error
        if (p.state === "busy") return p.detail || "Working" // includes a manual run while off
        if (p.enabled && p.state !== "idle") return p.detail || "Working"
        if (p.enabled) return `Today: ${root.countsLine(s, "today")}`
        if (!TheTowerService.daemonActive) return "Service stopped"
        let anyToday = s.counters.some(c => TheTowerService.count(p, "today", c.name) > 0)
        return anyToday ? `Today: ${root.countsLine(s, "today")}` : s.about
    }

    function badge(p) {
        if (InputService.shiftHeld) return { text: "›",       color: Theme.subtext }
        if (p.error)               return { text: "Error",   color: Theme.urgent }
        if (p.state === "waiting") return { text: "Waiting", color: Theme.warning }
        return { text: "", color: Theme.subtext }   // on/off is shown by the icon colour
    }

    // Subtitle is state only; the counts live in the stats row under the header.
    function pageSubtitle(s) {
        let p = s.part
        if (p.error) return `Error: ${p.error}`
        if (p.state === "busy" || p.state === "waiting") return p.detail || "Working"
        if (!p.enabled) return "Inactive"
        let started = p.counts?.sessionStarted ? Qt.formatDateTime(new Date(p.counts.sessionStarted * 1000), "MMM d, h:mm AP") : "?"
        return `Started ${started}`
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
