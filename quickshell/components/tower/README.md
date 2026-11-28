# components/tower

The Tower rail on the desktop: the phone remote's rail (towersuite's `towerlink/`, context in its `REMOTE.md`), as a
real window beside Waydroid with one border around both. Built 2026-11-25 as a tile; rebuilt 2026-11-28 as a floating
window on the game's screen-edge side that follows the game when it's dragged. Switch: `towerRail` in
`core/UserConfig.qml` (width `towerRailWidth`, 44).

| File | What |
|---|---|
| `TowerRail.qml` | the rail window (`FloatingWindow`, title "Tower Rail"): Auto-Run and Auto-Gem (click switches, right-click: switch, Run now, Dry run, Open log; red border on an error, amber while waiting), next check, Bob and Ad Claims today, ⋯ for the Tower menu. No health dot or tier/wave/run (the phone's, for when it can't see the game) (opens past the game's other side, never over it); the slide out from behind the game |
| `LabRing.qml` | one lab slot on the rail: a ring filling (Rend's green) with the current level's progress, the level inside, time left under it (`1d10`, `21h32`, `12m`); an empty slot is a dashed ring + "empty" |
| `LabsCard.qml` | the hover card (a `PopupWindow` beside the rail over the game's edge, only while the pointer is on the rail's labs, never takes input): Rend's "Current Labs" trimmed: name + `Lv n / max`, `31% · 4×` (speed in amber), green bar, finish date + time left; empty slot = dashed row "Empty slot · Slot n" |
| `IconCaption.qml` | text with an icon before it, a fixed size (14 px) centred on the text (the flask, `Assets.towerFlask`) |
| `../../services/tower/TowerSaveService.qml` | towersave's `save.json` (for now the lab slots) (`UserConfig.towerSaveFile`): `slots`, `progress(slot, now)`, `secondsLeft(slot, now)` |
| `RailAction.qml` | a quick action above ⋯ (glyph button, brighter on hover). Now: 󰄀 screenshot the game → satty (`TowerRailService.screenshotGame()`: `grim` of Waydroid's window, satty decides copy/save/annotate, like SUPER+SHIFT+S) |
| `../../core/TowerPalette.qml` | Project Rend's "Dark" theme (from Rend's `dist-services/types/theme.js`), so the Tower pieces match Rend beside the game rather than the desktop's Tokyo Night; what each colour is used for |
| `TowerFrame.qml` | one border around rail + Waydroid while they're linked: a bottom layer (`quickshell-towerframe`) under the windows, so it only shows in the gaps; fills the seam with the rail's colour; grows out from the game's edge with the slide; never takes clicks |
| `../../services/tower/TowerRailService.qml` | follows the game: picks the rail's side, asks `hyprland.lua` for room, parks the rail during a drag, moves it to its spot, snaps it back, tags Waydroid while linked; IPC target `towerrail` (`place`, `status`) |
| `../base/Menu.qml` | `placeAt` + `placeScreen`: open a menu at a screen point (the rail is a window, not a layer, so `anchorItem` can't place it) |
| `hypr/hyprland.lua` | rules `tower-rail` (floating, opens on `special:towerrail`, no border/shadow/blur) and `tower-tile` (tag → Waydroid's border transparent); `tower_rail_room` (the room); Waydroid's locked width (450) |

## How it fits together
- **The hard constraint:** Android's screen follows the Waydroid window's size, and towerd's templates, the run
  tracker's digits and Bob's orbit are matched at **450×1017**. So the rail is never a tile: a split would resize
  the game. Dragging the game re-tiles it (a transient resize Hyprland does on any drop), and the width is fixed back.
- **Side:** while Waydroid is a full-height column at an edge of its workspace, the rail goes on the edge side: game
  on the left edge → rail on its left, right edge → right. Stacked, in the middle or alone: no rail.
- **Room:** `tower_rail_room(workspace, side, room)` in `hyprland.lua` widens that workspace's outer gap on that
  side by rail + seam (44 + 14), re-sets `general.gaps_out` (same value) so the visible workspace is laid out again
  at once, and queues the locked-width fix (a gap change resizes both tiles by the split ratio). Saved in
  `~/.local/state/quickshell/tower-rail-room` (`5 left 58`), so a Hyprland reload keeps it. Side `""` removes it
  (Waydroid closed, rail switched off, no edge).
- **Parking:** the rail opens on `special:towerrail` (never shown) and goes back there while the game is dragged
  (Waydroid reports `floating` only during a drag), fullscreen, or being laid out by the Tower menu.
- **Dragging the game:** pick-up parks the rail at once; while dragging, the room moves to the half of the screen
  the game is over, so the drop already lands with it. After the drop holds still: room on the final side, width
  fix, rail moved next to the game (workspace, size, position), then it slides out (`reveal` 0 → 1, 280 ms, in
  both `TowerRail` and `TowerFrame`).
- **Dragging the rail:** it's floating, so nothing re-tiles; once SUPER is up and it holds still, it's moved back
  (Hyprland animates the snap). Made a tile by hand, it's floated again at once.
- **Polling:** geometry changes send no Hyprland event, so clients are re-read every second while the rail is up,
  every 120 ms while SUPER is held (`InputService.superHeld`) or a move is settling. Nothing acts while SUPER is down
  except the pick-up.
- **One border:** while linked, Waydroid wears the `towertile` tag (transparent border, no shadow); the rail never has
  its own. TowerFrame draws the ring.

## Labs
- From towersave's `save.json` (`labs`: per slot `level` = the level being researched, `progress` at `savedAt`,
  `speed`, `endAt` with the speed already in; an empty slot is `{slot, idle: true}`). Progress now is that level's
  progress carried on at the slot's pace; the times count down from `endAt`, so they're live between saves.
- Labs auto-queue: a finished level starts the next one, so there's no "done" state; a slot is either running or
  empty (nothing queued, e.g. maxed or unaffordable), and the rail doesn't say why.
- Names only in the card (the rail is too narrow); the card follows Rend's Current Labs component (no costs, nothing
  "to max"). Reading `save.json` is part of the interface listed in towersuite's README, "Used by Quickshell".

## Findings (Hyprland 0.56, Lua config)
- Dispatches are Lua: `hyprctl dispatch 'hl.dsp.cursor.move({ x = 1, y = 2 })'`; a `function() … end` string runs
  in the config's Lua state, so globals it defines (`tower_rail_room`) can be called that way. `io` and `os` exist.
- A runtime `hl.workspace_rule` registers at once but only applies when that workspace is laid out again: switching
  to it, a window moving in or out, or `hl.config` setting any value (visible workspaces only).
- Dragging a tiled window floats it for the drag (`floating: true` in `hyprctl clients`); the drop re-tiles it beside
  the tile under the cursor. There's no drag event in the Lua API.
- A runtime `hl.window_rule` (`workspace = "9 silent"`) didn't apply to windows opened after it.
- Floating moves: `hl.dsp.window.move({ window, x, y })` (global coords) and `hl.dsp.window.resize({ window, x, y })`;
  resize before move, or the move is clamped to the old size.
- `hl.dsp.window.set_prop` for border colours drops a gradient's first colour and `'unset'` doesn't restore the
  default: use a tag + window rule (what `tower-tile` does).
- Quickshell windows have class `org.quickshell`. A new `components/` folder needs one more reload before
  `qs.components.<name>` resolves.
- Adding a new inline `component` to `TowerRail.qml` failed on hot reload ("X is not a type" at its declaration, even
  empty, 2026-11-28); the same thing as its own file loaded at once. New pieces go in their own files.

## Testing safely
- The user's run is always going: never drag or resize Waydroid yourself, never take the Android foreground, check
  `adb shell wm size` (expect 450x1017) before and after anything that touches the Tower workspace.
- Rehearse layout changes with stand-ins (`qs -p` with `FloatingWindow`s shaped like Rend and Waydroid) on an empty
  workspace. Runtime window rules don't route them there, so they open on the focused workspace: move them off at once.
- Safe to drive: `qs ipc call towerrail place` (park, then back with the slide), SUPER-dragging the rail (snap-back).
- `qst` (qs-test skill) for clicks and shots; only click the rail's own buttons, and left-click Auto-Run/Auto-Gem
  only when you mean to switch them.

## Next (to test together; also in `dotfiles/TODO.md`)
1. Drag the game to the other edge and back (the rail's left side hasn't run on the real game yet).
2. No bar on the Tower workspace (or the Tower on a special workspace like Discord's). Hiding the bar changes the
   reserved space, so Waydroid gets taller unless the gaps make up for it.
3. A new Waydroid size using the freed height: towerd re-checked at that size (Retry/Resume/Ad Claim templates, run
   tracker digits, Bob's orbit centre y 309, the New session OCR). Then `towerWaydroidWidth` and `hyprland.lua`.
4. No padding on the Tower workspace: the base gaps are in `tower_rail_room`'s rule for that workspace.
5. The rail through a Waydroid restart: it should close with Waydroid, open parked, and come back after the layout fix.
