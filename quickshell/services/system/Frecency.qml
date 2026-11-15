// services/system/Frecency.qml
pragma Singleton
import QtQuick
import Quickshell

// Frecency shared by the launcher (apps, commands, files) and the emoji picker: each use counts 1, halving every week.
Singleton {
    readonly property real halfLifeMs: 7 * 24 * 3600 * 1000

    // times: timestamps in ms (missing counts as never used).
    function score(times, now) {
        if (!times) return 0
        return times.reduce((sum, t) => sum + Math.pow(0.5, (now - t) / halfLifeMs), 0)
    }
}
