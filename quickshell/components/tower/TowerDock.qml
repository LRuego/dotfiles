// components/tower/TowerDock.qml
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.core
import qs.components.base
import qs.services.ui
import qs.services.tower

// The phone remote's rail on the desktop: a floating window beside Waydroid, on the game's screen-edge side
// (TowerDockService places it, parks it while the game is dragged and slides it back out from behind the game).
// Auto-Run and Auto-Gem (click switches, right-click for more), next check, Bob and Ad Claims, the labs, quick actions
// (relaunch a closed app, screenshot) and ⋯ for the Tower menu over the game.
// No health dot or tier/wave/run: those are the phone's, for when it can't see the game; here the game is right there.
// Colours: Project Rend's Dark theme (TowerPalette), the gem as on the phone.
FloatingWindow {
    id: root

    title:          TowerDockService.title
    visible:        TowerDockService.wanted
    implicitWidth:  TowerDockService.dockWidth
    implicitHeight: 1017
    color:          "transparent" // the content slides in; TowerFrame's fill shows behind it meanwhile

    // --- PALETTE (Project Rend's Dark theme, TowerPalette) ---
    readonly property color bg:      TowerPalette.background
    readonly property color tile:    TowerPalette.card
    readonly property color line:    TowerPalette.border
    readonly property color fg:      TowerPalette.foreground
    readonly property color label:   TowerPalette.mutedForeground
    readonly property color muted:   TowerPalette.dim
    readonly property color green:   TowerPalette.live
    readonly property color pink:    TowerPalette.gem
    readonly property color purple:  TowerPalette.primaryLight
    readonly property color amber:   TowerPalette.warning
    readonly property color red:     TowerPalette.error
    readonly property color runTint: TowerPalette.run

    // --- SIZES ---
    // Desktop-sized (the phone's 44 px buttons are touch targets on a 3× screen); glows are the phone's CSS scaled the
    // same way: box-shadow 0 0 12px -2px outside, inset 0 0 10px -4px inside.
    readonly property int  buttonSize: 40
    readonly property int  buttonRadius: 11
    readonly property real glowScale: root.buttonSize / 44

    // --- STATE ---
    readonly property var  status:   TowerService.status
    readonly property var  run:      TowerService.run
    readonly property var  gem:      TowerService.gem

    // Seconds, ticking while the dock shows (countdowns and run time).
    property real now: Date.now() / 1000
    Timer {
        interval: 1000
        repeat:   true
        running:  root.visible
        onTriggered: root.now = Date.now() / 1000
    }


    function clock(s) {
        s = Math.max(0, Math.round(s))
        return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`
    }

    readonly property string nextText: {
        if (!TowerService.daemonActive) return "—"
        if (!root.run.enabled) return "off"
        if (root.run.state === "busy") return "busy"
        if (root.run.state === "waiting") return "wait"
        return root.run.next ? root.clock(root.run.next - root.now) : "—"
    }


    // --- PARTS ---
    component ScriptButton: Rectangle {
        id: btn
        property string partKey: ""
        property var    part:    ({})
        property string icon:    ""
        property string image:   "" // a full-colour image instead of the tinted icon
        property real   iconScale: 1.0
        property color  tint:    root.green
        readonly property bool on:   part.enabled === true
        readonly property color edge: !on ? root.line : (part.error ? root.red : part.state === "waiting" ? root.amber : btn.tint)

        width:  root.buttonSize
        height: root.buttonSize
        radius: root.buttonRadius
        color:  root.tile
        border.width: 1.25
        border.color: btn.edge
        anchors.horizontalCenter: parent.horizontalCenter
        scale: mouse.pressed ? 0.93 : 1.0

        Behavior on scale { NumberAnimation { duration: 100 } }
        Behavior on border.color { ColorAnimation { duration: 200 } }

        // Neon glow while on: a blurred shadow outside (under the button)...
        RectangularShadow {
            z:            -1
            anchors.fill: parent
            radius:       parent.radius
            blur:         12 * root.glowScale
            spread:       -2 * root.glowScale
            color:        btn.edge
            opacity:      btn.on ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }

        // ...and one inside: a blurred ring along the border, cut to the button's shape.
        Item {
            anchors.fill:  parent
            opacity:       btn.on ? 0.55 : 0
            visible:       opacity > 0
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource:  innerMask
            }
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Rectangle {
                anchors.fill:  parent
                radius:        btn.radius
                color:         "transparent"
                border.width:  4 * root.glowScale
                border.color:  btn.edge
                layer.enabled: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur:        1.0
                    blurMax:     Math.round(10 * root.glowScale)
                }
            }
        }

        Rectangle {
            id:            innerMask
            anchors.fill:  parent
            radius:        btn.radius
            visible:       false
            layer.enabled: true
        }

        IconLabel {
            visible:    btn.image === ""
            anchors.centerIn: parent
            icon:       btn.icon
            iconSize:   Math.round(20 * btn.iconScale)
            colorize:   true
            iconColor:  btn.on ? btn.edge : root.muted
            showText:   false
        }

        // A full-colour image (the game's gem), drawn like towerlink's rail: its own colours with a glow in the
        // button's colour while on, grey and dimmed while off.
        Image {
            visible:          btn.image !== ""
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 1 // the gem's weight is in its wide top: down a pixel to look centred
            source:           btn.image
            width:            24 // even, like the button, so it centres on whole pixels
            height:           24
            sourceSize:       Qt.size(48, 48)
            smooth:           true
            layer.enabled:    visible
            layer.effect: MultiEffect {
                saturation:             btn.on ? 0 : -1
                brightness:             btn.on ? 0 : -0.4
                shadowEnabled:          btn.on
                shadowColor:            Qt.rgba(btn.edge.r, btn.edge.g, btn.edge.b, 0.8)
                shadowBlur:             1.0
                blurMax:                Math.round(4 * root.glowScale) * 2 // the phone's drop-shadow(0 0 4px)
                shadowHorizontalOffset: 0
                shadowVerticalOffset:   0
            }
        }

        // A round in progress: an amber arc turning around the button.
        Rectangle {
            visible:         btn.part.state === "busy"
            anchors.fill:    parent
            anchors.margins: -4
            radius:          root.buttonRadius + 3
            color:           "transparent"
            border.width:    2
            border.color:    root.amber
            opacity:         0.8
            SequentialAnimation on opacity {
                running: btn.part.state === "busy"
                loops:   Animation.Infinite
                NumberAnimation { from: 0.9; to: 0.25; duration: 600 }
                NumberAnimation { from: 0.25; to: 0.9; duration: 600 }
            }
        }

        MouseArea {
            id:              mouse
            anchors.fill:    parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape:     Qt.PointingHandCursor
            onClicked: (e) => {
                if (e.button === Qt.RightButton) partMenu.open = !partMenu.open
                else TowerService.togglePart(btn.partKey)
            }
        }

        ContextMenu {
            id:         partMenu
            anchorItem: btn
            menuWidth:  170
            model: [
                { text: btn.on ? "Switch off" : "Switch on", action: () => TowerService.togglePart(btn.partKey) },
                { text: "Run now",  action: () => TowerService.runOnce(btn.partKey, false) },
                { text: "Dry run",  action: () => TowerService.runOnce(btn.partKey, true) },
                { text: "Open log", action: () => TowerService.openLog(btn.partKey) }
            ]
        }
    }

    component Sep: Rectangle {
        width: 26; height: 1
        color: root.line
        anchors.horizontalCenter: parent.horizontalCenter
    }

    component Small: Text {
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        font.family:    Theme.fontFamily
        font.pixelSize: 10
        color:          root.label
    }

    // --- SLIDE ---
    // Out from behind the game once the dock is at its spot. reveal runs 0 → 1 here and in TowerFrame (same timing,
    // keep in step): the frame's outer edge moves out by the dock's width × reveal, and the content's edge follows it,
    // so the dock is drawn exactly as far as the frame has grown.
    readonly property int slideMs: 180
    property real reveal: 0
    Component.onCompleted: root.reveal = TowerDockService.shown ? 1 : 0

    Connections {
        target: TowerDockService
        function onShownChanged() {
            revealIn.stop()
            if (TowerDockService.shown) revealIn.restart()
            else root.reveal = 0
        }
    }

    NumberAnimation {
        id:       revealIn
        target:   root
        property: "reveal"
        from:     0
        to:       1
        duration: root.slideMs
        easing.type: Easing.OutCubic
    }

    Item {
        id: slide
        readonly property real drawn: root.width * root.reveal
        width:  root.width
        height: root.height
        x:      TowerDockService.side === "left" ? root.width - drawn : drawn - root.width

        Rectangle {
            anchors.fill: parent
            color:        root.bg
        }

        Column {
            anchors.fill:      parent
            anchors.topMargin: 12
            spacing:           6

            ScriptButton {
                partKey:   "run"
                part:      root.run
                icon:      Assets.towerAutoRestart
                tint:      root.runTint
            }
            Small {
                text:  root.nextText
                color: root.run.state === "busy" || root.run.state === "waiting" ? root.amber : root.run.enabled ? root.label : root.muted
            }

            Sep {}

            ScriptButton {
                partKey:   "gem"
                part:      root.gem
                image:     Assets.towerGemGame
                tint:      root.pink
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(TowerService.count(root.gem, "today", "gems"))
                color: root.fg
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.bold: true
            }
            Small {
                readonly property var ads: root.gem.adClaims
                text:  ads ? `${ads.today}/${ads.max}` : String(TowerService.count(root.gem, "today", "rewards"))
                color: root.muted
            }

            Item { width: 1; height: 4 }

            // Labs: level in the ring, time left under it; hover for the card with names (LabsCard)
            Column {
                id: labsSection
                visible: TowerSaveService.slots.length > 0
                width:   parent.width
                spacing: 0

                HoverHandler { id: labsHover }

                Sep {}
                Item { width: 1; height: 8 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text:               "LABS"
                    color:              labsHover.hovered ? root.fg : root.label
                    font.family:        Theme.fontFamily
                    font.pixelSize:     7
                    font.bold:          true
                    font.letterSpacing: 0.8
                }
                Item { width: 1; height: 6 }
                Repeater {
                    model: TowerSaveService.slots
                    LabRing {
                        required property var modelData
                        anchors.horizontalCenter: parent.horizontalCenter
                        slot: modelData
                        now:  root.now
                    }
                }
            }
        }

        // Quick actions, above ⋯
        DockAction {
            id: camera
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom:       more.top
            anchors.bottomMargin: 8
            size:      root.buttonSize
            radius:    root.buttonRadius
            glyph:     "󰄀" // nf-md-camera
            onClicked: TowerDockService.screenshotGame()
        }

        // ⋯: the dock's menu (DockMenu), over the game
        Rectangle {
            id: more
            width: root.buttonSize; height: root.buttonSize; radius: root.buttonRadius
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            color: root.tile
            border.width: 1.25
            border.color: root.menuOpen ? root.fg : moreHover.hovered ? root.label : root.line

            HoverHandler { id: moreHover }

            Row {
                anchors.centerIn: parent
                spacing: 4
                Repeater {
                    model: 3
                    Rectangle { width: 4; height: 4; radius: 2; color: root.menuOpen ? root.fg : root.muted }
                }
            }

            // Rend or the Tower's Helium is closed: relaunch it from the menu's Apps.
            Rectangle {
                visible: TowerService.rendAddress === "" || TowerService.heliumAddress === ""
                x:       parent.width - width - 5
                y:       5
                width:   6
                height:  6
                radius:  3
                color:   root.amber
            }

            MouseArea {
                anchors.fill: parent
                cursorShape:  Qt.PointingHandCursor
                onClicked:    root.menuOpen = !root.menuOpen
            }
        }
    }

    // --- LABS CARD ---
    // Beside the dock over the game's edge, only while the pointer is on the dock's labs. Never takes input (empty
    // mask), so it can't catch a click meant for the game.
    PopupWindow {
        id: labsPopup
        readonly property int pad:  24 // room for the shadow
        readonly property bool dockRight: TowerDockService.side === "right"

        anchor.item:       labsSection
        anchor.edges:      Edges.Top | Edges.Left
        anchor.gravity:    labsPopup.dockRight ? (Edges.Bottom | Edges.Left) : (Edges.Bottom | Edges.Right)
        anchor.adjustment: PopupAdjustment.Slide
        anchor.rect: labsPopup.dockRight ? Qt.rect(-6 + labsPopup.pad, -6 - labsPopup.pad, 1, 1)
                                         : Qt.rect(labsSection.width + 6 - labsPopup.pad, -6 - labsPopup.pad, 1, 1)

        implicitWidth:  labsCard.width + labsPopup.pad * 2
        implicitHeight: labsCard.implicitHeight + labsPopup.pad * 2
        color:   "transparent"
        mask:    Region { item: null }
        visible: labsHover.hovered && TowerDockService.shown && TowerSaveService.slots.length > 0 && !root.menuOpen

        onVisibleChanged: if (visible) labsIn.restart()

        RectangularShadow {
            anchors.fill:     labsCard
            radius:           labsCard.radius
            blur:             20
            offset.y:         4
            color:            Qt.rgba(0, 0, 0, 0.85)
            opacity:          labsCard.opacity
        }

        LabsCard {
            id:  labsCard
            x:   labsPopup.pad
            y:   labsPopup.pad
            now: root.now
        }

        // Out from behind the dock: a short slide away from it and a fade.
        ParallelAnimation {
            id: labsIn
            NumberAnimation { target: labsCard; property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation {
                target: labsCard; property: "x"; duration: 140; easing.type: Easing.OutCubic
                from: labsPopup.pad + (labsPopup.dockRight ? 8 : -8); to: labsPopup.pad
            }
        }
    }

    // --- ⋯ MENU ---
    // The bar's Tower menu in the dock's colours (DockMenu), over the game at its width, its bottom level with ⋯'s and
    // as tall as the page. Closes on ⋯, a click anywhere else, or when the dock parks (the game being dragged).
    property bool menuOpen: false

    Connections {
        target: TowerDockService
        function onShownChanged() { if (!TowerDockService.shown) root.menuOpen = false }
    }

    PopupWindow {
        id: menuPopup
        readonly property var game: TowerDockService.link.game ?? null

        anchor.window:     root
        anchor.edges:      Edges.Top | Edges.Left
        anchor.gravity:    Edges.Top | Edges.Right // grows up from ⋯'s bottom edge
        anchor.adjustment: PopupAdjustment.None
        // x: the game's left edge (past the dock on the left; the game's width back from it on the right).
        // y: ⋯'s bottom edge.
        anchor.rect: Qt.rect(TowerDockService.side === "left" ? root.width : -(menuPopup.game?.w ?? 0),
                             more.y + more.height, 1, 1)

        implicitWidth:  menuPopup.game?.w ?? 450
        implicitHeight: Math.max(1, dockMenu.implicitHeight)
        color:   "transparent"
        visible: root.menuOpen && TowerDockService.shown && menuPopup.game !== null

        DockMenu {
            id: dockMenu
            width:            menuPopup.width
            height:           menuPopup.height
            open:             menuPopup.visible
            now:              root.now
            onCloseRequested: root.menuOpen = false

            HoverHandler { id: menuHover }
        }

        ClickAway {
            active:        menuPopup.visible
            key:           "towerdock-menu"
            inside:        [menuHover, moreHover, FocusService.openContextMenu]
            onClickedAway: root.menuOpen = false
        }
    }
}
