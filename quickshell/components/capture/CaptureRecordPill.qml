// components/capture/CaptureRecordPill.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.services.ui.capture
import "../../lib/captureModes.js" as CaptureModes

// While a recording runs (RecordService): a pill with a pulsing dot, the time, what's recorded with it and a stop
// button, and a thin red frame just outside a recorded region (outside, so it's never in the video). The pill sits on
// another monitor than a whole-monitor recording when there is one, and beside a region, never over it. Its layer
// takes clicks on the pill only.
Scope {
    id: root

    // Screens the recording covers
    readonly property var _recorded: {
        if (!RecordService.recording) return []
        let screens = Array.from(Quickshell.screens)
        if (RecordService.target !== "region") return [RecordService.target]
        let r = RecordService.region
        if (!r) return []
        return screens.filter(s => r.x < s.x + s.width && r.x + r.w > s.x && r.y < s.y + s.height && r.y + r.h > s.y)
                      .map(s => s.name)
    }

    // Where the pill goes: a region's own monitor, or one that isn't being recorded
    readonly property string _host: {
        if (!RecordService.busy) return ""
        let screens = Array.from(Quickshell.screens)
        if (RecordService.target === "region") return root._recorded[0] ?? screens[0]?.name ?? ""
        return (screens.find(s => !root._recorded.includes(s.name)) ?? screens[0])?.name ?? ""
    }

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: slot
            required property var modelData
            readonly property string name: slot.modelData?.name ?? ""
            // The pill's monitor, and the monitors a region's frame is drawn on (a whole monitor has no frame)
            active: RecordService.recording && (root._host === slot.name
                    || RecordService.target === "region" && root._recorded.includes(slot.name))

            PanelWindow {
                id: win

                screen: slot.modelData
                readonly property bool host: root._host === slot.name
                // The recorded region in this screen's coordinates (null for a whole-monitor recording)
                readonly property var area: {
                    let r = RecordService.region, s = slot.modelData
                    return RecordService.target === "region" && r && s ? { x: r.x - s.x, y: r.y - s.y, w: r.w, h: r.h } : null
                }

                // --- WINDOW CONFIG ---
                WlrLayershell.layer:         WlrLayer.Overlay
                WlrLayershell.namespace:     "quickshell-capture-rec"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode:               ExclusionMode.Ignore
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                // Clicks land on the pill only; elsewhere (and on a frame-only monitor) they go through.
                mask: Region { item: win.host ? pill : noInput }
                Item { id: noInput; width: 0; height: 0 }

                // --- FRAME ---
                Rectangle {
                    visible: !!win.area
                    x: (win.area?.x ?? 0) - 4
                    y: (win.area?.y ?? 0) - 4
                    width:  (win.area?.w ?? 0) + 8
                    height: (win.area?.h ?? 0) + 8
                    radius: 4
                    color:        "transparent"
                    border.color: Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.85)
                    border.width: 2
                }

                // --- PILL ---
                Rectangle {
                    id: pill
                    visible: win.host

                    // Under the bar, or at the bottom when the region is up there
                    readonly property bool low: !!win.area && win.area.y < 140
                    x: Math.round((win.width - width) / 2)
                    y: low ? win.height - height - 40 : 52
                    width:  pillRow.implicitWidth + 2 * 12
                    height: 36
                    radius: 18
                    color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.94)
                    border.color: Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.6)
                    border.width: 1

                    opacity: 0
                    Component.onCompleted: fadeIn.start()
                    NumberAnimation { id: fadeIn; target: pill; property: "opacity"; to: 1; duration: 200 }

                    readonly property bool converting: RecordService.phase === "converting"
                    readonly property string time: {
                        let t = RecordService.elapsed
                        let h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = t % 60
                        let two = v => String(v).padStart(2, "0")
                        return h > 0 ? `${h}:${two(m)}:${two(s)}` : `${two(m)}:${two(s)}`
                    }

                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: 10

                        // Pulsing dot (amber while the GIF is made)
                        Rectangle {
                            id: dot
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            radius: 5
                            color: pill.converting ? Theme.warning : Theme.urgent
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: true
                                NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1;   duration: 700; easing.type: Easing.InOutSine }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text:           pill.converting ? "Making GIF…" : pill.time
                            color:          Theme.text
                            font.family:    Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            font.bold:      true
                        }

                        // What's recorded with it
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible:        !pill.converting
                            text:           [RecordService.audio ? CaptureModes.glyphs.audio : CaptureModes.glyphs.audioOff,
                                             RecordService.mic ? CaptureModes.glyphs.mic : "",
                                             RecordService.gif ? CaptureModes.glyphs.gif : ""].filter(g => g).join("  ")
                            color:          Theme.subtext
                            font.family:    Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall + 1
                        }

                        // Stop
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !pill.converting
                            width:  stopRow.implicitWidth + 14
                            height: 24
                            radius: 12
                            color: stopHover.hovered ? Theme.urgent : Qt.rgba(Theme.urgent.r, Theme.urgent.g, Theme.urgent.b, 0.18)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            HoverHandler { id: stopHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: RecordService.stop() }

                            Row {
                                id: stopRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text:           CaptureModes.glyphs.stop
                                    color:          stopHover.hovered ? Theme.base : Theme.urgent
                                    font.family:    Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall + 1
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text:           "Stop"
                                    color:          stopHover.hovered ? Theme.base : Theme.urgent
                                    font.family:    Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold:      true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
