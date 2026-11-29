# Scripts

Helper scripts used by Quickshell services. All scripts live in `scripts/` and are symlinked to `~/.config/quickshell/scripts/`. Services reference them via `Qt.resolvedUrl()` relative to the service file.

## aur_deps.sh

The AUR packages paru would also build for the launcher's packages tab (`services/system/AurReviewService.qml`, the
review step).

**Arguments:** `TARGET...` (package names)

**Behavior:**
- Follows every depends, makedepends and checkdepends that isn't installed (`pacman -T`, provides included) and isn't
  in the official repos down through the AUR
- Prints `::dep <name>\t<first package that needs it>\t<targets, comma-separated>` per package, in the order found
- `::error <message>` when the AUR can't be asked (nothing follows it)

---

## aur_review.sh

What an AUR package's build files would change, for the launcher's review step (`AurReviewService.qml`).

**Arguments:** `PKGBASE [SINCE]` (`SINCE`: the commit last approved; default the clone's HEAD, i.e. what was last built)

**Behavior:**
- Fetches paru's clone of the package base (cloning it the first time, as paru would)
- Prints `::head <sha>` (what would be built), `::base <sha>|none` (none: the files follow in full), `::oldhost <host>`
  per URL host in the old PKGBUILD, then `::diff` and a unified diff of every file but `.SRCINFO`

---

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
- Custom icons (`tower/`) and logos (`assets/app/`) aren't in the manifest and are left alone

**Dependencies:** none (Python standard library, network access)

---

## capture.sh

The capture overlay's grabs and what a pick turns into (`services/ui/capture/CaptureService.qml`, SUPER+SHIFT+S/A/P/R).
Needs grim, jq, ImageMagick, zbar, Python, wl-clipboard.

**Arguments:**
- `scan DIR [--codes] NAME...`: grabs each monitor (`grim -o`) to `DIR/NAME.ppm`, lists the windows, and with
  `--codes` looks for QR codes. `DIR` is one capture's own folder, `<...>/capture/<number>` (anything else is refused);
  numbered siblings older than 5 minutes are removed
- `codes DIR NAME...`: the QR codes on grabs already taken (switching to text mode)
- `text DIR X Y W H SCREENS [--one-line]`: reads a region of the desktop (`ocr.sh read`)
- `shot DIR X Y W H SCREENS`: quick copy: a region as a screenshot in `~/Pictures/Screenshots`, saved and copied with
  a "Screenshot" notification (a preview through `image-path`, the card's copy/open icons through `x-quickshell-file`)
- `crop DIR X Y W H SCREENS OUT`: a region into the file `OUT`: the capture overlay's edit stage, finished (its
  annotations are drawn on it, `EditorExport`)
- `pixel DIR NAME X Y SW SH`: prints `R G B` of one pixel of `DIR/NAME.ppm`, `X Y` in the logical coordinates of an
  `SWxSH` screen (the color mode's fallback)

`text`, `shot`, `crop` and `pixel` remove `DIR` once they've used the grabs (~22 MB per 5120×1440 monitor, in RAM),
through `drop()`, which only ever removes a numbered folder inside a folder named `capture`.

`text` and `shot` regions are in global logical coordinates and may span monitors; `SCREENS` is
`NAME:X,Y,W,H;...` (each monitor's logical place). The region is cut from every grab it touches (`DIR/NAME.ppm`): on one
monitor a plain crop at the grab's resolution, on several a canvas at the largest scale among them with each part
scaled to it (gaps between monitors stay transparent).

**Behavior:**
- `scan` prints JSON lines: `{"frame": NAME, "w", "h"}` per grab as soon as all are taken; `{"window": {address,
  class, title, x, y, w, h}}` per window on a shown workspace (global logical coordinates, front-most first: special
  workspaces, fullscreen, floating, most recently focused); then `{"code": {"screen", "x", "y", "w", "h", "data"}}` per
  QR code, in the grab's pixels. QR codes only (zbar on every other pixel row, capped at 0.6 s): barcodes over a whole
  screen of text could be read out of nothing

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

## hide_app.sh

Hides or unhides desktop entries for the launcher's `!hidden` (`services/ui/launcher/HiddenAppsProvider.qml`).

**Arguments:** `<desktop id>...`, or `--unhide <desktop id>...`

**Behavior:**
- Writes `~/.local/share/applications/<id>.desktop` with `NoDisplay=true` (a user entry shadows the system one)
- Copies a system entry there first, keeping `MimeType` so `xdg-open` still works; edits an existing user entry in place
- Searches like launchers do: user flatpaks, then every XDG data dir

---

## ocr.sh

Reading for the text extractor (`capture.sh text`, SUPER+SHIFT+A) and the clipboard picker's `t` key
(`services/ui/ClipboardService.qml`). Needs ImageMagick, tesseract, zbar, wl-clipboard.

**Arguments:** `read FILE [--one-line]`

**Behavior:**
- Copies what's in the image (`wl-copy`) and posts a "Text extraction" notification: a QR code or barcode copies what
  it encodes, otherwise tesseract reads the text. The image is grayed, inverted when its background is dark and scaled
  3x first (tesseract reads dark-on-light text at a decent size best)
- `--one-line` joins the text: a line-end hyphen inside a word is dropped, other line breaks become spaces
- `OCR_LANGS` sets tesseract's languages (default `eng`; e.g. `eng+jpn` with `tesseract-data-jpn`)

---

## record.sh

A screen recording for the capture overlay's record mode (`services/ui/capture/RecordService.qml`, SUPER+SHIFT+R), run
by `systemd-run --user --unit=qs-record` so a Quickshell reload can't stop it. Needs gpu-screen-recorder, ffmpeg (GIF),
jq, wl-clipboard.

**Arguments:** `run STATE TARGET [--region WxH+X+Y] [--gif] [--audio] [--mic]` (`TARGET`: a monitor name, or `region`
with `--region` in global logical coordinates)

**Behavior:**
- Records to `~/Videos/Recordings/<stamp>.mp4` at 60 fps with the cursor; `--audio` desktop audio
  (`default_output`), `--mic` the microphone (`default_input`), merged into one track
- Writes `STATE` (JSON: `phase` recording/converting/done/failed, `started` ms, `file`, `target`, `region`, `gif`,
  `audio`, `mic`, and at the end `result`, `thumb`, `seconds`, `error`) for RecordService. It ends at `done` or
  `failed` and is left for RecordService, which posts the notification and removes it (`thumb`: the first frame,
  640 wide, in `~/.cache/quickshell/capture/`)
- Stops on SIGINT to the script (`systemctl --user kill --kill-whom=main -s INT qs-record`), which passes it to
  gpu-screen-recorder once (it saves on SIGINT); job control is on so the recorder doesn't start with SIGINT ignored
- `--gif`: then `<stamp>.gif` next to the video (ffmpeg palettegen/paletteuse: 15 fps, at most 960 wide, bayer dither)
- The result is copied as a `file://` uri (pasting it into a chat uploads it)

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

---

## tower_front.sh

Brings an Android app to the front inside Waydroid's full UI, for the Tower's Launch (`services/tower/TowerService.qml`).

**Arguments:** `<package>`

**Behavior:**
- `am start` of the app's launcher activity over adb; never `waydroid app launch` / `app intent`, which give the app
  its own window (and everything opened after it another one)
- Waits up to 90 s for Android to boot; one run at a time (a lock in `$XDG_RUNTIME_DIR`)
- Every adb call has a timeout, and a failed one drops the connection: after a session restart the adb server can keep
  listing the old one as `device` while every command on it hangs

**Dependencies:** `waydroid`, `adb` (`android-tools`)

---

## update_job.sh

One paru job for the launcher's packages tab (`services/system/UpdateService.qml`), run in its own user unit
(`systemd-run`) so a Quickshell reload or crash can't kill pacman mid-transaction.

**Arguments:** `LOG FIFO paru-args...`

**Behavior:**
- Writes the job's output to `LOG`, which Quickshell follows (and reattaches to after a reload); marker lines start
  with `::qs::`
- The sudo password arrives once through `FIFO` (made 0600 by Quickshell), is checked with `sudo -k -v` and piped into
  paru's first sudo (`--sudoflags -S`); it never reaches argv, the environment or the log

**Dependencies:** `paru`, `systemd-run`
