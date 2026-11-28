// components/tower/LabsCard.qml
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.core
import qs.services.tower

// The labs hover card (shown while the pointer is on the dock's labs): Project Rend's "Current Labs", trimmed to what
// the dock needs. Per lab: name, Lv n / max, % of this level and the slot's speed (amber), a progress bar, when this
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
    color:          DockTheme.background
    radius:         8
    border.width:   1
    border.color:   DockTheme.border

    // "1d 10h", "21h 30m", "12m" (Rend's)
    function longLeft(s) {
        s = Math.max(0, Math.floor(s))
        let d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return d > 0 ? `${d}d ${h}h` : h > 0 ? `${h}h ${m}m` : `${m}m`
    }

    // Text with an icon before it (the flask): an Image sized by height with the icon's own aspect, recolored,
    // and the text's own font weight; base/IconLabel only draws square icons and has no gap or weight setting.
    component IconCaption: Item {
        id: caption

        property url    icon:      ""
        property real   aspect:    450 / 504 // the icon's width / height (the flask's)
        property int    iconSize:  14        // the icon's height
        property string text:      ""
        property color  color:     "white"
        property color  iconColor: caption.color
        property int    gap:       7
        property font   font

        implicitWidth:  img.width + caption.gap + label.implicitWidth
        implicitHeight: Math.max(label.implicitHeight, img.height)

        Text {
            id:    label
            x:     img.width + caption.gap
            anchors.verticalCenter: parent.verticalCenter
            text:  caption.text
            color: caption.color
            font:  caption.font
        }

        Image {
            id: img
            height:     caption.iconSize
            width:      Math.round(caption.iconSize * caption.aspect)
            anchors.verticalCenter: parent.verticalCenter
            source:     caption.icon
            sourceSize: Qt.size(img.width * 2, img.height * 2)
            smooth:     true
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization:      1.0
                colorizationColor: caption.iconColor
            }
        }
    }

    component Label: Text {
        font.family:    DockTheme.font
        font.pixelSize: 11
        color:          DockTheme.mutedForeground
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
                color:     DockTheme.foreground
                font.family:    DockTheme.font
                font.pixelSize: 13
                font.weight:    Font.DemiBold
            }
        }
        Rectangle { width: parent.width; height: 1; color: DockTheme.border }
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

                // --- EMPTY SLOT ---
                Item {
                    visible: row.idle
                    width:   parent.width
                    height:  root.idleRow

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: DockTheme.border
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
                        color:     DockTheme.mutedForeground
                        iconColor: DockTheme.dim
                        font.family:    DockTheme.font
                        font.pixelSize: 12
                        font.weight:    Font.Medium
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text:  `Slot ${row.lab.slot + 1}`
                        color: DockTheme.dim
                    }
                }

                // --- RUNNING LAB ---
                Rectangle {
                    visible:      !row.idle
                    width:        parent.width
                    height:       root.labRow
                    radius:       6
                    color:        DockTheme.card
                    border.width: 1
                    border.color: DockTheme.border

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
                            color:          DockTheme.foreground
                            font.family:    DockTheme.font
                            font.pixelSize: 12
                            font.weight:    Font.Medium
                        }
                        Row {
                            id: lv
                            Label { text: `Lv ${row.lab.level}`; font.pixelSize: 12 }
                            Label { visible: !!row.lab.max; text: ` / ${row.lab.max}`; font.pixelSize: 12; color: DockTheme.dim }
                        }
                    }
                    Row {
                        id: right
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        y: 16 - height / 2
                        Label { text: `${Math.round(parent.parent.progress * 100)}% · ` }
                        Label { text: `${row.lab.speed ?? 1}×`; color: DockTheme.warning; font.weight: Font.DemiBold }
                    }

                    // Progress bar
                    Rectangle {
                        x: 12; y: 28
                        width:  parent.width - 24
                        height: 5
                        radius: 2.5
                        color:  DockTheme.border
                        Rectangle {
                            width:  parent.width * parent.parent.progress
                            height: parent.height
                            radius: parent.radius
                            color:  DockTheme.lab
                        }
                    }

                    Rectangle { x: 1; y: 44; width: parent.width - 2; height: 1; color: DockTheme.border }

                    // When this level finishes                1d 10h left
                    Text {
                        x: 12
                        y: 54 - height / 2
                        text:           row.lab.endAt ? Qt.formatDateTime(new Date(row.lab.endAt * 1000), "MM/dd/yyyy HH:mm") : "—"
                        color:          DockTheme.foreground
                        font.family:    DockTheme.font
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

