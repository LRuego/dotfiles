// core/Paths.qml
pragma Singleton
import QtQuick
import Quickshell

// Where the shell keeps its files; services build their paths from these instead of reading $HOME themselves.
Singleton {
    readonly property string home:    Quickshell.env("HOME")
    // Kept across reboots: launcher/clipboard/emoji state, notification history markers, update logs
    readonly property string state:   home + "/.local/state/quickshell"
    readonly property string share:   home + "/.local/share/quickshell"
    readonly property string cache:   home + "/.cache/quickshell"
    // Cleared on logout (tmpfs): decoded images, thumbnails, job files
    readonly property string runtime: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/quickshell"
}
