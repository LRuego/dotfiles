// components/editor/EditorHandles.qml
import QtQuick
import qs.core
import "../../lib/annotations.js" as Ann

// The capture overlay's region in its edit stage (CaptureOverlay): its border, the eight handles that resize it
// (corners and edge middles, lib/annotations.js handles()) and its size above it. In the region's own coordinates
// (the overlay's global desktop); each monitor's window draws its part.
Item {
    id: root

    property rect  region: Qt.rect(0, 0, 0, 0)
    property color tone:   Theme.primary

    readonly property int handle: 10 // keep in step with CaptureState's handle reach

    Rectangle {
        x:      root.region.x
        y:      root.region.y
        width:  root.region.width
        height: root.region.height
        color:        "transparent"
        border.color: root.tone
        border.width: 2
    }

    Repeater {
        model: Ann.handles(root.region)
        Rectangle {
            required property var modelData
            x:      modelData.x - root.handle / 2
            y:      modelData.y - root.handle / 2
            width:  root.handle
            height: root.handle
            radius: 2
            color:        root.tone
            border.color: Theme.base
            border.width: 1
        }
    }

    // Size, above the region (inside it at the top of the screen)
    Rectangle {
        readonly property bool above: root.region.y >= height + 10
        x:      root.region.x
        y:      above ? root.region.y - height - 8 : root.region.y + 8
        width:  sizeText.implicitWidth + 12
        height: 20
        radius: 5
        color:  root.tone

        Text {
            id: sizeText
            anchors.centerIn: parent
            text:           `${Math.round(root.region.width)} × ${Math.round(root.region.height)}`
            color:          Theme.base
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny + 1
            font.bold:      true
        }
    }
}
