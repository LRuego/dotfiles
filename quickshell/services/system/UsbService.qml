// services/system/UsbService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.ui

Item {
    id: root

    property var peripherals: []
    property var storageDevices: []
    // Disks with an eject in progress: name → true
    property var ejecting: ({})

    // The first query of each kind only records the starting state, so boot doesn't notify every device.
    property bool _usbReady:     false
    property bool _storageReady: false

    // One notification per thing the user does:
    // a drive shows only its storage notification, and the removal an eject causes is silent.
    // Ports that have carried a drive (their plain hardware notifications are covered by the storage ones)
    property var _storagePorts: ({})
    // Disks and ports being ejected by us: their removal is expected (key → expiry in ms)
    property var _ejected: ({})
    // New devices wait briefly, since a drive's storage shows up about a second after its USB device
    property var _pendingAdds: []

    Timer {
        id: addSettle
        interval: 2500
        onTriggered: {
            for (let d of root._pendingAdds)
                if (!root._storagePorts[d.key] && root.peripherals.some(p => p.key === d.key))
                    NotificationService.notify({ source: "USB", title: "Hardware connected", body: d.name + " (port " + d.key + ")", icon: "dialog-information", transient: true })
            root._pendingAdds = []
        }
    }

    function _expected(key) {
        return key !== "" && root._ejected[key] !== undefined && Date.now() < root._ejected[key]
    }

    // --- TIMERS FOR DEBOUNCING UDEV EVENTS ---
    Timer {
        id: refreshUsbTimer
        interval: 500
        onTriggered: usbQuery.running = true
    }

    Timer {
        id: refreshStorageTimer
        interval: 500
        onTriggered: storageQuery.running = true
    }

    // --- UDEV MONITOR (Persistent Trigger) ---
    Process {
        id: udevMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--subsystem-match=block", "--subsystem-match=usb"]
        running: true
        stdout: SplitParser {
            onRead: (data) => {
                if (data.includes("block")) refreshStorageTimer.restart()
                if (data.includes("usb")) refreshUsbTimer.restart()
            }
        }
        onExited: (code) => {
            console.log("[UsbService] udevadm monitor exited with code " + code + ", restarting...")
            udevRestartTimer.start()
        }
    }

    Timer {
        id: udevRestartTimer
        interval: 3000
        onTriggered: udevMonitor.running = true
    }

    // --- QUERIES ---
    // One "sysfs-dir|product" line per device, so identical devices stay distinct. The sysfs dir (e.g. 1-5) is bus-port.
    Process {
        id: usbQuery
        command: ["sh", "-c", "for d in /sys/bus/usb/devices/*; do [ -f \"$d/product\" ] && echo \"${d##*/}|$(cat \"$d/product\")\"; done 2>/dev/null"]

        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                for (let line of text.split("\n")) {
                    let sep = line.indexOf("|")
                    if (sep < 0) continue
                    let name = line.slice(sep + 1).trim()
                    if (name !== "" && !name.includes("xHCI Host Controller"))
                        list.push({ key: line.slice(0, sep), name: name })
                }

                if (root._usbReady) {
                    let oldKeys = root.peripherals.map(d => d.key)
                    let newKeys = list.map(d => d.key)
                    let added = list.filter(d => !oldKeys.includes(d.key))
                    if (added.length > 0) {
                        root._pendingAdds = root._pendingAdds.concat(added)
                        addSettle.restart()
                    }
                    for (let d of root.peripherals) {
                        if (newKeys.includes(d.key)) continue
                        let quiet = root._storagePorts[d.key] || root._expected(d.key)
                        delete root._storagePorts[d.key]
                        if (!quiet) NotificationService.notify({ source: "USB", title: "Hardware disconnected", body: d.name + " (port " + d.key + ")", icon: "dialog-warning", transient: true })
                    }
                }

                root.peripherals = list
                root._usbReady = true
            }
        }
    }

    Process {
        id: storageQuery
        // lsblk's JSON, then "@@PORTS" and one "disk sysfs-path" line per disk to find its USB port
        command: ["sh", "-c", 'lsblk -J -o NAME,LABEL,SIZE,MOUNTPOINTS,RM,TRAN; echo @@PORTS; ' +
                              'for d in /sys/block/*; do echo "${d##*/} $(readlink -f "$d")"; done']

        stdout: StdioCollector {
            onStreamFinished: {
                let split = text.indexOf("@@PORTS")
                if (split < 0) return
                // USB port of each disk, e.g. ".../usb1/1-6/1-6:1.0/..." → "1-6"
                let portOf = {}
                for (let line of text.slice(split).split("\n")) {
                    let m = line.match(/^(\S+) .*\/(\d+-[\d.]+):\d+\.\d+\//)
                    if (m) portOf[m[1]] = m[2]
                }
                let drives = []
                try {
                    for (let dev of JSON.parse(text.slice(0, split)).blockdevices ?? []) {
                        // Only removable or USB-connected drives
                        if (dev.rm !== true && dev.tran !== "usb") continue
                        // Filesystems usually live on partitions, so labels and mounts come from the children too
                        let nodes  = [dev].concat(dev.children ?? [])
                        let mounts = []
                        for (let n of nodes)
                            for (let m of n.mountpoints ?? []) if (m !== null) mounts.push(m)
                        let label  = nodes.map(n => n.label).find(l => l) ?? "USB Drive"
                        drives.push({
                            name:       dev.name,
                            port:       portOf[dev.name] ?? "",
                            label:      label,
                            size:       dev.size,
                            mountpoint: mounts[0] ?? "",
                            isMounted:  mounts.length > 0
                        })
                    }
                } catch (e) {
                    console.log("[UsbService] Error parsing lsblk JSON:", e)
                    return
                }

                for (let d of drives) if (d.port !== "") root._storagePorts[d.port] = true

                if (root._storageReady) {
                    let oldNames = root.storageDevices.map(d => d.name)
                    let newNames = drives.map(d => d.name)
                    for (let d of drives)
                        if (!oldNames.includes(d.name))
                            NotificationService.notify({ source: "USB", title: "Storage connected", body: d.label + " (" + d.size + ")" + (d.port ? " · port " + d.port : ""), icon: "drive-removable-media", transient: true })
                    for (let d of root.storageDevices)
                        if (!newNames.includes(d.name) && !root._expected(d.name))
                            NotificationService.notify({ source: "USB", title: "Storage removed", body: d.label + " (" + d.size + ") was unplugged without ejecting", icon: "dialog-warning", transient: true })
                }

                root.storageDevices = drives
                root._storageReady = true
            }
        }
    }

    // --- EJECT ---
    // Unmounts every mounted filesystem on the disk, then powers it off; each step needs the previous one to succeed.
    function eject(disk) {
        if (root.ejecting[disk]) return
        let drive = root.storageDevices.find(d => d.name === disk)
        let job = ejectJob.createObject(root, { disk: disk, port: drive?.port ?? "", label: drive?.label ?? disk })
        root._setEjecting(disk, true)
        job.begin()
    }

    function _setEjecting(disk, busy) {
        let next = Object.assign({}, root.ejecting)
        if (busy) next[disk] = true
        else delete next[disk]
        root.ejecting = next
    }

    Component {
        id: ejectJob
        Item {
            id: job
            property string disk:  ""
            property string port:  ""
            property string label: ""
            property string phase: "list"
            property var    steps: []

            // Each step prints its own output, then "EXIT:<code>" as the last line.
            Process {
                id: stepProc
                stdout: StdioCollector {
                    onStreamFinished: {
                        let lines = text.replace(/\s+$/, "").split("\n")
                        let code  = parseInt((lines.pop() ?? "").replace("EXIT:", ""))
                        job.stepDone(code, lines.join("\n").trim())
                    }
                }
            }

            function run(args) {
                stepProc.command = ["sh", "-c", '"$@" 2>&1; echo "EXIT:$?"', "sh"].concat(args)
                stepProc.running = true
            }

            function begin() {
                NotificationService.notify({ source: "USB", title: "Ejecting", body: "Safely unmounting " + job.label + "...", icon: "dialog-information", transient: true })
                run(["lsblk", "-J", "-o", "NAME,MOUNTPOINTS", "/dev/" + job.disk])
            }

            function stepDone(code, output) {
                if (code !== 0) {
                    finish("Couldn't eject " + job.label, output !== "" ? output : "udisksctl failed (exit " + code + ")", "dialog-error")
                    return
                }
                if (job.phase === "list") {
                    let mounted = []
                    try {
                        let walk = n => {
                            if ((n.mountpoints ?? []).some(m => m !== null)) mounted.push(n.name)
                            for (let c of n.children ?? []) walk(c)
                        }
                        for (let n of JSON.parse(output).blockdevices ?? []) walk(n)
                    } catch (e) {
                        finish("Couldn't eject " + job.label, "Couldn't read the drive's partitions", "dialog-error")
                        return
                    }
                    job.steps = mounted.map(n => ["udisksctl", "unmount", "-b", "/dev/" + n])
                                       .concat([["udisksctl", "power-off", "-b", "/dev/" + job.disk]])
                    job.phase = "steps"
                }
                if (job.steps.length === 0) {
                    finish("Safe to Remove", job.label + " can now be unplugged.", "dialog-information")
                    return
                }
                let next = job.steps[0]
                job.steps = job.steps.slice(1)
                // Powering off takes the drive off the bus; that removal is expected, so it stays silent
                if (job.steps.length === 0) {
                    let until = Date.now() + 15000
                    let marks = Object.assign({}, root._ejected)
                    marks[job.disk] = until
                    if (job.port !== "") marks[job.port] = until
                    root._ejected = marks
                }
                run(next)
            }

            function finish(summary, body, icon) {
                NotificationService.notify({ source: "USB", title: summary, body: body, icon: icon })
                root._setEjecting(job.disk, false)
                job.destroy()
            }
        }
    }

    // Initialize on boot
    Component.onCompleted: {
        usbQuery.running = true
        storageQuery.running = true
    }
}
