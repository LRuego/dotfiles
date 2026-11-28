// services/input/InputService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    // --- DEBUG ---
    readonly property bool debug: false

    // --- GESTURE TUNING ---
    // A release only counts as a tap when the key was down shorter than this and nothing else was pressed meanwhile.
    readonly property int tapMaxMs: 250

    // --- MODIFIER STATE ---
    // Counts come from every live watcher's held keys, so an unplugged keyboard can't leave a modifier stuck.
    property int shiftCount: 0
    property int ctrlCount:  0
    property int altCount:   0
    property int superCount: 0

    readonly property bool shiftHeld: shiftCount > 0
    readonly property bool ctrlHeld:  ctrlCount > 0
    readonly property bool altHeld:   altCount > 0
    readonly property bool superHeld: superCount > 0

    readonly property var _modifiers: ({
        "KEY_LEFTSHIFT": "shiftCount", "KEY_RIGHTSHIFT": "shiftCount",
        "KEY_LEFTCTRL":  "ctrlCount",  "KEY_RIGHTCTRL":  "ctrlCount",
        "KEY_LEFTALT":   "altCount",   "KEY_RIGHTALT":   "altCount",
        "KEY_LEFTMETA":  "superCount", "KEY_RIGHTMETA":  "superCount"
    })

    // --- POINTER CLICKS ---
    // Fire on any mouse button press / release anywhere, while at least one caller wants them (see watchPointer).
    signal pointerPressed()
    signal pointerReleased()
    property int  _pointerUsers:    0
    property var  _pointerWatchers: []

    // Ref-counted: mice are only watched while something needs clicks (an open click-through menu, a Tower drag).
    function watchPointer(on) {
        root._pointerUsers = Math.max(0, root._pointerUsers + (on ? 1 : -1))
        if (root._pointerUsers > 0 && root._pointerWatchers.length === 0 && !pointerDiscover.running) {
            pointerDiscover.running = true
        } else if (root._pointerUsers === 0) {
            for (let w of root._pointerWatchers) w.destroy()
            root._pointerWatchers = []
        }
    }

    Process {
        id: pointerDiscover
        command: ["bash", "-c", "for dev in /sys/class/input/event*; do udevadm info -q property -p $dev 2>/dev/null | grep -q 'ID_INPUT_MOUSE=1' && echo /dev/input/${dev##*/}; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._pointerUsers === 0) return
                root._pointerWatchers = text.split("\n").filter(p => p !== "")
                    .map(p => pointerWatcher.createObject(root, { devicePath: p }))
            }
        }
    }

    // Only button presses and releases get through grep, so pointer motion never reaches QML. evtest is the process
    // itself (exec), so when it's killed grep sees EOF and exits too; a plain pipeline would leave both behind.
    Component {
        id: pointerWatcher
        Process {
            property string devicePath: ""
            running: true
            command: ["bash", "-c", 'exec stdbuf -oL evtest "$1" 2>/dev/null > >(grep --line-buffered -E "BTN_(LEFT|RIGHT|MIDDLE)\\), value [01]$")', "bash", devicePath]
            stdout: SplitParser {
                onRead: line => line.endsWith("value 0") ? root.pointerReleased() : root.pointerPressed()
            }
        }
    }

    // --- INTERNAL STATE ---
    property var holdTimers:  ({})
    property var keyHandlers: ({})
    // One watcher per /dev/input/eventN
    property var _watchers:   ({})
    // Keys down right now: key → { time, chorded }
    property var _down:       ({})

    // Debounce re-scans triggered by udev so a dongle reconnect (which fires
    // several add events in quick succession) only causes one discoverProcess run.
    Timer {
        id: rescanDebounce
        interval: 500
        repeat:   false
        onTriggered: {
            if (root.debug) console.log("[InputService] Hotplug: running targeted re-scan...")
            discoverProcess.restart()
        }
    }

    // --- HOTPLUG MONITOR ---
    // Watches udev for input subsystem events. A new device schedules a debounced re-scan; a removed one has its
    // watcher destroyed, so a replug on the same node never ends up with two watchers.
    Process {
        id: udevMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--subsystem-match=input"]

        stdout: SplitParser {
            onRead: line => {
                // Lines look like:
                //   UDEV  [timestamp] add      /devices/.../input/eventX (input)
                //   UDEV  [timestamp] remove   /devices/.../input/eventX (input)
                let addMatch    = line.match(/add.*\/input\/(event\d+)/)
                let removeMatch = line.match(/remove.*\/input\/(event\d+)/)

                if (removeMatch) {
                    let removedPath = "/dev/input/" + removeMatch[1]
                    if (root.debug) console.log("[InputService] Hotplug: device removed:", removedPath)
                    let w = root._watchers[removedPath]
                    if (w) w.dispose()
                }

                if (addMatch) {
                    if (root.debug) console.log("[InputService] Hotplug: device added:", "/dev/input/" + addMatch[1])
                    rescanDebounce.restart()
                }
            }
        }

        stderr: SplitParser {
            onRead: line => {
                if (root.debug) console.log("[InputService] udevadm:", line)
            }
        }

        // If udevadm dies for any reason, restart it after a short delay.
        onExited: (code, status) => {
            console.log("[InputService] udevadm monitor exited with code " + code + ", restarting...")
            udevRestartTimer.start()
        }
    }

    Timer {
        id: udevRestartTimer
        interval: 3000
        repeat:   false
        onTriggered: udevMonitor.running = true
    }

    // --- KEY EVENTS ---
    function _onKey(watcher, key, value) {
        if (value === 1) {
            // Any key going down turns the keys already held into a chord and cancels their pending holds.
            for (let other in root._down) {
                if (other === key) continue
                root._down[other].chorded = true
                root.cancelHold(other)
            }
            root._down[key] = { time: Date.now(), chorded: false }
            watcher.held[key] = true
            if (key in root._modifiers) root._recount()
            if (root.keyHandlers[key])
                root.keyHandlers[key].forEach(h => h.onPress && h.onPress())
        } else if (value === 0) {
            let info = root._down[key] ?? { time: Date.now(), chorded: true }
            delete root._down[key]
            delete watcher.held[key]
            if (key in root._modifiers) root._recount()
            if (root.keyHandlers[key])
                root.keyHandlers[key].forEach(h => h.onRelease && h.onRelease(info))
        }
        // value 2 (auto-repeat) intentionally ignored
    }

    // Forgets every key a watcher had down, e.g. when its keyboard goes away mid-press.
    function _releaseAll(watcher) {
        let keys = Object.keys(watcher.held)
        if (keys.length === 0) return
        for (let key of keys) {
            delete root._down[key]
            root.cancelHold(key)
        }
        watcher.held = {}
        root._recount()
    }

    function _recount() {
        let counts = { shiftCount: 0, ctrlCount: 0, altCount: 0, superCount: 0 }
        for (let path in root._watchers) {
            for (let key in root._watchers[path].held) {
                let prop = root._modifiers[key]
                if (prop) counts[prop]++
            }
        }
        for (let prop in counts) if (root[prop] !== counts[prop]) root[prop] = counts[prop]
    }

    // --- HANDLER REGISTRATION ---
    // onRelease receives { time, chorded } for the press it ends.
    function connectKey(key, onPress, onRelease) {
        if (!keyHandlers[key]) keyHandlers[key] = []
        keyHandlers[key].push({ onPress: onPress, onRelease: onRelease })
    }

    // --- HOLD TIMER INTERNALS ---
    function startHold(key, interval, callback) {
        if (holdTimers[key]) holdTimers[key].destroy()
        let t = holdTimerComponent.createObject(root, {
            interval: interval,
            key: key,
            callback: callback
        })
        holdTimers[key] = t
        t.start()
    }

    function cancelHold(key) {
        if (holdTimers[key]) {
            holdTimers[key].stop()
            holdTimers[key].destroy()
            delete holdTimers[key]
        }
    }

    Component {
        id: holdTimerComponent
        Timer {
            property string key: ""
            property var callback: null
            repeat: false
            onTriggered: if (callback) callback()
        }
    }

    // --- PUBLIC API ---

    // onHeld fires once the key has been held alone for interval ms; onReleased fires when that hold ends.
    function onHold(key, interval, onHeld, onReleased) {
        let held = false
        connectKey(key,
            () => {
                startHold(key, interval, () => {
                    held = true
                    onHeld()
                })
            },
            () => {
                cancelHold(key)
                if (held) {
                    held = false
                    onReleased()
                }
            }
        )
    }

    // Two clean taps (short, no other key pressed) within interval ms.
    function onDoubleTap(key, interval, callback) {
        let lastTap = 0
        connectKey(key,
            null,
            (info) => {
                let now = Date.now()
                if (info.chorded || now - info.time >= root.tapMaxMs) {
                    lastTap = 0
                    return
                }
                if (now - lastTap < interval) {
                    callback()
                    lastTap = 0
                } else {
                    lastTap = now
                }
            }
        )
    }

    // --- KEYBOARD DISCOVERY ---
    Process {
        id: discoverProcess
        command: [
            "bash", "-c",
            "for dev in /sys/class/input/event*; do if udevadm info -q property -p $dev 2>/dev/null | grep -q 'ID_INPUT_KEYBOARD=1'; then echo \"$dev/device/name:$(cat $dev/device/name 2>/dev/null)\"; fi; done"
        ]
        stdout: SplitParser {
            onRead: line => {
                let parts = line.split(":")
                if (parts.length < 2) return
                let devSys = parts[0].replace("/device/name", "")
                let name = parts.slice(1).join(":")

                // Udev already verified this hardware has KEYBOARD capabilities!
                // We just ignore standard system buttons and mice.
                let isKeyboard = !name.includes("Power Button") &&
                                 !name.includes("virtual device") &&
                                 !name.includes("Consumer Control") &&
                                 !name.includes("Mouse")

                if (isKeyboard) {
                    let path = devSys.replace("/sys/class/input/", "/dev/input/")
                    if (root._watchers[path]) return

                    if (root.debug) console.log("[InputService] Found keyboard:", path, "→", name)
                    root._watchers[path] = keyboardWatcher.createObject(root, { devicePath: path })
                }
            }
        }
    }

    // --- PER-KEYBOARD WATCHER ---
    Component {
        id: keyboardWatcher
        Item {
            id: watcher
            property string devicePath: ""
            property int    retryCount: 0
            property bool   disposing:  false
            property var    held:       ({})
            readonly property int maxRetries:   5
            readonly property int retryDelayMs: 2000

            // Stops evtest and removes this watcher for good.
            function dispose() {
                if (disposing) return
                disposing = true
                retryTimer.stop()
                root._releaseAll(watcher)
                if (root._watchers[devicePath] === watcher) delete root._watchers[devicePath]
                proc.running = false
                watcher.destroy()
            }

            // Backoff timer — fires after retryDelayMs to restart evtest
            Timer {
                id: retryTimer
                interval: watcher.retryDelayMs
                repeat:   false
                onTriggered: {
                    if (root.debug) console.log("[InputService] Retrying evtest for", watcher.devicePath, "(attempt", watcher.retryCount + ")")
                    proc.running = true
                }
            }

            Process {
                id: proc
                command: ["stdbuf", "-oL", "evtest", watcher.devicePath]

                stderr: SplitParser {
                    onRead: line => {
                        if (root.debug) console.log("[InputService] evtest error (" + watcher.devicePath + "):", line)
                    }
                }

                onExited: (code, status) => {
                    if (watcher.disposing) return
                    root._releaseAll(watcher)

                    if (watcher.retryCount >= watcher.maxRetries) {
                        console.log("[InputService] evtest for", watcher.devicePath, "failed", watcher.maxRetries, "times, giving up.")
                        watcher.dispose()
                        return
                    }

                    if (root.debug) console.log("[InputService] evtest exited with code " + code + " for " + watcher.devicePath)
                    watcher.retryCount++
                    retryTimer.start()
                }

                stdout: SplitParser {
                    onRead: line => {
                        // evtest printed something, so the device opened: a later failure gets a fresh set of retries.
                        watcher.retryCount = 0

                        let keyMatch = line.match(/KEY_\w+/)
                        if (!keyMatch) return
                        let valueMatch = line.match(/value (\d)/)
                        if (!valueMatch) return
                        root._onKey(watcher, keyMatch[0], parseInt(valueMatch[1]))
                    }
                }
            }

            Component.onCompleted: proc.running = true
        }
    }

    Component.onCompleted: {
        if (debug) console.log("[InputService] Starting keyboard discovery...")
        discoverProcess.running = true
        udevMonitor.running = true
    }
}
