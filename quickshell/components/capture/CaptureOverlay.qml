// components/capture/CaptureOverlay.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.services.ui
import qs.services.ui.capture
import qs.components.editor

// The capture overlay (CaptureService): a window on every monitor showing its frozen frame, darkened but for what a
// click would take, in one of four modes. The monitors act as one desktop: the pointer, the drag and the target live
// in CaptureState in global coordinates, so a drag crosses monitors and each window draws its part of it.
// Screenshot and record: the window under the pointer (CaptureWindowBox) or the whole monitor, or a dragged region.
// Text: a dragged region or a QR code (CaptureCodeBox). Color: the pixel under the loupe (CaptureLoupe), nothing
// dimmed. The HUD (CaptureHud) sits on the pointer's monitor.
// Keys: 1–4 modes, Tab the mode's option, a/m the recording's audio, Esc (or a right click) cancels.
Scope {
    id: root

    // --- SHORTCUTS ---
    // The same mode's key again closes the overlay, another mode's switches to it (CaptureService.start).
    GlobalShortcut {
        name:        "captureShot"
        description: "Screenshot a region, a window or a monitor"
        onPressed:   CaptureService.start("shot")
    }
    GlobalShortcut {
        name:        "captureText"
        description: "Extract text or a QR code from the screen"
        onPressed:   CaptureService.start("text")
    }
    GlobalShortcut {
        name:        "captureColor"
        description: "Pick a color from the screen"
        onPressed:   CaptureService.start("color")
    }
    GlobalShortcut {
        name:        "captureRecord"
        description: "Record a region, a window or a monitor (again while recording: stop)"
        onPressed:   CaptureService.start("record")
    }

    IpcHandler {
        target: "capture"
        function shot(): void   { CaptureService.start("shot") }
        function text(): void   { CaptureService.start("text") }
        function color(): void  { CaptureService.start("color") }
        function record(): void { CaptureService.start("record") }
        function close(): void  { CaptureService.cancel() }
    }

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: slot
            required property var modelData
            active: CaptureService.active

            PanelWindow {
                id: win

                screen: slot.modelData
                readonly property string name: slot.modelData?.name ?? ""

                // --- WINDOW CONFIG ---
                // Every monitor's window takes the keyboard: while a layer holds it exclusively, Hyprland gives the
                // pointer only to such layers, so with one exclusive window the other monitors would never see it.
                WlrLayershell.layer:         WlrLayer.Overlay
                WlrLayershell.namespace:     "quickshell-capture"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                exclusionMode:               ExclusionMode.Ignore
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"

                // --- STATE ---
                // This screen's place on the desktop, and CaptureState's pointer and target in its own coordinates
                readonly property real ox: slot.modelData?.x ?? 0
                readonly property real oy: slot.modelData?.y ?? 0
                readonly property real lx: CaptureState.px - win.ox
                readonly property real ly: CaptureState.py - win.oy
                readonly property bool inside: CaptureState.moved && CaptureState.pointerScreen === win.name

                readonly property string mode: CaptureService.mode
                // The edit stage: a screenshot being annotated on the frozen screen (CaptureState.doc), every monitor
                readonly property bool editing: CaptureService.editing
                readonly property var codesHere: win.mode === "text"
                                                 ? CaptureService.codes.filter(c => c.screen === win.name) : []
                readonly property color tone: CaptureState.tone
                property Item frame: frameView // the frozen frame (the loupe magnifies it)

                function overHud(x, y) {
                    return hud.visible && x >= hud.x && x <= hud.x + hud.width && y >= hud.y && y <= hud.y + hud.height
                }

                // --- FROZEN FRAME ---
                // Shown as soon as it's captured; CaptureService grabs the monitors once every one shows its frame.
                // Record mode shows the live screen instead (a recording is of the live screen; its targets come from
                // the window list): the frame fades out, and back in when leaving record mode, still the moment the
                // overlay opened, which the grabs hold.
                // The edit stage's export (EditorExport): the crop with the annotations at full resolution, drawn
                // once by the first monitor's window, under the frozen frame where it's never seen.
                Loader {
                    active: CaptureService.exportFile !== "" && win.name === (Quickshell.screens[0]?.name ?? "")
                    sourceComponent: Component {
                        EditorExport {
                            source: CaptureService.exportFile
                            doc:    CaptureState.doc
                            region: CaptureState.doc.crop
                            action: CaptureService.exportAction
                            onDone: CaptureService.endEdit()
                        }
                    }
                }

                ScreencopyView {
                    id: frameView
                    anchors.fill:  parent
                    captureSource: win.screen
                    live:          false
                    opacity:       win.mode === "record" ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    onHasContentChanged: if (hasContent) CaptureService.frozen(win.name)
                }

                // --- INPUT ---
                // Under the UI, so the HUD's mode chips get their clicks (overHud keeps them from also picking).
                // Positions go to CaptureState in global coordinates; during a drag this window keeps getting them
                // past its edge, which carries the drag onto the next monitor.
                MouseArea {
                    anchors.fill:    parent
                    hoverEnabled:    true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: {
                        if (win.editing) {
                            let h = CaptureState.handleUnder
                            return h === "tl" || h === "br" ? Qt.SizeFDiagCursor : h === "tr" || h === "bl" ? Qt.SizeBDiagCursor
                                 : h === "t" || h === "b" ? Qt.SizeVerCursor : h === "l" || h === "r" ? Qt.SizeHorCursor
                                 : CaptureState.doc.tool === "pointer" ? Qt.ArrowCursor : Qt.CrossCursor
                        }
                        return CaptureState.hoverCode ? Qt.PointingHandCursor : Qt.CrossCursor
                    }

                    onEntered: CaptureState.move(win.ox + mouseX, win.oy + mouseY)
                    onPositionChanged: mouse => {
                        if (win.editing)
                            return CaptureState.editMove(win.ox + mouse.x, win.oy + mouse.y,
                                                         (mouse.modifiers & Qt.ShiftModifier) !== 0)
                        CaptureState.move(win.ox + mouse.x, win.oy + mouse.y)
                        if (win.mode === "color") sampler.requestPaint()
                    }
                    onPressed: mouse => {
                        if (win.overHud(mouse.x, mouse.y)) return
                        if (win.editing) {
                            if (mouse.button === Qt.LeftButton)
                                CaptureState.editPress(win.ox + mouse.x, win.oy + mouse.y,
                                                       (mouse.modifiers & Qt.ShiftModifier) !== 0)
                            return
                        }
                        if (mouse.button === Qt.LeftButton) CaptureState.press(win.ox + mouse.x, win.oy + mouse.y)
                    }
                    onReleased: mouse => {
                        if (win.editing) {
                            if (mouse.button === Qt.LeftButton) CaptureState.editRelease(win.ox + mouse.x, win.oy + mouse.y)
                            return
                        }
                        let gx = win.ox + mouse.x, gy = win.oy + mouse.y
                        if (!CaptureState.dragging && win.overHud(mouse.x, mouse.y)) return CaptureState.abort()
                        if (win.mode === "color" && mouse.button === Qt.LeftButton) {
                            CaptureState.move(gx, gy)
                            if (sampler.valid) CaptureService.pickColor(sampler.red, sampler.green, sampler.blue)
                            else CaptureService.pickPixel(win.name, mouse.x, mouse.y)
                            return
                        }
                        CaptureState.release(gx, gy, mouse.button === Qt.RightButton,
                                             (mouse.modifiers & Qt.ShiftModifier) !== 0)
                    }
                }

                // --- UI ---
                // Hidden until the grabs are taken, so they never see it.
                Item {
                    id: ui
                    anchors.fill: parent
                    // Not drawn at all until the grabs are taken, so they see the plain screen, never the UI; then it
                    // fades in.
                    visible: CaptureService.grabbed
                    opacity: 0
                    onVisibleChanged: {
                        if (visible) fadeIn.restart()
                        else { fadeIn.stop(); opacity = 0 }
                    }
                    Component.onCompleted: if (visible) fadeIn.restart()
                    NumberAnimation {
                        id: fadeIn
                        target: ui; property: "opacity"; from: 0; to: 1
                        duration: 160; easing.type: Easing.OutCubic
                    }

                    readonly property color dim: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.62)

                    // The undimmed area: CaptureState's target in this screen's coordinates (off the screen when the
                    // target is on another monitor, which dims all of this one). Nothing is dimmed in color mode. It
                    // glides between targets and snaps to the drag (and to the edit stage's region handles).
                    Item {
                        id: spot
                        readonly property bool full: win.mode === "color"
                        readonly property rect t: CaptureState.target
                        x:      Math.round(full ? 0 : t.x - win.ox)
                        y:      Math.round(full ? 0 : t.y - win.oy)
                        width:  Math.round(full ? ui.width : t.width)
                        height: Math.round(full ? ui.height : t.height)
                        Behavior on x      { enabled: !CaptureState.dragging && !CaptureState.editing; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on y      { enabled: !CaptureState.dragging && !CaptureState.editing; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on width  { enabled: !CaptureState.dragging && !CaptureState.editing; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on height { enabled: !CaptureState.dragging && !CaptureState.editing; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }

                    // --- ANNOTATIONS ---
                    // The edit stage's document, in global coordinates, under the dim: what's outside the region is cut
                    // from the screenshot. Blur and pixelate read this monitor's frozen frame.
                    Item {
                        visible: win.editing
                        x: -win.ox
                        y: -win.oy

                        EditorLayer {
                            id: editLayer
                            doc:          CaptureState.doc
                            imageWidth:   1920
                            image:        win.frame
                            sourceOffset: Qt.point(win.ox, win.oy)
                            typingHere:   !!CaptureState.doc.text
                                          && CaptureState.screenAt(CaptureState.doc.text.x, CaptureState.doc.text.y)?.name === win.name
                            onTypingEnded: keys.forceActiveFocus()
                            Component.onCompleted: if (win.name === (Quickshell.screens[0]?.name ?? ""))
                                                       CaptureState.doc.textSize = i => editLayer.textSizeOf(i)
                        }
                    }

                    // --- DIM ---
                    // Four bands around the spot
                    Rectangle { x: 0; y: 0; width: ui.width; height: Math.max(0, spot.y); color: ui.dim }
                    Rectangle {
                        x: 0; y: Math.max(0, spot.y + spot.height)
                        width: ui.width; height: Math.max(0, ui.height - y); color: ui.dim
                    }
                    Rectangle {
                        x: 0; y: Math.max(0, spot.y)
                        width: Math.max(0, Math.min(ui.width, spot.x)); height: Math.max(0, spot.height); color: ui.dim
                    }
                    Rectangle {
                        x: Math.max(0, spot.x + spot.width); y: Math.max(0, spot.y)
                        width: Math.max(0, ui.width - x); height: Math.max(0, spot.height); color: ui.dim
                    }

                    // --- REGION ---
                    // The edit stage's region: border, handles, size
                    Item {
                        visible: win.editing
                        x: -win.ox
                        y: -win.oy
                        EditorHandles {
                            region: CaptureState.doc.crop
                            tone:   win.tone
                        }
                    }

                    // --- WHOLE MONITOR ---
                    Rectangle {
                        anchors.fill: parent
                        visible:      CaptureState.wholeMonitor === win.name && !win.editing
                        color:        "transparent"
                        border.color: win.tone
                        border.width: 3
                    }

                    // --- GUIDES ---
                    // Crosshair lines through the pointer, over windows too (not over a code: its box is the target)
                    Rectangle {
                        visible: win.inside && !win.editing && !CaptureState.dragging && !CaptureState.hoverCode
                        x: Math.round(win.lx); y: 0; width: 1; height: ui.height
                        color: Qt.rgba(win.tone.r, win.tone.g, win.tone.b, 0.3)
                    }
                    Rectangle {
                        visible: win.inside && !win.editing && !CaptureState.dragging && !CaptureState.hoverCode
                        x: 0; y: Math.round(win.ly); width: ui.width; height: 1
                        color: Qt.rgba(win.tone.r, win.tone.g, win.tone.b, 0.3)
                    }

                    // --- CODES ---
                    Repeater {
                        model: win.editing ? [] : win.codesHere
                        CaptureCodeBox {
                            required property var modelData
                            code:    modelData
                            origin:  Qt.point(win.ox, win.oy)
                            hovered: CaptureState.hoverCode === modelData
                        }
                    }

                    // --- WINDOW ---
                    // Follows the spot, so it glides with it; a window across two monitors shows on both.
                    CaptureWindowBox {
                        visible: !!CaptureState.hoverWindow && !win.editing
                        x: spot.x; y: spot.y; width: spot.width; height: spot.height
                        target:  CaptureState.hoverWindow
                        tone:    win.tone
                        pointer: win.inside ? Qt.point(win.lx - spot.x, win.ly - spot.y) : Qt.point(-1, -1)
                    }

                    // --- SELECTION ---
                    Rectangle {
                        visible: CaptureState.dragging
                        x: spot.x; y: spot.y; width: spot.width; height: spot.height
                        color:        Qt.rgba(win.tone.r, win.tone.g, win.tone.b, 0.05)
                        border.color: win.tone
                        border.width: 2
                        radius:       2

                        // Corner handles
                        Repeater {
                            model: 4
                            Rectangle {
                                required property int index
                                x: (index % 2 === 1 ? parent.width : 0) - 4
                                y: (index > 1 ? parent.height : 0) - 4
                                width: 8; height: 8; radius: 2
                                color:        win.tone
                                border.color: Theme.base
                                border.width: 1
                            }
                        }
                    }

                    // Size at the corner the drag started from: it stays put and is always away from the pointer,
                    // so it never covers what's being aimed at. Outside the selection, inside it when there's no room;
                    // on the monitor that corner is on.
                    Rectangle {
                        readonly property rect s: CaptureState.selection
                        readonly property bool fromLeft: CaptureState.sx <= CaptureState.px
                        readonly property bool fromTop:  CaptureState.sy <= CaptureState.py
                        readonly property real cy: fromTop ? spot.y : spot.y + spot.height // the start corner's y
                        visible: CaptureState.dragging && s.width > 0
                                 && CaptureState.screenAt(CaptureState.sx, CaptureState.sy)?.name === win.name
                        x: Math.max(4, Math.min(fromLeft ? spot.x : spot.x + spot.width - width, ui.width - width - 4))
                        y: fromTop ? (cy - height - 8 >= 4 ? cy - height - 8 : cy + 8)
                                   : (cy + height + 8 <= ui.height - 4 ? cy + 8 : cy - height - 8)
                        width: sizeText.implicitWidth + 12; height: 20; radius: 5
                        color: win.tone

                        Text {
                            id: sizeText
                            anchors.centerIn: parent
                            text:           `${Math.round(CaptureState.selection.width)} × ${Math.round(CaptureState.selection.height)}`
                            color:          Theme.base
                            font.family:    Theme.fontFamily
                            font.pixelSize: Theme.fontSizeTiny + 1
                            font.bold:      true
                        }
                    }

                    // --- LOUPE ---
                    // Beside the pointer, flipped to the other side near the right and bottom edges
                    CaptureLoupe {
                        visible: win.mode === "color" && win.inside
                        x: win.lx + 28 + width > ui.width ? win.lx - 28 - width : win.lx + 28
                        y: win.ly + 28 + height > ui.height ? win.ly - 28 - height : win.ly + 28
                        source: win.frame
                        px:     win.lx
                        py:     win.ly
                        valid:  sampler.valid
                        red:    sampler.red
                        green:  sampler.green
                        blue:   sampler.blue
                        format: CaptureService.colorFormat
                    }

                    // --- HUD ---
                    // On the pointer's monitor: at the bottom, or the top while the pointer is near the bottom beside it
                    // (or dragging there). Coming at it from above, it stays, so its mode chips can be clicked. In the
                    // edit stage it's the toolbar, on the monitor holding most of the region (CaptureState.hudScreen):
                    // it stays put for the pointer and only keeps clear of the region (when the top has room for it).
                    CaptureHud {
                        id: hud
                        visible: CaptureState.hudScreen === win.name
                        readonly property rect region:     CaptureState.doc.crop
                        readonly property bool regionHere: region.x < win.ox + ui.width && region.x + region.width > win.ox
                        readonly property bool atTop: win.editing
                            ? regionHere && region.y + region.height - win.oy > ui.height - height - 60
                              && region.y - win.oy > height + 60
                            : win.inside && win.ly > ui.height - height - 110
                              && (CaptureState.dragging || win.lx < x - 24 || win.lx > x + width + 24)
                        x: Math.round((ui.width - width) / 2)
                        y: atTop ? 40 : ui.height - height - 40
                        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        mode:         win.mode
                        code:         CaptureState.hoverCode
                        target:       CaptureState.hoverWindow
                        dragging:     CaptureState.dragging
                        selWidth:     Math.round(CaptureState.selection.width)
                        selHeight:    Math.round(CaptureState.selection.height)
                        spans:        CaptureState.dragging ? CaptureState.spans.length : 1
                        screenName:   win.name
                        screenWidth:  win.width
                        screenHeight: win.height
                        codeCount:    CaptureService.codes.length
                        scanned:      CaptureService.scanned
                        colorValid:   sampler.valid
                        red:          sampler.red
                        green:        sampler.green
                        blue:         sampler.blue
                        modeTone:     CaptureState.tone
                        oneLine:      CaptureService.oneLine
                        quick:        CaptureService.quick
                        colorFormat:  CaptureService.colorFormat
                        gif:          CaptureService.gif
                        audio:        CaptureService.audio
                        mic:          CaptureService.mic
                        editing:      win.editing
                        doc:          CaptureState.doc
                        onModePicked: mode => CaptureService.setMode(mode)
                    }
                }

                // --- COLOR ---
                // Reads the pixel under the pointer from the grab (the frozen frame shown is a texture QML can't
                // read): the grab loads into an Image, and a 1×1 Canvas draws the pixel from it. The grab is in the
                // monitor's pixels, so the pointer is scaled to it.
                Image {
                    id: grab
                    visible:      false
                    asynchronous: true
                    cache:        false
                    source: CaptureService.grabbed && win.mode === "color"
                            ? `file://${CaptureService.dir}/${win.name}.ppm` : ""
                    onSourceChanged: sampler.valid = false
                    onStatusChanged: if (status === Image.Ready) sampler.requestPaint()
                }

                Canvas {
                    id: sampler
                    width:   1
                    height:  1
                    opacity: 0

                    property bool valid: false
                    property int  red:   0
                    property int  green: 0
                    property int  blue:  0

                    onPaint: {
                        if (grab.status !== Image.Ready || !win.inside || win.width <= 0) return
                        let kx = grab.implicitWidth / win.width, ky = grab.implicitHeight / win.height
                        let ctx = getContext("2d")
                        ctx.clearRect(0, 0, 1, 1)
                        ctx.drawImage(grab, Math.floor(win.lx * kx), Math.floor(win.ly * ky), 1, 1, 0, 0, 1, 1)
                        let d = ctx.getImageData(0, 0, 1, 1).data
                        sampler.red   = d[0]
                        sampler.green = d[1]
                        sampler.blue  = d[2]
                        sampler.valid = true
                    }
                }

                // --- KEYS ---
                Item {
                    id: keys
                    anchors.fill: parent
                    focus: true
                    Keys.onPressed: event => {
                        if (win.editing) {
                            if (CaptureState.doc.handleKey(event)) event.accepted = true
                            return
                        }
                        let n = "1234".indexOf(event.text)
                        if (event.key === Qt.Key_Escape) {
                            CaptureService.cancel()
                        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                            CaptureService.toggleOption()
                        } else if (n >= 0 && event.text !== "") {
                            CaptureService.setMode(CaptureService.modes[n])
                        } else if (win.mode === "record" && event.text === "a") {
                            CaptureService.audio = !CaptureService.audio
                        } else if (win.mode === "record" && event.text === "m") {
                            CaptureService.mic = !CaptureService.mic
                        } else {
                            return
                        }
                        event.accepted = true
                    }
                }
            }
        }
    }
}
