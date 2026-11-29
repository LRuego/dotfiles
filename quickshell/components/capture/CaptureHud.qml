// components/capture/CaptureHud.qml
import QtQuick
import qs.core
import qs.lib
import qs.services.ui
import qs.components.editor
import "../../lib/captureModes.js" as CaptureModes
import "../../lib/colorFormat.js" as ColorFormat

// The capture overlay's bar on the pointer's monitor (CaptureOverlay): the mode strip on top, then what a click would
// do right now, and the keys. Over a QR code it previews what the code holds, over a window its title, while dragging
// the region's size, in color mode the color under the pointer. Each mode's Tab option (and the recording's audio)
// lights up when on.
Rectangle {
    id: root

    // --- API ---
    property string mode:       "text"
    property var    code:       null  // the hovered QR code (text mode)
    property var    target:     null  // the hovered window (screenshot, record)
    property bool   dragging:   false
    property int    selWidth:   0
    property int    selHeight:  0
    property int    spans:      1     // monitors the drag touches
    property string screenName: ""
    property int    screenWidth:  0
    property int    screenHeight: 0
    property int    codeCount:  0
    property bool   scanned:    false
    // color mode
    property bool   colorValid: false
    property int    red:        0
    property int    green:      0
    property int    blue:       0
    // options
    property bool   oneLine:     false
    property bool   quick:       false
    property string colorFormat: "hex"
    property bool   gif:         false
    property bool   audio:       true
    property bool   mic:         false
    // The edit stage: the mode strip and the mode's line give way to the region's size and the editor's toolbar
    property bool      editing: false
    property EditorDoc doc:     null

    signal modePicked(string mode)

    // The mode's color: the selection, the badge and the border take it.
    property color  modeTone:   Theme.primary // CaptureState.tone

    // The selection, the badge and the border take it; cyan over a code.
    readonly property color tone: root.code ? Theme.info : root.modeTone

    readonly property bool _swatch: root.mode === "color" && root.colorValid

    readonly property string glyph: {
        if (root.code) return root.code.info.glyph
        if (root.mode === "text" && root.oneLine) return CaptureModes.glyphs.oneLine
        if ((root.mode === "shot" || root.mode === "record") && !root.dragging)
            return root.target ? CaptureModes.glyphs.window : CaptureModes.glyphs.monitor
        return CaptureModes.info(root.mode).glyph
    }

    readonly property string title: {
        switch (root.mode) {
        case "text":
            if (root.code) return root.code.info.title
            if (root.dragging) return root.oneLine ? "Release to copy it as one line" : "Release to copy the text"
            return root.oneLine ? "Text extraction · one line" : "Text extraction"
        case "color":
            return root.colorValid ? ColorFormat.format(root.red, root.green, root.blue, root.colorFormat) : "Color picker"
        default: {
            let verb = root.mode === "record" ? "Record" : root.quick ? "Copy" : "Screenshot"
            if (root.dragging) return `${verb} this region`
            if (root.target) return root.target.title || root.target.cls
            return `${verb} the whole monitor`
        }
        }
    }

    readonly property string detail: {
        switch (root.mode) {
        case "text":
            if (root.code) return root.code.info.detail
            if (root.dragging) return `${root.selWidth} × ${root.selHeight}`
            if (!root.scanned) return "Looking for QR codes…"
            if (root.codeCount > 0)
                return `${root.codeCount} QR code${root.codeCount > 1 ? "s" : ""} on screen · hover one to see it`
            return "Drag over text to copy it"
        case "color": {
            if (!root.colorValid) return "Reading the screen…"
            let others = ColorFormat.formats.filter(f => f !== root.colorFormat)
            return others.map(f => ColorFormat.format(root.red, root.green, root.blue, f)).join("  ·  ")
        }
        default: {
            let size = root.dragging ? `${root.selWidth} × ${root.selHeight}`
                     : root.target ? `${root.target.cls} · ${Math.round(root.target.w)} × ${Math.round(root.target.h)}`
                     : `${root.screenName} · ${root.screenWidth} × ${root.screenHeight}`
            if (root.mode === "record") {
                let sound = `${root.audio ? "desktop audio" : "no audio"}${root.mic ? " + mic" : ""}`
                // gpu-screen-recorder records one monitor (CaptureService.recordArea)
                let one = root.dragging && root.spans > 1 ? " · records the monitor it covers most" : ""
                return `${size} · ${sound}${root.gif ? " · GIF" : ""}${one}`
            }
            return `${size} · ${root.quick ? "saved and copied" : "edit, then copy"}`
        }
        }
    }

    width:  Math.max(column.implicitWidth, 0) + 2 * 16
    height: column.implicitHeight + 2 * 12
    radius: 16
    color:        Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.94)
    border.color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.6)
    border.width: 1
    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 160 } }

    // --- OPEN ANIMATION ---
    opacity: 0
    Component.onCompleted: openAnim.start()
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: 180; easing.type: Easing.OutCubic }
        NumberAnimation { target: lift; property: "y"; from: 14; to: 0; duration: 240; easing.type: Easing.OutCubic }
    }
    transform: Translate { id: lift }

    Column {
        id: column
        anchors.centerIn: parent
        spacing: 10

        CaptureModeStrip {
            visible: !root.editing
            anchors.horizontalCenter: parent.horizontalCenter
            mode: root.mode
            tone: root.tone
            onPicked: mode => root.modePicked(mode)
        }

        Rectangle {
            visible: !root.editing
            anchors.horizontalCenter: parent.horizontalCenter
            width:  content.implicitWidth
            height: 1
            color:  Theme.overlay
        }

        // --- EDIT STAGE ---
        Row {
            visible: root.editing
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width:  38
                height: 38
                radius: 11
                color:        Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.16)
                border.color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.5)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text:           CaptureModes.info("shot").glyph
                    color:          root.tone
                    font.family:    Theme.fontFamily
                    font.pixelSize: 20
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text:           root.doc ? `${Math.round(root.doc.crop.width)} × ${Math.round(root.doc.crop.height)}` : ""
                    color:          Theme.text
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold:      true
                }
                Text {
                    text:           "Enter copies · Ctrl+S saves"
                    color:          Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            EditorToolbar {
                anchors.verticalCenter: parent.verticalCenter
                doc:  root.doc
                bare: true
            }
        }

        Row {
            id: content
            visible: !root.editing
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 14

            // --- BADGE ---
            // The mode's glyph, or the color itself in color mode
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width:  38
                height: 38
                radius: 11
                color:        root._swatch ? Qt.rgba(root.red / 255, root.green / 255, root.blue / 255, 1)
                                           : Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.16)
                border.color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.5)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 90 } }

                Text {
                    anchors.centerIn: parent
                    visible:        !root._swatch
                    text:           root.glyph
                    color:          root.tone
                    font.family:    Theme.fontFamily
                    font.pixelSize: 20
                }
            }

            // --- TEXT ---
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    width:          Math.min(implicitWidth, 520)
                    text:           root.title
                    elide:          Text.ElideRight
                    color:          Theme.text
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.bold:      true
                }
                Text {
                    width:          Math.min(implicitWidth, 520)
                    text:           root.detail
                    elide:          Text.ElideMiddle
                    color:          root.code ? Theme.info : Theme.subtext
                    font.family:    Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width:  1
                height: 30
                color:  Theme.overlay
            }

            // --- KEYS ---
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                // text: a code opens on a click (a link in the browser), Shift+click copies it
                CaptureKey {
                    visible:  root.mode === "text" && !!root.code
                    key:      "click"
                    label:    !root.code ? "" : root.code.info.open !== "" ? "open"
                            : root.code.info.kind === "wifi" && root.code.info.sensitive ? "copy password" : "copy"
                    lit:      true
                    litColor: Theme.info
                }
                CaptureKey {
                    visible: root.mode === "text" && !!root.code && root.code.info.open !== ""
                    key:     "⇧ click"
                    label:   "copy"
                }
                CaptureKey {
                    visible:  root.mode === "text" && !root.code
                    key:      "tab"
                    label:    "one line"
                    lit:      root.oneLine
                    litColor: Theme.secondary
                }

                // screenshot
                CaptureKey {
                    visible:  root.mode === "shot"
                    key:      "tab"
                    label:    "quick copy"
                    lit:      root.quick
                    litColor: root.tone
                }

                // color
                CaptureKey {
                    visible: root.mode === "color"
                    key:     "click"
                    label:   "copy"
                }
                CaptureKey {
                    visible:  root.mode === "color"
                    key:      "tab"
                    label:    root.colorFormat.toUpperCase()
                    lit:      true
                    litColor: root.tone
                }

                // record
                CaptureKey {
                    visible:  root.mode === "record"
                    key:      "tab"
                    label:    "GIF"
                    lit:      root.gif
                    litColor: root.tone
                }
                CaptureKey {
                    visible:  root.mode === "record"
                    key:      "a"
                    label:    root.audio ? CaptureModes.glyphs.audio : CaptureModes.glyphs.audioOff
                    lit:      root.audio
                    litColor: root.tone
                }
                CaptureKey {
                    visible:  root.mode === "record"
                    key:      "m"
                    label:    root.mic ? CaptureModes.glyphs.mic : CaptureModes.glyphs.micOff
                    lit:      root.mic
                    litColor: root.tone
                }

                CaptureKey {
                    key:   "esc"
                    label: "cancel"
                }
            }
        }
    }
}
