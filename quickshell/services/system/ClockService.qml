// services/system/ClockService.qml
pragma Singleton
import QtQuick
import Quickshell

QtObject {
    id: root
    property var _sysClock: SystemClock { precision: SystemClock.Minutes }
    // ?? new Date(): the clock reads undefined while the old config tears down on reload
    readonly property var _now: root._sysClock?.date ?? new Date()

    readonly property string time: Qt.formatTime(root._now, "hh:mm")
    readonly property string date: Qt.formatDate(root._now, "MM-dd")
    readonly property string fullDate: Qt.formatDate(root._now, "MM/dd/yyyy")
    readonly property string utcTime: {
        let d = root._now;
        return d.getUTCHours().toString().padStart(2, '0') + ":" + d.getUTCMinutes().toString().padStart(2, '0') + " UTC";
    }
}
