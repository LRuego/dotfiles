# Quickshell pickers

The clipboard (`SUPER+V`) and emoji (`SUPER+.`) pickers, plus `Picker.qml`, the base they and the launcher
(`components/launcher/`) are built on. Same look and keys as the launcher: centered a quarter down the focused monitor, the search
field always has focus, tab chips at the top right, key hints in the footer. They replace the rofi clipboard binds and
hypremoji.

## Files
- `Picker.qml`: the base every picker is built on, like `components/base/Menu.qml` for the bar menus. It has the
  search row, a list (`listDelegate`, `columns: 1`) or grid (`gridDelegate`, `columns` > 1), a `below` slot, the
  footer, the selection, every shared key (see Keys), opening with the focused window recorded (`show()`, `opening`),
  and `copy(command, stdin, paste)`, which closes, copies and pastes. A picker sets `items`, `tabs`, `hints` and its
  delegates; it handles `activated(index, shift)` and adds its own keys through `keyHook(event, nav)` (return true
  when handled). The UI state (open, query, tab, selection, search mode) lives here; the services hold only data.
  Also: `navigable: false` (always searching, Tab left to `keyHook`; the launcher's apps, run and files tabs),
  `keyProp` (the row property the list matches rows by), `userMoved` (the selection was moved by keys or hover since
  the query changed), `closeHook` (asked before `Esc`, a click outside or a toggle closes it; return true to stay),
  `password` (masks the field), `navPlaceholder`, and an `above` slot between the search row and the results.
- `PickerRow.qml`: one list row: theme icon or Nerd Font glyph, title, dimmed subtitle, a tag ("core", "AUR"), pin
  mark, running dot. Used by the clipboard picker and the launcher.
- `PickerWindow.qml`: the overlay window (layer namespace `layerName`, exclusive keyboard while `open`, fixed size with a
  mask, 110 ms fade/scale, `ClickAway` so clicking outside closes it without swallowing that click) with the panel column and the preview card on
  the right (`previewVisible`, `previewTitle`, `previewInfo`, `previewBody`). `panelMaxWidth` sets the window's width
  for a panel that changes width (the launcher's packages tab), so the surface never resizes.
- `PickerSearch.qml`: glyph (in a fixed 24 px box, so the field doesn't move when it changes), text field and tab chips (`emoji: true` draws a chip with Noto Color Emoji, `glyph: true`
  a one-character chip, `icon` an SVG, `tip` a hover tooltip). `password: true` masks the field with ●.
- `PickerFooter.qml`: key hints, plus a left text (the emoji picker's name bar). `PickerRule.qml`: the 1 px divider.
- `ClipboardPicker.qml` + `services/ui/ClipboardService.qml` (cliphist, thumbnails, pins, preview, copy and delete
  commands): clipboard picker, namespace `quickshell-clipboard`.
- `EmojiPicker.qml` + `services/ui/EmojiService.qml` (the tables, search, recents, tones): emoji picker (with Nerd
  Font glyphs and symbols), namespace `quickshell-emoji`. The sets, tone row and picked row are the picker's.

All three windows are created once in `shell.qml`; opening only shows them. Each picker owns its `GlobalShortcut`s and
`IpcHandler`. The text preview is fetched through `lib/LatestProcess.qml` (newest request wins).

## Opening
Hyprland binds `SUPER+V`, `SUPER+SHIFT+V` and `SUPER+.` to `hl.dsp.global("quickshell:clipboard" | "clipboardImages" | "emoji")`.
`hypr/hyprland.lua` has a layer rule for both namespaces (blur, `ignore_alpha`, `no_anim`). IPC:
```
qs ipc call clipboard toggle | open | images | close
qs ipc call emoji toggle | open | close
qs ipc call emoji glyphs | symbols  # opens on that set
qs ipc call emoji search "thumbs"   # opens with the query filled in
```

## Pasting
Emoji: `Enter` copies, closes, and pastes into the window that had focus when the picker opened, as hypremoji did;
`Shift+Enter` only copies. Clipboard is the other way round: `Enter` (and a click or `Ctrl+1…9`) only copies,
`Shift+Enter` pastes. The paste:
`HyprlandService.pasteInto()` waits 80 ms for the layer to go (keys sent while it holds the keyboard would go to it),
then sends `hl.dsp.send_shortcut` Ctrl+V to that window, or Ctrl+Shift+V for `UserConfig.pasteShiftClasses` (ghostty,
kitty, foot, Alacritty). The paste waits until `wl-copy` has exited, so big images are on the clipboard first.
With no focused window (empty workspace) it only copies.

A window only gets the clipboard while it has keyboard focus (Wayland), so pasting into an unfocused window sends the
keys but not the text; that's why it pastes after focus is back on the window, not while the picker is open.

## Clipboard
Tabs **text · images · pinned**, drawn as Phosphor icons like the launcher's (`Assets.textIcon`, `imageIcon`, `pinIcon`; named on hover) (`Ctrl+Tab`, `Alt+1/2/3`, or click). `SUPER+V` opens on text, `SUPER+SHIFT+V` on images.
- History is `cliphist list` (run on every open, previews 400 characters wide), newest first. cliphist itself is fed by
  the `wl-paste --watch cliphist store` lines in `hypr/hyprland.lua` (1000 items).
- Text rows: link 󰌷, path , else 󰅍. cliphist's list folds newlines, so the preview card decodes the selected entry
  (60 ms debounce, first 20000 bytes) and shows it with a line and character count. The card scrolls (mouse wheel,
  or `l` to focus it, then `j`/`k`, the arrows, `g`/`G`; `h` goes back to the list) and starts at the top per entry.
- Links: `o` (`Ctrl+O`) opens a link entry in the launcher's browser (`launcherBrowser`), a path entry with
  `xdg-open`, and other text at its first link; links in a rendered Markdown preview open on click. Both close the picker.
- Markdown: cliphist keeps no MIME type (and apps copy Markdown as `text/plain`), so the preview guesses from the text: a
  code fence or table divider, or two different weaker marks (heading, list, task, link, `**bold**`, inline code,
  quote); a lone `# ` line only counts before a blank line, so shell/YAML comments don't. Scripts (`#!`), HTML and
  code-heavy text never count. A match renders as Markdown with `markdown` in the info line; `m` (`Ctrl+M`) switches it
  to raw and back. Images render as their alt text (nothing is fetched); a fence the 20000-byte cut left open is closed.
  Sentence punctuation after a link (`.`, `,`, `?` …) is left out of what `o` opens.
- Images: a 4-column grid of thumbnails, made by `scripts/clip_thumbs.sh` into `$XDG_RUNTIME_DIR/quickshell/clip-thumbs/`
  (`<id>.png`, at most 480 px, ~100 ms each the first time, then reused until logout; ones gone from history are deleted).
  The full images are 2 MiB 4K screenshots, so only thumbnails are kept. The preview card draws the thumbnail with the
  type, size and dimensions.
- Search: every word must appear in the entry (any case); order stays newest first. Images match on `image`, the
  type, dimensions or size.
- Pins (`p`, like clipse, or `Ctrl+S`): saved in `~/.local/state/quickshell/clipboard.json`, pinned images as files in
  `~/.local/state/quickshell/clip-pins/`, so they outlive cliphist's 1000-item cap and `cliphist wipe`. History entries
  that match a pin (same preview text, or the image it was pinned from) show the pin mark.
- `d` (or `Ctrl+H`) deletes the entry from cliphist (and its pin); on the
  pinned tab it unpins.
- Image actions: `Space` opens the image in feh, `e` in the image editor (`components/editor/`; Ctrl+S saves to
  `~/Pictures/Screenshots`, Esc copies the edit; webp and other formats Qt can't read go through a PNG), `t` copies the text or QR code in it (`scripts/ocr.sh read`, the SUPER+SHIFT+A text extractor's reading), `s` saves it
  to `~/Pictures/Clipboard/` with a notification. History images are decoded once to
  `$XDG_RUNTIME_DIR/quickshell/clip-open/`; pins use their own file. All but saving close the picker.

## Emoji
- Data: `assets/emoji.tsv` from `scripts/build_emoji.py`: Unicode's `emoji-test.txt` (order, groups, names) and
  CLDR's English annotations (keywords), only what `NotoColorEmoji.ttf` can draw (its cmap and GSUB ligatures), skin
  tones folded under their base. 1914 emoji, 313 with tones (Unicode 17, noto-fonts-emoji 2.051). Rerun after a font
  or Unicode update; nothing is downloaded at runtime.
- Tabs are the sets: **emoji · symbols · glyphs** (`[` / `]`, `Alt+1/2/3`, or the chips on the right). Each set is
  one scrolling grid (10 columns, about 7 rows visible, emoji drawn with `Noto Color Emoji`) with a header per category,
  so the categories are sections, not filters: Recent (the set's 20 most used, when it has any), then the categories.
  The top section's header stays pinned above the list (`EmojiSectionHead.qml`), and the next one pushes it up.
- The strip under the search row lists the set's categories (🕘 recent, smileys, people, animals, food, travel,
  activities, objects, symbols, flags for emoji). It lights the section at the top of the list as you scroll; a click
  (or `H` / `L`) jumps to a section and puts it at the top. `j` / `k` run across section boundaries.
- The list is `Picker`'s list mode with rows of cells and header rows (`listHeight` set from their heights); the
  picker keeps its own cell cursor, and the base's `selected` follows it as the cell's row. Browse layouts are built
  once per set and rebuilt only when recents change.
- Search covers the current set; the query stays when you switch sets. Hits stay under their category headers, and a
  category comes where its best hit ranks, so the best match is first: name equal, name start, a name word start, a
  keyword start, then name anywhere; every query word must start a word of the name or keywords. Recent use breaks
  ties. Each set's words are one string scanned with `indexOf` (~1 ms for the 10,610 glyphs; looping over word arrays
  took 15–60 ms, and `fzf --filter` 5–16 ms for the process alone). A strip chip clears the query.
- The footer shows the selected item's name and keywords.
- `t` on an emoji with skin tones lists the base and its five tones; `Enter` there picks one and remembers it for
  that emoji (the grid then shows it); `Esc`/`t` goes back.
- It always opens on emoji at the top; each set keeps its place while the picker is open.
- Glyphs: every Nerd Font icon in JetBrainsMono Nerd Font (10,610), from `assets/glyphs.tsv`
  (`scripts/build_glyphs.py`). Sections are the icon sets (md, fa, cod, dev, oct, weather, linux, other for the small
  ones). Search matches the name with or without its prefix (`clipboard` finds `md-clipboard`). The footer shows the
  name, code point and set; `y` copies the name instead of the glyph (no paste, kept in cliphist).
- Symbols: 530 Unicode characters the font draws, from `assets/symbols.tsv`: arrows, math, punctuation, Greek,
  superscripts, currency, box drawing, shapes. Search by Unicode name (`degree`, `em dash`).
- Glyphs and symbols use the same recents as emoji; each set's Recent section lists its own.
- Picking several: `Space` adds the selected item to a row above the footer (from any set, a count shows on the cell),
  `Backspace` drops the last, `Esc` clears the row. `Enter` then pastes the whole row and records each item.
- Emoji, glyphs and symbols are copied with `wl-copy --sensitive`, so cliphist doesn't store them (it skips anything with
  `CLIPBOARD_STATE=sensitive`); the picker's own recents are the emoji history.
- Recents: last 20 uses per emoji, score Σ 0.5^(age in days / 7) like the launcher's apps, 20 shown. Saved with the
  tones to `~/.local/state/quickshell/emoji.json`. `d` (or `Ctrl+H`) forgets one.

## Keys
Both pickers open in **navigation**: letters are commands and never reach the field (it shows "Tab to search" and its
glyph is dimmed). `Tab` switches to **search**, where typing filters; `Tab` or `Esc` goes back to navigation and keeps
the filter. The arrows, `Enter` and the `Ctrl`/`Alt` keys work in both.

| Key | Clipboard | Emoji |
|---|---|---|
| `Tab` | search / back to navigation | search / back to navigation |
| `j` `k` (`↓` `↑`, `Ctrl+J/K`, `Ctrl+N/P`) | move (a row in the grid) | move a row |
| `h` `l` (`←` `→`) | move in the images grid; text: `l` focus the preview, `h` back to the list | move |
| `g` / `G` | first / last | first / last |
| `H` / `L` (`Alt+H` / `Alt+L` in search too, `Ctrl+Shift+Tab` / `Ctrl+Tab`) | previous / next tab | previous / next section |
| `[` / `]` | | previous / next set (emoji, symbols, glyphs) |
| `Enter` / `Shift+Enter` | copy only / paste | paste / copy only |
| `Alt+1/2/3` | text / images / pinned | emoji / symbols / glyphs |
| `Ctrl+1…9` | copy that item | paste that emoji |
| `p` (`Ctrl+S`) | pin / unpin | |
| `d`, `x`, `Delete` (`Ctrl+H`) | delete (unpin on pinned) | `d`: forget a recent one |
| `t` | | skin tones / back |
| `Space` (`Ctrl+O`) | images: open in feh | add to the picked row |
| `Backspace` | | drop from the picked row |
| `e` (`Ctrl+E`) | images: edit in the image editor | |
| `s` | images: save to `~/Pictures/Clipboard/` | |
| `m` (`Ctrl+M`) | Markdown preview: raw / rendered | |
| `o` (`Ctrl+O`) | text: open the link (browser) or path (`xdg-open`) | |
| `y` | | glyphs: copy the name |
| `Ctrl+U` | clear the query | clear the query |
| `Esc` | leave search, else close | back from tones, leave search, clear the picked row, else close |

In search, `Delete` only deletes the entry with the cursor at the end of the query, and `←` `→` move the text cursor
on the text and pinned tabs.

Hovering selects only when the mouse actually moves, as in the launcher; for 250 ms after the window opens or the
items change, hover is ignored (rows shifting under a still cursor report it at a new place). A change of items also
scrolls the list back to the selection.

The rofi config these replaced (clipboard scripts, themes, the old launcher theme) is kept on the `rofi-legacy` branch.
