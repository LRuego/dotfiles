// services/system/ResourceService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// CPU, RAM, GPU and VRAM use and temperatures, read straight from /proc and sysfs once a second (no processes;
// the old system_resources.sh spawned ~10 per tick, ~1.6% of a core).
Item {
    id: root

    // --- PROPERTIES ---
    property int  cpuUsage:         0
    property int  memUsagePercent:  0
    property real memUsageGiB:      0
    property int  gpuUsage:         0
    property int  vramUsagePercent: 0
    property real vramUsageGiB:     0
    property int  cpuTemp:          0
    property int  gpuTemp:          0

    // --- PATHS ---
    // Found once at startup: k10temp / amdgpu hwmon sensors and the amdgpu card's device folder.
    property string cpuTempPath: ""
    property string gpuTempPath: ""
    property string gpuDevice:   ""

    Process {
        running: true
        command: ["sh", "-c",
            'for h in /sys/class/hwmon/hwmon*; do case $(cat "$h/name") in k10temp) echo "CPU:$h/temp1_input";; amdgpu) echo "GPU:$h/temp1_input";; esac; done; ' +
            'for c in /sys/class/drm/card1/device /sys/class/drm/card0/device; do [ -e "$c/gpu_busy_percent" ] && { echo "DEV:$c"; break; }; done']
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("CPU:")) root.cpuTempPath = line.substring(4).trim()
                if (line.startsWith("GPU:")) root.gpuTempPath = line.substring(4).trim()
                if (line.startsWith("DEV:")) root.gpuDevice   = line.substring(4).trim()
            }
        }
        onExited: refreshTimer.running = true
    }

    // --- FILES ---
    // blockLoading makes text() valid right after reload(); these are tiny kernel files.
    function _read(file) {
        if (file.path === "") return ""
        file.reload()
        return file.text()
    }

    FileView { id: procStat; path: "/proc/stat"; blockLoading: true; printErrors: false }
    FileView { id: memInfo; path: "/proc/meminfo"; blockLoading: true; printErrors: false }
    FileView { id: gpuBusy; path: root.gpuDevice !== "" ? root.gpuDevice + "/gpu_busy_percent" : ""; blockLoading: true; printErrors: false }
    FileView { id: vramUsed; path: root.gpuDevice !== "" ? root.gpuDevice + "/mem_info_vram_used" : ""; blockLoading: true; printErrors: false }
    FileView { id: vramTotal; path: root.gpuDevice !== "" ? root.gpuDevice + "/mem_info_vram_total" : ""; blockLoading: true; printErrors: false }
    FileView { id: cpuTempF; path: root.cpuTempPath; blockLoading: true; printErrors: false }
    FileView { id: gpuTempF; path: root.gpuTempPath; blockLoading: true; printErrors: false }

    // --- CPU STATE ---
    property var lastCpu: ({ total: 0, idle: 0 })

    function _refresh() {
        // /proc/stat "cpu" line: user nice system idle iowait irq softirq steal
        let cpu = root._read(procStat).split("\n")[0].trim().split(/\s+/).slice(1, 9).map(n => parseInt(n) || 0)
        if (cpu.length >= 8) {
            let idle  = cpu[3] + cpu[4]
            let total = cpu.reduce((a, b) => a + b, 0)
            let dt    = total - root.lastCpu.total
            if (root.lastCpu.total !== 0 && dt > 0) root.cpuUsage = Math.round(100 * (dt - (idle - root.lastCpu.idle)) / dt)
            root.lastCpu = { total: total, idle: idle }
        }

        // Used = MemTotal - MemAvailable, like free(1).
        let mem = {}
        for (let line of root._read(memInfo).split("\n")) {
            let m = line.match(/^(\w+):\s+(\d+)/)
            if (m) mem[m[1]] = parseInt(m[2]) * 1024
        }
        if (mem.MemTotal > 0) {
            let used = mem.MemTotal - mem.MemAvailable
            root.memUsagePercent = Math.floor(used / mem.MemTotal * 100)
            root.memUsageGiB     = Math.round(used / 1024 ** 3 * 10) / 10
        }

        root.gpuUsage = parseInt(root._read(gpuBusy)) || 0
        let vu = parseInt(root._read(vramUsed)) || 0
        let vt = parseInt(root._read(vramTotal)) || 0
        if (vt > 0) {
            root.vramUsagePercent = Math.round(vu / vt * 100)
            root.vramUsageGiB     = Math.round(vu / 1024 ** 3 * 10) / 10
        }

        root.cpuTemp = Math.round((parseInt(root._read(cpuTempF)) || 0) / 1000)
        root.gpuTemp = Math.round((parseInt(root._read(gpuTempF)) || 0) / 1000)
    }

    // --- REFRESH TIMER ---
    Timer {
        id:               refreshTimer
        interval:         1000
        running:          false
        repeat:           true
        triggeredOnStart: true
        onTriggered:      root._refresh()
    }

    // For checks: `qs ipc call resources status` prints the current values.
    IpcHandler {
        target: "resources"
        function status(): string {
            return JSON.stringify({ cpu: root.cpuUsage, mem: root.memUsagePercent, memGiB: root.memUsageGiB, gpu: root.gpuUsage,
                                    vram: root.vramUsagePercent, vramGiB: root.vramUsageGiB, cpuTemp: root.cpuTemp, gpuTemp: root.gpuTemp })
        }
    }
}
