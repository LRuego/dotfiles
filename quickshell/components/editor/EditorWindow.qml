// components/editor/EditorWindow.qml
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.core
import qs.services.ui.editor

// The editor for an image file (EditorService.files): a floating window titled "Editor — <file>" (hyprland.lua's
// "editor" rule floats it at a lone tile's size), the image fitted above the toolbar. Closing the window discards.
FloatingWindow {
    id: root

    required property var modelData // an EditorService.files entry

    title: `Editor — ${root.modelData.name}`
    color: Theme.mantle

    // Big enough for the image at full size, within 85% of the focused monitor
    readonly property var _screen: Array.from(Quickshell.screens).find(s => s.name === Hyprland.focusedMonitor?.name)
                                   ?? Quickshell.screens[0]
    implicitWidth:  Math.max(toolbar.width + 32, Math.min((root._screen?.width ?? 1920) * 0.85, editor.imageWidth + 48))
    implicitHeight: Math.min((root._screen?.height ?? 1080) * 0.85, editor.imageHeight + toolbar.height + 72)

    property bool _finished: false

    onVisibleChanged: if (!visible && !root._finished) EditorService.close(root.modelData.id)

    Item {
        id: stage
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: toolbar.top }
        anchors.margins: 16
        clip: true

        // --- ZOOM / PAN ---
        // Fitted (never above 100%) and centered; the wheel zooms at the pointer (not below the fit, up to 8×), a
        // middle drag moves the image. Zooming back to the fit centers it again.
        readonly property real fit: Math.min(1, stage.width / Math.max(1, editor.area.width),
                                             stage.height / Math.max(1, editor.area.height))
        property real factor: 1
        property real ox: 0
        property real oy: 0

        // The editor fills the stage, so the wheel reaches it first; it passes it on (Editor.wheeled).
        function zoomAt(x, y, delta) {
            let z0 = editor.zoom
            let f = Math.max(1, Math.min(8 / stage.fit, stage.factor * (delta > 0 ? 1.2 : 1 / 1.2)))
            let z1 = stage.fit * f
            // Keep the image point under the pointer where it is
            let ix = (x - editor.panX) / z0, iy = (y - editor.panY) / z0
            stage.factor = f
            if (f === 1) { stage.ox = 0; stage.oy = 0; return }
            stage.ox = x - ix * z1 - (stage.width - editor.area.width * z1) / 2
            stage.oy = y - iy * z1 - (stage.height - editor.area.height * z1) / 2
        }

        DragHandler {
            target: null
            acceptedButtons: Qt.MiddleButton
            property real sx: 0
            property real sy: 0
            onActiveChanged: if (active) { sx = stage.ox; sy = stage.oy }
            onTranslationChanged: if (active) { stage.ox = sx + translation.x; stage.oy = sy + translation.y }
        }

        Editor {
            id: editor
            anchors.fill: parent
            source: root.modelData.path
            zoom: stage.fit * stage.factor
            panX: (width - area.width * zoom) / 2 + stage.ox
            panY: (height - area.height * zoom) / 2 + stage.oy
            onWheeled: (x, y, delta) => stage.zoomAt(x, y, delta)
            focus: true
            onFinished: action => EditorService.finish(editor, action, root.modelData.output, () => {
                root._finished = true
                EditorService.close(root.modelData.id)
            })
        }
    }

    EditorToolbar {
        id: toolbar
        doc: editor.doc
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
    }
}
