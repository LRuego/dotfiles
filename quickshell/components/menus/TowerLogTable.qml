// components/menus/TowerLogTable.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.system
import qs.services.ui

// The followed script log as a table (time, level, message) with day dividers and a Debug toggle.
// Rows keep their identity as lines arrive, so only new lines get delegates and the view stays put unless it was at
// the bottom, where it follows.
Column {
    id: table

    // Fixed columns, sized to their widest possible value.
    readonly property int timeWidth:  Math.ceil(timeMetrics.width)
    readonly property int levelWidth: Math.ceil(levelMetrics.width)
    readonly property int colGap:     10

    TextMetrics {
        id:             timeMetrics
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        text:           "00:00:00"
    }

    TextMetrics {
        id:             levelMetrics
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.bold:      true
        text:           "[ERROR]"
    }

    TextMetrics {
        id:             rowMetrics
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        text:           "X"
    }

    // Log tags into plain words.
    function _message(text) {
        return text
            .replace(/^RUN_COMPLETE run time (\S+).*$/, "Triggered retry (run lasted $1)")
            .replace(/^GEM_TAPPED /, "Tapped ")
    }

    function levelColor(level) {
        if (level === "ERROR") return Theme.urgent
        if (level === "WARN")  return Theme.warning
        if (level === "INFO")  return ThemeState.accent
        return Theme.subtext   // DEBUG, DRY
    }

    function messageColor(level) {
        if (level === "ERROR") return Theme.urgent
        if (level === "WARN")  return Theme.warning
        if (level === "DRY")   return Theme.subtext
        return ThemeState.text
    }

    // Row objects by entry seq ("d:<date>" for dividers), reused while their line stays in the last 100.
    // Updated in place (never reassigned), so the rows binding doesn't re-trigger itself.
    readonly property var _cache: ({})

    // { time, level: "INFO"|"WARN"|"ERROR"|"DEBUG"|"DRY", msg, stripe } plus { divider: "Oct 17" } where the day changes.
    // DEBUG lines show only with the Debug toggle; stripes follow the line number, so they don't shift as lines drop off.
    readonly property var rows: {
        let cache = {}
        let out   = []
        let lastDate = null
        for (let e of TheTowerService.logEntries) {
            if (e.level === "DEBUG" && !TheTowerService.logDebug) continue
            if (e.date && e.date !== lastDate) {
                let key = "d:" + e.date
                cache[key] = table._cache[key] ?? { divider: Qt.formatDate(new Date(`${e.date}T00:00:00`), "MMM d") }
                out.push(cache[key])
                lastDate = e.date
            }
            let row = table._cache[e.seq]
            if (!row) {
                let dry = e.text.startsWith("[dry] ")
                row = { time: e.time, level: dry ? "DRY" : (e.level === "WARNING" ? "WARN" : e.level),
                        msg: table._message(dry ? e.text.slice(6) : e.text), stripe: e.seq % 2 === 1 }
            }
            cache[e.seq] = row
            out.push(row)
        }
        for (let k in table._cache) if (!(k in cache)) delete table._cache[k]
        Object.assign(table._cache, cache)
        return out
    }

    // Column headers, with the Debug toggle on the right of the same line.
    Item {
        width:  parent.width
        height: headerRow.height

        Row {
            id:            headerRow
            x:             12
            topPadding:    6
            bottomPadding: 4
            spacing:       table.colGap

            Repeater {
                model: [
                    { text: "Time",    width: table.timeWidth },
                    { text: "Level",   width: table.levelWidth },
                    { text: "Message", width: 0 }
                ]
                delegate: Text {
                    required property var modelData
                    width:          modelData.width > 0 ? modelData.width : implicitWidth
                    text:           modelData.text
                    color:          Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold:      true
                }
            }
        }

        // Debug toggle: switches the table (and "Open log") to the debug file, which includes DEBUG lines.
        Text {
            anchors.right:          parent.right
            anchors.rightMargin:    12
            anchors.verticalCenter: headerRow.verticalCenter
            text:                   "Debug"
            color:                  TheTowerService.logDebug ? ThemeState.accent : (debugArea.containsMouse ? ThemeState.text : ThemeState.border)
            font.family:            Theme.fontFamily
            font.pixelSize:         Theme.fontSizeTiny
            font.bold:              true

            MouseArea {
                id:           debugArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onClicked:    TheTowerService.logDebug = !TheTowerService.logDebug
            }
        }
    }

    Text {
        visible:        logList.count === 0
        x:              12
        bottomPadding:  4
        text:           "No logs yet"
        color:          Theme.subtext
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }

    // Full-bleed rows with alternating backgrounds; cells keep the 12px inset.
    // Long messages are cut with … and shown in full in a tooltip on hover.
    ListView {
        id:      logList
        visible: count > 0
        width:   parent.width
        clip:    true
        spacing: 0
        model:   ScriptModel { values: table.rows }

        readonly property int rowHeight:  Math.ceil(rowMetrics.height) + 6
        readonly property int maxVisible: 5
        height: Math.min(count, maxVisible) * rowHeight

        // Follows new lines unless scrolled up to read older ones.
        property bool follow: true
        onMovementEnded:   follow = atYEnd
        onMovementStarted: TooltipService.hide(null)
        onCountChanged:    if (follow) Qt.callLater(() => logList.positionViewAtEnd())
        Component.onCompleted: Qt.callLater(() => logList.positionViewAtEnd())

        Connections {
            target: TheTowerService
            function onLogEntriesChanged() {
                if (logList.follow) Qt.callLater(() => logList.positionViewAtEnd())
            }
        }

        delegate: Rectangle {
            id:     logRow
            width:  logList.width
            height: logList.rowHeight
            color:  modelData.stripe === true ? Theme.mantle : "transparent"

            required property var modelData
            readonly property bool isDivider: modelData.divider !== undefined

            // --- DATE DIVIDER ---
            Row {
                visible: logRow.isDivider
                x:       12
                width:   parent.width - 24
                spacing: 8
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    id:             dividerText
                    text:           logRow.modelData.divider ?? ""
                    color:          Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTiny
                    font.bold:      true
                }

                Rectangle {
                    width:  parent.width - dividerText.width - parent.spacing
                    height: 1
                    color:  ThemeState.border
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // --- LOG ROW ---
            Row {
                visible: !logRow.isDivider
                x:       12
                width:   parent.width - 24
                spacing: table.colGap
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    width:          table.timeWidth
                    text:           logRow.modelData.time ?? ""
                    color:          Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    width:          table.levelWidth
                    text:           logRow.modelData.level ? `[${logRow.modelData.level}]` : ""
                    color:          table.levelColor(logRow.modelData.level)
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold:      true
                }

                Text {
                    id:             messageText
                    width:          parent.width - x
                    elide:          Text.ElideRight
                    text:           logRow.modelData.msg ?? ""
                    color:          table.messageColor(logRow.modelData.level)
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall

                    MouseArea {
                        anchors.fill:    parent
                        hoverEnabled:    true
                        acceptedButtons: Qt.NoButton
                        onEntered: if (messageText.truncated) TooltipService.show(messageText, messageText.text)
                        onExited:  TooltipService.hide(messageText)
                    }
                }
            }
        }
    }
}
