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

// The dock's ⋯ menu: the bar's Tower menu in the dock's colours, opened over the game. Main page: The Tower header
// (icon: start/stop towerd, ▶: Launch), the scripts (left click switches one, right click or Shift opens its page,
// ScriptPage) and the apps (Rend and Helium: jump to, or launch when closed). Same pages and clicks as the bar's,
// and the same wording (lib/towerScripts.js).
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
    Component.onDestruction: TowerService.requestLog(root, "")

    // As the bar's Tower menu, with each script's colour on the dock.
    readonly property var scripts: [
        { key: "run", name: "Auto-Run", part: TowerService.run, icon: Assets.towerAutoRestart, iconScale: 1.0,
          tint: TowerPalette.run, about: "Clicks retry when a run ends",
          counters: [{ name: "triggers", label: "Triggers" }] },
        { key: "gem", name: "Auto-Gem", part: TowerService.gem, icon: Assets.towerGem, iconScale: 0.9,
          tint: TowerPalette.gem, about: "Taps Bob and Ad Claim gems",
          counters: [{ name: "gems", label: "Bob" }, { name: "rewards", label: "Ad Claim" }] }
    ]
    readonly property var current: root.scripts.find(s => s.key === root.page) ?? null

    implicitHeight: (root.current ? scriptPage.item?.implicitHeight ?? 0 : mainPage.implicitHeight) + 2
    color:          TowerPalette.background
    radius:         8
    border.width:   1
    border.color:   TowerPalette.border

    // --- MAIN PAGE ---
    Column {
        id: mainPage
        visible: root.current === null
        x:       1
        y:       1
        width:   root.width - 2

        Header {
            // The bar emblem, rainbow once today's Ad Claims hit the daily 60.
            readonly property bool active:   TowerService.scriptsEnabled || TowerService.launching
            readonly property bool adsMaxed: TowerService.count(TowerService.gem, "today", "rewards") >= 60
            width:         parent.width
            icon:          adsMaxed ? Assets.towerEmblemRainbow : Assets.towerEmblem
            iconTinted:    !adsMaxed
            iconColor:     active ? TowerPalette.primaryLight : TowerPalette.dim
            iconClickable: true
            onIconClicked: TowerService.toggleService() // same as clicking the bar module
            pulsing:       TowerService.launching
            title:         "The Tower"
            subtitle: {
                if (TowerService.launching) return TowerService.launchStep + "..."
                if (!TowerService.daemonActive) return "Service stopped"
                let on = root.scripts.filter(s => s.part.enabled).length
                return `${on}/${root.scripts.length} on  ·  ${TowerService.todayTaps()} taps today`
            }
            // Launch: opens whatever is missing (Waydroid, Project Rend, Helium in Rend's group).
            buttonIcon:    Assets.play
            onButtonClicked: (button) => { if (button === Qt.LeftButton) TowerService.launch() }
        }

        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }

        Text {
            leftPadding:        14
            topPadding:         10
            bottomPadding:      6
            text:               "SCRIPTS"
            color:              TowerPalette.mutedForeground
            font.family:        "Inter"
            font.pixelSize:     10
            font.weight:        Font.Bold
            font.letterSpacing: 1.4
        }

        Repeater {
            model: root.scripts

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var  part:  modelData.part
                readonly property var  badge: TowerScripts.badge(row.part, InputService.shiftHeld)

                width:  mainPage.width
                height: 50
                color:  rowMouse.containsMouse ? TowerPalette.card : "transparent"

                Image {
                    id: rowIcon
                    x:          14 + (22 - width) / 2
                    width:      Math.round(22 * row.modelData.iconScale)
                    height:     width
                    sourceSize: Qt.size(44, 44)
                    anchors.verticalCenter: parent.verticalCenter
                    source:     row.modelData.icon
                    smooth:     true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization:      1.0
                        colorizationColor: row.part.enabled ? row.modelData.tint : TowerPalette.dim
                    }
                }

                Column {
                    x:       48
                    width:   badgeText.x - x - 10
                    spacing: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text:           row.modelData.name
                        color:          TowerPalette.foreground
                        font.family:    "Inter"
                        font.pixelSize: 13
                        font.weight:    Font.DemiBold
                    }
                    Text {
                        width:          parent.width
                        elide:          Text.ElideRight
                        text:           TowerScripts.detail(row.modelData, TowerService.daemonActive)
                        color:          row.part.error ? TowerPalette.error : TowerPalette.mutedForeground
                        font.family:    "Inter"
                        font.pixelSize: 11
                    }
                }

                Text {
                    id: badgeText
                    x:              parent.width - width - 14
                    anchors.verticalCenter: parent.verticalCenter
                    text:           row.badge.text
                    color:          row.badge.kind === "error" ? TowerPalette.error
                                  : row.badge.kind === "warning" ? TowerPalette.warning : TowerPalette.mutedForeground
                    font.family:    "Inter"
                    font.pixelSize: row.badge.kind === "hint" ? 16 : 11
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

        Item { width: 1; height: 4 }
        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }

        // --- APPS ---
        // Rend and the Tower's Helium (the one in Rend's group). Open: click jumps to it. Closed: click launches, which
        // opens whatever is missing (Rend on the game's workspace as a group, Helium inside it).
        Text {
            leftPadding:        14
            topPadding:         10
            bottomPadding:      6
            text:               "APPS"
            color:              TowerPalette.mutedForeground
            font.family:        "Inter"
            font.pixelSize:     10
            font.weight:        Font.Bold
            font.letterSpacing: 1.4
        }

        Repeater {
            model: [
                { name: "Project Rend", icon: Assets.rendApp, address: TowerService.rendAddress },
                { name: "Helium",       icon: Assets.helium,  address: TowerService.heliumAddress }
            ]

            delegate: Rectangle {
                id: app
                required property var modelData
                readonly property var  win:    TowerService.client(app.modelData.address)
                readonly property bool closed: !app.win

                width:  mainPage.width
                height: 46
                color:  appMouse.containsMouse ? TowerPalette.card : "transparent"

                Image {
                    x:          14
                    width:      22
                    height:     22
                    sourceSize: Qt.size(44, 44)
                    anchors.verticalCenter: parent.verticalCenter
                    source:     app.modelData.icon
                    smooth:     true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        saturation: app.closed ? -1 : 0
                        brightness: app.closed ? -0.35 : 0
                    }
                }

                Column {
                    x:       48
                    width:   parent.width - x - 14
                    spacing: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text:           app.modelData.name
                        color:          app.closed ? TowerPalette.mutedForeground : TowerPalette.foreground
                        font.family:    "Inter"
                        font.pixelSize: 13
                        font.weight:    Font.DemiBold
                    }
                    Text {
                        text: app.closed ? (TowerService.launching ? TowerService.launchStep + "..." : "Closed · click to launch")
                                         : `Workspace ${app.win.workspace.name}`
                        color:          app.closed ? TowerPalette.warning : TowerPalette.mutedForeground
                        font.family:    "Inter"
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    id:           appMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape:  Qt.PointingHandCursor
                    onClicked: {
                        if (app.closed) TowerService.launch()
                        else HyprlandService.focusWindow(app.modelData.address)
                    }
                }
            }
        }

        Item { width: 1; height: 6 }
    }

    // --- A SCRIPT'S PAGE ---
    Loader {
        id: scriptPage
        x:       1
        y:       1
        width:   root.width - 2
        active:  root.current !== null
        visible: active
        sourceComponent: Component {
            ScriptPage {
                menu:   root
                script: root.current
            }
        }
    }

    // --- PARTS (only used in this menu) ---

    // A page header in the dock's menu, the bar's MenuHeader in the dock's colours: icon (clickable), title, subtitle and
    // one button on the right (left and right click, like MenuHeaderButton).
    component Header: Item {
        id: header

        property url    icon:          ""
        property int    iconSize:      26
        property color  iconColor:     TowerPalette.foreground
        property bool   iconTinted:    true  // false: the icon's own colours (the rainbow emblem)
        property bool   iconClickable: false
        property bool   pulsing:       false
        property string title:         ""
        property string subtitle:      ""
        property color  subtitleColor: TowerPalette.mutedForeground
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
                color:          TowerPalette.foreground
                font.family:    "Inter"
                font.pixelSize: 15
                font.weight:    Font.Bold
            }
            Text {
                width:          parent.width
                elide:          Text.ElideRight
                text:           header.subtitle
                color:          header.subtitleColor
                font.family:    "Inter"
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
            color:        buttonMouse.containsMouse ? TowerPalette.accent : "transparent"
            border.width: 1
            border.color: buttonMouse.containsMouse ? TowerPalette.mutedForeground : TowerPalette.border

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
                    colorizationColor: buttonMouse.containsMouse ? TowerPalette.foreground : TowerPalette.mutedForeground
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

    // An Auto-Run / Auto-Gem page in the dock's menu, the bar's TowerScriptPage in the dock's colours: header (icon: back,
    // ▶: run once now, right click or Shift: dry run), today / all counts, the live log, and "Open log".
    component ScriptPage: Column {
        id: page

        required property var menu
        required property var script
        readonly property var part: page.script.part

        Header {
            width:         parent.width
            icon:          page.script.icon
            iconSize:      Math.round(26 * page.script.iconScale)
            iconColor:     page.part.enabled ? page.script.tint : TowerPalette.dim
            iconClickable: true
            onIconClicked: page.menu.page = "main"
            pulsing:       page.part.state === "busy"
            title:         page.script.name
            subtitle:      TowerScripts.subtitle(page.part)
            subtitleColor: page.part.error ? TowerPalette.error : TowerPalette.mutedForeground
            buttonIcon:    InputService.shiftHeld ? Assets.flask : Assets.play
            onButtonClicked: (button) => TowerService.runOnce(page.script.key, button === Qt.RightButton || InputService.shiftHeld)
        }

        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }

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
                color:  statRow.index % 2 === 1 ? TowerPalette.card : "transparent"

                Row {
                    x:     14
                    width: parent.width - 28
                    anchors.verticalCenter: parent.verticalCenter

                    // A label column only with more than one counter (Auto-Gem).
                    Text {
                        visible:        statRow.labelled
                        width:          visible ? 80 : 0
                        text:           statRow.modelData.label
                        color:          TowerPalette.mutedForeground
                        font.family:    "Inter"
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
                                color:          TowerPalette.mutedForeground
                                font.family:    "Inter"
                                font.pixelSize: 12
                            }
                            Text {
                                text:           TowerScripts.count(page.part, modelData[1], statRow.modelData.name)
                                color:          TowerPalette.foreground
                                font.family:    Theme.fontFamily
                                font.pixelSize: 12
                                font.bold:      true
                            }
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }

        Log {
            width:  parent.width
            height: 26 + 1 + 8 * 22 // header and eight lines
        }

        Rectangle { width: parent.width; height: 1; color: TowerPalette.border }

        // Open log: the whole file in the floating terminal.
        Rectangle {
            width:  parent.width
            height: 38
            radius: 7
            color:  openMouse.containsMouse ? TowerPalette.card : "transparent"

            // Only the bottom corners round, to sit inside the menu's border.
            Rectangle { width: parent.width; height: parent.radius; color: parent.color }

            Text {
                x:              14
                anchors.verticalCenter: parent.verticalCenter
                text:           "Open log"
                color:          openMouse.containsMouse ? TowerPalette.foreground : TowerPalette.mutedForeground
                font.family:    "Inter"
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
    // dividers, Debug) in the dock's colours, filling the height it's given. Follows new lines unless scrolled up.
    component Log: Item {
        id: log

        readonly property var _cache: ({})
        readonly property var rows:   TowerLog.rows(TowerService.logEntries, TowerService.logDebug, log._cache)

        readonly property int timeWidth:  Math.ceil(timeMetrics.width)
        readonly property int levelWidth: Math.ceil(levelMetrics.width)
        readonly property int colGap:     10
        readonly property int inset:      12

        TextMetrics { id: timeMetrics;  font.family: Theme.fontFamily; font.pixelSize: 11; text: "00:00:00" }
        TextMetrics { id: levelMetrics; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; text: "ERROR" }

        function levelColor(level) {
            if (level === "ERROR") return TowerPalette.error
            if (level === "WARN")  return TowerPalette.warning
            if (level === "INFO")  return TowerPalette.primaryLight
            return TowerPalette.dim  // DEBUG, DRY
        }

        function messageColor(level) {
            if (level === "ERROR") return TowerPalette.error
            if (level === "WARN")  return TowerPalette.warning
            if (level === "DRY" || level === "DEBUG") return TowerPalette.mutedForeground
            return TowerPalette.foreground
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
                        color:          TowerPalette.mutedForeground
                        font.family:    "Inter"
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
                color:          TowerService.logDebug ? TowerPalette.primaryLight
                              : debugMouse.containsMouse ? TowerPalette.foreground : TowerPalette.dim
                font.family:    "Inter"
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

        Rectangle { y: head.height; width: parent.width; height: 1; color: TowerPalette.border }

        Text {
            visible:        logList.count === 0
            x:              log.inset
            y:              head.height + 10
            text:           "No log lines yet"
            color:          TowerPalette.dim
            font.family:    "Inter"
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
                color:  !row.isDivider && row.modelData.stripe === true ? TowerPalette.card : "transparent"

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
                        color:          TowerPalette.mutedForeground
                        font.family:    "Inter"
                        font.pixelSize: 10
                        font.weight:    Font.Bold
                    }
                    Rectangle {
                        width:  parent.width - dividerText.width - 8
                        height: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color:  TowerPalette.border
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
                        color:          TowerPalette.dim
                        font.family:    Theme.fontFamily
                        font.pixelSize: 11
                    }
                    Text {
                        width:          log.levelWidth
                        text:           row.modelData.level ?? ""
                        color:          log.levelColor(row.modelData.level)
                        font.family:    Theme.fontFamily
                        font.pixelSize: 11
                        font.bold:      true
                    }
                    Text {
                        id:             msg
                        width:          row.width - log.inset * 2 - log.timeWidth - log.levelWidth - log.colGap * 2
                        elide:          Text.ElideRight
                        text:           row.modelData.msg ?? ""
                        color:          log.messageColor(row.modelData.level)
                        font.family:    "Inter"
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
