// components/base/ContextMenu.qml
import QtQuick
import Quickshell
import qs.services.ui
import qs.core

PopupWindow {
    id: contextMenuRoot

    // --- API ---
    // menuHandle: DBus tray menus. model: custom static menus.
    property var        menuHandle: null
    property var        model:      []
    property bool       open:       false
    property var        anchorItem: null
    property int        menuWidth:  200
    // Set both (>=0) to anchor at a point within anchorItem instead of its
    // whole bounding box — for right-click menus that should open at the cursor.
    property real       anchorX:    -1
    property real       anchorY:    -1
    readonly property bool hovered: panelHover.hovered

    // DBus submenus open in place: entering one pushes its entry, the back row pops it. Every open level keeps its
    // own QsMenuOpener, since closing a parent level invalidates its children (a second popup per submenu crashed).
    property var _stack: []
    readonly property var _currentOpener: [menuOpener, subOpener1, subOpener2, subOpener3][Math.min(_stack.length, 3)]

    function enterSubmenu(entry) {
        if (contextMenuRoot._stack.length < 3) contextMenuRoot._stack = contextMenuRoot._stack.concat([entry])
    }
    function leaveSubmenu()      { contextMenuRoot._stack = contextMenuRoot._stack.slice(0, -1) }

    signal dismissed()
    signal closedAll()

    onDismissed: contextMenuRoot.open = false

    // Opening this one closes whatever other ContextMenu was open, anywhere in the shell.
    onOpenChanged: {
        if (!open) {
            contextMenuRoot._stack = []
            FocusService.clearContextMenu(contextMenuRoot)
            return
        }
        // The press that closed it was on the button that opened it, whose click is now toggling it back open
        if (clickAway.justClosed()) {
            contextMenuRoot.open = false
            return
        }
        FocusService.requestContextMenuOpen(contextMenuRoot)
    }

    // --- WINDOW CONFIG ---
    anchor {
        item:        contextMenuRoot.anchorItem
        edges:       Edges.Bottom | Edges.Left
        gravity:     Edges.Bottom | Edges.Right
        adjustment:  PopupAdjustment.All
        margins.top: 5

        rect: {
            if (!anchorItem) return Qt.rect(0, 0, 0, 0)
            if (contextMenuRoot.anchorX >= 0 && contextMenuRoot.anchorY >= 0)
                return Qt.rect(contextMenuRoot.anchorX, contextMenuRoot.anchorY, 1, 1)
            return Qt.rect(0, 0, anchorItem.width, anchorItem.height)
        }
    }

    implicitWidth:  contextMenuRoot.menuWidth
    implicitHeight: contextColumn.implicitHeight + 10 + 5
    visible:        open && anchorItem !== null
    color:          "transparent"

    // --- CLOSING ---
    // No grab: a click outside closes it and still lands where it was aimed.
    ClickAway {
        id:     clickAway
        active: contextMenuRoot.visible
        key:    String(contextMenuRoot)
        inside: [contextMenuRoot]
        onClickedAway: contextMenuRoot.dismissed()
    }

    // Opens the DBus menu entries via QsMenuOpener
    QsMenuOpener {
        id:   menuOpener
        menu: contextMenuRoot.open ? contextMenuRoot.menuHandle : null
    }
    QsMenuOpener { id: subOpener1; menu: contextMenuRoot.open ? (contextMenuRoot._stack[0] ?? null) : null }
    QsMenuOpener { id: subOpener2; menu: contextMenuRoot.open ? (contextMenuRoot._stack[1] ?? null) : null }
    QsMenuOpener { id: subOpener3; menu: contextMenuRoot.open ? (contextMenuRoot._stack[2] ?? null) : null }

    // --- VISUALS ---
    Rectangle {
        anchors.top:       parent.top
        anchors.left:      parent.left
        anchors.right:     parent.right
        anchors.topMargin: 5
        height:            contextColumn.implicitHeight + 10
        // Same translucent panel as NotificationCenter; Hyprland blurs popups behind it.
        color:             Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.8)
        radius:            Theme.cornerRadius
        border.color:      ThemeState.border
        border.width:      1

        HoverHandler { id: panelHover }

        Column {
            id:              contextColumn
            anchors.fill:    parent
            anchors.margins: 5
            spacing:         0

            // Back row while inside a DBus submenu, titled with the submenu's own name
            MenuItem {
                id:             backRow
                visible:        contextMenuRoot._stack.length > 0
                width:          contextColumn.width
                implicitHeight: 22
                contentSpacing: 4
                radius:         5
                hoverColor:     ThemeState.accent
                onClicked: (button) => { if (button === Qt.LeftButton) contextMenuRoot.leaveSubmenu() }

                Text {
                    width:          14
                    text:           "‹"
                    color:          backRow.hovered ? Theme.base : Theme.subtext
                    font.pixelSize: Theme.fontSizeLarge
                    horizontalAlignment: Text.AlignHCenter
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text:           contextMenuRoot._stack.length > 0 ? contextMenuRoot._stack[contextMenuRoot._stack.length - 1].text : ""
                    color:          backRow.hovered ? Theme.base : Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // DBus menu entries
            Repeater {
                model: contextMenuRoot.menuHandle ? contextMenuRoot._currentOpener.children : []

                delegate: ContextMenuEntry {
                    required property var modelData
                    readonly property var menu: contextMenuRoot
                    width:     contextColumn.width
                    entry:     modelData
                    menuWidth: menu.menuWidth
                    onEnterSubmenu: menu.enterSubmenu(modelData)
                    onCloseAll: {
                        menu.open = false
                        menu.closedAll()
                    }
                }
            }

            // Static model entries
            Repeater {
                model: contextMenuRoot.menuHandle ? [] : contextMenuRoot.model

                delegate: Loader {
                    required property var modelData
                    readonly property var menu: contextMenuRoot
                    width: contextColumn.width

                    sourceComponent: modelData.separator ? separatorComponent : staticItemComponent

                    Component {
                        id: separatorComponent
                        Item {
                            width:  parent?.width ?? 0
                            height: 9

                            Rectangle {
                                anchors.centerIn: parent
                                width:            parent.width - 20
                                height:           1
                                color:            Qt.rgba(ThemeState.text.r, ThemeState.text.g, ThemeState.text.b, 0.12)
                            }
                        }
                    }

                    Component {
                        id: staticItemComponent
                        MenuItem {
                            id:    staticEntryItem
                            width: parent?.width ?? 0
                            implicitHeight: 22
                            contentSpacing: 4
                            radius:         5
                            disabled:       modelData.enabled === false
                            onClicked: (button) => {
                                if (button === Qt.LeftButton && modelData.action) {
                                    modelData.action()
                                    if (modelData.closeOnClick !== false) menu.open = false
                                }
                            }
                            // Entry color vocabulary: inactive->subtext, hovered->base on the accent pill, destructive-on-hover->urgent text.
                            readonly property color entryColor: {
                                if (modelData.enabled === false) return Theme.subtext
                                if (modelData.destructive && staticEntryItem.hovered) return Theme.urgent
                                if (staticEntryItem.hovered) return Theme.base
                                return ThemeState.text
                            }
                            // Destructive entries keep a neutral pill so the red text stays readable.
                            hoverColor: modelData.destructive ? Qt.rgba(ThemeState.text.r, ThemeState.text.g, ThemeState.text.b, 0.10) : ThemeState.accent

                            // macOS-style checkmark gutter, always reserved so labels line up.
                            Text {
                                width:          14
                                text:           modelData.checked ? "✓" : ""
                                color:          staticEntryItem.entryColor
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold:      true
                                horizontalAlignment: Text.AlignHCenter
                            }

                            IconLabel {
                                icon:      modelData.icon ?? ""
                                colorize:  true
                                iconSize:  Theme.fontSizeSmall
                                iconColor: staticEntryItem.entryColor
                                text:      modelData.text ?? ""
                                textSize:  Theme.fontSizeSmall
                                textColor: staticEntryItem.entryColor
                            }
                        }
                    }
                }
            }
        }
    }
}
