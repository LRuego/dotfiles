// services/system/CalendarService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

Item {
    id: root

    property var    events:      []
    property string _homeDir:    Quickshell.env("HOME") || ""
    property string _cacheDir:   _homeDir + "/.local/share/quickshell"
    property string _cacheFile:  _cacheDir + "/holidays.ics"
    property string _scriptPath: Qt.resolvedUrl("../../scripts/fetch_holidays.sh").toString().replace("file://", "")
    property string _calUrl:     UserConfig.holidayCalendarUrl

    // date → [names], so day cells look up instead of scanning every event
    property var _byDate: ({})

    // --- FETCH & PARSE ---
    Process {
        id: fetchProcess
        command: ["bash", root._scriptPath, root._calUrl, root._cacheFile]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                let byDate = {}
                for (let line of text.split("\n")) {
                    let parts = line.trim().split("|")
                    if (parts.length < 2) continue
                    let entry = { date: parts[0], name: parts.slice(1).join("|").trim() }
                    list.push(entry)
                    if (!byDate[entry.date]) byDate[entry.date] = []
                    byDate[entry.date].push(entry)
                }
                if (list.length === 0) return
                root._byDate = byDate
                root.events  = list
            }
        }
        onExited: (code) => {
            // Exit 1 means no cache and no network yet; try again later
            if (code !== 0) {
                console.log("[CalendarService] fetch_holidays.sh failed with code:", code)
                retryTimer.start()
            }
        }
    }

    Timer {
        id:          retryTimer
        interval:    3600000
        onTriggered: fetchProcess.running = true
    }

    Component.onCompleted: {
        if (root._calUrl !== "") {
            fetchProcess.running = true
        } else {
            console.log("[CalendarService] No holiday calendar URL set in UserConfig")
        }
    }

    // --- PUBLIC API ---
    function getEventsForDate(dateStr) {
        return root._byDate[dateStr] ?? []
    }

    function hasEvents(dateStr) {
        return root._byDate[dateStr] !== undefined
    }
}
