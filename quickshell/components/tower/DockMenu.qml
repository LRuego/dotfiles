// components/tower/DockMenu.qml
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.core
import qs.services.input
import qs.services.system
import qs.services.ui
import qs.services.tower
import "../../lib/towerLog.js" as TowerLog
import "../../lib/towerScripts.js" as TowerScripts

// The dock's menu, opened from its emblem (DockHero): a frosted black panel over the game (DockMenuOverlay places it
// and hyprland.lua blurs what's behind). Main page, as tall as its content: The Tower header (emblem: start/stop
// towerd, ▶: Launch, ✕), today's numbers, the scripts (left click switches one, right click or Shift opens its page,
// ScriptPage) and actions (screenshots, start/stop). No apps: TowerService keeps Rend and Helium open with the game.
// Script pages: the bar's, as tall as the overlay allows, the log taking the rest. Wording shared with the bar's Tower
// menu (lib/towerScripts.js).
Rectangle {
    id: root

    property bool open: false
    property real now:  Date.now() / 1000
    signal closeRequested()

    // "main" | "run" | "gem"; always reopens on main.
    property string page: "main"
    onOpenChanged: {
        if (!root.open) root.page = "main"
        root._follow()
    }

    // A script's log is followed only while its page shows (TowerService.requestLog; one owner at a time).
    function _follow() {
        TowerService.requestLog(root, root.open && root.page !== "main" ? root.page : "")
    }
    onPageChanged: root._follow()
    Component.onCompleted:   root._follow()
    Component.onDestruction: TowerService.requestLog(root, "")

    // As the bar's Tower menu, with each script's color on the dock.
    readonly property var scripts: [
        { key: "run", name: "Auto-Run", part: TowerService.run, icon: Assets.towerAutoRestart, iconScale: 1.0,
          tint: DockTheme.run, about: "Clicks retry when a run ends",
          counters: [{ name: "triggers", label: "Triggers" }] },
        { key: "gem", name: "Auto-Gem", part: TowerService.gem, icon: Assets.towerGem, iconScale: 0.9,
          tint: DockTheme.gem, about: "Taps Bob and Ad Claim gems",
          counters: [{ name: "gems", label: "Bob" }, { name: "rewards", label: "Ad Claim" }] }
    ]
    readonly property var current: root.scripts.find(s => s.key === root.page) ?? null

    readonly property int pad: 16 // the panel's side padding

    // The main page is as tall as what's on it; a script page takes all the height it's given (maxHeight), for its log.
    property real maxHeight: 800
    implicitHeight: root.current ? root.maxHeight : mainPage.height + 2 + 12 + actions.height + root.pad

    // Frosted black: translucent so hyprland.lua's blur (layer rule quickshell-tower-menu) shows through. A card
    // floating over the game, so rounder than the game's own corners.
    color:        Qt.rgba(0, 0, 0, 0.8)
    radius:       12
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.07)
    clip:         true

    // Swallow clicks on the panel's empty parts, so nothing reaches the game behind it.
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    // --- MAIN PAGE ---
    Item {
        anchors.fill: parent
        visible:      root.current === null

        Column {
            id: mainPage
            x:     1
            y:     1
            width: root.width - 2

            // The Tower: emblem (start/stop towerd, pulses during Launch, grey when stopped), status, ▶ Launch, ✕.
            Item {
                width:  parent.width
                height: 76

                DockHero {
                    id: menuHero
                    x:    root.pad - 4
                    size: 50
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: TowerService.toggleService()
                }

                Column {
                    x:       menuHero.x + menuHero.width + 10
                    width:   launchButton.x - x - 10
                    spacing: 3
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text:           "The Tower"
                        color:          DockTheme.foreground
                        font.family:    DockTheme.font
                        font.pixelSize: 17
                        font.weight:    Font.Bold
                    }
                    Text {
                        width:          parent.width
                        elide:          Text.ElideRight
                        text: {
                            if (TowerService.launching) return TowerService.launchStep + "..."
                            if (!TowerService.daemonActive) return "Service stopped"
                            let on = root.scripts.filter(s => s.part.enabled).length
                            return `${on}/${root.scripts.length} scripts on  ·  ${TowerService.todayTaps()} taps today`
                        }
                        color:          TowerService.daemonActive || TowerService.launching ? DockTheme.mutedForeground : DockTheme.warning
                        font.family:    DockTheme.font
                        font.pixelSize: 11
                    }
                }

                // Launch: opens whatever is missing (Waydroid, Project Rend, Helium in Rend's group).
                IconButton {
                    id: launchButton
                    x:    closeButton.x - width - 6
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Assets.play
                    tip:  "Launch: open whatever is missing"
                    onClicked: TowerService.launch()
                }
                IconButton {
                    id: closeButton
                    x:    parent.width - width - root.pad + 2
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Assets.close
                    onClicked: root.closeRequested()
                }
            }

            Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.07) }
            Item { width: 1; height: 12 }

            // --- TODAY ---
            Row {
                id: today
                x:       root.pad
                spacing: 8

                readonly property real tileWidth: Math.floor((root.width - 2 - root.pad * 2 - 8 * 3) / 4)
                readonly property var  ads:       TowerService.gem.adClaims

                Repeater {
                    model: [
                        { label: "Restarts",  color: DockTheme.run,  value: String(TowerScripts.count(TowerService.run, "today", "triggers")) },
                        { label: "Bob",       color: DockTheme.gem,  value: String(TowerScripts.count(TowerService.gem, "today", "gems")) },
                        { label: "Ad Claims", color: DockTheme.gem,
                          value: today.ads ? `${today.ads.today}/${today.ads.max}` : String(TowerScripts.count(TowerService.gem, "today", "rewards")) },
                        { label: "Taps",      color: DockTheme.foreground, value: String(TowerService.todayTaps()) }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        width:  today.tileWidth
                        height: 58
                        radius: 8
                        color:  Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.05)

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text:           modelData.value
                                color:          modelData.color
                                font.family:    DockTheme.fontMono
                                font.pixelSize: 18
                                font.bold:      true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text:               modelData.label.toUpperCase()
                                color:              DockTheme.mutedForeground
                                font.family:        DockTheme.font
                                font.pixelSize:     9
                                font.weight:        Font.Bold
                                font.letterSpacing: 0.8
                            }
                        }
                    }
                }
            }

            SectionLabel { text: "SCRIPTS" }

            Repeater {
                model: root.scripts

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property var  part:  modelData.part
                    readonly property var  badge: TowerScripts.badge(row.part, InputService.shiftHeld)

                    width:  mainPage.width
                    height: 50
                    color:  rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"

                    Image {
                        id: rowIcon
                        x:          root.pad + (22 - width) / 2
                        width:      Math.round(22 * row.modelData.iconScale)
                        height:     width
                        sourceSize: Qt.size(44, 44)
                        anchors.verticalCenter: parent.verticalCenter
                        source:     row.modelData.icon
                        smooth:     true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization:      1.0
                            colorizationColor: row.part.enabled ? row.modelData.tint : DockTheme.dim
                        }
                    }

                    Column {
                        x:       root.pad + 34
                        width:   badgeText.x - x - 10
                        spacing: 2
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            text:           row.modelData.name
                            color:          DockTheme.foreground
                            font.family:    DockTheme.font
                            font.pixelSize: 13
                            font.weight:    Font.DemiBold
                        }
                        Text {
                            width:          parent.width
                            elide:          Text.ElideRight
                            text:           TowerScripts.detail(row.modelData, TowerService.daemonActive)
                            color:          row.part.error ? DockTheme.error : DockTheme.mutedForeground
                            font.family:    DockTheme.font
                            font.pixelSize: 11
                        }
                    }

                    Text {
                        id: badgeText
                        x:              parent.width - width - root.pad
                        anchors.verticalCenter: parent.verticalCenter
                        text:           row.badge.text || "›"
                        color:          row.badge.kind === "error" ? DockTheme.error
                                      : row.badge.kind === "warning" ? DockTheme.warning
                                      : rowMouse.containsMouse ? DockTheme.mutedForeground : DockTheme.dim
                        font.family:    DockTheme.font
                        font.pixelSize: row.badge.text === "" || row.badge.kind === "hint" ? 16 : 11
                        font.weight:    Font.DemiBold
                    }

                    // Left: switch. Right / Shift: its page.
                    MouseArea {
                        id:              rowMouse
                        anchors.fill:    parent
                        hoverEnabled:    true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape:     Qt.PointingHandCursor
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton || InputService.shiftHeld) root.page = row.modelData.key
                            else TowerService.togglePart(row.modelData.key)
                        }
                    }
                }
            }
        }

        // --- ACTIONS (bottom) ---
        // Screenshots wait for the menu to close first, so it isn't in them.
        Row {
            id: actions
            x:       root.pad
            y:       mainPage.y + mainPage.height + 12
            spacing: 8

            readonly property real buttonWidth: (root.width - root.pad * 2 - spacing * 2) / 3

            ActionButton {
                width: actions.buttonWidth
                icon:  Assets.camera
                text:  "Game"
                onClicked: { root.closeRequested(); TowerDockService.screenshotGame(false, 0.25) }
            }
            ActionButton {
                width: actions.buttonWidth
                icon:  Assets.camera
                text:  "Game + dock"
                onClicked: { root.closeRequested(); TowerDockService.screenshotGame(true, 0.25) }
            }
            ActionButton {
                width: actions.buttonWidth
                icon:  Assets.power
                text:  TowerService.daemonActive ? "Stop towerd" : "Start towerd"
                tint:  TowerService.daemonActive ? DockTheme.error : DockTheme.live
                onClicked: TowerService.toggleService()
            }
        }
    }

    // --- SCRIPT PAGE ---
    Loader {
        id: scriptPage
        x:       1
        y:       1
        width:   root.width - 2
        height:  root.height - 2
        active:  root.current !== null
        visible: active
        sourceComponent: Component {
            ScriptPage {
                menu:   root
                script: root.current
            }
        }
    }

    // --- PARTS (used only in this menu) ---

    // A section's caps label (SCRIPTS).
    component SectionLabel: Text {
        leftPadding:        root.pad
        topPadding:         16
        bottomPadding:      6
        color:              DockTheme.mutedForeground
        font.family:        DockTheme.font
        font.pixelSize:     10
        font.weight:        Font.Bold
        font.letterSpacing: 1.4
    }

    // A square icon button in the main page's header (▶ Launch, ✕), brighter on hover; tip: a tooltip.
    component IconButton: Rectangle {
        id: iconButton
        property url    icon: ""
        property string tip:  ""
        signal clicked()

        width:  30
        height: 30
        radius: 7
        color:        iconMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
        border.width: 1
        border.color: iconMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.08)

        Image {
            anchors.centerIn: parent
            width:      14
            height:     14
            sourceSize: Qt.size(28, 28)
            source:     iconButton.icon
            smooth:     true
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization:      1.0
                colorizationColor: iconMouse.containsMouse ? DockTheme.foreground : DockTheme.mutedForeground
            }
        }

        MouseArea {
            id:           iconMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape:  Qt.PointingHandCursor
            onEntered:    if (iconButton.tip !== "") TooltipService.show(iconButton, iconButton.tip)
            onExited:     TooltipService.hide(iconButton)
            onClicked:    { TooltipService.hide(iconButton); iconButton.clicked() }
        }
    }

    // An action at the bottom of the main page: icon + text in a translucent pill; tint colors the icon.
    component ActionButton: Rectangle {
        id: action
        property url    icon: ""
        property string text: ""
        property color  tint: DockTheme.mutedForeground
        signal clicked()

        height: 38
        radius: 8
        color:        actionMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04)
        border.width: 1
        border.color: actionMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.06)
        scale:        actionMouse.pressed ? 0.96 : 1

        Behavior on scale { NumberAnimation { duration: 100 } }

        Row {
            anchors.centerIn: parent
            spacing: 7

            Image {
                width:      14
                height:     14
                sourceSize: Qt.size(28, 28)
                anchors.verticalCenter: parent.verticalCenter
                source:     action.icon
                smooth:     true
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: action.tint
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text:           action.text
                color:          actionMouse.containsMouse ? DockTheme.foreground : DockTheme.mutedForeground
                font.family:    DockTheme.font
                font.pixelSize: 12
                font.weight:    Font.DemiBold
            }
        }

        MouseArea {
            id:           actionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape:  Qt.PointingHandCursor
            onClicked:    action.clicked()
        }
    }

    // A script page's header in the dock's menu, the bar's MenuHeader in the dock's colors: icon (clickable), title, subtitle and
    // one button on the right (left and right click, like MenuHeaderButton).
    component Header: Item {
        id: header

        property url    icon:          ""
        property int    iconSize:      26
        property color  iconColor:     DockTheme.foreground
        property bool   iconTinted:    true  // false: the icon's own colors (the rainbow emblem)
        property bool   iconClickable: false
        property bool   pulsing:       false
        property string title:         ""
        property string subtitle:      ""
        property color  subtitleColor: DockTheme.mutedForeground
        property url    buttonIcon:    ""
        signal iconClicked()
        signal buttonClicked(int button)

        implicitHeight: 58

        Item {
            id: iconBox
            x:      14
            width:  30
            height: 30
            anchors.verticalCenter: parent.verticalCenter

            Image {
                anchors.centerIn: parent
                width:      header.iconSize
                height:     header.iconSize
                sourceSize: Qt.size(header.iconSize * 2, header.iconSize * 2)
                source:     header.icon
                smooth:     true
                opacity:    iconMouse.containsMouse && header.iconClickable ? 0.75 : 1
                layer.enabled: header.iconTinted
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: header.iconColor
                }

                SequentialAnimation on scale {
                    running: header.pulsing
                    loops:   Animation.Infinite
                    onStopped: parent.scale = 1
                    NumberAnimation { to: 0.86; duration: 550; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0;  duration: 550; easing.type: Easing.InOutSine }
                }
            }

            MouseArea {
                id:           iconMouse
                anchors.fill: parent
                enabled:      header.iconClickable
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onClicked:    header.iconClicked()
            }
        }

        Column {
            x:       iconBox.x + iconBox.width + 12
            width:   button.x - x - 10
            spacing: 3
            anchors.verticalCenter: parent.verticalCenter

            Text {
                width:          parent.width
                elide:          Text.ElideRight
                text:           header.title
                color:          DockTheme.foreground
                font.family:    DockTheme.font
                font.pixelSize: 15
                font.weight:    Font.Bold
            }
            Text {
                width:          parent.width
                elide:          Text.ElideRight
                text:           header.subtitle
                color:          header.subtitleColor
                font.family:    DockTheme.font
                font.pixelSize: 11
            }
        }

        Rectangle {
            id: button
            visible: header.buttonIcon != ""
            x:       parent.width - width - 12
            width:   30
            height:  30
            radius:  7
            anchors.verticalCenter: parent.verticalCenter
            color:        buttonMouse.containsMouse ? DockTheme.accent : "transparent"
            border.width: 1
            border.color: buttonMouse.containsMouse ? DockTheme.mutedForeground : DockTheme.border

            Image {
                anchors.centerIn: parent
                width:      15
                height:     15
                sourceSize: Qt.size(30, 30)
                source:     header.buttonIcon
                smooth:     true
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization:      1.0
                    colorizationColor: buttonMouse.containsMouse ? DockTheme.foreground : DockTheme.mutedForeground
                }
            }

            MouseArea {
                id:              buttonMouse
                anchors.fill:    parent
                hoverEnabled:    true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape:     Qt.PointingHandCursor
                onClicked:       (e) => header.buttonClicked(e.button)
            }
        }
    }

    // An Auto-Run / Auto-Gem page in the dock's menu, the bar's TowerScriptPage in the dock's colors: header (icon: back,
    // ▶: run once now, right click or Shift: dry run), today / all counts, the live log, and "Open log".
    component ScriptPage: Column {
        id: page

        required property var menu
        required property var script
        readonly property var part: page.script.part

        Header {
            id: pageHeader
            width:         parent.width
            icon:          page.script.icon
            iconSize:      Math.round(26 * page.script.iconScale)
            iconColor:     page.part.enabled ? page.script.tint : DockTheme.dim
            iconClickable: true
            onIconClicked: page.menu.page = "main"
            pulsing:       page.part.state === "busy"
            title:         page.script.name
            subtitle:      TowerScripts.subtitle(page.part)
            subtitleColor: page.part.error ? DockTheme.error : DockTheme.mutedForeground
            buttonIcon:    InputService.shiftHeld ? Assets.flask : Assets.play
            onButtonClicked: (button) => TowerService.runOnce(page.script.key, button === Qt.RightButton || InputService.shiftHeld)
        }

        Rectangle { width: parent.width; height: 1; color: DockTheme.border }

        // --- COUNTS (one line per counter: Today / All) ---
        Repeater {
            model: page.script.counters

            delegate: Rectangle {
                id: statRow
                required property var modelData
                required property int index
                readonly property bool labelled: page.script.counters.length > 1

                width:  page.width
                height: 28
                color:  statRow.index % 2 === 1 ? DockTheme.card : "transparent"

                Row {
                    x:     14
                    width: parent.width - 28
                    anchors.verticalCenter: parent.verticalCenter

                    // A label column only with more than one counter (Auto-Gem).
                    Text {
                        visible:        statRow.labelled
                        width:          visible ? 80 : 0
                        text:           statRow.modelData.label
                        color:          DockTheme.mutedForeground
                        font.family:    DockTheme.font
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: [["Today", "today"], ["All", "lifetime"]]

                        delegate: Row {
                            required property var modelData
                            width:   (parent.width - (statRow.labelled ? 80 : 0)) / 2
                            spacing: 7

                            Text {
                                text:           modelData[0]
                                color:          DockTheme.mutedForeground
                                font.family:    DockTheme.font
                                font.pixelSize: 12
                            }
                            Text {
                                text:           TowerScripts.count(page.part, modelData[1], statRow.modelData.name)
                                color:          DockTheme.foreground
                                font.family:    DockTheme.fontMono
                                font.pixelSize: 12
                                font.bold:      true
                            }
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: DockTheme.border }

        // The log takes whatever height the rest of the page leaves.
        Log {
            width:  parent.width
            height: Math.max(26 + 1 + 4 * 22, page.height - pageHeader.height - 3 - page.script.counters.length * 28 - openRow.height)
        }

        Rectangle { width: parent.width; height: 1; color: DockTheme.border }

        // Open log: the whole file in the floating terminal.
        Rectangle {
            id: openRow
            width:  parent.width
            height: 38
            radius: 7
            color:  openMouse.containsMouse ? DockTheme.card : "transparent"

            // Only the bottom corners round, to sit inside the menu's border.
            Rectangle { width: parent.width; height: parent.radius; color: parent.color }

            Text {
                x:              14
                anchors.verticalCenter: parent.verticalCenter
                text:           "Open log"
                color:          openMouse.containsMouse ? DockTheme.foreground : DockTheme.mutedForeground
                font.family:    DockTheme.font
                font.pixelSize: 12
                font.weight:    Font.DemiBold
            }

            MouseArea {
                id:           openMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape:  Qt.PointingHandCursor
                onClicked: {
                    TowerService.openLog(page.script.key)
                    page.menu.closeRequested()
                }
            }
        }
    }

    // The followed script's log on a script page of the dock's menu: the bar menu's log table (time, level, message, day
    // dividers, Debug) in the dock's colors, filling the height it's given. Follows new lines unless scrolled up.
    component Log: Item {
        id: log

        readonly property var _cache: ({})
        readonly property var rows:   TowerLog.rows(TowerService.logEntries, TowerService.logDebug, log._cache)

        readonly property int timeWidth:  Math.ceil(timeMetrics.width)
        readonly property int levelWidth: Math.ceil(levelMetrics.width)
        readonly property int colGap:     10
        readonly property int inset:      12

        TextMetrics { id: timeMetrics;  font.family: DockTheme.fontMono; font.pixelSize: 11; text: "00:00:00" }
        TextMetrics { id: levelMetrics; font.family: DockTheme.fontMono; font.pixelSize: 11; font.bold: true; text: "ERROR" }

        function levelColor(level) {
            if (level === "ERROR") return DockTheme.error
            if (level === "WARN")  return DockTheme.warning
            if (level === "INFO")  return DockTheme.primaryLight
            return DockTheme.dim  // DEBUG, DRY
        }

        function messageColor(level) {
            if (level === "ERROR") return DockTheme.error
            if (level === "WARN")  return DockTheme.warning
            if (level === "DRY" || level === "DEBUG") return DockTheme.mutedForeground
            return DockTheme.foreground
        }

        // Time  Level  Message                              Debug
        Item {
            id: head
            width:  parent.width
            height: 26

            Row {
                x:       log.inset
                spacing: log.colGap
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: [["Time", log.timeWidth], ["Level", log.levelWidth], ["Message", 0]]
                    delegate: Text {
                        required property var modelData
                        width:          modelData[1] > 0 ? modelData[1] : implicitWidth
                        text:           modelData[0]
                        color:          DockTheme.mutedForeground
                        font.family:    DockTheme.font
                        font.pixelSize: 10
                        font.weight:    Font.Bold
                    }
                }
            }

            Text {
                anchors.right:          parent.right
                anchors.rightMargin:    log.inset
                anchors.verticalCenter: parent.verticalCenter
                text:           "Debug"
                color:          TowerService.logDebug ? DockTheme.primaryLight
                              : debugMouse.containsMouse ? DockTheme.foreground : DockTheme.dim
                font.family:    DockTheme.font
                font.pixelSize: 11
                font.weight:    Font.DemiBold

                MouseArea {
                    id:           debugMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    TowerService.logDebug = !TowerService.logDebug
                }
            }
        }

        Rectangle { y: head.height; width: parent.width; height: 1; color: DockTheme.border }

        Text {
            visible:        logList.count === 0
            x:              log.inset
            y:              head.height + 10
            text:           "No log lines yet"
            color:          DockTheme.dim
            font.family:    DockTheme.font
            font.pixelSize: 11
        }

        ListView {
            id: logList
            y:       head.height + 1
            width:   parent.width
            height:  parent.height - y
            clip:    true
            model:   ScriptModel { values: log.rows }

            readonly property int rowHeight: 22

            property bool follow: true
            onMovementEnded:   follow = atYEnd
            onMovementStarted: TooltipService.hide(null)
            onCountChanged:    if (follow) Qt.callLater(() => logList.positionViewAtEnd())
            Component.onCompleted: Qt.callLater(() => logList.positionViewAtEnd())

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool isDivider: modelData.divider !== undefined

                width:  logList.width
                height: logList.rowHeight
                color:  !row.isDivider && row.modelData.stripe === true ? DockTheme.card : "transparent"

                // ── Nov 28 ──
                Row {
                    visible: row.isDivider
                    x:       log.inset
                    width:   parent.width - log.inset * 2
                    spacing: 8
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        id:             dividerText
                        text:           row.modelData.divider ?? ""
                        color:          DockTheme.mutedForeground
                        font.family:    DockTheme.font
                        font.pixelSize: 10
                        font.weight:    Font.Bold
                    }
                    Rectangle {
                        width:  parent.width - dividerText.width - 8
                        height: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color:  DockTheme.border
                    }
                }

                // time  level  message
                Row {
                    visible: !row.isDivider
                    x:       log.inset
                    spacing: log.colGap
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        width:          log.timeWidth
                        text:           row.modelData.time ?? ""
                        color:          DockTheme.dim
                        font.family:    DockTheme.fontMono
                        font.pixelSize: 11
                    }
                    Text {
                        width:          log.levelWidth
                        text:           row.modelData.level ?? ""
                        color:          log.levelColor(row.modelData.level)
                        font.family:    DockTheme.fontMono
                        font.pixelSize: 11
                        font.bold:      true
                    }
                    Text {
                        id:             msg
                        width:          row.width - log.inset * 2 - log.timeWidth - log.levelWidth - log.colGap * 2
                        elide:          Text.ElideRight
                        text:           row.modelData.msg ?? ""
                        color:          log.messageColor(row.modelData.level)
                        font.family:    DockTheme.font
                        font.pixelSize: 12
                    }
                }

                // The whole message on hover when it's cut.
                HoverHandler {
                    enabled: !row.isDivider
                    onHoveredChanged: {
                        if (hovered && msg.truncated) TooltipService.show(msg, row.modelData.msg)
                        else TooltipService.hide(msg)
                    }
                }
            }
        }
    }
}
