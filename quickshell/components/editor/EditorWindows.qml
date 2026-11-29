// components/editor/EditorWindows.qml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.services.ui.editor

// One editor window per open image file (EditorService.files), and the IPC that opens them:
// `qs ipc call editor open FILE` (the clipboard picker's `e`, feh, the Tower dock's screenshot). A file in Quickshell's
// runtime folder is a temporary one of ours (a grab, a converted or decoded clipboard image): it goes with its window.
Scope {
    id: root

    IpcHandler {
        target: "editor"
        function open(path: string): void {
            EditorService.open(path, "", String(path).startsWith(Paths.runtime + "/"))
        }
    }

    Variants {
        model: EditorService.files
        EditorWindow {}
    }
}
