# Hyprland Dotfiles (Tokyo Night)

Personal configuration files for my Arch Linux workstation.

## Overview

*   **OS:** Arch Linux
*   **WM:** Hyprland
*   **Terminal:** Ghostty + Zsh + Starship
*   **Editor:** Neovim (LazyVim-based custom config)
*   **Launcher:** Quickshell launcher (`SUPER+SPACE`), clipboard (`SUPER+V`) and emoji (`SUPER+.`) pickers
*   **File Manager:** Yazi, with Nemo as an optional GUI
*   **Shell/UI:** Quickshell (Bar, Menus, Notifications)
*   **Theme:** Customized [Tokyo Night](https://github.com/folke/tokyonight.nvim)
*   **Icons:** [Phosphor](https://phosphoricons.com) (Fill, a few Regular), listed in `quickshell/assets/icons/icons.tsv` and built by `quickshell/scripts/build_icons.py`

## Key Features

### 🛠️ Quickshell: A Reactive Desktop Environment
Built with a custom QML-based shell for high-performance and deep system integration.
*   **"Peek" & "Focus" UX:** Holding `L_ALT` (via a custom `InputService`) expands the bar to reveal hidden modules (GPU, VRAM) and secondary metrics like temperatures.
*   **Dynamic UI Expansion:** Modules like `SystemResources` and `Volume` physically expand their width to reveal more info when hovered or in Peek Mode.
*   **Advanced Input Handling:** Bypassing Wayland limitations by reading `/dev/input` directly via `evtest`, enabling global Tap, Hold, and Double-tap gestures.

### 🔎 Launcher
*   **Spotlight-style search:** `SUPER+SPACE` opens a centered launcher on the focused monitor. Apps are matched with `fzf` and ranked by how often and how recently you use them; pinned apps lead the empty view.
*   **Running apps and windows:** Enter focuses an app's existing window; Shift+Enter starts a new one. An app with several windows lists them, and open windows whose title matches the query come after the apps.
*   **More than apps:** typing a number runs `qalc` (math, units, currency) and `!yt`/`!aw`/… bangs search the web. `Ctrl+Tab` (or `Alt+1…4`) switches between the **apps**, **run** (shell commands, with history and Tab completion), **files** (`fd` under home, with a preview card) and **packages** tabs.
*   **Packages:** pending updates and a search of the official repos and the AUR in one table. Updates, installs and removes run as background `paru` jobs with the sudo password typed in the launcher, and AUR packages are reviewed first, along with the AUR dependencies they pull in (PKGBUILD diff since the last approval, flagged lines). Details in `quickshell/components/launcher/README.md`.
*   **Clipboard and emoji:** `SUPER+V` lists the cliphist history (text, an image grid, pins), `SUPER+.` emoji, Unicode symbol and Nerd Font glyph tabs, each one scrolling grid with category sections, plus search, skin tones and picking several at once. Both open in hjkl navigation (`Tab` to search); an emoji pastes into the window you were in, a clipboard entry copies (`Shift+Enter` pastes). Details in `quickshell/components/picker/README.md`.

### 📸 Capture: screenshots, text, colors, recordings
*   **One overlay, four keys:** `SUPER+SHIFT+S` screenshot, `SUPER+SHIFT+A` text, `SUPER+SHIFT+P` color, `SUPER+SHIFT+R` record. The screen freezes on every monitor; hover a window and it lights up with its app, title and size, click the desktop for the whole monitor, or drag a region. `1`–`4` switch modes, `Tab` toggles the mode's option, the HUD at the bottom shows what a click would do. The monitors act as one desktop: a drag can cross them.
*   **Screenshots** are edited on the frozen screen, like ShareX: after a pick the region keeps handles to resize it and the HUD becomes the editor's toolbar (arrows, boxes, text, numbered markers, blur or pixelate, highlight, brush, crop, with satty's keys), across both monitors; Enter copies, Ctrl+S saves (`Tab` before picking instead: saved to `~/Pictures/Screenshots` and copied straight away). Image files open in the same editor in a window (`qs ipc call editor open FILE`: the clipboard picker's `e`, feh, the Tower dock). Details in `quickshell/components/editor/README.md`.
*   **Text:** drag over text to copy it (tesseract, tuned for the dark theme; `Tab` joins it into one line), or click one of the QR codes found on screen, which get viewfinder corners and a preview of what they hold (a link, a Wi-Fi network): a click opens it (a link in the browser), Shift+click copies it. In the `SUPER+V` image grid, `t` reads a clipboard image.
*   **Colors:** a loupe shows the pixels under the pointer; click copies HEX, RGB or HSL (`Tab`).
*   **Recording:** gpu-screen-recorder in its own user unit (a Quickshell reload doesn't stop it) with desktop audio (`a`) and mic (`m`) toggles, or a GIF (`Tab`); a pill shows the time and a stop button, and the file is copied so it pastes into a chat as an upload. Details in `quickshell/components/capture/README.md`.

### 🔔 Notifications
*   **Own notification daemon:** popups (at most five, spec timeouts, critical ones stay) and a notification center with one card per app, newest first; apps that replace a notification (progress, now playing) update it in place.
*   **History and unread:** history is kept across reloads, and the bell counts messages newer than the center's last open.
*   **Updates row:** the center's bottom row shows pending updates (official and AUR) and opens the launcher's packages tab.
*   **Shell notifications:** USB, Tailscale, VNC, The Tower and Taildrop post through the same service, grouped by source; Taildrop files get copy/open buttons. Details in `quickshell/components/notifications/README.md`.

### 🎮 Gaming Mode Sync
*   **Automatic Trigger:** Detection of Feral GameMode (`gamemoded`) via `GamemodeService`.
*   **Environment Sync:** Automatically changing Hyprland border colors, group-bar colors, and Bar accent colors (Blue → Purple) when a game starts.

### 📡 Tailscale & Taildrop
*   **Peer Browser:** Custom QML menu listing peers, their OS (with icons), and "Last Seen" status.
*   **Taildrop Previews:** Integration with your Taildrop service to show image previews directly in notifications when receiving files.
*   **VNC over Tailscale:** `wayvnc.service` listens on the Tailscale IP only (no LAN exposure). A bar icon and menu show viewers (named from Tailscale peers), let you disconnect them, and pick what's captured (all monitors or one).

### 🗼 The Tower module
*   **Tower menu:** a bar icon and menu for The Tower (Android idle game in Waydroid): Auto-Run / Auto-Gem toggles, run status and the daemon's logs.
*   **Requires towersuite:** the menu is only the front end. It needs `towerd.service` from the separate `~/Agents/towersuite` repo running; the paths it uses are set in `quickshell/core/UserConfig.qml` (`towerService`, `towerDaemon`, `towerStatusFile`). That repo's README ("Used by Quickshell") lists the values.
*   **Workspace 5:** Hyprland rules open Waydroid and Project Rend (as a group) on workspace 5 (`towerWorkspace`); the menu's Launch opens whatever is missing, Helium inside Rend's group. Dock, game and Rend's group share one border, and the group's tab bar is hidden (SUPER + TAB still switches it). towerd's crash recovery runs the same launch with `qs ipc call tower layout`.

## Structure

*   **Architectural Standard:** All Quickshell logic follows a strict "Pure Data Service" layer (raw data only) and a "Component Helper" layer (UI mapping), ensuring the system is modular and maintainable.
*   `hypr/`: Hyprland configuration, keybindings, and custom scripts.
    *   `hyprsplit/`: Per-monitor workspaces.
*   `quickshell/`: Programmable QML environment handling the status bar, system menus, tooltips, and notification daemon.
*   `nvim/`: Neovim Lua configuration.
*   `ghostty/`: Terminal emulator config.
*   `.zshrc`: Shell configuration.
*   `yazi/`: TUI file manager config. `yazi-folder.desktop` makes yazi (in ghostty) the folder default, so `xdg-open <folder>` and apps' "open folder" use it; Save/Open dialogs use it through `xdg-desktop-portal-termfilechooser`.
*   `zathura/`: PDF viewer config.
*   `wayvnc/`: VNC server config (address/port) for `systemd/user/wayvnc.service`.
*   [`SYMLINKS.md`](SYMLINKS.md): where each of these is linked on the system.

## Acknowledgements

*   **Privacy Dots:** Quickshell's mic/camera/screen-share detection started from [privacy-dots](https://github.com/alvaniss/privacy-dots), originally by alibaghernejad; `PrivacyService` now watches PipeWire links and camera device opens itself.
*   **Phosphor Icons:** UI icons by [Phosphor](https://phosphoricons.com) (MIT).
* **Taildrop:** A systemd service that automatically receives files via Tailscale and triggers notifications with image previews.
*   **Tokyo Night:** Theme palette by [folke](https://github.com/folke/tokyonight.nvim).
