// components/launcher/PackageTableRow.qml
import QtQuick
import qs.core
import qs.services.ui
import "../../lib/packageTable.js" as Table

// One package in the packages tab's table: a cell per column (row.cells[key]), the repo cell as a tag ("core" in red),
// a dot when marked, ✓ in accent for an installed package.
Item {
    id: root

    property var  row:      ({})
    property var  columns:  []
    property bool selected: false
    property bool marked:   false

    signal hoveredAt(point globalPos)
    signal clicked()

    readonly property var _cells: Table.layout(root.columns, root.width)

    Rectangle {
        anchors.fill:        parent
        anchors.leftMargin:  6
        anchors.rightMargin: 6
        radius:  Theme.cornerRadius - 2
        color:   root.selected ? ThemeState.hover : "transparent"

        Rectangle {
            visible: root.selected
            width:   2
            height:  parent.height - 12
            radius:  1
            color:   ThemeState.accent
            anchors.left:           parent.left
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Rectangle {
        visible: root.marked
        x:       16
        width:   6
        height:  6
        radius:  3
        color:   ThemeState.accent
        anchors.verticalCenter: parent.verticalCenter
    }

    Repeater {
        model: root.columns

        Item {
            id: cell
            required property var modelData
            required property int index
            readonly property string value: String(root.row.cells?.[modelData.key] ?? "")
            readonly property bool   tag:   modelData.key === "repo" && value !== ""
            x:      root._cells[index]?.x ?? 0
            width:  root._cells[index]?.w ?? 0
            height: root.height

            Text {
                visible: !cell.tag
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                horizontalAlignment: cell.modelData.align === "right" ? Text.AlignRight : Text.AlignLeft
                text:  cell.value
                textFormat: Text.PlainText
                elide: cell.modelData.key === "version" ? Text.ElideMiddle : Text.ElideRight
                color: cell.modelData.key === "name" ? (root.row.warn ? Theme.urgent : ThemeState.text)
                     : cell.value === "✓" ? ThemeState.accent : Theme.subtext
                font.family:    Theme.fontFamily
                font.pixelSize: cell.modelData.key === "name" ? Theme.fontSizeSmall + 1 : Theme.fontSizeSmall
            }

            Rectangle {
                visible: cell.tag
                anchors.verticalCenter: parent.verticalCenter
                width:   Math.min(parent.width, tagText.implicitWidth + 10)
                height:  16
                radius:  8
                color:   "transparent"
                border.width: 1
                border.color: cell.value === "core" ? Theme.urgent : ThemeState.border

                Text {
                    id:               tagText
                    anchors.centerIn: parent
                    text:             cell.value
                    color:            cell.value === "core" ? Theme.urgent : Theme.subtext
                    font.family:      Theme.fontFamily
                    font.pixelSize:   Theme.fontSizeTiny
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onPositionChanged: (mouse) => root.hoveredAt(mapToGlobal(mouse.x, mouse.y))
        onClicked:         root.clicked()
    }
}
