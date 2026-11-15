// services/ui/launcher/FilePreviewProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.services.system

// The selected file's type, size and date, plus its first lines (text), a listing (folder) or a picture: images draw
// from the file itself, videos and PDFs from a thumbnail.
Singleton {
    id: root

    property string path:  "" // what the fields below describe; "" for nothing
    property string type:  ""
    property string info:  ""
    property string text:  ""
    property string thumb: ""
    readonly property bool   image:  root.type.startsWith("image/") || root.thumb !== ""
    readonly property string source: root.path === "" ? "" : root.fileUrl(root.thumb !== "" ? root.thumb : root.path)

    readonly property string _home: Quickshell.env("HOME")

    function preview(target) {
        if (target !== "") return proc.request(target)
        proc.cancel()
        root.path = ""
    }

    // Per segment, so names with # or % still load.
    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    // Thumbnails: the shared freedesktop cache (named by the md5 of the file's URI) when another app made one, else the
    // launcher's own cache, regenerated when the file is newer.
    // GLib's URI escaping: everything but unreserved characters, sub-delims, ":", "@" and "/" (encodeURI leaves # and ?).
    function _thumbName(path) {
        let uri = path.replace(/[^A-Za-z0-9\-._~!$&'()*+,;=:@\/]/g, c => encodeURIComponent(c))
        return Qt.md5("file://" + uri) + ".png"
    }

    // Lines: type, size, modified, thumbnail (videos, PDFs), then the body after "---". Binary files get no body.
    // Under timeout, and the body is read from regular files only, so a FIFO or a stuck mount can't hold previews up.
    LatestProcess {
        id:    proc
        delay: 60
        command: path => ["timeout", "8", "sh", "-c",
            'p="$1"; shared="$2"; own="$3"; d=$(date -r "$p" "+%Y-%m-%d %H:%M" 2>/dev/null); ' +
            'if [ -d "$p" ]; then echo folder; echo "$(ls -A -- "$p" 2>/dev/null | wc -l) items"; echo "$d"; echo; echo ---; ' +
            'ls -A -p --group-directories-first -- "$p" 2>/dev/null | head -n 40; exit; fi; ' +
            'm=$(file -b --mime -- "$p"); t=""; ' +
            'case "$m" in video/*|application/pdf*) ' +
                'if [ -s "$shared" ]; then t="$shared"; ' +
                'elif [ -s "$own" ] && [ "$own" -nt "$p" ]; then t="$own"; ' +
                'else mkdir -p "${own%/*}"; case "$m" in ' +
                    'video/*) timeout 5 ffmpegthumbnailer -i "$p" -o "$own" -s 512 -q 8 >/dev/null 2>&1;; ' +
                    '*) timeout 5 pdftoppm -png -singlefile -scale-to 512 -f 1 -l 1 -- "$p" "${own%.png}" >/dev/null 2>&1;; esac; ' +
                    '[ -s "$own" ] && t="$own"; fi;; esac; ' +
            'echo "${m%%;*}"; du -h --apparent-size -- "$p" | cut -f1; echo "$d"; echo "$t"; echo ---; ' +
            '[ -f "$p" ] || exit 0; case "$m" in *charset=binary*) ;; *) head -c 4000 -- "$p" | head -n 40;; esac',
            "sh", path, root._home + "/.cache/thumbnails/large/" + root._thumbName(path),
            root._home + "/.cache/quickshell/launcher-thumbs/" + root._thumbName(path)]
        onAnswered: (path, text) => {
            let lines = text.split("\n")
            let cut   = lines.indexOf("---")
            let head  = cut >= 0 ? lines.slice(0, cut) : lines
            root.type  = head[0] ?? ""
            root.info  = head.slice(0, 3).filter(l => l !== "").join("  ·  ")
            root.thumb = head[3] ?? ""
            root.text  = cut >= 0 ? lines.slice(cut + 1).join("\n").replace(/\s+$/, "") : ""
            root.path  = path
        }
    }
}
