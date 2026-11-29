# Editor: annotate an image

The image editor that replaced satty. Two hosts share one document type (`lib/EditorDoc.qml`) and the same renderers:
- **The capture overlay's edit stage** (`components/capture/`): a screenshot pick (SUPER+SHIFT+S, quick copy off) keeps
  the overlay frozen. The region gets handles (resize from its corners and edges; the pointer tool moves it from
  inside; the crop tool drags a new one) and the HUD becomes this toolbar. Annotations go anywhere on the desktop,
  across monitors; what's outside the region stays dimmed and is cut from the screenshot.
- **A window** for an image file: `qs ipc call editor open FILE`, used by the clipboard picker's `e`, the Tower dock's
  screenshot button and feh's edit action. A floating window titled "Editor — <file>", the size of a lone tile on
  its workspace (hyprland.lua's `editor` rule and `lone_tile_windows`: worked out from the monitor, bar, gaps and
  border when it opens); the wheel zooms at the pointer, a middle drag pans. Closing the window discards.

## Keys
satty's, from the old `satty/config.toml`, so they carry over:

| key | | key | |
|---|---|---|---|
| `p` | pointer: select, drag to move, Delete removes (overlay: drag inside the region moves it) | `t` | text (Esc or Ctrl+Enter commits it) |
| `c` | crop (overlay: drag a new region) | `m` | numbered marker (1, 2, 3…) |
| `b` | brush | `u` | blur |
| `i` | line | `g` | highlight |
| `z` | arrow (the first tool) | `[` `]` | size S/M/L |
| `r` | rectangle | `f` | fill rectangles and ellipses |
| `e` | ellipse | Tab | blur style: blur or pixelate |
| Shift (drawing) | 45° lines and arrows, squares and circles | | |

Ctrl+Z / Ctrl+Shift+Z (Ctrl+Y) undo and redo (a region resize too). **Enter, Esc or Ctrl+C copy and close**, Ctrl+S
saves to `~/Pictures/Screenshots` (or the caller's file) and copies, Ctrl+W discards. The palette is satty's eight.

## Files
| file | what |
|---|---|
| `lib/EditorDoc.qml` | the document: annotations, crop, tool and style, undo/redo (snapshots, 100 steps), the tools' pointer input and keys, in the host's coordinates |
| `EditorLayer.qml` | draws a document: annotations, the one being drawn, the text box, the selection |
| `Editor.qml` | the window's canvas: the image, a layer over it, the pointer mapped into image pixels, the export |
| `EditorWindow.qml` / `EditorWindows.qml` | the window host, one per `EditorService.files` entry, and the `editor` IPC |
| `EditorHandles.qml` | the overlay's region: border, eight handles, size |
| `EditorExport.qml` | the overlay's export: the region cut from the grabs with the annotations moved into its pixels |
| `EditorToolbar.qml` / `EditorButton.qml` | the toolbar (the window's, and the HUD's in the edit stage) |
| `EditorShape.qml` | line, arrow, rectangle, ellipse (QtQuick.Shapes) |
| `EditorStroke.qml` | brush strokes |
| `EditorText.qml` | text |
| `EditorMarker.qml` | numbered markers |
| `EditorBlur.qml` | blur (`MultiEffect` with a margin so the edges don't fade) or pixelate (a tiny unsmoothed copy, scaled up) |
| `EditorHighlight.qml` | block highlights |
| `EditorSelection.qml` | the pointer tool's selection and the crop being dragged |

The work is in `services/ui/editor/EditorService.qml` (the open files; finishing: clipboard, save, notification,
temporary files) and `lib/annotations.js` (the annotations as data: making, bounds, hit tests, moving, moving into
another space, the arrow head, marker numbers, region handles; the tools' keys and glyphs; palette and sizes).

## How it works
- **Annotations are data** in the document's coordinates (`{ kind, color, size, fill, x0, y0, x1, y1 }`, points for
  the brush, text, a number for markers, `pixel` for blur). A Repeater draws one renderer per kind; every change
  replaces the list, and the old list (with the crop) is an undo step.
- **Coordinates:** image pixels in the window; the global logical desktop on the overlay, where each monitor's window
  draws the same layer offset by its position (so annotations and the region cross monitors). Blur and pixelate read
  the image (window) or that monitor's frozen frame (overlay).
- **Exports are full resolution.** Window: the canvas (never transformed; a parent item zooms and pans it) grabbed at
  the cropped area's pixel size. Overlay: `capture.sh crop` cuts the region from the grabs (stitched across monitors),
  and `EditorExport` draws the annotations moved into its pixels (k = crop pixels per logical pixel; sizes scale
  through `imageWidth`), under the frozen frame where it's never seen, then grabs it.
- **Finishing** (`EditorService.finish`, any exporter with `exportTo(path, done)`): the export goes to
  `$XDG_RUNTIME_DIR/quickshell/editor/copies/`, then to the clipboard (`CopyService`) and, for Save, is moved to its
  file. The "Screenshot copied"/"Screenshot saved" notification is a quick copy's: the file's name, its preview and
  the copy/open icons. A copy's export stays for them and is pruned after 10 minutes (that folder only; saved files
  never). Temporary sources (a crop, a grab, a converted clipboard image: anything in Quickshell's runtime folder) are
  removed when they're done.
- **Sizes** scale with the image: strokes, fonts, markers and pixelate blocks grow for images wider than 1920 px.
