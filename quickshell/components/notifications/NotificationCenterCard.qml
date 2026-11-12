// components/notifications/NotificationCenterCard.qml
import QtQuick
import qs.core
import qs.services.ui
import qs.components.base

Item {
    id: root

    // --- PROPERTIES ---
    property string appName: ""
    property string summary: ""
    property string body:    ""
    property string icon:    ""
    property string image:   ""
    property int    notifId:    -1
    property int    count:      1
    property bool   hasDefault: false
    property var    time:       0
    property string filePath:   ""

    onIconChanged: appIcon.failed = false
    // Nested ListModel of every kept message, newest first
    property var    messages:   null
    property bool   expanded:   false

    // --- STYLE ---
    property int tinySize:  Theme.fontSizeTiny
    property int iconSlot:  28 + 10

    readonly property int olderCount: (messages?.count ?? 1) - 1

    width:  parent?.width ?? 320
    height: Math.max(56, cardLayout.implicitHeight + 24)

    // Fades in only when really added, not when scrolling recreates the card.
    ListView.onAdd:    function() { addAnim.start() }
    ListView.onRemove: function() { removeAnim.start() }

    NumberAnimation {
        id:       addAnim
        target:   root
        property: "opacity"
        from:     0; to: 1
        duration: 300; easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: removeAnim
        PropertyAction { target: root; property: "ListView.delayRemove"; value: true }
        NumberAnimation {
            target:   root
            property: "opacity"
            to:       0
            duration: 250; easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target:   root
            property: "height"
            to:       0
            duration: 200; easing.type: Easing.OutQuad
        }
        PropertyAction { target: root; property: "ListView.delayRemove"; value: false }
    }

    // --- HOVER TINT (full bleed — card spans panel edge-to-edge) ---
    Rectangle {
        anchors.fill: parent
        color:        cardHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    HoverHandler { id: cardHover }

    Column {
        id:      cardLayout
        anchors {
            fill:         parent
            topMargin:    12
            bottomMargin: 12
            leftMargin:   16
            rightMargin:  16
        }
        spacing: 8

        // --- NEWEST MESSAGE (click opens, right click dismisses the whole app) ---
        Item {
            width:          parent.width
            implicitHeight: mainColumn.implicitHeight

            // Under the content, so the file icons get their own clicks.
            MouseArea {
                anchors.fill:    parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape:     root.hasDefault ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton && root.hasDefault)
                        NotificationService.invokeDefault(root.notifId, root.appName)
                    else if (mouse.button === Qt.RightButton)
                        NotificationService.dismissHistory(root.appName)
                }
            }

            Column {
                id:      mainColumn
                width:   parent.width
                spacing: 8

                Row {
                    width:   parent.width
                    spacing: 10

                    // --- ICON + BADGE CONTAINER ---
                    Item {
                        width:                  28
                        height:                 28
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            id:                appIcon
                            anchors.fill:      parent
                            sourceSize.width:  width
                            sourceSize.height: height
                            smooth:            true
                            mipmap:            true

                            // A missing or broken icon shows the fallback; a reused card starts over when its icon changes.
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
                            width:               Math.max(16, badgeText.implicitWidth + 6)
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

                    // --- TEXT ---
                    Column {
                        width:                  parent.width - 28 - 10
                        spacing:                2
                        anchors.verticalCenter: parent.verticalCenter

                        Row {
                            width:   parent.width
                            spacing: 6

                            Text {
                                text:           root.appName
                                color:          ThemeState.text
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold:      true
                                elide:          Text.ElideRight
                                width:          parent.width - timeText.implicitWidth - 6
                            }

                            Text {
                                id:             timeText
                                // minuteTick re-evaluates it every minute while the center is open
                                text:           (NotificationService.minuteTick, root.time > 0 ? _formatTime(root.time) : "")
                                color:          Theme.subtext
                                font.family:    Theme.fontFamily
                                font.pixelSize: Theme.fontSizeTiny
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Text {
                            text:           root.summary
                            textFormat:     Text.PlainText
                            width:          parent.width
                            color:          ThemeState.text
                            font.family:    Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            elide:          Text.ElideRight
                        }

                        Text {
                            text:             root.body
                            textFormat:       Text.PlainText
                            width:            parent.width
                            color:            Theme.subtext
                            font.family:      Theme.fontFamily
                            font.pixelSize:   Theme.fontSizeSmall
                            elide:            Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                }

                // --- IMAGE PREVIEW ---
                Item {
                    width:   parent.width
                    height:  imagePreview.visible ? 80 : deletedLabel.visible ? 20 : 0
                    visible: root.image !== ""

                    Image {
                        id:                imagePreview
                        anchors.fill:      parent
                        source:            root.image !== "" ? (root.image.startsWith("/") ? "file://" + root.image : root.image) : ""
                        fillMode:          Image.PreserveAspectCrop
                        autoTransform:     true
                        sourceSize.width:  width * 2
                        sourceSize.height: height * 2
                        asynchronous:      true
                        visible:           status !== Image.Error && root.image !== ""

                        Rectangle {
                            anchors.fill: parent
                            color:        "transparent"
                            border.color: ThemeState.border
                            border.width: 1
                            radius:       4
                        }
                    }

                    Text {
                        id:               deletedLabel
                        anchors.centerIn: parent
                        visible:          imagePreview.status === Image.Error
                        text:             "Image deleted"
                        color:            Theme.subtext
                        font.family:      Theme.fontFamily
                        font.pixelSize:   Theme.fontSizeSmall
                        font.italic:      true
                    }
                }

                NotificationFileActions {
                    path: root.filePath
                    x:    parent.width - width
                }
            }
        }

        // --- OLDER MESSAGES TOGGLE (right-aligned pill) ---
        Item {
            visible:        root.olderCount > 0
            width:          parent.width
            implicitHeight: togglePill.height

            Rectangle {
                id:            togglePill
                anchors.right: parent.right
                width:         toggleRow.implicitWidth + 16
                height:        toggleRow.implicitHeight + 6
                radius:        height / 2
                color:         toggleArea.containsMouse ? ThemeState.hover : "transparent"
                border.color:  ThemeState.border
                border.width:  1
                Behavior on color { ColorAnimation { duration: 100 } }

                Row {
                    id:               toggleRow
                    anchors.centerIn: parent
                    spacing:          4

                    Text {
                        text:           root.expanded ? "Show less" : root.olderCount + " more"
                        color:          toggleArea.containsMouse ? ThemeState.text : Theme.subtext
                        font.family:    Theme.fontFamily
                        font.pixelSize: root.tinySize
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    IconLabel {
                        icon:      Assets.caretDown
                        colorize:  true
                        iconColor: toggleArea.containsMouse ? ThemeState.text : Theme.subtext
                        size:      root.tinySize
                        rotation:  root.expanded ? 180 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                }

                MouseArea {
                    id:           toggleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    root.expanded = !root.expanded
                }
            }
        }

        // --- OLDER MESSAGES (one line each, under a rail; click opens, right click dismisses) ---
        Item {
            visible:        root.expanded && root.olderCount > 0
            width:          parent.width
            implicitHeight: olderColumn.implicitHeight

            Rectangle {
                x:      root.iconSlot - 10
                width:  2
                height: parent.height
                radius: 1
                color:  ThemeState.border
            }

            Column {
                id:      olderColumn
                x:       root.iconSlot - 4
                width:   parent.width - x
                spacing: 2

                Repeater {
                    model: root.expanded ? root.messages : null

                    delegate: Item {
                        id:             msgItem
                        required property int    index
                        required property string summary
                        required property string body
                        required property var    time
                        required property int    notifId
                        required property bool   hasDefault

                        visible:        index > 0
                        width:          olderColumn.width
                        implicitHeight: msgRow.implicitHeight + 6

                        Rectangle {
                            anchors.fill: parent
                            radius:       4
                            color:        msgArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                        }

                        Row {
                            id:                     msgRow
                            x:                      6
                            width:                  parent.width - 12
                            spacing:                6
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                id:             msgSummary
                                text:           msgItem.summary
                                textFormat:     Text.PlainText
                                color:          ThemeState.text
                                font.family:    Theme.fontFamily
                                font.pixelSize: root.tinySize
                                font.bold:      true
                                elide:          Text.ElideRight
                                width:          Math.min(implicitWidth, (parent.width - msgTime.implicitWidth) * 0.45)
                            }

                            Text {
                                text:           msgItem.body
                                textFormat:     Text.PlainText
                                color:          Theme.subtext
                                font.family:    Theme.fontFamily
                                font.pixelSize: root.tinySize
                                elide:          Text.ElideRight
                                width:          parent.width - msgSummary.width - msgTime.implicitWidth - 12
                            }

                            Text {
                                id:             msgTime
                                text:           msgItem.time > 0 ? root._formatTime(msgItem.time) : ""
                                color:          Theme.subtext
                                opacity:        0.7
                                font.family:    Theme.fontFamily
                                font.pixelSize: root.tinySize
                            }
                        }

                        MouseArea {
                            id:              msgArea
                            anchors.fill:    parent
                            hoverEnabled:    true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape:     msgItem.hasDefault ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton && msgItem.hasDefault)
                                    NotificationService.invokeDefault(msgItem.notifId, root.appName)
                                else if (mouse.button === Qt.RightButton)
                                    NotificationService.dismissMessage(root.appName, msgItem.index)
                            }
                        }
                    }
                }
            }
        }
    }

    // --- HELPERS ---
    function _formatTime(ts) {
        let diff = Math.floor((Date.now() - ts) / 1000)

        if (diff < 60)   return "just now"

        if (diff < 3600) {
            return Math.floor(diff / 60) + "m ago"
        }

        if (diff < 86400) {
            let h = Math.floor(diff / 3600)
            let m = Math.floor((diff % 3600) / 60)
            return m > 0 ? h + "h " + m + "m ago" : h + "h ago"
        }

        // plain "Xd ago" for days 1–3, compound units kick in after 3 days
        if (diff < 259200) {
            return Math.floor(diff / 86400) + "d ago"
        }

        if (diff < 2592000) { // up to 30 days
            let w = Math.floor(diff / 604800)
            let d = Math.floor((diff % 604800) / 86400)
            if (w > 0) return d > 0 ? w + "w " + d + "d ago" : w + "w ago"
            return Math.floor(diff / 86400) + "d ago"
        }

        // older than 30 days → absolute date
        let date     = new Date(ts)
        let months   = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
        let sameYear = date.getFullYear() === new Date().getFullYear()
        return months[date.getMonth()] + " " + date.getDate() + (sameYear ? "" : ", " + date.getFullYear())
    }
}
