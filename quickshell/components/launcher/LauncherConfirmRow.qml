// components/launcher/LauncherConfirmRow.qml
import QtQuick
import qs.core
import qs.services.ui

// A question with two buttons (the packages tab's confirm and leave steps). Enter answers yes, Esc no.
Item {
    id: root

    property var row: ({}) // { title, subtitle, yes, no }

    signal answered(bool yes)

    Text {
        id: question
        x:  20
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.row.subtitle ? -8 : 0
        width: buttons.x - x - 12
        text:  root.row.title ?? ""
        color: ThemeState.text
        elide: Text.ElideRight
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold:      true
    }

    Text {
        visible: !!root.row.subtitle
        anchors.top:  question.bottom
        anchors.left: question.left
        width: question.width
        text:  root.row.subtitle ?? ""
        color: Theme.subtext
        elide: Text.ElideRight
        font.family:    Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
    }

    Row {
        id:      buttons
        anchors.right:          parent.right
        anchors.rightMargin:    18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Repeater {
            model: [{ yes: false, label: root.row.no ?? "Cancel", key: "esc" }, { yes: true, label: root.row.yes ?? "OK", key: "↵" }]

            Rectangle {
                id: button
                required property var modelData
                width:  label.implicitWidth + 24
                height: 28
                radius: Theme.cornerRadius - 2
                color:  modelData.yes ? (area.containsMouse ? Qt.lighter(ThemeState.accent, 1.15) : ThemeState.accent)
                                      : (area.containsMouse ? ThemeState.hover : "transparent")
                border.width: modelData.yes ? 0 : 1
                border.color: ThemeState.border

                Text {
                    id:               label
                    anchors.centerIn: parent
                    text:             button.modelData.label
                    color:            button.modelData.yes ? Theme.base : ThemeState.text
                    font.family:      Theme.fontFamily
                    font.pixelSize:   Theme.fontSizeSmall
                    font.bold:        button.modelData.yes
                }

                MouseArea {
                    id:           area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    root.answered(button.modelData.yes)
                }
            }
        }
    }
}
