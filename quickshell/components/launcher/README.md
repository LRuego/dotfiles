# Quickshell Launcher

Spotlight-style launcher on `SUPER+SPACE`, replacing `rofi -show drun`. Opens centered on the focused monitor, a quarter of the way down.

## Architecture

### Files
- `Launcher.qml`: built on `components/picker/Picker.qml` like the clipboard and emoji pickers (overlay layer, namespace `quickshell-launcher`). It owns the UI state (tab, query, mode, selection, the actions sub-modes, Enter before results), the keys Picker leaves to it (`keyHook`), activation, the preview card, the `GlobalShortcut` and the `launcher` IPC target. Created once in `shell.qml` and only shown/hidden, so opening never builds QML.
- `LauncherRows.qml`: the apps, run and files tabs' rows (wording, glyphs) and footer hints, built from the launcher's state and the providers' answers. Rows are drawn by `components/picker/PickerRow.qml`.
- `LauncherPackages.qml`: the packages tab (see Packages tab): its table, filters, sort, marks, the job steps and their keys. With `PackageFilters`, `PackageTableHeader`, `PackageTableRow` (`table.js` lines their columns up), `LauncherConfirmRow` (the two-button questions), `UpdateDiffView` (AUR review) and `UpdateLogView` (a job's live log).
- `services/ui/launcher/`: one data provider per job, each with its own process, returning plain records (no rows, no wording): `CalcProvider` (qalc), `FileSearchProvider` (fd | fzf, which recent files are gone), `FilePreviewProvider` (type, info, text, thumbnails), `FileActionsProvider` (gio mime handlers and the actions), `RunProvider` (the `whence` zsh, path completion, running), `HiddenAppsProvider` (`NoDisplay` entries, hide/unhide).
- `services/system/AppIndexService.qml`: the app list from `DesktopEntries`, fzf search, ranking, frecency and pins, run-mode command history, recent files, calc history, bang edits, running-window lookup.
- `services/system/UpdateService.qml`, `AurReviewService.qml`, `aurRules.js`: pending updates, the package index and searches, the detached jobs, the AUR review (see Packages tab).
- `services/system/LatestProcess.qml` ("latest request wins": one run at a time, stale output dropped, the newest rerun) and `Frecency.qml` (the shared score), also used by the clipboard and emoji pickers.

### Opening
Hyprland binds `SUPER+SPACE` to `hl.dsp.global("quickshell:launcher")`, which fires the `GlobalShortcut` directly (no process start). IPC also works:
```
qs ipc call launcher toggle | open | close | packages
qs ipc call launcher search "!aw hyprland"   # opens with the query filled in
```
`hypr/hyprland.lua` has a layer rule for the namespace: blur, `ignore_alpha`, and `no_anim` because QML runs its own 110 ms fade/scale.

### Search
- **Apps:** every keystroke runs `fzf --filter` over a prebuilt `index \t name \t genericName keywords` list (one fzf at a time; the newest query wins and stale output is dropped). The hits are reordered: exact name, then name prefix, then word-start prefix, then the rest, with frecency and then fzf's order inside each group.
- **Frecency:** last 20 launch times per app, score Σ 0.5^(age in days / 7). Saved with pins and command history to `~/.local/state/quickshell/launcher.json`, 1 s after a launch. Focusing a running app counts as a launch.
- **Empty query:** pins, then the most-used apps (8 max). With no history it shows a hint row.

### Tabs
`Ctrl+Tab` / `Ctrl+Shift+Tab` cycle **apps → run → files → packages**, `Alt+1…4` jump to one (or click a tab at the top right). The tabs are SVG icons (`core/Assets.qml`, named on hover); on apps the icon shows what the query turned into (calculator, globe for a web bang, eye-slash for `!hidden`, `!` for `!bangs`). The query stays, so the same text searches the next tab. Opening always starts on apps.

| Tab | Query | Provider |
|---|---|---|
| apps | text | apps, plus a last "Search the web for …" row. An app among the first six with 2+ windows is followed by its windows (title, workspace; up to 6), and windows of other apps whose title contains the query (2+ characters) come after the apps. `Enter` on a window row focuses that window. |
| apps | starts with a number, `(`, `.`, `-` | `qalc` (60 ms debounce; the last `reading = result` line is parsed): math, units, currency. Words alone aren't sent, since qalc reads them as units. The tab reads `calc`. Each row shows qalc's reading next to the result (`84 = 12 × 7`, `≈ 5 meters`), so a misread unit is visible. qalc reads a bare `c` as the speed of light and `f` as femto, so `c`/`f` after a number or after `to`/`in` also get a temperature reading (`°C`/`°F`), listed first when its result is a temperature: `2 c to f` shows both 35.6 °F and the speed-of-light answer. Under the result, up to 5 past results whose expression starts with what you typed. |
| apps | starts with `=` | past results (50 max), filtered by what follows the `=`; when that is a math expression it is also calculated live, a word only filters (qalc would read it as a unit). Results are saved when copied with `Enter` (newest first, one per expression, 50 kept); `Ctrl+H` forgets one. |
| apps | `!bangs` | edit the bangs: lists them (exact key, key prefix, then name match on the text after it); `Enter` fills the field with `!bangs key name url` to edit, `Ctrl+H` deletes. `!bangs key name url-with-%s` shows an Add/Update row; `Enter` saves. Edits go to `launcher.json` (`bangs`) over the defaults in `UserConfig.qml`: a deleted default is stored as `null`, re-adding a default unchanged drops the edit. `!hidden` and `!bangs` can't be used as keys. |
| apps | `!bang text` or `text !bang` | web search; a lone `!` (first or last word) lists the bangs. The tab reads `web`. Bangs, the default engine and the terminals live in `core/UserConfig.qml`. Results open with `launcherBrowser` (Helium's Default profile via `helium-safe-launch`, like `SUPER+B`), not `xdg-open`, which would pick the last-used profile. |
| run | a shell command | first row runs what you typed; under it, past commands containing it (prefix, then word start, then anywhere; frecency inside each). Empty query lists recent commands. |
| files | empty | recent files and folders opened from this tab (frecency, 30 max; ones that are gone are skipped). |
| files | text | files under home: `fd` (first word, literal, no hidden folders or symlinks, `launcherFileExcludes` skipped) piped through `fzf --filter` for ranking, 120 ms debounce, 40 results. |

Run tab details:
- Commands run with `zsh -ic`, which loads `~/.zshrc` (about 75 ms), so aliases (`n`) and functions (`y`) work.
- `Enter` runs in the background. If the command exits with an error (below 128; signals usually mean a closed app), a notification shows the command and the last 5 lines of stderr.
- `Shift+Enter` runs it in `launcherRunTerminal`: ghostty titled `term-float`, so the `term-float` rule in `hypr/hyprland.lua` floats and centers it, with `--wait-after-command` so the output stays readable. History remembers this, so `Enter` on that entry opens a terminal again.
- The command's first word is checked with zsh's `whence` (aliases, functions and PATH; 60 ms debounce); "not found" shows in red before you run it. One interactive zsh answers every check while the run tab is open (a fresh `zsh -ic` per word cost ~28% of a core while typing; now ~3%), answers are cached until the launcher closes, and it's stopped by closing its stdin since interactive zsh ignores SIGTERM.
- History keeps the last 20 run times per command and the 200 best commands. `Ctrl+H` forgets the selected one.
- `Tab` completes into the field so you can edit before running: a history row fills its command; a path row fills its path; on the typed row it completes the last word's path (one match fully, several to their common prefix) or, with no path, fills the top history row. Paths complete for a last word starting with `~` or `/` (up to 20 rows, below the typed row); dotfiles show once the name part starts with `.`. A folder keeps the cursor inside it, a file adds a space. `Enter` on a path row runs the command with that path.

Files tab details:
- `Tab` on a file lists actions (the preview stays): copy path, copy file (`text/uri-list`, pastes into file managers and browsers), show/open in yazi, terminal here, and "Open with …" for every app `gio mime` registers for its type (default first; hidden entries like feh included). Browsers collapse into one row for the default browser (`xdg-settings`), opened through `launcherBrowser`; the rest launch with `gtk-launch <id> <file>`. `Esc`/`Tab` goes back.
- Opened files and folders (`Enter`, and the folder for `Ctrl+Enter`) are recorded in `launcher.json` like apps: last 20 times each, 200 kept. Nothing else here records recent files (`recently-used.xbel` is mostly GTK-dialog folders; yazi, nvim and zathura don't write it). `Ctrl+H` forgets a recent one.
- A preview card sits to the right of the panel while a file row is selected (60 ms debounce): the file name on top; images drawn scaled, a thumbnail for videos (`ffmpegthumbnailer`) and PDFs (first page, `pdftoppm`), the first 40 lines of a text file, or a folder's listing; type, size and date in a footer the height of the panel's. Binary files show only the info. Thumbnails come from the shared cache (`~/.cache/thumbnails/large`, named by the md5 of the file URI) when another app made one, else from `~/.cache/quickshell/launcher-thumbs/` (made on first preview, 5 s limit, remade when the file is newer). The window is wide enough for the card on both sides so the panel stays centered; the mask only covers what's visible.

Exchange rates: qalc never downloads them on its own here (`auto_update_exchange_rates=-1`), and the package's bundled ones go stale. `systemd/user/qalc-rates.timer` runs `qalc -e` daily (`Persistent=true`), saving fresh rates to `~/.local/share/qalculate/` (ECB for the major currencies, floatrates/currency-api for the rest, Coinbase for BTC). A failed download keeps the last saved rates.

Hidden folders and symlinks are skipped on purpose: `~/.local`, `~/.cache` and `~/.config` hold about 1.5 million files and Steam's symlinks loop, which made a whole-home search take 14 s to minutes instead of ~13 ms.

## Keys
| Key | Action |
|---|---|
| type | search (the field always has focus) |
| `↓` `↑`, `Ctrl+J/K`, `Ctrl+N/P` | move |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | next / previous tab |
| `Enter` | focus the app's window if it has one, else launch; copy a calc result; open a URL or file; run a command. Pressed before the results for the current text arrive (apps, calc, files), it waits for them and acts on the top row; typing more cancels it. |
| `Shift+Enter` | new instance (apps); run in a terminal (run tab); `Ctrl+Enter` opens a file's folder with the folder default (`xdg-open`, which is yazi) |
| `Alt+1…4` | apps / run / files / packages tab |
| `Ctrl+1…9` | activate that row |
| `Tab` / `Shift+Tab` | show / leave the app's desktop actions ("New Window", …); `Tab` completes on the run tab |
| `Ctrl+S` | pin / unpin |
| `Ctrl+Shift+J/K` | move a pinned app down / up (pin order is the empty view's order) |
| `Ctrl+H` | hide the app (see Hiding apps); forget the command (run tab), recent file (files tab) or past calculation |
| `Ctrl+U` | clear the query |
| `Esc` | back from actions, else close; clicking outside also closes |

Hovering selects a row only when the mouse actually moves, so rows don't change under a still cursor while typing.

## Packages tab
Pending updates, package search, installs and removes, all inside the launcher: a separate terminal or polkit window
can't get the keyboard while the launcher holds it. The panel widens to 820 px for it (the window keeps that width on
every tab, so it never resizes). The notification center's updates row and the job notification open it
(`UpdateService.requestOpen()`).

**Navigation**, like the clipboard and emoji pickers: it opens with letters as commands; `Tab` searches and back.

| Key (navigating) | While searching | Action |
|---|---|---|
| `j` `k`, `g` `G` | `↓` `↑`, `Ctrl+J/K` | move, first / last |
| `Space` | `Ctrl+Space` | mark (and move on) |
| `Enter` | `Enter` | install the marked packages, else the selected one; on the update row, update |
| `d` | `Ctrl+H` | remove (marked or selected, installed only) |
| `s` | `Ctrl+S` | sort: repo / name / size (pending), relevance / name / repo / updated / votes (search) |
| `[` `]` | `Ctrl+Shift+F` `Ctrl+F` | filter |
| `r` | `Ctrl+R` | check for updates again |
| `H` `L` | `Ctrl+Tab` | other launcher tab |
| `Esc` | `Esc` (leaves search) | clear marks, else close |

**Table.** The filter row (`all · official · aur · installed`, sort shown on the right) sits over the column header.
- No query: pending updates (`checkupdates`, `paru -Qua`; the lists and the time are kept in
  `~/.local/state/quickshell/updates-checked`, so a reload shows them without checking again within the hour), with
  old → new, repo (`core` red: boot-critical) and the new version's download size (expac over checkupdates' own fresh
  databases). The top row updates what the filter shows: all (`paru -Syu`), official (`paru -Syu --repo`, still a
  full repo upgrade), AUR (`paru -Sua`).
- `installed` with no query: what you installed on purpose (`pacman -Qe`), the place to remove things from.
- Typing: repos are searched in memory over an expac index of every sync package (~0.2 s to build, reloaded when the
  tab opens if older than 10 min and after every job), so it filters per key and offline; the AUR through its search
  API (first word, the rest filtered here, 300 ms after the last key). Exact name, name prefix, name, description;
  official before AUR, AUR by popularity. Columns: version (installed → available when different), repo, votes or ✓
  for installed, last update. Out-of-date AUR packages are red. 300 rows at most; the footer counts all.
- The selected package's details (`pacman -Si`, `paru -Sai`) show in the preview card.
- Busy states cycle dots like the Bluetooth scan: "checking...", "searching AUR...", a starting job.

**A job** (update, install, remove) goes: confirm (two buttons; `Enter`/`Esc`) → AUR review if it builds AUR packages
→ the sudo password, typed in the launcher's field (masked, ●) → the live log.
- The job runs `scripts/update_job.sh` in its own user unit (`systemd-run --user`, `qs-update-<time>`), outside
  Quickshell's process tree, so a reload or crash can't kill pacman mid-transaction; Quickshell follows the log
  (`tail -F`) and reattaches after a reload (`$XDG_RUNTIME_DIR/quickshell/update/job.json`). A unit that vanishes
  without its exit line is reported as stopped.
- The password goes through a FIFO in that 0700 folder (0600, deleted once read), is held in an unexported shell
  variable, checked with `sudo -S -k -v` (a wrong one asks again: 3 misses lock sudo for a while), then piped into
  paru's first sudo (`--sudoflags -S`, `--sudoloop`); sudo's timestamp covers the rest. It never reaches argv, the
  environment or the log. paru runs with `--noconfirm`; nothing is ever handed to a terminal.
- The log: progress from `(n/m)` and `==> Making package` lines, errors red, warnings yellow, following the end
  unless scrolled. Saved in full to `~/.local/state/quickshell/updates/<time>.log`. `Esc` hides the launcher and the
  job keeps going; a notification reports the result (click: back to the tab). `Enter` dismisses a finished job.
- While the job waits on you (review, password), `Esc`, a click outside or `SUPER+SPACE` asks "The update is waiting
  for you" (Leave cancels it, Stay goes back).

**AUR review.** For each AUR package the job builds, the asked-for ones and the AUR dependencies paru would build with
them, `scripts/aur_review.sh` fetches paru's clone
(`~/.cache/paru/clone/<pkgbase>`, cloned the first time as paru would) and diffs every file but `.SRCINFO` from the
commit you last approved (`~/.local/state/quickshell/aur-reviewed.json`), else from the clone's HEAD (your last build),
to the new HEAD; a first install shows every file in full. The diff is in the preview card. `Enter` approves (the
commit and maintainer are kept), `x` / `Ctrl+H` skips (an update `--ignore`s it, an install leaves it out); the job then
runs with `--skipreview`.
- Dependencies come from `scripts/aur_deps.sh`: every depends/makedepends/checkdepends that isn't installed
  (`pacman -T`, provides count) or in the official repos, resolved on the AUR by name, else by the first package that
  provides it (what `paru --noconfirm` picks), and followed down. They're listed after the asked-for packages as
  "dependency of …". Skipping one skips the packages it's built for, and a dependency left with nothing to build
  for is skipped too. If the AUR can't be asked, each package gets a "couldn't check its AUR dependencies" badge.
- Badges from the AUR API: new (under 30 days), orphaned, maintainer changed since your approval, under 10 votes,
  flagged out of date.
- Flagged lines (yellow, with the reason under them) come from `services/system/aurRules.js`: regex rules over the
  added lines (plain http, raw IPs, paste/file hosts, `curl | sh`, `base64 -d`, `eval`, hex escapes, inline
  scripts, `sudo`, sockets, setuid, `systemctl`/`crontab`, home folders, writes outside `$pkgdir`, a checksum replaced
  by `SKIP`, a new download host) and a note on any new or changed `.install`. They catch the obvious; anything
  obfuscated gets past them, so they never block.

## Hiding apps
There's no hide list in the launcher. `DesktopEntries` already skips entries with `NoDisplay=true` or
`Hidden=true`, and an entry in `~/.local/share/applications/` shadows the system one with the same id.
`scripts/hide_app.sh <id>...` (and `Ctrl+H`) writes that entry:
- a system app is copied there with `NoDisplay=true` and a first-line marker comment; it keeps `MimeType`, so
  `xdg-open` still uses the app
- an existing user entry is edited in place (a linked one, like `feh.desktop`, is edited at its target)
- `hide_app.sh --unhide <id>...` deletes a marked copy, or removes the `NoDisplay=true` line from your own entry
- `!hidden` in the launcher (first or last word, like a bang; it's also in the `!` list) lists every entry there with
  `NoDisplay=true`, filtered by the rest of the query. `Enter` runs `--unhide` on the selected one and keeps the
  launcher open; the list reloads and the app reappears once `DesktopEntries` rescans. Entries the script didn't make
  (Waydroid's Android apps, wine extensions, `helium`, `feh`, ...) are marked "your own entry": unhiding those only
  drops their `NoDisplay=true` line.

Hidden on 2026-11-11: lstopo, cmake-gui, uuctl, scrcpy-console, electron36, electron37, bssh, bvnc, avahi-discover,
assistant, qdbusviewer, linguist, designer, qv4l2, qvidcap, rofi, rofi-theme-selector. These files live outside
dotfiles (see `SYMLINKS.md`), so a fresh install needs the command rerun.

## Notes
- Focusing a window waits 80 ms after the launcher hides: Hyprland gives focus back to the previous window when an exclusive-keyboard layer closes, which undid a focus sent while it was still open.
- Qt's JS engine has no `Array.prototype.flatMap`, and QML list properties (`list<string>`, `var` lists from `UserConfig`) aren't plain arrays: wrap them in `Array.from` before `concat`/`map`.
- `mode` is a binding on `tab` and `query`; `_refresh()` (their change handlers) calls `_modeFor()` itself because the binding may not have updated yet when the handler runs. Same trap in `LauncherPackages.onStepChanged`, which reads `step` rather than `password`.
