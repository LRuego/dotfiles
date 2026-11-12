# InputService

`InputService.qml` is a singleton service that provides a high-level API for global keyboard events within Quickshell. It bypasses standard Wayland input limitations by reading directly from raw input devices using `evtest`.

## Setup & Permissions

For `InputService` to function, the user running Quickshell must have read access to the raw input devices in `/dev/input/`.

### 1. Install evtest
Ensure `evtest` is installed via your distribution's package manager (e.g., `apt`, `dnf`, `pacman`, `zypper`).

### 2. Configure Permissions (udev)
The most secure and modern way to grant access without using the `input` group is via a `udev` rule using the `uaccess` tag. This grants the active logged-in user permission to read the device.

Create a new udev rule file (e.g., `/etc/udev/rules.d/99-quickshell-input.rules`):

```udev
# Grant the active session user read access to all keyboard devices
SUBSYSTEM=="input", ENV{ID_INPUT_KEYBOARD}=="1", TAG+="uaccess", TAG+="seat"
```

**Why these tags?**
- `TAG+="uaccess"`: Tells systemd-logind to apply an ACL giving the current user `rw` access.
- `TAG+="seat"`: (Required on some systems, especially with custom session managers) Ensures the device is associated with your hardware seat so `logind` knows which user is "active".

After creating the file, apply the changes:
```bash
sudo udevadm control --reload-rules && sudo udevadm trigger
```

### 3. Verification
You can verify the permissions are correctly applied by checking the ACLs on your keyboard's event node:
```bash
# Replace eventX with your actual keyboard node (e.g., event12)
getfacl /dev/input/eventX
```
The output should show `user:yourusername:rw-`.

## How it Works

### 1. Keyboard Discovery
At startup, and after a udev `add` event (debounced), the service lists every `/sys/class/input/event*` node that udev
marks `ID_INPUT_KEYBOARD=1`.
- It skips nodes named "Power Button", "virtual device", "Consumer Control" or "Mouse".
- Watchers are kept per device path in `_watchers`; a path that already has a live watcher is never watched twice.

### 2. Device Monitoring
For every discovered keyboard, a `keyboardWatcher` component is created. This component spawns an `evtest` process for the specific `/dev/input/eventX` path.
- **stdout Parsing**: The service parses the raw output of `evtest` using a `SplitParser`.
- **Event Filtering**: It looks for `KEY_` patterns and their values:
    - `value 1`: Key Pressed.
    - `value 0`: Key Released.
    - `value 2`: Auto-repeat (intentionally ignored to prevent duplicate triggers).

### 3. Hotplug and Recovery
- A udev `remove` event destroys that device's watcher at once, so a reconnect on the same node gets exactly one new watcher.
- If `evtest` exits on its own (permission loss, device gone), the watcher retries after 2 seconds, up to 5 times, then gives up and removes itself.
- The retry counter only resets once `evtest` has printed output, so a device that never opens can't retry forever.

### 4. Modifier Tracking
Each watcher remembers which keys are down on its keyboard. `shiftCount`, `ctrlCount`, `altCount` and `superCount` are recounted from all live watchers, and `shiftHeld`, `altHeld` etc. are true while any Left or Right key of that kind is down. When a watcher's process exits or the keyboard is removed, its keys are released, so a modifier can't get stuck.

### 5. Chords
Pressing any key while another is down marks the held key as chorded and cancels its pending hold. Gestures use this so Alt+Tab never counts as an Alt hold or tap.

## Public API

| Function | Description |
|----------|-------------|
| `onHold(key, interval, onHeld, onReleased)` | `onHeld` fires after the key is held alone for `interval` ms; `onReleased` fires when that hold ends. Another key pressed first cancels it. |
| `onDoubleTap(key, interval, callback)` | Fires on two taps within `interval` ms. A tap is a press shorter than `tapMaxMs` (250 ms) with no other key pressed. |
| `connectKey(key, onPress, onRelease)` | Low-level press/release handlers; `onRelease` receives `{ time, chorded }`. |
