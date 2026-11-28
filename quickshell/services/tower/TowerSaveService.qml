// services/tower/TowerSaveService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// towersave's save.json (towersuite): for now the lab slots (towersuite; its README lists what Quickshell reads). Labs
// auto-queue: a finished level starts the next one, so a slot only goes empty when nothing could be queued.
// Each slot: { slot, idle } or { slot, lab, name, level (the one being researched), max, progress (at save time),
// speed (the slot's multiplier), endAt (when this level finishes, speed included) }.
Item {
    id: root

    property var  slots:   []
    property real savedAt: 0 // when the game wrote the save the slots come from

    // This level's progress at `now` (seconds): the save's progress, carried on at the slot's pace.
    function progress(s, now) {
        if (!s || s.idle || !s.endAt) return 0
        let p = s.progress ?? 0
        if (p >= 1 || root.savedAt <= 0) return Math.min(1, p)
        let total = (s.endAt - root.savedAt) / (1 - p)
        return total > 0 ? Math.max(0, Math.min(1, 1 - (s.endAt - now) / total)) : 1
    }

    function secondsLeft(s, now) {
        return s && s.endAt ? Math.max(0, s.endAt - now) : 0
    }

    function _onSave(text) {
        try {
            let save = JSON.parse(text)
            root.savedAt = save.savedAt ?? 0
            root.slots   = (save.labs ?? []).slice().sort((a, b) => a.slot - b.slot)
        } catch (e) {
            // a half-written file: keep the last good slots
        }
    }

    FileView {
        id:           saveFile
        path:         UserConfig.towerSaveFile
        watchChanges: true
        printErrors:  false
        onFileChanged: reload()
        onLoaded:      root._onSave(text())
    }

    // In case the file watch misses a replace.
    Timer {
        interval: 60000
        running:  true
        repeat:   true
        onTriggered: saveFile.reload()
    }
}
