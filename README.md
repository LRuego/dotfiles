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

## Key Features

### 🛠️ Quickshell: A Reactive Desktop Environment
Built with a custom QML-based shell for high-performance and deep system integration.
*   **"Peek" & "Focus" UX:** Holding `L_ALT` (via a custom `InputService`) expands the bar to reveal hidden modules (GPU, VRAM) and secondary metrics like temperatures.
*   **Dynamic UI Expansion:** Modules like `SystemResources` and `Volume` physically expand their width to reveal more info when hovered or in Peek Mode.
*   **Advanced Input Handling:** Bypassing Wayland limitations by reading `/dev/input` directly via `evtest`, enabling global Tap, Hold, and Double-tap gestures.

### 🔎 Launcher
*   **Spotlight-style search:** `SUPER+SPACE` opens a centered launcher on the focused monitor. Apps are matched with `fzf` and ranked by how often and how recently you use them; pinned apps lead the empty view.
*   **Running apps:** Enter focuses an app's existing window; Shift+Enter starts a new one.
*   **More than apps:** typing a number runs `qalc` (math, units, currency) and `!yt`/`!aw`/… bangs search the web. `Ctrl+Tab` switches to the **run** tab (shell commands, with history) and the **files** tab (`fd` under home). Details in `quickshell/components/launcher/README.md`.
*   **Clipboard and emoji:** `SUPER+V` lists the cliphist history (text, an image grid, pins), `SUPER+.` a Noto Color Emoji grid with search, categories and skin tones, plus Nerd Font glyph and Unicode symbol sets and picking several at once. Both open in hjkl navigation (`Tab` to search); an emoji pastes into the window you were in, a clipboard entry copies (`Shift+Enter` pastes). Details in `quickshell/components/picker/README.md`.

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
*   **Workspace 5:** the launcher and layout fix always put Waydroid, Rend and Helium on workspace 5 (`towerWorkspace`), and a Hyprland rule opens Waydroid there. towerd's crash recovery re-runs the layout with `qs ipc call tower layout`.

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

*   **Privacy Dots:** The recording detection logic in Quickshell is powered by [privacy-dots](https://github.com/alvaniss/privacy-dots), originally by alibaghernejad.
* **Taildrop:** A systemd service that automatically receives files via Tailscale and triggers notifications with image previews.
*   **Tokyo Night:** Theme palette by [folke](https://github.com/folke/tokyonight.nvim).
