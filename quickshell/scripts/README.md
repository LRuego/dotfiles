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
