// components/notifications/NotificationFileActions.qml
import QtQuick
import qs.core
import qs.services.system
import qs.services.ui

// Icon-only actions for a notification that carries a received file (Taildrop): copy path, copy image (images
// only), open folder, open file. Each names its action in a tooltip; a copy says "Copied".
Row {
    id: root

    property string path: ""

    spacing: 4
    visible: root.path !== ""

    readonly property var actions: [
        { glyph: "󰆏", tip: "Copy path",   run: () => CopyService.copyText(root.path),          copies: true },
        { glyph: "󰋩", tip: "Copy image",  run: () => CopyService.copyFile(root.path),          copies: true, imageOnly: true },
        { glyph: "󰝰", tip: "Open folder", run: () => NotificationService.openFolder(root.path), copies: false },
        { glyph: "󰏌", tip: "Open file",   run: () => NotificationService.openFile(root.path),   copies: false }
    ].filter(a => !a.imageOnly || NotificationService.isImage(root.path))

    Repeater {
        model: root.actions

        delegate: Rectangle {
            id: action

            required property var modelData

            width:  26
            height: 22
            radius: 4
            color:  area.containsMouse ? ThemeState.hover : "transparent"

            Text {
                anchors.centerIn: parent
                text:             action.modelData.glyph
                color:            area.containsMouse ? ThemeState.text : Theme.subtext
                font.family:      Theme.fontFamily
                font.pixelSize:   Theme.fontSize
            }

            MouseArea {
                id:           area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onEntered:    TooltipService.show(action, action.modelData.tip)
                onExited:     TooltipService.hide(action)
                onClicked: {
                    action.modelData.run()
                    if (action.modelData.copies) TooltipService.show(action, "Copied")
                }
            }
        }
    }
}
