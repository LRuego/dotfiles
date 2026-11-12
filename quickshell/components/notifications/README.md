# Quickshell Notification System

A fully native notification system for Quickshell, replacing Dunst by claiming `org.freedesktop.Notifications` directly via D-Bus.

## Architecture

### Files
- `NotificationService.qml` — singleton service, D-Bus server, state management, persistence
- `NotificationCard.qml` — popup card component
- `NotificationPopup.qml` — popup window (layer shell, overlay)
- `NotificationCenter.qml` — history panel (layer shell, overlay, slide-in)
- `NotificationCenterCard.qml` — history card component
- `UpdateService.qml` — singleton service, polls for pending pacman/AUR updates
- `UpdatesSection.qml` — updates panel component, embedded at the bottom of NotificationCenter

### Data Flow
```
D-Bus → NotificationServer → NotificationService → popupList → NotificationPopup
                                                 → historyList → NotificationCenter
                                                 → notifications.json (persistence)

checkupdates ─┐
paru -Qua     ├─→ UpdateService → extraUpdates ─┐
pacman -Sl    ┘                 → aurUpdates    ├─→ UpdatesSection → NotificationCenter
                                → checking      ┘
```

## Features

### Popup System
- **App grouping** — multiple notifications from the same app stack into one card with a badge counter instead of flooding the screen
- **Hover pause** — hovering a card pauses its dismiss timer and resumes from where it left off when you leave
- **Image previews** — automatically detects and displays images from screenshots (Satty), file transfers (Taildrop), and `image-path` hints
- **Urgency styling** — critical notifications (`urgency = 2`) render with a red border via `Theme.urgent`, stay until dismissed and show even under DND
- **Expiry** — the app's timeout is honoured (`0` = stays until dismissed, `-1` = `defaultTimeout`); a timeout only hides the popup, the notification stays live and clickable in the center
- **Updates in place** — an app replacing its notification (progress, now playing, `notify-send -r`) refreshes the card without counting as new
- **Left click** — invokes the notification's default action if one exists (e.g. opens the relevant app/conversation)
- **Right click** — dismisses the card immediately
- **Transient support** — notifications marked transient show as popups but are never stored in history
- **Stack limit** — at most `popupsMax` (5) popups at once; the oldest makes room
- **Received files (Taildrop)** — a notification with an `x-taildrop-path` hint (sent by `scripts/taildrop_notify.sh`) gets icon actions on the right: copy path, copy image (images only), open folder, open file. The script also sends a preview: the image itself, or a 512 px thumbnail for PDFs (first page), videos (a frame) and HEIC/AVIF photos, cached in `~/.cache/quickshell/taildrop-thumbs/`. `taildrop_notify.sh --notify FILE` re-sends the notification for a file on disk through the same code.
- **Quickshell's own notifications** — the popup leads with their source ("The Tower", "VNC") above the title and body
- **DND mode** — set `NotificationService.dnd = true` to suppress non-critical popups while still logging to history

### Notification Center
- Right-side panel that slides in with a fade + spring animation
- Grouped by app — each app shows its latest message, summary, and a count badge; the service keeps up to `messagesMax` messages per app
- **Newest-first history ordering** — newest notifications (or updates to existing ones) jump to the top of the list
- Count badge in header — the number of app cards
- Scrollable list for large history
- "Clear all" button wipes history and persists the change
- **Left click** — runs the app rule's action (e.g. the Discord workspace) and the notification's own default action while it is still live; after it closes or a restart only the rule action is left
- **Closing** — dismissing a card or clearing history closes its live notifications for the sending app too
- **Right click** — dismisses a history card immediately — no dismiss button
- **Relative timestamps** — history cards show human-readable relative times (e.g. "5m ago", "2h ago")
- Image preview with "Image deleted" fallback if the file no longer exists
- Frosted glass background via Hyprland `layerrule` blur
- Click-outside to close via `ClickAway` (no pointer grab: the click still lands where it was aimed)
- Popups are instantly dismissed when the center opens

### Updates Section
- Pinned at the bottom of the notification center
- Polls `checkupdates` (official repos) and `paru -Qua` (AUR) every hour, each under a 120 s timeout; on startup only if the last check (kept in `~/.local/state/quickshell/updates-checked`) is over an hour old
- A failed check (offline, database locked, AUR down) shows "Couldn't check: …" instead of "up to date", and keeps the previous list for that source
- Manual refresh button triggers an immediate re-check
- Packages split into `[Official]` and `[AUR]` sections
- `[core]` packages flagged with an urgent dot indicator — these warrant extra caution
- Click any package to copy `paru -S <pkg>` to clipboard
- Partial upgrade warning footer always visible when expanded
- Collapse/expand toggle — state persists in memory across notification center opens/closes
- Shows last checked timestamp
- Scrollable package list capped at 200px, footer always visible below

### Persistence
- History is saved to `~/.local/share/quickshell/notifications.json`
- Restored on startup; a file that won't parse is kept as `notifications.json.bad-<time>` and never overwritten (saving stops for the session); one broken entry is skipped
- The time the center was last open is kept in `~/.local/state/quickshell/notifications-seen`
- Cleared when you use "Clear all" or dismiss individual entries
- Only stores primitives — structure is ready for `FileView` to extend

### Bar Module
- `Notifications.qml` in `components/bar/` — drop-in bar module
- Inbox icon dims when DND is active
- Red dot when `unreadCount > 0`: messages newer than the last time the center was open (opening or closing it marks everything seen; survives reloads)

## Configuration

All tunable values live at the top of `NotificationService.qml`:

| Property | Default | Description |
|---|---|---|
| `defaultTimeout` | `5000` | Popup duration in ms when app sends no expiry |
| `minRemaining` | `500` | Minimum time left after hover resume |
| `historyMax` | `100` | Max apps in history before the oldest is dropped |
| `messagesMax` | `20` | Max messages kept per app; older live ones are closed |
| `popupsMax` | `5` | Max popups stacked at once |
| `dnd` | `false` | Suppress non-critical popups when true |

All tunable values for updates live at the top of `UpdateService.qml`:

| Property | Default | Description |
|---|---|---|
| `panelCollapsed` | `true` | Initial collapsed state of the updates section |

## Dependencies

The updates section requires the following packages:
```bash
sudo pacman -S pacman-contrib   # provides checkupdates
paru                            # AUR helper, must be in PATH
```

## Hyprland Setup

Add to your `hyprland.conf` for blur support on the notification center:
```
layerrule = blur on, match:namespace notifications-center
layerrule = ignore_alpha 0.5, match:namespace notifications-center
```

## Quickshell's own notifications
`NotificationService.notify({ source, title, body, icon, timeout, image, transient, onClick })`:
- `source` ("VNC", "The Tower", "USB", "Tailscale", "Hyprland", "Quickshell") is the app name: each source gets its own popup and history card
- `timeout` in ms (default `defaultTimeout`; `0` keeps it until dismissed); `transient` skips history
- `onClick` runs when the popup or its card is clicked (this session only), e.g. Tailscale's login link

App rules (`appRules`) match the app name or desktop-entry hint, never the summary text.

## Roadmap

### Action Buttons
**Goal:** Display interactive buttons on popup cards for notifications that include actions (e.g. Spotify play/pause/skip, email reply/archive).

- Not drawn on purpose for now: the apps in use (Discord, Chrome/Helium) mostly send only the default click. `actionsSupported` must stay on regardless, since the default click is itself an action.
- Backend: live notifications are tracked in `_live` (actions read from `n.actions`); `invokeDefault()` only handles the `default` action

### DND Toggle
**Goal:** Toggle DND from within the notification center header rather than requiring an external binding.

- `NotificationService.dnd` property already exists
- **UI needed:** A toggle button in the `NotificationCenter.qml` header row, bound to `NotificationService.dnd`

### Updates — Run Upgrade
**Goal:** Button in the updates section footer to run `paru -Syu` directly from the notification center, launching in a terminal.

- `UpdateService.refresh()` already exists for post-upgrade re-check
- **UI needed:** A button in the footer row that runs `paru -Syu` in the user's preferred terminal
