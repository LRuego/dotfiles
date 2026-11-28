// components/launcher/PackageTableHeader.qml
import QtQuick
import qs.core
import qs.services.ui
import "../../lib/packageTable.js" as Table

// Column titles over the packages tab's table; the sorted column gets ▾.
Item {
    id: root

    property var    columns: [] // { key, title, width, align, sort }
    property string sortKey: ""

    readonly property var _cells: Table.layout(root.columns, root.width)

    height: 26

    Repeater {
        model: root.columns

        Text {
            required property var modelData
            required property int index
            x:     root._cells[index]?.x ?? 0
            width: root._cells[index]?.w ?? 0
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: modelData.align === "right" ? Text.AlignRight : Text.AlignLeft
            text:  modelData.title + (modelData.sort && modelData.sort === root.sortKey ? " ▾" : "")
            color: modelData.sort && modelData.sort === root.sortKey ? ThemeState.text : Theme.subtext
            elide: Text.ElideRight
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            font.bold:      true
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        x:      12
        width:  parent.width - 24
        height: 1
        color:  ThemeState.border
        opacity: 0.6
    }
}
