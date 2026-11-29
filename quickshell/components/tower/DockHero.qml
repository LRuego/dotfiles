// components/tower/DockHero.qml
import QtQuick
import QtQuick.Effects
import qs.core
import qs.components.base
import qs.services.ui
import qs.services.tower

// The Tower's emblem at the top of the dock, and the button for its menu (DockMenu, over the game): the neon rainbow
// Tower in its own colors while towerd is running, grey and dimmed while it's stopped, pulsing while Launch runs; an
// amber dot while Rend or the Tower's Helium is closed (TowerService reopens them while the game is open). Click: the menu; right
// click: Launch, start/stop towerd. Hover: where it stands (scripts on, taps today, or the launch step).
Item {
    id: root

    property int  size:   46 // the art's glow takes about a sixth of each side
    property url  source: Assets.towerNeonRainbow
    property bool open:   false // its menu is showing
    readonly property bool hovered: mouse.containsMouse // for the menu's ClickAway
    signal clicked()

    readonly property bool active: TowerService.scriptsEnabled || TowerService.launching

    readonly property string status: {
        if (TowerService.launching) return TowerService.launchStep + "..."
        if (!TowerService.daemonActive) return "The Tower · service stopped"
        let parts = [TowerService.run, TowerService.gem]
        return `The Tower · ${parts.filter(p => p.enabled).length}/${parts.length} on · ${TowerService.todayTaps()} taps today`
    }
    onStatusChanged: if (mouse.containsMouse) TooltipService.show(root, root.status)

    width:  root.size
    height: root.size

    // Pulses while Launch runs (the hover and press scale is on the emblem inside).
    Item {
        id: pulse
        anchors.fill: parent

        SequentialAnimation on scale {
            running:   TowerService.launching
            loops:     Animation.Infinite
            onStopped: pulse.scale = 1
            NumberAnimation { to: 0.86; duration: 550; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0;  duration: 550; easing.type: Easing.InOutSine }
        }

        Image {
            id: emblem
            anchors.centerIn: parent
            width:      root.size
            height:     root.size
            sourceSize: Qt.size(root.size * 2, root.size * 2)
            source:     root.source
            smooth:     true
            mipmap:     true // from 1024 px
            scale:      mouse.pressed ? 0.93 : mouse.containsMouse || root.open ? 1.06 : 1
            layer.enabled: true
            layer.effect: MultiEffect {
                saturation: root.active ? 0 : -1
                brightness: root.active ? 0 : -0.45
            }

            Behavior on scale { NumberAnimation { duration: 100 } }
        }
    }

    MouseArea {
        id:              mouse
        anchors.fill:    parent
        hoverEnabled:    true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape:     Qt.PointingHandCursor
        onEntered:       TooltipService.show(root, root.status)
        onExited:        TooltipService.hide(root)
        onClicked: (e) => {
            TooltipService.hide(root)
            if (e.button === Qt.RightButton) menu.open = !menu.open
            else root.clicked()
        }
    }

    // Rend or the Tower's Helium is closed (reopened a moment later while the game is open; Launch otherwise).
    Rectangle {
        visible: TowerService.rendAddress === "" || TowerService.heliumAddress === ""
        x:       parent.width - width - 3
        y:       3
        width:   7
        height:  7
        radius:  3.5
        color:   DockTheme.warning
        border.width: 1.5
        border.color: DockTheme.background
    }

    ContextMenu {
        id:         menu
        anchorItem: root
        menuWidth:  170
        model: [
            { text: "Launch", action: () => TowerService.launch() }, // opens whatever is missing
            { text: TowerService.daemonActive ? "Stop service" : "Start service", action: () => TowerService.toggleService() }
        ]
    }
}
