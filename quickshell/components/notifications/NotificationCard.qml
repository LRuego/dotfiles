// components/notifications/NotificationCard.qml
import QtQuick
import qs.core
import qs.services.ui
import qs.components.base

Rectangle {
    id: root

    // --- PROPERTIES ---
    property string summary:    ""
    property string body:       ""
    property string icon:       ""
    property string image:      ""
    property string appName:    ""
    property int    notifId:    -1
    property int    count:      1
    property bool   hasDefault: false
    property int    urgency:    1
    property string filePath:   ""

    // Quickshell's own notifications (negative ids) lead with their source ("The Tower"), then the title and body.
    readonly property bool   internal:    root.notifId < 0
    readonly property string headingText: root.internal ? root.appName : root.summary
    readonly property string bodyText:    root.internal ? [root.summary, root.body].filter(t => t !== "").join("\n") : root.body

    onIconChanged: iconImage.failed = false

    width:        320
    height:       Math.max(64, mainLayout.implicitHeight + 32)
    radius:       Theme.cornerRadius
    color:        Theme.surface0
    border.color: root.urgency === 2 ? Theme.urgent : ThemeState.border
    border.width: 1
    opacity:      0
    x:            30

    Component.onCompleted: addAnim.start()

    ListView.onAdd:    function() { addAnim.start() }
    ListView.onRemove: function() { removeAnim.start() }

    ParallelAnimation {
        id: addAnim
        NumberAnimation { target: root; property: "opacity"; from: 0;  to: 1; duration: 400; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "x";       from: 30; to: 0; duration: 400; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: removeAnim
        PropertyAction { target: root; property: "ListView.delayRemove"; value: true }
        ParallelAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0;  duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "x";       to: 30; duration: 300; easing.type: Easing.OutCubic }
        }
        PropertyAction { target: root; property: "ListView.delayRemove"; value: false }
    }

    // Under the content, so the file icons get their own clicks; hover pauses the timer anywhere on the card.
    MouseArea {
        anchors.fill:    parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape:     root.hasDefault ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton && root.hasDefault)
                NotificationService.invokeDefault(root.notifId, root.appName)
            else
                NotificationService.dismiss(root.notifId)
        }
    }

    HoverHandler {
        onHoveredChanged: hovered ? NotificationService.pauseTimer(root.appName) : NotificationService.resumeTimer(root.appName)
    }

    // --- LAYOUT ---
    Column {
        id:              mainLayout
        anchors.fill:    parent
        anchors.margins: 16
        spacing:         12

        Row {
            id:      contentRow
            width:   parent.width
            spacing: 12

            // --- ICON + BADGE CONTAINER ---
            Item {
                width:                  32
                height:                 32
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    id:                iconImage
                    anchors.fill:      parent
                    sourceSize.width:  width
                    sourceSize.height: height
                    smooth:            true
                    mipmap:            true

                    // A missing or broken icon shows the fallback; a reused row starts over when its icon changes.
                    property bool failed: false
                    readonly property string targetIcon: root.icon !== "" && !failed ? root.icon : Assets.notificationFallback

                    source: {
                        if (targetIcon.startsWith("file://")) return targetIcon
                        if (targetIcon.startsWith("/"))       return "file://" + targetIcon
                        return "image://icon/" + targetIcon
                    }

                    onStatusChanged: if (status === Image.Error && root.icon !== "") failed = true

                    fillMode: Image.PreserveAspectFit
                }

                // --- BADGE (top-right of icon) ---
                Rectangle {
                    visible:             root.count > 1
                    width:               badgeText.implicitWidth + 6
                    height:              16
                    radius:              8
                    color:               Theme.urgent
                    anchors.top:         parent.top
                    anchors.right:       parent.right
                    anchors.topMargin:   -4
                    anchors.rightMargin: -6
                    z:                   10

                    Text {
                        id:               badgeText
                        anchors.centerIn: parent
                        text:             root.count > 99 ? "99+" : root.count
                        color:            Theme.base
                        font.family:      Theme.fontFamily
                        font.pixelSize:   Theme.fontSizeTiny - 2
                        font.bold:        true
                    }
                }
            }

            Column {
                id:      textColumn
                width:   parent.width - 32 - 12
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    text:           root.headingText
                    textFormat:     Text.PlainText
                    width:          parent.width
                    color:          ThemeState.text
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold:      true
                    elide:          Text.ElideRight
                }

                Text {
                    text:             root.bodyText
                    visible:          text !== ""
                    textFormat:       Text.PlainText
                    width:            parent.width
                    color:            Theme.subtext
                    font.family:      Theme.fontFamily
                    font.pixelSize:   Theme.fontSizeSmall
                    wrapMode:         Text.Wrap
                    maximumLineCount: root.image !== "" ? 2 : 4
                    elide:            Text.ElideRight
                }
            }
        }

        Image {
            id:                previewImage
            width:             parent.width
            height:            120
            source:            root.image !== "" ? (root.image.startsWith("/") ? "file://" + root.image : root.image) : ""
            visible:           root.image !== "" && status !== Image.Error
            asynchronous:      true
            fillMode:          Image.PreserveAspectCrop
            autoTransform:     true
            sourceSize.width:  width * 2
            sourceSize.height: height * 2

            Rectangle {
                anchors.fill: parent
                color:        "transparent"
                border.color: ThemeState.border
                border.width: 1
                radius:       4
            }
        }

        NotificationFileActions {
            path: root.filePath
            x:    parent.width - width
        }
    }
}
