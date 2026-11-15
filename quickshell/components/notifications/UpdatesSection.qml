// components/notifications/UpdatesSection.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.ui
import qs.services.system
import qs.components.base

// Pending updates at the bottom of the notification center: count (or why the check failed, or a running job's
// progress) with the official/AUR split. A click closes the center and opens the launcher's packages tab.
Item {
    id: root

    width:          parent?.width ?? 320
    implicitHeight: 48

    readonly property bool jobRunning: UpdateService.jobState === "running"

    Rectangle {
        anchors.fill: parent
        radius:       4
        color:        area.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
        Behavior on color { ColorAnimation { duration: 80 } }
    }

    Row {
        anchors {
            left:           parent.left
            right:          parent.right
            verticalCenter: parent.verticalCenter
            rightMargin:    4
        }
        spacing: 8

        IconLabel {
            icon:                   Assets.packageIcon
            iconSize:               Theme.iconSize
            colorize:               true
            iconColor:              UpdateService.totalCount > 0 || root.jobRunning ? ThemeState.accent : Theme.subtext
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            spacing:                2
            anchors.verticalCenter: parent.verticalCenter
            width:                  parent.width - Theme.iconSize - 8

            // A failed check never reads "up to date".
            Text {
                text:           root.jobRunning ? UpdateService.jobTitle
                              : UpdateService.checking ? "Checking…"
                              : UpdateService.totalCount > 0 ? UpdateService.totalCount + " updates pending"
                              : UpdateService.error !== "" ? "Couldn't check for updates" : "System up to date"
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.bold:      true
                color:          UpdateService.totalCount > 0 || root.jobRunning ? ThemeState.text : Theme.subtext
                elide:          Text.ElideRight
                width:          parent.width
            }

            Text {
                visible:        root.jobRunning || !UpdateService.checking && (UpdateService.totalCount > 0 || UpdateService.error !== "")
                text:           root.jobRunning ? (UpdateService.jobProgress || "starting…")
                              : UpdateService.error !== "" ? UpdateService.error
                              : UpdateService.extraUpdates.length + " official  ·  " + UpdateService.aurUpdates.length + " AUR"
                font.family:    Theme.fontFamily
                font.pixelSize: Theme.fontSizeTiny
                color:          !root.jobRunning && UpdateService.error !== "" ? Theme.warning : Theme.subtext
                elide:          Text.ElideRight
                width:          parent.width
            }
        }
    }

    MouseArea {
        id:           area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked: {
            NotificationService.centerVisible = false
            UpdateService.requestOpen()
        }
    }
}
