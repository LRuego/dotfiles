# Symlink Map

Repo paths (relative to this directory) and where they are linked on the system. Nothing is installed automatically; create these by hand with `ln -s`.

## Whole-directory links (`~/.config/<name>` -> `<name>/`)

| Repo path | Link |
|---|---|
| `feh/` | `~/.config/feh` |
| `ghostty/` | `~/.config/ghostty` |
| `hypr/` | `~/.config/hypr` |
| `lazygit/` | `~/.config/lazygit` |
| `nvim/` | `~/.config/nvim` |
| `quickshell/` | `~/.config/quickshell` |
| `satty/` | `~/.config/satty` |
| `starship/` | `~/.config/starship` |
| `wayvnc/` | `~/.config/wayvnc` |
| `xdg-desktop-portal/` | `~/.config/xdg-desktop-portal` |
| `xdg-desktop-portal-termfilechooser/` | `~/.config/xdg-desktop-portal-termfilechooser` |
| `yazi/` | `~/.config/yazi` |

## Per-file links

| Repo path | Link |
|---|---|
| `.zshrc` | `~/.zshrc` |
| `zathura/zathurarc` | `~/.config/zathura/zathurarc` |
| `zathura/atheme` | `~/.config/zathura/atheme` |
| `eza/theme.yml` | `~/.config/eza/theme.yml` |
| `feh/feh.desktop` | `~/.local/share/applications/feh.desktop` (runs `feh-fit`) |
| `yazi/yazi-folder.desktop` | `~/.local/share/applications/yazi-folder.desktop` (folder default: `xdg-mime default yazi-folder.desktop inode/directory`) |
| `systemd/user/bt-agent.service` | `~/.config/systemd/user/bt-agent.service` |
| `systemd/user/qalc-rates.service` | `~/.config/systemd/user/qalc-rates.service` |
| `systemd/user/qalc-rates.timer` | `~/.config/systemd/user/qalc-rates.timer` |
| `systemd/user/taildrop.service` | `~/.config/systemd/user/taildrop.service` |
| `systemd/user/wayvnc.service` | `~/.config/systemd/user/wayvnc.service` |

`systemd/scripts/` holds scripts the units run in place (not linked anywhere).

Enabling a unit (`systemctl --user enable <unit>`) creates its own links in `~/.config/systemd/user/*.wants/`. Those are generated state and are not tracked.

## Not tracked

Live files in `~/.config` and `~/.local` with no copy in this repo: `mimeapps.list`, `user-dirs.dirs`, `autostart/`, and `~/.local/share/applications/`.
