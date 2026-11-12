// components/base/ContextMenuEntry.qml
import QtQuick
import Quickshell
import qs.services.ui
import qs.core

Item {
    id: entryRoot

    required property var entry
    property int          menuWidth: 200

    signal closeAll()
    // Rows with children don't trigger: the menu swaps to their entries in place
    signal enterSubmenu()

    width:          parent?.width ?? 200
    implicitHeight: entry.isSeparator ? 9 : 22

    // --- SEPARATOR ---
    Rectangle {
        visible:          entry.isSeparator
        anchors.centerIn: parent
        width:            parent.width - 20
        height:           1
        color:            Qt.rgba(ThemeState.text.r, ThemeState.text.g, ThemeState.text.b, 0.12)
    }

    // --- MENU ITEM ---
    MenuItem {
        id:             entryItem
        visible:        !entry.isSeparator
        width:          parent.width
        implicitHeight: 22
        contentSpacing: 4
        radius:         5
        hoverColor:     ThemeState.accent
        disabled:       !entry.enabled

        // Hovered rows sit on the accent pill, so their text flips to the base colour.
        readonly property color textColor: !entry.enabled ? Theme.subtext : (hovered ? Theme.base : ThemeState.text)

        onClicked: (button) => {
            if (!entry.enabled) return
            if (button === Qt.LeftButton) {
                if (entry.hasChildren) {
                    entryRoot.enterSubmenu()
                } else {
                    entry.triggered()
                    entryRoot.closeAll()
                }
            }
        }

        // Check indicator
        Item {
            width:                  14 // macOS-style gutter, always reserved
            height:                 parent.height
            anchors.verticalCenter: parent.verticalCenter

            Text {
                anchors.centerIn: parent
                visible:          entry.checkState === Qt.Checked
                text:             "✓"
                color:            entryItem.textColor
                font.pixelSize:   Theme.fontSizeSmall
                font.bold:        true
            }
        }

        // Icon
        Image {
            visible:                entry.icon !== ""
            source:                 entry.icon
            width:                  16
            height:                 16
            sourceSize.width:       width
            sourceSize.height:      height
            anchors.verticalCenter: parent.verticalCenter
            opacity:                entry.enabled ? 1 : 0.4
        }

        // Text — same entry color vocabulary as ContextMenu.qml's static entries.
        Text {
            text:                   entry.text
            color:                  entryItem.textColor
            font.family:            Theme.fontFamily
            font.pixelSize:         Theme.fontSizeSmall
            anchors.verticalCenter: parent.verticalCenter
            width:                  entryRoot.menuWidth - 50 - (entry.icon !== "" ? 20 : 0) - (entry.hasChildren ? 16 : 0)
            elide:                  Text.ElideRight
        }

        // Submenu arrow
        Text {
            visible:                entry.hasChildren
            text:                   "›"
            color:                  entryItem.textColor
            font.pixelSize:         Theme.fontSizeLarge
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
