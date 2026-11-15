// components/launcher/UpdateDiffView.qml
import QtQuick
import QtQuick.Controls
import qs.core
import qs.services.ui

// An AUR package's build-file changes in the review step: file headers, added lines green, removed red, flagged lines
// yellow with their reasons under them. Starts at the first flag, if any.
ListView {
    id: root

    property var  files: [] // AurRules.review's files
    property bool devel: false // a -git style package: it builds upstream's latest commit whatever the files say

    readonly property var lines: {
        let out = []
        for (let f of root.files) {
            out.push({ kind: "file", text: f.file + (f.isNew ? "  (new)" : "") })
            if (f.note !== "") out.push({ kind: "flag", text: "⚠ " + f.note })
            for (let l of f.lines.slice(0, 1500)) {
                out.push({ kind: l.kind, text: l.text, flagged: l.reasons.length > 0 })
                if (l.reasons.length > 0) out.push({ kind: "flag", text: "⚠ " + l.reasons.join(" · ") })
            }
        }
        return out.length > 0 ? out : [{ kind: " ", text: "No changes to the build files." + (root.devel ? " It builds upstream's latest commit." : "") }]
    }

    clip:           true
    boundsBehavior: Flickable.StopAtBounds
    model:          root.lines
    onFilesChanged: Qt.callLater(() => {
        let i = root.lines.findIndex(l => l.kind === "flag")
        root.positionViewAtIndex(Math.max(0, i - 3), ListView.Beginning)
    })

    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    delegate: Rectangle {
        required property var modelData
        width:  ListView.view.width
        height: line.implicitHeight + (modelData.kind === "file" ? 8 : 1)
        color:  modelData.flagged ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.16) : "transparent"

        Text {
            id:     line
            anchors.bottom: parent.bottom
            width:  parent.width - 8
            x:      modelData.kind === "flag" ? 10 : 2
            text:   modelData.kind === "file" || modelData.kind === "flag" ? modelData.text
                  : (modelData.kind === "@" ? "" : modelData.kind) + modelData.text
            textFormat: Text.PlainText
            wrapMode:   modelData.kind === "flag" ? Text.Wrap : Text.NoWrap
            elide:      modelData.kind === "flag" ? Text.ElideNone : Text.ElideRight
            color: modelData.kind === "file" ? ThemeState.accent
                 : modelData.kind === "flag" ? Theme.warning
                 : modelData.kind === "+" ? Theme.success
                 : modelData.kind === "-" ? Theme.urgent
                 : Theme.subtext
            opacity:        modelData.kind === " " || modelData.kind === "@" ? 0.6 : 1
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeTiny
            font.bold:      modelData.kind === "file"
        }
    }
}
