// components/launcher/UpdateLogView.qml
import QtQuick
import QtQuick.Controls
import qs.core
import qs.services.ui

// A paru job's live output under its status row: a progress bar, then the log, following the end until scrolled up.
// error lines red, warnings yellow.
Item {
    id: root

    property var  lines:    []
    property real fraction: 0
    property bool running:  false

    Rectangle {
        id:     track
        x:      20
        width:  parent.width - 40
        height: 3
        radius: 1.5
        color:  ThemeState.border

        Rectangle {
            width:  track.width * Math.max(0, Math.min(1, root.fraction))
            height: parent.height
            radius: parent.radius
            color:  ThemeState.accent
            Behavior on width { NumberAnimation { duration: 200 } }
        }
    }

    ListView {
        id: log
        anchors.top:       track.bottom
        anchors.topMargin: 8
        anchors.bottom:    parent.bottom
        x:     20
        width: parent.width - 32
        clip:  true
        boundsBehavior: Flickable.StopAtBounds
        model: root.lines

        // Follows the end unless the reader scrolled up.
        property bool follow: true
        onMovementEnded: follow = atYEnd
        onCountChanged:  if (follow) Qt.callLater(positionViewAtEnd)

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Text {
            required property var modelData
            width:      ListView.view.width - 10
            text:       modelData
            textFormat: Text.PlainText
            elide:      Text.ElideRight
            color: /^(error|==> ERROR)/i.test(modelData) ? Theme.urgent
                 : /^(warning|==> WARNING)/i.test(modelData) ? Theme.warning
                 : /^(::|==>)/.test(modelData) ? ThemeState.text
                 : Theme.subtext
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
        }
    }
}
