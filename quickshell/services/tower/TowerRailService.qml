// services/tower/TowerRailService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.services.input
import qs.services.system

// The Tower rail: a floating Quickshell window beside Waydroid, on the game's screen-edge side (game on the left edge
// → rail on its left, right edge → right). Never a tile: Android's screen follows Waydroid's window, so nothing here
// may split it. Room for the rail comes from hyprland.lua (tower_rail_room: a wider outer gap on that side).
// While the game is dragged the rail is parked on a hidden special workspace; once the game is dropped at an edge it
// comes back on that side (TowerRail slides it out from behind the game). A rail dragged away snaps back.
Item {
    id: root

    readonly property bool   enabled:   UserConfig.towerRail
    readonly property int    railWidth: UserConfig.towerRailWidth
    readonly property string title:     "Tower Rail" // hyprland.lua's tower-rail rule matches this title
    readonly property string tag:       "towertile"
    readonly property string parking:   "special:towerrail" // the tower-rail rule opens it there

    // The rail window exists only while Waydroid does.
    readonly property bool wanted: root.enabled && TowerService.waydroidAddress !== ""

    readonly property var rail:     TowerService.clients.find(c => c.mapped && c["class"] === "org.quickshell" && c.title === root.title) ?? null
    readonly property var waydroid: TowerService.client(TowerService.waydroidAddress)

    // The rail sits at its spot and shows (TowerRail and TowerFrame animate on this).
    property bool   shown: false
    // The side the rail is on, or goes to: "left", "right" or "".
    property string side:  ""

    // { linked, workspace, monitor (name), x, y, w, h (global, both windows), game: {x, w}, railLeft, focused }
    readonly property var link: root._link(root.rail, root.waydroid, root.shown)

    function _link(r, w, shown) {
        if (!shown || !r || !w || w.floating || r.fullscreen || w.fullscreen) return { linked: false }
        if (r.workspace.id !== w.workspace.id) return { linked: false }
        if (Math.abs(r.at[1] - w.at[1]) > 2 || Math.abs(r.size[1] - w.size[1]) > 2) return { linked: false }
        let railLeft = r.at[0] < w.at[0]
        let left = railLeft ? r : w, right = railLeft ? w : r
        let gap = right.at[0] - (left.at[0] + left.size[0])
        if (gap < 0 || gap > 24) return { linked: false }
        let mon = Hyprland.monitors.values.find(m => m.id === w.monitor)
        return {
            linked:    true,
            workspace: w.workspace.id,
            monitor:   mon ? mon.name : "",
            x: left.at[0], y: w.at[1], w: right.at[0] + right.size[0] - left.at[0], h: w.size[1],
            game:      { x: w.at[0], w: w.size[0] },
            railLeft:  railLeft,
            focused:   r.focusHistoryID === 0 || w.focusHistoryID === 0
        }
    }

    // --- THE TAG (no border of Waydroid's own while the frame is around both) ---
    property string _tagged: ""

    onLinkChanged: {
        let address = root.link.linked === true ? root.waydroid.address : ""
        if (address === root._tagged) return
        if (root._tagged !== "") root._tagWindow(root._tagged, false)
        if (address !== "") root._tagWindow(address, true)
        root._tagged = address
    }

    function _tagWindow(address, on) {
        HyprlandService.dispatch(`hl.dsp.window.tag({ window = ${root._win(address)}, tag = ${HyprlandService.luaString((on ? "+" : "-") + root.tag)} })`)
    }

    function _win(address) {
        return HyprlandService.luaString("address:" + address)
    }

    Component.onDestruction: {
        if (root._tagged !== "") root._tagWindow(root._tagged, false)
    }

    // --- FOLLOWING THE WINDOWS ---
    // Geometry changes without an event (resizes, retiling, drags), so poll: every second while the rail is up, and
    // fast while SUPER is held (a drag may be on) or a move is still settling.
    property bool _settling: false

    Timer {
        interval: InputService.superHeld || root._settling ? 120 : 1000
        repeat:   true
        running:  root.rail !== null && !TowerService.launching
        onTriggered: TowerService.refreshClients()
    }

    Connections {
        target: TowerService
        function onClientsChanged() { root._evaluate() }
        function onSequenceDone() { root._evaluate() }
    }

    Connections {
        target: InputService
        function onSuperHeldChanged() { if (!InputService.superHeld) TowerService.refreshClients() }
    }

    onWantedChanged: if (!root.wanted) root._requestRoom(null, "")

    // Everything that decides where the game sits, so a drop or a retile is only acted on once it holds still.
    property string _lastSig: ""

    function _signature(w) {
        if (!w) return ""
        let tiles = root._tilesBeside(w).map(c => `${c.at}/${c.size}`).join(";")
        let r = root.rail
        return `${w.workspace.id}|${w.floating}|${w.fullscreen}|${w.at}|${w.size}|${r?.workspace.name}|${r?.at}|${r?.floating}|${tiles}`
    }

    // Other tiles on the game's workspace (not in a group with it, not the rail).
    function _tilesBeside(w) {
        return TowerService.clients.filter(c => c.mapped && !c.floating && c.workspace.id === w.workspace.id
            && c.address !== w.address && !w.grouped.includes(c.address) && c.title !== root.title)
    }

    // The game's screen-edge side when it's a full column at an edge: "left", "right", or "" (stacked, in the middle,
    // alone).
    function _edgeSide(w) {
        let tiles = root._tilesBeside(w)
        if (tiles.length === 0) return ""
        let x0 = w.at[0], x1 = w.at[0] + w.size[0]
        if (tiles.some(c => c.at[0] < x1 && c.at[0] + c.size[0] > x0)) return ""
        let leftOf  = tiles.some(c => c.at[0] + c.size[0] <= x0)
        let rightOf = tiles.some(c => c.at[0] >= x1)
        if (leftOf && rightOf) return ""
        return leftOf ? "right" : "left"
    }

    // The rail's rect for a side, and whether it fits there (on the monitor, over no tile).
    function _spot(w, side) {
        // Right against the game: the rail covers the whole strip the room makes (its own border space included), so
        // its content is centred in what you see.
        let x = side === "right" ? w.at[0] + w.size[0] : w.at[0] - root.railWidth
        let mon = Hyprland.monitors.values.find(m => m.id === w.monitor)
        let fits = !!mon && x >= mon.x && x + root.railWidth <= mon.x + mon.width
            && !root._tilesBeside(w).some(c => c.at[0] < x + root.railWidth && c.at[0] + c.size[0] > x)
        return { workspace: w.workspace.id, x: x, y: w.at[1], h: w.size[1], fits: fits }
    }

    function _evaluate() {
        let r = root.rail, w = root.waydroid
        let sig = root._signature(w)
        let still = sig === root._lastSig
        root._lastSig = sig
        if (!r) {
            root.shown = false
            return
        }
        // A rail made a tile (toggled by hand) would split Waydroid's: float it again at once.
        if (!r.floating) HyprlandService.dispatch(`hl.dsp.window.float({ window = ${root._win(r.address)}, action = "enable" })`)
        if (!w || TowerService.launching) return root._park()
        if (w.floating) {
            // Picked up: the rail goes, and the room moves to the side the game is heading for, so the drop lands
            // with it (no second resize). The game only floats while dragged (hyprland.lua never floats it).
            root._park()
            let mon = Hyprland.monitors.values.find(m => m.id === w.monitor)
            if (InputService.superHeld && mon) root._requestRoom(w.workspace.id, w.at[0] + w.size[0] / 2 < mon.x + mon.width / 2 ? "left" : "right")
            root._settling = true
            return
        }
        if (w.fullscreen) return root._park()
        // Something is being dragged or is still moving: act once it holds still.
        if (InputService.superHeld || !still) {
            root._settling = true
            return
        }
        let side = root._edgeSide(w)
        root._requestRoom(w.workspace.id, side)
        if (side === "") {
            root._settling = false
            return root._park()
        }
        if (side !== root.side) root._park()
        root.side = side
        let s = root._spot(w, side)
        // The room isn't there yet, or the width fix after it is still running. A drop ends with no Hyprland event, so
        // nothing else would run that fix: ask again (hyprland.lua fixes the locked widths on every ask).
        if (!s.fits || Math.abs(w.size[0] - TowerService.waydroidWidth) > 2) {
            if (Date.now() - root._askedAt > 1000) root._requestRoom(w.workspace.id, side, true)
            root._settling = true
            return
        }
        let at = r.workspace.id === s.workspace && Math.abs(r.at[0] - s.x) <= 1 && Math.abs(r.at[1] - s.y) <= 1
            && Math.abs(r.size[0] - root.railWidth) <= 1 && Math.abs(r.size[1] - s.h) <= 1
        if (!at) {
            root._moveRail(r, s)
            root._settling = true
            return
        }
        root._settling = false
        root.shown = true
    }

    // To the spot: onto the game's workspace (it may come from the parking one), sized to the game, then placed.
    // A rail dragged away comes back the same way, and Hyprland animates the move.
    function _moveRail(r, s) {
        let win = root._win(r.address)
        HyprlandService.dispatch(`function()
            ${r.workspace.id !== s.workspace ? `hl.dispatch(hl.dsp.window.move({ window = ${win}, workspace = ${HyprlandService.luaString(String(s.workspace))}, follow = false }))` : ""}
            hl.dispatch(hl.dsp.window.resize({ window = ${win}, x = ${root.railWidth}, y = ${s.h} }))
            hl.dispatch(hl.dsp.window.move({ window = ${win}, x = ${s.x}, y = ${s.y} }))
        end`)
    }

    function _park() {
        root.shown = false
        let r = root.rail
        if (r && r.workspace.name !== root.parking)
            HyprlandService.dispatch(`hl.dsp.window.move({ window = ${root._win(r.address)}, workspace = ${HyprlandService.luaString(root.parking)}, follow = false })`)
    }

    // --- THE ROOM (hyprland.lua's tower_rail_room) ---
    property var  _room:    null // { workspace, side, size } last asked for; null until the first ask
    property real _askedAt: 0

    function _requestRoom(workspace, side, again) {
        let room = { workspace: workspace, side: side, size: root.railWidth }
        if (!again && root._room && root._room.workspace === room.workspace && root._room.side === room.side
            && root._room.size === room.size) return
        root._room    = room
        root._askedAt = Date.now()
        let ws = workspace === null ? "nil" : Number(workspace)
        HyprlandService.dispatch(`function() tower_rail_room(${ws}, ${HyprlandService.luaString(side)}, ${room.size}) end`)
    }

    // --- SCREENSHOT ---
    // The game's area of the screen (Waydroid's window, no border) into satty, like SUPER+SHIFT+S: satty decides what
    // happens next (annotate, copy, save to ~/Pictures/Screenshots). A desktop grab, so nothing touches Android.
    function screenshotGame() {
        let w = root.waydroid
        if (!w) return
        let geometry = `${w.at[0]},${w.at[1]} ${w.size[0]}x${w.size[1]}`
        Quickshell.execDetached(["bash", "-c",
            'grim -g "$1" -t ppm - | satty --filename - --output-filename "$2/Pictures/Screenshots/$(date +%Y%m%d-%H%M%S).png"',
            "bash", geometry, Paths.home])
    }

    // `qs ipc call towerrail place`: ask for the room again and put the rail back at its spot.
    // `qs ipc call towerrail status`: where it stands.
    IpcHandler {
        target: "towerrail"

        function place(): void {
            root._room    = null
            root._lastSig = ""
            root._park()
            TowerService.refreshClients()
        }

        function status(): string {
            let r = root.rail
            return JSON.stringify({ enabled: root.enabled, rail: r?.address ?? null, workspace: r?.workspace.name ?? null,
                                    side: root.side, shown: root.shown, linked: root.link.linked === true,
                                    room: root._room, settling: root._settling })
        }
    }
}
