// components/launcher/PackageFilters.qml
import QtQuick
import qs.core
import qs.services.ui

// The packages table's filter chips (all, core, extra, multilib, aur, installed) over its column header, and the
// sort on the right. [ / ] (Ctrl+F while searching) cycle them; a click picks one.
Item {
    id: root

    property var    filters: [] // { key, label }
    property string current: ""
    property string sortLabel: ""

    signal picked(string key)

    height: 34

    Row {
        x:       16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            model: root.filters

            Rectangle {
                id: chip
                required property var modelData
                readonly property bool on: modelData.key === root.current
                width:  label.implicitWidth + 18
                height: 22
                radius: 11
                color:  on ? ThemeState.hover : area.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                border.width: on ? 0 : 1
                border.color: ThemeState.border

                Text {
                    id:               label
                    anchors.centerIn: parent
                    text:             chip.modelData.label
                    color:            chip.on ? ThemeState.accent : Theme.subtext
                    font.family:      Theme.fontFamily
                    font.pixelSize:   Theme.fontSizeSmall
                    font.bold:        chip.on
                }

                MouseArea {
                    id:           area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    root.picked(chip.modelData.key)
                }
            }
        }
    }

    Text {
        anchors.right:          parent.right
        anchors.rightMargin:    20
        anchors.verticalCenter: parent.verticalCenter
        text:           root.sortLabel
        color:          Theme.subtext
        opacity:        0.7
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeTiny
    }
}
