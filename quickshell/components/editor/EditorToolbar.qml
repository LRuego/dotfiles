// components/editor/EditorToolbar.qml
import QtQuick
import qs.core
import qs.lib
import "../../lib/annotations.js" as Ann

// The editor's toolbar (the editor window, and the capture overlay's HUD in its edit stage): the tools with satty's
// keys, the palette, size, fill and blur style, undo/redo, and copy, save and discard. Drives an editor document
// (EditorDoc); finishing goes through the document's `finished`.
Rectangle {
    id: root

    property EditorDoc doc:  null
    property bool      bare: false // no background of its own (inside the capture HUD)

    width:  row.implicitWidth + (root.bare ? 0 : 16)
    height: 44
    radius: 12
    color:        root.bare ? "transparent" : Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, 0.95)
    border.color: Theme.overlay
    border.width: root.bare ? 0 : 1

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2

        // --- TOOLS ---
        Repeater {
            model: Ann.tools
            EditorButton {
                required property var modelData
                glyph: modelData.glyph
                tip:   `${modelData.label} (${modelData.key})`
                lit:   root.doc?.tool === modelData.tool
                onClicked: root.doc.setTool(modelData.tool)
            }
        }

        Rectangle { width: 1; height: 24; color: Theme.overlay; anchors.verticalCenter: parent.verticalCenter }

        // --- STYLE ---
        Repeater {
            model: Ann.palette
            EditorButton {
                required property string modelData
                swatch: modelData
                tip:    modelData
                lit:    String(root.doc?.color ?? "") === modelData
                onClicked: root.doc.color = modelData
            }
        }

        Rectangle { width: 1; height: 24; color: Theme.overlay; anchors.verticalCenter: parent.verticalCenter }

        Repeater {
            model: ["S", "M", "L"]
            EditorButton {
                required property string modelData
                required property int index
                text: modelData
                tip:  `Size ${modelData} ([ ])`
                lit:  root.doc?.size === index
                onClicked: root.doc.size = index
            }
        }
        EditorButton {
            glyph: Ann.glyphs.fill
            tip:   "Fill rectangles and ellipses (f)"
            lit:   root.doc?.fill ?? false
            onClicked: root.doc.fill = !root.doc.fill
        }
        EditorButton {
            glyph: Ann.glyphs.pixel
            tip:   "Blur style: pixelate (Tab)"
            lit:   root.doc?.pixel ?? false
            onClicked: root.doc.pixel = !root.doc.pixel
        }

        Rectangle { width: 1; height: 24; color: Theme.overlay; anchors.verticalCenter: parent.verticalCenter }

        // --- HISTORY ---
        EditorButton {
            glyph: Ann.glyphs.undo
            tip:   "Undo (Ctrl+Z)"
            available: root.doc?.canUndo ?? false
            onClicked: root.doc.undo()
        }
        EditorButton {
            glyph: Ann.glyphs.redo
            tip:   "Redo (Ctrl+Shift+Z)"
            available: root.doc?.canRedo ?? false
            onClicked: root.doc.redo()
        }

        Rectangle { width: 1; height: 24; color: Theme.overlay; anchors.verticalCenter: parent.verticalCenter }

        // --- FINISH ---
        EditorButton {
            glyph: Ann.glyphs.copy
            tip:   "Copy and close (Enter, Esc)"
            tone:  Theme.success
            onClicked: root.doc.finished("copy")
        }
        EditorButton {
            glyph: Ann.glyphs.save
            tip:   "Save to Screenshots and copy (Ctrl+S)"
            tone:  Theme.success
            onClicked: root.doc.finished("save")
        }
        EditorButton {
            glyph: Ann.glyphs.discard
            tip:   "Discard (Ctrl+W)"
            tone:  Theme.urgent
            onClicked: root.doc.finished("discard")
        }
    }
}
