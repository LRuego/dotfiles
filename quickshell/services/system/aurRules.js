// services/system/aurRules.js
// Warnings for the launcher's AUR review: regex rules over the lines a PKGBUILD diff adds. They catch the obvious
// cases (and some harmless ones); anything obfuscated gets past them, so a flag is a hint to read closer, never a verdict.
.pragma library

// { pattern, reason, files }: files limits a rule to matching file names (default: every file in the diff).
var rules = [
    { pattern: /\bhttp:\/\//,                                                reason: "plain http download" },
    { pattern: /\b(?:https?|ftp):\/\/\d{1,3}(?:\.\d{1,3}){3}\b/,              reason: "download from a raw IP address" },
    { pattern: /\b(?:pastebin\.com|paste\.ee|hastebin|ghostbin|termbin|dpaste|rentry\.(?:co|org)|ix\.io|0x0\.st|transfer\.sh|file\.io|catbox\.moe|gofile\.io|anonfiles|bashupload|temp\.sh|cdn\.discordapp\.com|discord(?:app)?\.com\/attachments)\b/i,
                                                                              reason: "paste or file-sharing host" },
    { pattern: /\b(?:curl|wget)\b[^|#]*\|\s*(?:sudo\s+)?(?:ba|z|da|k)?sh\b/,  reason: "downloads a script and runs it" },
    { pattern: /\b(?:curl|wget)\b/,                                          reason: "downloads outside source=", files: /(^|\/)PKGBUILD$|\.install$/ },
    { pattern: /\bbase64\s+(?:-d|--decode)\b|\bxxd\s+-r\b/,                  reason: "decodes hidden data" },
    { pattern: /\beval\b/,                                                   reason: "eval runs built-up text as code" },
    { pattern: /(?:\\x[0-9a-f]{2}){4,}/i,                                    reason: "hex-escaped text" },
    { pattern: /\b(?:python3?|perl|ruby|node)\s+-[ce]\b/,                    reason: "inline script in another language" },
    { pattern: /\bsudo\b/,                                                   reason: "sudo in a build file" },
    { pattern: /\/dev\/(?:tcp|udp)\/|\b(?:nc|ncat|socat)\s+-/,               reason: "opens a network connection" },
    { pattern: /\bchmod\s+(?:[0-7]?[4-7][0-7]{3}\b|[ugo]*\+[rwx]*s)/,        reason: "sets a setuid/setgid bit" },
    { pattern: /\b(?:systemctl|crontab)\b/,                                  reason: "manages services or scheduled jobs" },
    { pattern: /(?:\$HOME|\$\{HOME\}|~\/|\/home\/|\/root\/)/,                 reason: "touches a home folder" },
    // Writes to a system path without $pkgdir in front: lands on the real system, not in the package.
    { pattern: /(?:>{1,2}\s*|\b(?:cp|mv|install|ln|tee|rm|chmod|chown|mkdir|touch)\b[^#]*\s)["']?\/(?:etc|usr|opt|var|boot|lib|lib64|bin|sbin|srv)\//,
      reason: "writes outside $pkgdir", unless: /pkgdir|srcdir/ }
]

// The hosts a URL line points at ("github.com", "dl.google.com").
function hosts(line) {
    var out = []
    var re = /\b(?:https?|ftp):\/\/([^\/"'\s)]+)/g
    var m
    while ((m = re.exec(line)) !== null) out.push(m[1].toLowerCase())
    return out
}

// Parses the review script's diff into files of lines: { file, isNew, lines: [{ text, kind: "+", "-", " ", "@",
// reasons: [] }] }. oldHosts: hosts in the old PKGBUILD; an added source somewhere new is flagged.
function review(diffText, oldHosts, firstTime) {
    var files = []
    var file  = null
    var removedSums = false
    var lines = diffText.split("\n")
    for (var i = 0; i < lines.length; i++) {
        var l = lines[i]
        var m = l.match(/^diff --git a\/(.*) b\/(.*)$/)
        if (m) {
            file = { file: m[2], isNew: false, lines: [] }
            files.push(file)
            continue
        }
        if (!file) continue
        if (/^new file/.test(l)) { file.isNew = true; continue }
        if (/^(?:index |--- |\+\+\+ |deleted file|old mode|new mode|similarity|rename )/.test(l)) continue
        var kind = l.charAt(0)
        if (kind === "@") { file.lines.push({ text: l, kind: "@", reasons: [] }); continue }
        if (kind !== "+" && kind !== "-" && kind !== " ") continue
        var text = l.slice(1)
        var line = { text: text, kind: kind, reasons: [] }
        if (kind === "-" && /sums\s*=|^\s*['"][0-9a-f]{32,}['"]/.test(text) && /[0-9a-f]{32,}/.test(text)) removedSums = true
        if (kind === "+") line.reasons = flags(file.file, text, oldHosts, firstTime, removedSums)
        file.lines.push(line)
    }
    // A new or changed install script runs as root when the package is installed.
    for (var j = 0; j < files.length; j++) {
        var f = files[j]
        f.note = /\.install$/.test(f.file) ? (f.isNew ? "new install script: runs as root on install" : "install script changed: runs as root")
               : ""
    }
    return files
}

function flags(file, text, oldHosts, firstTime, removedSums) {
    var out = []
    if (/^\s*#/.test(text)) return out // comments don't run
    for (var i = 0; i < rules.length; i++) {
        var r = rules[i]
        if (r.files && !r.files.test(file)) continue
        if (!r.pattern.test(text)) continue
        if (r.unless && r.unless.test(text)) continue
        out.push(r.reason)
    }
    if (/SKIP/.test(text) && removedSums) out.push("a checksum was replaced with SKIP")
    if (!firstTime && /(?:^|\/)PKGBUILD$/.test(file)) {
        var hs = hosts(text)
        for (var k = 0; k < hs.length; k++) {
            if (oldHosts.indexOf(hs[k]) < 0) { out.push("new download host: " + hs[k]); break }
        }
    }
    return out
}
