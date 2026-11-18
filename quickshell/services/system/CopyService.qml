// services/system/CopyService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Every copy to the clipboard goes through here: text (sent on stdin, so no option or length trouble), files,
// uri lists and cliphist entries.
Singleton {
    id: root

    // spec: { text } | { file } | { cliphist: id }, plus optional type (mime) and sensitive (cliphist skips it).
    // done(ok) runs once wl-copy has taken the data, e.g. to paste it.
    function copy(spec, done) {
        copyJob.createObject(root, { spec: spec, done: done ?? null }).running = true
    }

    function copyText(text, sensitive) {
        root.copy({ text: String(text), sensitive: sensitive === true })
    }

    function copyFile(path, type) {
        root.copy({ file: path, type: type ?? root.imageMime(path) })
    }

    function copyUris(urls) {
        root.copy({ text: urls.join("\n") + "\n", type: "text/uri-list" })
    }

    // Image mime type from a file name or bare extension; "" when it isn't an image.
    function imageMime(name) {
        let ext = (String(name).match(/(?:^|\.)(\w+)$/)?.[1] ?? "").toLowerCase()
        return ({ png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif",
                  webp: "image/webp", svg: "image/svg+xml" })[ext] ?? ""
    }

    function _command(spec) {
        let flags = (spec.type ? ["--type", spec.type] : []).concat(spec.sensitive ? ["--sensitive"] : [])
        if (spec.file !== undefined)
            return ["sh", "-c", 'f=$1; shift; exec wl-copy "$@" < "$f"', "sh", spec.file].concat(flags)
        if (spec.cliphist !== undefined)
            return ["sh", "-c", 'id=$1; shift; cliphist decode "$id" | wl-copy "$@"', "sh", String(spec.cliphist)].concat(flags)
        return ["wl-copy"].concat(flags)
    }

    Component {
        id: copyJob
        Process {
            property var spec: ({})
            property var done: null
            readonly property bool hasText: spec.text !== undefined

            command:      root._command(spec)
            stdinEnabled: hasText
            onStarted: {
                if (!hasText) return
                if (spec.text !== "") write(spec.text)
                stdinEnabled = false // closes stdin so wl-copy takes what was written
            }
            onExited: (code) => {
                if (code !== 0) console.warn("[CopyService] copy failed, exit", code)
                if (done) done(code === 0)
                destroy()
            }
        }
    }
}
