// services/tower/TowerDockService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.input
import qs.services.system

// The Tower's layout and its dock. Waydroid floats at the game's size against one side of its workspace (hyprland.lua's
// tower_layout places it and widens that side's gap to hold it), the dock (a floating Quickshell window) beside it at
// the screen edge, and the tiles (Rend's group) fill the rest. The game is never a tile: Android's screen follows
// Waydroid's window, so tiling would resize the game. Dragged across the middle of its monitor, the room switches
// sides at once, so Rend moves out of the way and the game drops into the empty slot; then it snaps to its spot. While
// it's dragged the dock is parked on a hidden special workspace, and it slides back out from behind the game after.
// A dock dragged away snaps back.
Item {
    id: root

    readonly property bool   enabled:   UserConfig.towerDock
    readonly property int    dockWidth: UserConfig.towerDockWidth
    readonly property string title:     "Tower Dock" // hyprland.lua's tower-dock rule matches this title
    readonly property string tileTag:   "tower-tile"  // hyprland.lua's tower-tile rule: Waydroid's border transparent
    readonly property string groupTag:  "tower-group" // hyprland.lua's tower-group rule: no tab bar, border or shadow
    readonly property string parking:   "special:towerdock" // the tower-dock rule opens it there

    // The dock window exists only while Waydroid does.
    readonly property bool wanted: root.enabled && TowerService.waydroidAddress !== ""

    readonly property var dock:     TowerService.clients.find(c => c.mapped && c["class"] === "org.quickshell" && c.title === root.title) ?? null
    readonly property var waydroid: TowerService.client(TowerService.waydroidAddress)
    readonly property var rend:     TowerService.client(TowerService.rendAddress) // its group's members share its rect

    // The dock sits at its spot and shows (TowerDock and TowerFrame animate on this).
    property bool   shown: false
    // The side the dock is on, or goes to: "left", "right" or "".
    property string side:  ""

    // { linked, workspace, monitor (name), dockLeft, focused, dock, game, group } while the dock is beside the game.
    // dock, game: { x, y, w, h } (global, window content); group: the same for Rend's group on the game's other side,
    // or null when it isn't there.
    readonly property var link: root._link(root.dock, root.waydroid, root.rend, root.shown)

    function _rect(c) {
        return { x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] }
    }

    function _link(r, w, g, shown) {
        if (!shown || !r || !w || r.fullscreen || w.fullscreen) return { linked: false }
        if (r.workspace.id !== w.workspace.id) return { linked: false }
        if (Math.abs(r.at[1] - w.at[1]) > 2 || Math.abs(r.size[1] - w.size[1]) > 2) return { linked: false }
        let dockLeft = r.at[0] < w.at[0]
        let left = dockLeft ? r : w, right = dockLeft ? w : r
        let gap = right.at[0] - (left.at[0] + left.size[0])
        if (gap < 0 || gap > 24) return { linked: false }
        let mon = Hyprland.monitors.values.find(m => m.id === w.monitor)
        let group = root._groupBeside(w, g, dockLeft)
        let members = group ? g.grouped.map(a => TowerService.client(a)).filter(c => c) : []
        return {
            linked:    true,
            workspace: w.workspace.id,
            monitor:   mon ? mon.name : "",
            dockLeft:  dockLeft,
            focused:   [r, w].concat(members).some(c => c.focusHistoryID === 0),
            dock:      root._rect(r),
            game:      root._rect(w),
            group:     group
        }
    }

    // Rend's group when it's the tile on the game's other side (away from the dock), else null. Loose on y: the tab bar
    // shifts it until the tower-group tag takes the decorations off.
    function _groupBeside(w, g, dockLeft) {
        if (!g || g.floating || g.fullscreen || g.workspace.id !== w.workspace.id) return null
        if (Math.abs(g.at[1] - w.at[1]) > 24 || Math.abs(g.at[1] + g.size[1] - w.at[1] - w.size[1]) > 24) return null
        let gap = dockLeft ? g.at[0] - (w.at[0] + w.size[0]) : w.at[0] - (g.at[0] + g.size[0])
        return gap >= 0 && gap <= 24 ? root._rect(g) : null
    }

    // --- TAGS ---
    // Waydroid wears tower-tile (transparent border) while the frame is around it. Rend's group wears tower-group (no
    // tab bar, border or shadow) whenever it shares the game's workspace with the dock switched on, so it doesn't jump
    // while the game is dragged. SUPER + TAB still switches the group.
    property string _tileTagged:  ""
    property var    _groupTagged: []

    onLinkChanged: {
        let address = root.link.linked === true ? root.waydroid.address : ""
        if (address === root._tileTagged) return
        if (root._tileTagged !== "") root._tagWindow(root._tileTagged, root.tileTag, false)
        if (address !== "") root._tagWindow(address, root.tileTag, true)
        root._tileTagged = address
    }

    function _syncGroupTags() {
        let w = root.waydroid, g = root.rend
        let want = root.enabled && w && g && g.workspace.id === w.workspace.id
            ? (g.grouped.length > 0 ? g.grouped : [g.address]) : []
        for (let a of root._groupTagged) if (!want.includes(a)) root._tagWindow(a, root.groupTag, false)
        for (let a of want) if (!root._groupTagged.includes(a)) root._tagWindow(a, root.groupTag, true)
        root._groupTagged = want.slice()
    }

    function _tagWindow(address, tag, on) {
        HyprlandService.dispatch(`hl.dsp.window.tag({ window = ${root._win(address)}, tag = ${HyprlandService.luaString((on ? "+" : "-") + tag)} })`)
    }

    function _win(address) {
        return HyprlandService.luaString("address:" + address)
    }

    Component.onDestruction: {
        if (root._tileTagged !== "") root._tagWindow(root._tileTagged, root.tileTag, false)
        for (let a of root._groupTagged) root._tagWindow(a, root.groupTag, false)
        if (root._watchingDrops) InputService.watchPointer(false)
    }

    // --- FOLLOWING ---
    // Geometry changes without an event (drags, the tiles moving), so poll: every second while Waydroid is open, fast
    // while SUPER is held (a drag may be on) or a move is still settling.
    property bool _settling: false

    Timer {
        interval: root._settling ? 60 : InputService.superHeld ? 120 : 1000
        repeat:   true
        running:  root.waydroid !== null
        onTriggered: TowerService.refreshClients()
    }

    Connections {
        target: TowerService
        function onClientsChanged() {
            root._syncGroupTags()
            root._evaluate()
        }
    }

    // The drop: the mouse button coming up ends a SUPER-drag (SUPER may still be held), so the game and the dock go to
    // their spots at once, no waiting for it to hold still; the side already follows the drag. SUPER coming up first
    // does the same. The mouse is only watched while SUPER is held and Waydroid is open.
    readonly property bool _watchDrops: InputService.superHeld && root.waydroid !== null
    property bool _watchingDrops: false

    on_WatchDropsChanged: {
        if (root._watchDrops === root._watchingDrops) return
        root._watchingDrops = root._watchDrops
        InputService.watchPointer(root._watchDrops)
    }
    function _drop() {
        if (root._placedAt === "dragging" && root.waydroid) root._place(root.waydroid)
        TowerService.refreshClients()
    }

    Connections {
        target: InputService
        function onSuperHeldChanged() { if (!InputService.superHeld) root._drop() }
        function onPointerReleased() { if (InputService.superHeld) root._drop() }
    }

    onEnabledChanged: {
        root._syncGroupTags()
        root._layoutKey = ""
        root._evaluate()
    }

    // Where the game and its dock sit and when they last moved, so a drag or a move is only acted on once it holds still.
    property string _lastSig: ""

    function _signature(w) {
        if (!w) return ""
        let r = root.dock
        return `${w.workspace.id}|${w.fullscreen}|${w.at}|${w.size}|${r?.workspace.name}|${r?.at}|${r?.size}`
    }

    // Other tiles on the game's workspace (not the dock).
    function _tilesBeside(w) {
        return TowerService.clients.filter(c => c.mapped && !c.floating && c.workspace.id === w.workspace.id
            && c.address !== w.address && c.title !== root.title)
    }

    function _monitor(w) {
        return Hyprland.monitors.values.find(m => m.id === w.monitor) ?? null
    }

    // The half of its monitor the game is over: where a drop puts it.
    function _half(w) {
        let mon = root._monitor(w)
        return mon && w.at[0] + w.size[0] / 2 >= mon.x + mon.width / 2 ? "right" : "left"
    }

    // The dock's rect for a side, and whether it fits there (on the monitor, over no tile).
    function _spot(w, side) {
        // Right against the game: the dock covers the whole strip the room makes (its own border space included), so
        // its content is centered in what you see.
        let x = side === "right" ? w.at[0] + w.size[0] : w.at[0] - root.dockWidth
        let mon = root._monitor(w)
        let fits = !!mon && x >= mon.x && x + root.dockWidth <= mon.x + mon.width
            && !root._tilesBeside(w).some(c => c.at[0] < x + root.dockWidth && c.at[0] + c.size[0] > x)
        return { workspace: w.workspace.id, x: x, y: w.at[1], h: w.size[1], fits: fits }
    }

    // The game's geometry once it was put at its spot ("" until then): moved away from it, it's put back.
    property string _placedAt: ""
    property bool   _placing:  false

    function _evaluate() {
        let r = root.dock, w = root.waydroid
        let sig = root._signature(w)
        let still = sig === root._lastSig
        root._lastSig = sig
        if (!w) {
            root.shown = false
            root._placedAt = ""
            root._layout(null, "", null)
            return
        }
        // A dock made a tile (toggled by hand) would take a tile's place: float it again at once.
        if (r && !r.floating) HyprlandService.dispatch(`hl.dsp.window.float({ window = ${root._win(r.address)}, action = "enable" })`)
        if (w.fullscreen) return root._park()
        if (root.side === "") root.side = root._half(w) // e.g. after a Quickshell reload: keep the side it's on
        let geometry = `${w.workspace.id}|${w.at}|${w.size}`
        // Dragging (SUPER held and the game off its spot): the dock goes, and the room follows the half of the screen the
        // game is over, so the tiles (Rend) move out of its way live and it drops into an empty slot.
        if (InputService.superHeld && root._placedAt !== "" && geometry !== root._placedAt) {
            root._park()
            root._placedAt = "dragging"
            root.side = root._half(w)
            root._layout(w.workspace.id, root.side, null)
            root._settling = true
            return
        }
        if (InputService.superHeld || !still) {
            root._settling = true
            return
        }
        // Held still: the game goes to its spot (hyprland.lua's tower_layout places it; nothing moves if it's there).
        if (root._placing) {
            root._placing  = false
            root._placedAt = geometry
        } else if (geometry !== root._placedAt || root._layoutKey !== root._key(w.workspace.id, root.side)) {
            root._place(w)
            return
        }
        if (!r) {
            root._settling = false
            return
        }
        let s = root._spot(w, root.side)
        if (!s.fits) {
            root._settling = false
            return root._park()
        }
        let at = r.workspace.id === s.workspace && Math.abs(r.at[0] - s.x) <= 1 && Math.abs(r.at[1] - s.y) <= 1
            && Math.abs(r.size[0] - root.dockWidth) <= 1 && Math.abs(r.size[1] - s.h) <= 1
        if (!at) {
            root._moveDock(r, s)
            root._settling = true
            return
        }
        root._settling = false
        root.shown = true
    }

    // The game to its spot and the dock beside it, in one go (tower_layout), so both land together.
    function _place(w) {
        let r = root.enabled ? root.dock : null
        root._layout(w.workspace.id, root.side, w.address, r ? r.address : null)
        root._placing  = true
        root._settling = true
    }

    // The dock alone to its spot (a dock dragged away): onto the game's workspace (it may come from the parking one),
    // sized to the game, then placed. Hyprland animates the move.
    function _moveDock(r, s) {
        let win = root._win(r.address)
        HyprlandService.dispatch(`function()
            ${r.workspace.id !== s.workspace ? `hl.dispatch(hl.dsp.window.move({ window = ${win}, workspace = ${HyprlandService.luaString(String(s.workspace))}, follow = false }))` : ""}
            hl.dispatch(hl.dsp.window.resize({ window = ${win}, x = ${root.dockWidth}, y = ${s.h} }))
            hl.dispatch(hl.dsp.window.move({ window = ${win}, x = ${s.x}, y = ${s.y} }))
        end`)
    }

    function _park() {
        root.shown = false
        let r = root.dock
        if (r && r.workspace.name !== root.parking)
            HyprlandService.dispatch(`hl.dsp.window.move({ window = ${root._win(r.address)}, workspace = ${HyprlandService.luaString(root.parking)}, follow = false })`)
    }

    // --- LAYOUT (hyprland.lua's tower_layout) ---
    // The room on the game's side holds the dock (when it's on) and the game; address: also put Waydroid at its spot,
    // dockAddress: and the dock beside it.
    property string _layoutKey: "" // the room last asked for

    function _key(workspace, side) {
        return `${workspace}|${side}|${root.enabled ? root.dockWidth : 0}|${TowerService.waydroidWidth}`
    }

    function _layout(workspace, side, address, dockAddress) {
        let key = workspace === null ? "" : root._key(workspace, side)
        if (!address && key === root._layoutKey) return
        root._layoutKey = key
        let ws   = workspace === null ? "nil" : Number(workspace)
        let dock = root.enabled ? root.dockWidth : 0
        let win  = address ? HyprlandService.luaString(address) : "nil"
        let bar  = dockAddress ? HyprlandService.luaString(dockAddress) : "nil"
        HyprlandService.dispatch(`function() tower_layout(${ws}, ${HyprlandService.luaString(side)}, ${dock}, ${TowerService.waydroidWidth}, ${win}, ${bar}) end`)
    }

    // --- SCREENSHOT ---
    // The game's area of the screen (Waydroid's window, no border) into the image editor (`qs ipc call editor open`;
    // annotate, copy, or save to ~/Pictures/Screenshots). A desktop grab, so nothing touches Android. The grab is a
    // temp file in the runtime folder; the editor removes it when it closes.
    // withDock: the dock and the game together (the box around both, the seam between them included) while they're
    // linked; just the game otherwise. delay (s): wait first, e.g. for the dock's menu over the game to close.
    function screenshotGame(withDock, delay) {
        let w = root.waydroid
        if (!w) return
        let r = root._rect(w)
        if (withDock && root.link.linked === true) {
            let d = root.link.dock, g = root.link.game
            let x0 = Math.min(d.x, g.x), y0 = Math.min(d.y, g.y)
            r = { x: x0, y: y0, w: Math.max(d.x + d.w, g.x + g.w) - x0, h: Math.max(d.y + d.h, g.y + g.h) - y0 }
        }
        Quickshell.execDetached(["bash", "-c",
            'sleep "$3"; mkdir -p "$2" && f="$2/tower-$(date +%Y%m%d-%H%M%S).png" && grim -g "$1" "$f" && qs ipc call editor open "$f"',
            "bash", `${r.x},${r.y} ${r.w}x${r.h}`, Paths.runtime + "/editor", String(delay ?? 0)])
    }

    // `qs ipc call towerdock place`: ask for the room again and put the game and the dock back at their spots.
    // `qs ipc call towerdock status`: where it stands.
    IpcHandler {
        target: "towerdock"

        function place(): void {
            root._layoutKey = ""
            root._placedAt  = ""
            root._lastSig   = ""
            root._park()
            TowerService.refreshClients()
        }

        function status(): string {
            let r = root.dock
            return JSON.stringify({ enabled: root.enabled, dock: r?.address ?? null, workspace: r?.workspace.name ?? null,
                                    side: root.side, shown: root.shown, linked: root.link.linked === true,
                                    layout: root._layoutKey, placed: root._placedAt, settling: root._settling })
        }
    }
}
