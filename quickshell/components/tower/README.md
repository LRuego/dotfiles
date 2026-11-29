# components/tower

The Tower dock on the desktop: the phone remote's rail (towersuite's `towerlink/`, context in its `REMOTE.md`), as a
real window beside Waydroid with one border around dock, game and Rend's group: a floating window on the game's
screen-edge side that follows the game when it's dragged. Switch: `towerDock` in `core/UserConfig.qml` (width
`towerDockWidth`, 58: the whole strip beside the game). Colors and fonts: `core/DockTheme.qml`.

| File | What |
|---|---|
| `TowerDock.qml` | the dock window (`FloatingWindow`, title "Tower Dock"): the emblem on top (`DockHero`); centred between it and the quick actions, where the hand is: Auto-Run and Auto-Gem (click switches, right-click: switch, Run now, Dry run, Open log; red border on an error, amber while waiting), next check, Bob and Ad Claims today, the labs, and the quick actions at the bottom. The emblem opens the dock's menu over the game. No health dot or tier/wave/run (the phone's, for when it can't see the game); the slide out from behind the game |
| `DockHero.qml` | the Tower emblem at the dock's top (`Assets.towerNeonRainbow`, its `source`), and the menu's button: its own colors while towerd runs, grey and dimmed when stopped, pulsing during Launch, an amber dot while Rend or Helium is closed. Click: the menu (`DockMenu`); right click: Launch, start/stop towerd; hover: the status (launch step, or scripts on and taps today) |
| `LabRing.qml` | one lab slot on the dock: a ring filling (Rend's green) with the current level's progress, the level inside, time left under it (`1d10`, `21h32`, `12m`); an empty slot is a dashed ring + "empty" |
| `LabsCard.qml` | the hover card, drawn by `LabsOverlay` beside the dock over the game's edge while the pointer is on the dock's labs: Rend's "Current Labs" trimmed: name + `Lv n / max`, `31% · 4×` (speed in amber), green bar, finish date + time left; empty slot = dashed row "Empty slot · Slot n"; the flask header uses its inline `IconCaption` (icon + text) |
| `LabsOverlay.qml` | the layer that shows `LabsCard` (`quickshell-tower-labs`, one per screen, above the windows, empty input region, like `TowerFrame`): placed from the dock's spot on screen (`TowerDockService.link`) and the labs' height in the dock (`TowerDock.labsY`), shown while `TowerDock.labsHovered` |
| `../../services/tower/TowerSaveService.qml` | towersave's `save.json` (for now the lab slots) (`UserConfig.towerSaveFile`): `slots`, `progress(slot, now)`, `secondsLeft(slot, now)` |
| `DockAction.qml` | a quick action at the dock's bottom (glyph or app logo, brighter on hover). Relaunch: the logo of Project Rend or the Tower's Helium while it's closed, dashed like an empty lab slot (click: Launch, which opens whatever is missing). 󰄀 screenshot the game → the image editor (`TowerDockService.screenshotGame(withDock)`: `grim` of Waydroid's window to a temp file, `qs ipc call editor open`: annotate, copy or save); right click: the game and the dock together (the box around both while they're linked) |
| `DockMenu.qml` | the emblem's menu, one file (the script page, its parts and the log are inline components at the end): a frosted black card. Main page, as tall as its content: The Tower header (emblem: start/stop towerd, ▶ Launch, ✕), today's tiles (restarts, Bob, Ad Claims, taps), the scripts (left click: switch, right click / Shift: its page), the apps, and actions (screenshot the game, game + dock, start/stop towerd; screenshots wait for the menu to close). No labs (the dock's hover card has them). Script page, as tall as the room allows: back, ▶ run now (right click: dry run), Today / All, the live log filling the rest (Debug), Open log. Wording shared with the bar menu (`lib/towerScripts.js`, `lib/towerLog.js`) |
| `DockMenuOverlay.qml` | the layer that shows `DockMenu` over the game (`quickshell-tower-menu`, one per screen, above the windows; `hyprland.lua`'s layer rule blurs behind it): placed from `TowerDockService.link`, 14 px in from the game's sides and top and clear of its bottom tab bar (46 px), centred in that room; slides in from the dock's side with a fade; input only on the card (`mask`); closes on the emblem, a click elsewhere or a drag |
| `../../core/DockTheme.qml` | the dock's own theme, separate from the desktop's Tokyo Night: Project Rend's "Dark" colors (from Rend's `dist-services/types/theme.js`), what each is used for, and its fonts (`font`: Inter, `fontMono`, `fontIcons`), so the dock matches Rend beside the game |
| `TowerFrame.qml` | one border around dock + Waydroid + Rend's group while they're linked: a bottom layer (`quickshell-tower-frame`) under the windows, so it only shows in the gaps; fills the gaps with the dock's color; grows out from the game's edge with the slide; never takes clicks |
| `../../services/tower/TowerDockService.qml` | follows the game: picks the dock's side, asks `hyprland.lua` for room, parks the dock during a drag, moves it to its spot, snaps it back, tags Waydroid while linked and Rend's group while it shares the game's workspace; IPC target `towerdock` (`place`, `status`) |
| `hypr/hyprland.lua` | rules `tower-dock` (floating, opens on `special:towerdock`, no border/shadow/blur), `tower-rend` (Rend opens on workspace 5 as a group), `tower-tile` (tag → Waydroid's border transparent) and `tower-group` (tag → no tab bar, border or shadow); `waydroid` (floating, workspace 5); `tower_layout` (the room and the game's spot) |

## How it fits together
- **The hard constraint:** Android's screen follows the Waydroid window's size, and towerd's templates, the run
  tracker's digits and Bob's orbit are matched at **450×1017**. So the game is never a tile: tiling resizes tiles on
  every window change, and every resize is one for Android. Waydroid floats (the `waydroid` rule) at the game's size.
- **Layout:** `tower_layout(workspace, side, dock, game, address)` in `hyprland.lua` widens that side's outer gap to
  hold the dock's strip and the game (plus a tile seam), so the tiles (Rend's group, anything else) fill the rest, and
  with an address puts Waydroid at its spot (resized only if it's off, before the move). It reads the monitor's size,
  scale and reserved area, the gaps and the border itself, so nothing about the monitor is hard-coded; the game's width
  comes from `towerWaydroidWidth`. Saved in `~/.local/state/quickshell/tower-layout` (`5 left 58 450`), so a Hyprland
  reload keeps the room. Side `""` removes it (Waydroid closed).
- **Side:** whichever half of the monitor the game is on; after a Quickshell reload it keeps that side. The dock goes
  on the screen-edge side of the game: `[dock][game][Rend]`, or `[Rend][game][dock]`. With the dock switched off the
  room holds just the game.
- **Rend's group:** nothing lays it out: `tower-rend` opens Rend on the game's workspace as a group, it tiles into
  the room's other side, and Launch focuses Rend before starting Helium so Helium opens inside the group
  (`group:add` if it didn't). While it shares the game's workspace (dock switched on), every member wears
  `tower-group`: no tab bar, border or shadow, so the frame takes it in; SUPER + TAB still switches. Opening, closing
  or regrouping it never moves the game. Dragged out of the group, a window is left where you put it.
- **Kept together:** while the game is open, closing Project Rend or the Tower's Helium (or either crashing) reopens
  it at once and puts it back: Rend on the game's workspace as a group, Helium back into it (a Helium that's still
  open rejoins the new Rend instead of a second one opening). `TowerService` "KEEP TOGETHER", switch
  `towerKeepApps` in `core/UserConfig.qml`. Waydroid is never reopened this way (towerd's recovery owns that), and
  after a failed reopen it waits 10 minutes (or for a Launch) before trying again. So the menu has no Apps section.
  Each reopen logs its steps with timings in the Quickshell log (`tower: ... (+N ms)`, `tower: reopened in N ms`).
  Helium reopens fast while another Helium window keeps its process running; Rend is an AppImage cold start (seconds).
- **Parking:** the dock opens on `special:towerdock` (never shown) and goes back there while the game is dragged or
  fullscreen.
- **Dragging the game:** SUPER-drag (it's floating, so nothing splits or re-tiles). Off its spot with SUPER down the
  dock parks, and the room follows the half of the screen the game is over, live: Rend moves out of the way and the
  game drops into the empty slot. Once SUPER is up and it holds still, `tower_layout` snaps it to its spot (no
  resize), and the dock beside it in the same call, the moment SUPER comes up; the dock slides out (`reveal` 0 → 1, 180 ms, in both `TowerDock` and
  `TowerFrame`).
- **Dragging the dock:** it's floating, so nothing re-tiles; once SUPER is up and it holds still, it's moved back
  (Hyprland animates the snap). Made a tile by hand, it's floated again at once.
- **Polling:** geometry changes send no Hyprland event, so clients are re-read every second while Waydroid is open,
  every 120 ms while SUPER is held (`InputService.superHeld`) or a move is settling. Nothing acts while SUPER is down
  except the drag.
- **One border:** while linked, Waydroid wears the `tower-tile` tag (transparent border, no shadow); the dock never has
  its own. TowerFrame draws the ring.

## Labs
- From towersave's `save.json` (`labs`: per slot `level` = the level being researched, `progress` at `savedAt`,
  `speed`, `endAt` with the speed already in; an empty slot is `{slot, idle: true}`). Progress now is that level's
  progress carried on at the slot's pace; the times count down from `endAt`, so they're live between saves.
- Labs auto-queue: a finished level starts the next one, so there's no "done" state; a slot is either running or
  empty (nothing queued, e.g. maxed or unaffordable), and the dock doesn't say why.
- Names only in the card (the dock is too narrow); the card follows Rend's Current Labs component (no costs, nothing
  "to max"). Reading `save.json` is part of the interface listed in towersuite's README, "Used by Quickshell".

## Findings (Hyprland 0.56, Lua config)
- A `PopupWindow` anchored to the dock doesn't survive a SUPER-drag of the game (the dock is parked and comes back):
  afterwards it showed over the dock and took the pointer, so hover stopped working until a reload. The labs card is
  a layer with an empty input region instead (`LabsOverlay`), and the menu a layer whose input region is the panel
  (`DockMenuOverlay`; a layer is also blurred by its own layer rule, without blurring every app's popups). Popups
  with `Region { item: null }` still took the pointer; `Region {}` is the empty one.
- Dispatches are Lua: `hyprctl dispatch 'hl.dsp.cursor.move({ x = 1, y = 2 })'`; a `function() … end` string runs
  in the config's Lua state, so globals it defines (`tower_layout`) can be called that way. `io` and `os` exist.
- A runtime `hl.workspace_rule` registers at once but only applies when that workspace is laid out again: switching
  to it, a window moving in or out, or `hl.config` setting any value (visible workspaces only).
- Dragging a tiled window floats it for the drag (`floating: true` in `hyprctl clients`); the drop re-tiles it beside
  the tile under the cursor. There's no drag event in the Lua API.
- A runtime `hl.window_rule` (`workspace = "9 silent"`) didn't apply to windows opened after it.
- Floating moves: `hl.dsp.window.move({ window, x, y })` (global coords) and `hl.dsp.window.resize({ window, x, y })`;
  resize before move, or the move is clamped to the old size.
- `hl.dsp.window.set_prop` for border colors drops a gradient's first color and `'unset'` doesn't restore the
  default: use a tag + window rule (what `tower-tile` does).
- Quickshell windows have class `org.quickshell`. A new `components/` folder needs one more reload before
  `qs.components.<name>` resolves.
- Adding a new inline `component` to `TowerDock.qml` failed on hot reload ("X is not a type" at its declaration, even
  empty, 2026-11-28); the same thing as its own file loaded at once. New pieces go in their own files.

## Testing safely
- The user's run is always going: never drag or resize Waydroid yourself, never take the Android foreground, check
  `adb shell wm size` (expect 450x1017) before and after anything that touches the Tower workspace.
- Rehearse layout changes with stand-ins (`qs -p` with `FloatingWindow`s shaped like Rend and Waydroid) on an empty
  workspace. Runtime window rules don't route them there, so they open on the focused workspace: move them off at once.
- Not safe to run casually: `qs ipc call tower layout` is Launch (it sends the game to the front over adb and focuses
  Rend); harmless with everything open, but it's the user's to run.
- Safe to drive: `qs ipc call towerdock place` (park, then back with the slide), SUPER-dragging the dock (snap-back).
- The menu sits over the game, and every saved edit reloads Quickshell, which closes it: before clicking inside it,
  check `qst layers` shows `quickshell-tower-menu`, or the click lands in the game (a right click there went to
  Android, 2026-11-29; harmless that time).
- `qst` (qs-test skill) for clicks and shots; only click the dock's own buttons, and left-click Auto-Run/Auto-Gem
  only when you mean to switch them.

## Next (to test together; also in `dotfiles/TODO.md`)
1. No bar on the Tower workspace (or the Tower on a special workspace like Discord's). Hiding the bar changes the
   reserved space, so Waydroid gets taller unless the gaps make up for it.
2. A new Waydroid size using the freed height: towerd re-checked at that size (Retry/Resume/Ad Claim templates, run
   tracker digits, Bob's orbit center y 309, the New session OCR). Then `towerWaydroidWidth`.
3. No padding on the Tower workspace: the base gaps are in `tower_layout`'s rule for that workspace.
4. The dock through a Waydroid restart: it should close with Waydroid, open parked, and come back once Waydroid is
   placed again.
5. Any monitor: a fixed game height (`towerWaydroidHeight`), scale in `_half`/`_spot`, and whether Rend follows the
   game to another monitor (details in `dotfiles/TODO.md`, "Tower dock: any monitor").
