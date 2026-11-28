// components/tower/LabsOverlay.qml
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.services.tower

// The labs hover card (LabsCard) beside the dock, over the game's edge, while the pointer is on the dock's labs. A layer
// above the windows with an empty input region (like TowerFrame), placed from the dock's spot on screen
// (TowerDockService.link), so it never takes the pointer or a click meant for the game. A popup window anchored to the
// dock didn't survive a drag of the game: it came back over the dock and took the pointer, so hovering did nothing.
PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    property bool hovered: false             // the dock's labs are hovered (shell.qml binds TowerDock's)
    property real labsY:   0                 // the labs' top inside the dock window
    property real now:     Date.now() / 1000

    readonly property var  link: TowerDockService.link
    readonly property bool here: link.linked === true && link.monitor === root.modelData.name
    readonly property int  gap:  6 // between the dock and the card

    WlrLayershell.layer:     WlrLayer.Top
    WlrLayershell.namespace: "quickshell-tower-labs"
    exclusionMode:           ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color:   "transparent"
    mask:    Region {}
    visible: root.here && root.hovered

    // Screen-local: on the game's side of the dock, its top 6 px above the labs.
    readonly property real home: !root.here ? 0
        : root.link.dockLeft ? root.link.dock.x + root.link.dock.w + root.gap - root.modelData.x
                             : root.link.dock.x - root.gap - card.width - root.modelData.x
    readonly property real top: !root.here ? 0 : root.link.dock.y + root.labsY - 6 - root.modelData.y

    // Out from behind the dock: a short slide away from it and a fade.
    property real slide: 0
    onVisibleChanged: if (visible) cardIn.restart()

    ParallelAnimation {
        id: cardIn
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
        NumberAnimation {
            target: root; property: "slide"; duration: 140; easing.type: Easing.OutCubic
            from: root.link.dockLeft ? -8 : 8; to: 0
        }
    }

    RectangularShadow {
        anchors.fill: card
        radius:       card.radius
        blur:         20
        offset.y:     4
        color:        Qt.rgba(0, 0, 0, 0.85)
        opacity:      card.opacity
    }

    LabsCard {
        id: card
        x:       root.home + root.slide
        y:       root.top
        opacity: 0
        now:     root.now
    }
}
