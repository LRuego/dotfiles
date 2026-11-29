# Capture: screenshots, text, colors, recordings

One overlay for everything taken from the screen. Each mode has its own key; the screen freezes, and you pick on the
frozen frame:

| key | mode | click | drag | Tab |
|---|---|---|---|---|
| SUPER+SHIFT+S | screenshot | a window, or the desktop for the whole monitor | a region | **quick copy**: saved and copied instead of edited |
| SUPER+SHIFT+A | text | a QR code: opens it (a link in the browser), Shift+click copies it | a region: its text, or the code in it | **one line**: wrapped lines joined |
| SUPER+SHIFT+P | color | copies the pixel under the loupe | – | the format: HEX → RGB → HSL |
| SUPER+SHIFT+R | record | a window, or the desktop for the whole monitor | a region | **GIF**; `a` desktop audio (on), `m` mic (off) |

The monitors are one desktop: the HUD follows the pointer to whichever monitor it's on, a drag can cross from one
monitor to the other (screenshots and text are stitched from both), and a window across two monitors is taken whole.
Record mode doesn't freeze: it shows the live screen under the dim and the HUD (switching to it fades the frozen frame
out; switching away brings back the frame from when the overlay opened, which is what the crops are cut from).
A recording keeps to one monitor (gpu-screen-recorder records one output): a region across two records the part on the
monitor it covers most, and the HUD says so.

In the overlay, `1`–`4` (or a click on the HUD's mode strip) switch modes, Esc or a right click cancels.
The same key again closes it, another mode's key switches to that mode, and SUPER+SHIFT+R while recording stops the
recording. Options are kept for the next time (until Quickshell restarts).

A screenshot pick (quick copy off) goes to the **edit stage**, like ShareX: the overlay stays frozen, the region keeps
handles to resize it (the pointer tool moves it from inside, the crop tool drags a new one), and the HUD's mode strip
gives way to the region's size and the image editor's toolbar (`components/editor/`, its README; no mode switching
there). Annotations go anywhere on the desktop, across monitors; what's outside the region is cut. Enter or Esc copies
and closes, Ctrl+S saves too, Ctrl+W (or the same key again) discards. Finishing cuts the region from the grabs at full
resolution and draws the annotations on it (`EditorExport`).

## Files
| file | what |
|---|---|
| `CaptureOverlay.qml` | one `quickshell-capture` layer per monitor while picking (`LazyLoader`): the frozen frame (`ScreencopyView`), the dim around what a click would take, crosshair guides, the drag selection with its size, the code and window boxes, the loupe and the HUD; the shortcuts (`captureShot`, `captureText`, `captureColor`, `captureRecord`), IPC `capture shot/text/color/record/close`, mouse and keys |
| `CaptureHud.qml` | the bar on the pointer's monitor (the top while the pointer is near the bottom): the mode strip, then what a click would do (a code's preview, a window's title and size, the color, the region's size) and the keys, each option lit when on |
| `CaptureModeStrip.qml` | the four modes with their number keys |
| `CaptureKey.qml` | one key hint |
| `CaptureCodeBox.qml` | a QR code: viewfinder corners that lock on, breathe while idle, spread out with a border and a scan sweep while hovered; a chip naming what it holds |
| `CaptureWindowBox.qml` | the hovered window: a border that glides with the spot, a chip with the app's icon, title and size |
| `CaptureLoupe.qml` | the color mode's magnifier: 15×15 pixels blown up with a grid, the picked one ringed, its value |
| `CaptureRecordPill.qml` | while recording (`quickshell-capture-rec`, click-through but the pill): time, audio/mic/GIF, stop; a red frame just outside a recorded region; on another monitor than a whole-monitor recording when there is one |

The work is in `services/ui/capture/` (`CaptureService`: the session, the scan, turning picks into results;
`CaptureState`: the pointer, drag and target across all monitors, in global coordinates; `RecordService`: the
recording's unit and state), `scripts/capture.sh` (grabs, windows, codes, crops, screenshots),
`scripts/ocr.sh` (reading), `scripts/record.sh` (gpu-screen-recorder, GIF), and `lib/` (`qrContent.js`: what a code
holds; `colorFormat.js`; `captureModes.js`: the modes' keys, labels and glyphs).

## How a session runs
1. `CaptureService.start(mode)`: the overlays load; the session gets a folder of its own for its grabs
   (`$XDG_RUNTIME_DIR/quickshell/capture/<ms>/`) and each overlay shows its monitor's frozen frame, with the UI not
   drawn at all.
2. Once every overlay shows its frame (or after 400 ms; record mode doesn't wait, it shows the live screen),
   `capture.sh scan` grabs each monitor with grim. The grabs see the frozen frame, identical to what's on screen,
   never the UI.
3. When all grabs are on disk (`grabbed`) the UI fades in; the windows follow (`hyprctl clients`). QR codes are only
   looked for in text mode (`scan --codes`, or `capture.sh codes` on the grabs when switching to it; `scanned`, about
   0.1 s on 5120×1440).
4. A pick: text and screenshots are cut from the grabs (`capture.sh text`/`shot`: a region on several monitors is
   stitched, each part scaled to the largest scale among them; on one monitor it's a plain crop at full resolution; a
   pick made before the grabs were done waits for them). A code is copied from what the scan decoded and a color from the
   pixel the overlay read out of the grab (a `Canvas`; `capture.sh pixel` if it couldn't), both through `CopyService`.
   A recording starts in RecordService a moment after the overlay is gone, so it isn't in the first frame.
5. The freeze's folder (~22 MB per 5120×1440 monitor, in RAM) is removed by whatever uses it last: `capture.sh
   text`/`shot`/`pixel` once they've cut from it, CaptureService on a cancel, a code, a color or a recording, and
   `scan` removes folders older than 5 minutes that nothing finished with. Both only ever touch numbered folders inside
   `capture/`.

## Recording
`scripts/record.sh` runs in the `qs-record` user unit, so a Quickshell reload or crash doesn't stop it, and writes its
state to `$XDG_RUNTIME_DIR/quickshell/capture/record.json`, which RecordService reads back (the pill comes back after a
reload). Stopping sends SIGINT to the script, which passes it to gpu-screen-recorder; with GIF on, ffmpeg makes the
GIF next to the video. The result lands in `~/Videos/Recordings` and is copied as a file, so pasting it into a chat
uploads it. A window is recorded as its region (gpu-screen-recorder can't follow a window on Wayland).

## Pointer across monitors
Every monitor's window takes the keyboard exclusively. While a layer holds it that way, Hyprland gives the pointer only
to such layers: with one exclusive window, the other monitors never saw the pointer (their HUD and clicks were dead).
Each window feeds its pointer events to `CaptureState` in global coordinates and draws the shared target in its own;
while a button is held, the window it was pressed on keeps getting the pointer past its edge, which carries a drag onto
the next monitor.

## Notifications
One icon per mode (`assets/icons/capture/`: a tile in the mode's color with viewfinder corners, like the HUD badge),
set by NotificationService's rules for what the scripts send (`notify-send -i` never reaches the icon) and passed by
the services for their own. Text, codes, colors and screenshots are popups only; recordings stay in history.
Screenshots and recordings show a preview and the copy/open icons (`x-quickshell-file`); a recording's notification is
posted by RecordService from the state record.sh leaves (a thumbnail, the length), and a click opens the file. A
failed pick is named after its mode.

Hyprland's `quickshell-capture(-rec)` layer rule turns off their layer animations: the frozen frame has to appear and
go at once, and QML fades the rest itself.
