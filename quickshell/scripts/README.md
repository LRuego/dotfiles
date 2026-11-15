# Scripts

Helper scripts used by Quickshell services. All scripts live in `scripts/` and are symlinked to `~/.config/quickshell/scripts/`. Services reference them via `Qt.resolvedUrl()` relative to the service file.

## build_emoji.py

Builds `assets/emoji.tsv` for the emoji picker (`services/ui/EmojiService.qml`). Run by hand after a Unicode or
`noto-fonts-emoji` update; the table is committed and nothing is downloaded at runtime.

**Behavior:**
- Downloads Unicode's `emoji-test.txt` and CLDR's English annotations (cldr-json on GitHub)
- Keeps fully-qualified emoji that `NotoColorEmoji.ttf` can draw (its cmap and GSUB ligatures, via fontTools)
- Folds skin-tone variants under their base; drops mixed-tone sequences
- Writes `emoji \t name \t keywords \t group \t five tone variants` per line

**Dependencies:** `python-fonttools`, `noto-fonts-emoji`

---

## build_glyphs.py

Builds `assets/glyphs.tsv` and `assets/symbols.tsv` for the emoji picker's glyph and symbol sets. Run by hand after a
nerd-fonts update; nothing is downloaded.

**Behavior:**
- Finds the shell font (`fc-match "JetBrainsMono Nerd Font"`) and reads it with fontTools
- Glyphs: every named private-use icon (`md-clipboard`, `fa-code`, ...), the set taken from the name's prefix
- Symbols: characters from a few Unicode blocks (arrows, math, punctuation, Greek, superscripts, currency, box drawing,
  shapes) that the font draws, named by Python's `unicodedata`
- Writes `char \t name \t group` per line

**Dependencies:** `python-fonttools`, `ttf-jetbrains-mono-nerd`

---

## build_icons.py

Builds the UI icons in `assets/icons/` from the manifest `assets/icons/icons.tsv` (`core/Assets.qml` points at the
files). Run by hand after editing the manifest or bumping the Phosphor version; the icons are committed and nothing is
downloaded at runtime.

**Behavior:**
- Reads `file \t phosphor name \t weight \t optional transform` per row (Fill unless a row picks another weight)
- Downloads each SVG from `@phosphor-icons/core` (version pinned in the script) on jsDelivr
- Writes it with the set's header (`16x16`, `fill="#ffffff"`, so `colorize` tints it), wrapped in `<g transform>` when
  the row has one (the USB icon is rotated upright)
- Checks every icon path in `core/Assets.qml` exists and lists icon files nothing points at
- Custom icons (`the_tower/`) and logos (`assets/app/`) aren't in the manifest and are left alone

**Dependencies:** none (Python standard library, network access)

---

## clip_thumbs.sh

Thumbnails for the clipboard picker's images tab (`services/ui/ClipboardService.qml`).

**Arguments:** `DIR` then cliphist image ids

**Behavior:**
- Makes `DIR/<id>.png` (fits 480x480) for each id that has none (`cliphist decode | magick -thumbnail`)
- Prints each id once its thumbnail exists, so the grid fills in as they're made
- Deletes thumbnails of ids not passed (gone from history)

**Dependencies:** `cliphist`, `imagemagick`

---

## fetch_holidays.sh

Fetches and parses a holiday ICS calendar file for `CalendarService.qml`.

**Arguments:**
1. `URL` — ICS calendar URL (set via `UserConfig.holidayCalendarUrl`)
2. `CACHE_FILE` — path to cache the downloaded ICS file

**Behavior:**
- Creates cache directory if it doesn't exist
- Refetches if cache file doesn't exist or is older than 7 days
- Parses all years from the ICS (not just current year)
- Outputs sorted `YYYY-MM-DD|Holiday Name` pairs to stdout

**Cache location:** `~/.local/share/quickshell/holidays.ics`

---

## taildrop_notify.sh

Watches for incoming Tailscale file transfers and sends desktop notifications. Runs as a persistent systemd user service.

**Arguments:** None

**Behavior:**
- Saves received files to `~/Downloads/Taildrop/`
- Sends a `notify-send` notification for every received file
- Attaches `image-path` hint for image files so `NotificationService` shows a preview
- Supports filenames with spaces

**Dependencies:** `tailscale`, `notify-send`

**Systemd service:** `systemd/user/taildrop.service`
