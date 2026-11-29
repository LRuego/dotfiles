// components/editor/EditorButton.qml
import QtQuick
import qs.core
import qs.services.ui

// One button in the editor's toolbar (EditorToolbar): a glyph or a color swatch, lit when on, its name and key in the
// shared tooltip (TooltipService). Separate from CaptureKey: that's a key hint, this is clicked.
Rectangle {
    id: root

    property string glyph:    ""
    property string text:     ""      // a short label instead of a glyph (sizes)
    property string swatch:   ""      // a color: drawn as a dot instead of a glyph
    property string tip:      ""
    property bool   lit:      false
    property bool   available: true    // dimmed and inert when false (undo with nothing to undo)
    property color  tone:     Theme.primary

    signal clicked()

    width:  30
    height: 30
    radius: 8
    color:  root.lit ? Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.22)
          : hover.hovered && root.available ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.6)
          : "transparent"
    border.color: root.lit ? Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.7) : "transparent"
    border.width: 1
    opacity: root.available ? 1 : 0.35
    Behavior on color { ColorAnimation { duration: 120 } }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: hovered && root.tip !== "" ? TooltipService.show(root, root.tip) : TooltipService.hide(root)
    }
    TapHandler {
        onTapped: if (root.available) root.clicked()
    }

    Text {
        anchors.centerIn: parent
        visible:        root.swatch === ""
        text:           root.glyph !== "" ? root.glyph : root.text
        color:          root.lit ? root.tone : Theme.text
        font.family:    Theme.fontFamily
        font.pixelSize: root.glyph !== "" ? 17 : Theme.fontSizeSmall
        font.bold:      root.glyph === ""
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.swatch !== ""
        width:  root.lit ? 18 : 14
        height: width
        radius: width / 2
        color:  root.swatch !== "" ? root.swatch : "transparent"
        border.color: root.lit ? Theme.text : Qt.rgba(1, 1, 1, 0.2)
        border.width: root.lit ? 2 : 1
        Behavior on width { NumberAnimation { duration: 120 } }
    }
}
