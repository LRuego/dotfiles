// components/tower/LabsCard.qml
import QtQuick
import QtQuick.Shapes
import qs.core
import qs.services.tower

// The labs hover card (shown while the pointer is on the rail's labs): Project Rend's "Current Labs", trimmed to what
// the rail needs. Per lab: name, Lv n / max, % of this level and the slot's speed (amber), a progress bar, when this
// level finishes and the time left. An empty slot is a dashed row. No costs, nothing "to max".
Rectangle {
    id: root

    property real now: Date.now() / 1000

    readonly property int pad:     10
    readonly property int rowGap:  8
    readonly property int labRow:  64
    readonly property int idleRow: 44

    width:          392
    implicitHeight: content.implicitHeight + root.pad
    color:          TowerPalette.background
    radius:         8
    border.width:   1
    border.color:   TowerPalette.border

    // "1d 10h", "21h 30m", "12m" (Rend's)
    function longLeft(s) {
        s = Math.max(0, Math.floor(s))
        let d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return d > 0 ? `${d}d ${h}h` : h > 0 ? `${h}h ${m}m` : `${m}m`
    }

    component Label: Text {
        font.family:    "Inter"
        font.pixelSize: 11
        color:          TowerPalette.mutedForeground
    }

    Column {
        id: content
        x:       root.pad
        width:   root.width - root.pad * 2
        spacing: 0

        // Header: flask + Current Labs
        Item {
            width:  parent.width
            height: 38
            IconCaption {
                x:         2
                anchors.verticalCenter: parent.verticalCenter
                icon:      Assets.towerFlask
                text:      "Current Labs"
                color:     TowerPalette.foreground
                font.family:    "Inter"
                font.pixelSize: 13
                font.weight:    Font.DemiBold
            }
        }
        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }
        Item { width: 1; height: 6 }

        Repeater {
            model: TowerSaveService.slots

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property var  lab:  row.modelData
                readonly property bool idle: row.lab.idle === true

                width:  content.width
                height: (row.idle ? root.idleRow : root.labRow) + (row.index < TowerSaveService.slots.length - 1 ? root.rowGap : 0)

                // --- an empty slot ---
                Item {
                    visible: row.idle
                    width:   parent.width
                    height:  root.idleRow

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: TowerPalette.border
                            strokeWidth: 1.5
                            fillColor:   "transparent"
                            strokeStyle: ShapePath.DashLine
                            dashPattern: [4, 2.7]
                            PathRectangle { x: 0.75; y: 0.75; width: row.width - 1.5; height: root.idleRow - 1.5; radius: 6 }
                        }
                    }
                    IconCaption {
                        x:         12
                        anchors.verticalCenter: parent.verticalCenter
                        icon:      Assets.towerFlask
                        text:      "Empty slot"
                        color:     TowerPalette.mutedForeground
                        iconColor: TowerPalette.dim
                        font.family:    "Inter"
                        font.pixelSize: 12
                        font.weight:    Font.Medium
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text:  `Slot ${row.lab.slot + 1}`
                        color: TowerPalette.dim
                    }
                }

                // --- a running lab ---
                Rectangle {
                    visible:      !row.idle
                    width:        parent.width
                    height:       root.labRow
                    radius:       6
                    color:        TowerPalette.card
                    border.width: 1
                    border.color: TowerPalette.border

                    readonly property real progress: TowerSaveService.progress(row.lab, root.now)

                    // Name  Lv n / max                        30% · 4×
                    Row {
                        id: title
                        x:       12
                        y:       16 - height / 2
                        spacing: 5
                        Text {
                            width:          Math.min(implicitWidth, parent.parent.width - 24 - lv.width - title.spacing - right.width - 12)
                            elide:          Text.ElideRight
                            text:           row.lab.name ?? ""
                            color:          TowerPalette.foreground
                            font.family:    "Inter"
                            font.pixelSize: 12
                            font.weight:    Font.Medium
                        }
                        Row {
                            id: lv
                            Label { text: `Lv ${row.lab.level}`; font.pixelSize: 12 }
                            Label { visible: !!row.lab.max; text: ` / ${row.lab.max}`; font.pixelSize: 12; color: TowerPalette.dim }
                        }
                    }
                    Row {
                        id: right
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        y: 16 - height / 2
                        Label { text: `${Math.round(parent.parent.progress * 100)}% · ` }
                        Label { text: `${row.lab.speed ?? 1}×`; color: TowerPalette.warning; font.weight: Font.DemiBold }
                    }

                    // Progress bar
                    Rectangle {
                        x: 12; y: 28
                        width:  parent.width - 24
                        height: 5
                        radius: 2.5
                        color:  TowerPalette.border
                        Rectangle {
                            width:  parent.width * parent.parent.progress
                            height: parent.height
                            radius: parent.radius
                            color:  TowerPalette.lab
                        }
                    }

                    Rectangle { x: 1; y: 44; width: parent.width - 2; height: 1; color: TowerPalette.border }

                    // When this level finishes                1d 10h left
                    Text {
                        x: 12
                        y: 54 - height / 2
                        text:           row.lab.endAt ? Qt.formatDateTime(new Date(row.lab.endAt * 1000), "MM/dd/yyyy HH:mm") : "—"
                        color:          TowerPalette.foreground
                        font.family:    "Inter"
                        font.pixelSize: 12
                        font.weight:    Font.DemiBold
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        y: 54 - height / 2
                        text: row.lab.endAt ? `${root.longLeft(TowerSaveService.secondsLeft(row.lab, root.now))} left` : ""
                    }
                }
            }
        }
    }
}
