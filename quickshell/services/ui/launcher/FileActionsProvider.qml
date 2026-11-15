// services/ui/launcher/FileActionsProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.core
import qs.services.system

// What a file can be done with: copy its path or the file itself, show it in yazi, open a terminal there, or open it
// with any app registered for its type (gio mime; the default first), launched with gtk-launch. Browsers collapse into
// the default browser (xdg-settings), opened like web results through launcherBrowser.
Singleton {
    id: root

    property var    apps:      [] // { id, browser }, the default first
    property string loadedFor: ""

    function load(path) {
        root.apps      = []
        root.loadedFor = ""
        proc.request(path)
    }

    // Line 1: the default browser; then the mime type, gio's "Default application for ...: id" and "Registered applications:" list.
    LatestProcess {
        id: proc
        command: path => ["sh", "-c", 'xdg-settings get default-web-browser 2>/dev/null | sed "s/^/Browser: /"; ' +
                          'm=$(xdg-mime query filetype "$1" 2>/dev/null); [ -d "$1" ] && m=inode/directory; echo "$m"; gio mime "$m" 2>/dev/null',
                          "sh", path]
        onAnswered: (path, text) => {
            let lines = text.split("\n")
            let def   = (lines.find(l => l.startsWith("Default application")) ?? "").split(": ")[1] ?? ""
            let reg   = []
            let inReg = false
            for (let l of lines) {
                if (/^\S/.test(l)) inReg = l.startsWith("Registered applications")
                else if (inReg && l.trim() !== "") reg.push(l.trim())
            }
            let browserId = ((lines.find(l => l.startsWith("Browser: ")) ?? "").slice(9)).replace(/\.desktop$/, "")
            let ids  = (def !== "" ? [def] : []).concat(reg.filter(id => id !== def)).map(id => id.replace(/\.desktop$/, ""))
            let apps = []
            for (let id of ids) {
                let browser = Array.from(DesktopEntries.byId(id)?.categories ?? []).includes("WebBrowser")
                let use     = browser && browserId !== "" ? browserId : id
                if (!apps.some(x => x.id === use)) apps.push({ id: use, browser: browser })
            }
            root.apps      = apps
            root.loadedFor = path
        }
    }

    // --- ACTIONS ---
    function copyPath(path) {
        UtilService.copyToClipboard(path)
    }

    function copyFile(path) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | wl-copy --type text/uri-list', "sh", FilePreviewProvider.fileUrl(path)])
    }

    function showInYazi(path) {
        Quickshell.execDetached(Array.from(UserConfig.launcherTerminal).concat(["yazi", path]))
    }

    // ghostty takes the folder as a flag; any other terminal starts from a shell already in it.
    function terminalAt(dir) {
        let term = Array.from(UserConfig.launcherTerminal)
        if (term[0].endsWith("ghostty")) Quickshell.execDetached([term[0], "--working-directory=" + dir])
        else Quickshell.execDetached(["sh", "-c", 'cd "$1" && shift && exec "$@"', "sh", dir, term[0]])
    }

    function openWith(app, path) {
        let browser = Array.from(UserConfig.launcherBrowser)
        if (app.browser && browser.length > 0) Quickshell.execDetached(browser.concat([FilePreviewProvider.fileUrl(path)]))
        else                                   Quickshell.execDetached(["gtk-launch", app.id, path])
    }
}
