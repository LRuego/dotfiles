// services/ui/launcher/CalcProvider.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.services.system
import qs.lib

// qalc answers for the launcher. Each answer is { result, sign: "=" or "≈", reading: how qalc read the input }. qalc
// reads a bare c as the speed of light and f as femto, so c/f after a number or after to/in also get a temperature
// reading (°C/°F), kept only when its result really is a temperature.
Singleton {
    id: root

    property var    main:        null
    property var    temp:        null // also has expr: the temperature version of the input
    property string answeredFor: ""

    signal answered()

    // qalc reads plain words as units ("firefox" is 0 bytes), so only number-like input counts.
    function isMath(q) {
        return /^\s*([\d.(]|-\s*[\d.(])/.test(q)
    }

    function calculate(expr) {
        if (expr !== "") proc.request(expr)
    }

    function _tempExpr(expr) {
        let t = expr.replace(/(\d\s*|\b(?:to|in)\s+)([cf])\b/gi, (m, pre, u) => pre + "°" + u.toUpperCase())
        return t !== expr ? t : ""
    }

    // qalc's last line: "<reading> = <result>" (or ≈); a bare echo of the input means it found nothing to do.
    function _parse(line, expr) {
        line = (line ?? "").trim()
        let m = line.match(/^(.*?)\s(=|≈)\s(.*)$/)
        if (!m) return line === "" || line === expr ? null : { result: line, sign: "=", reading: expr }
        if (m[3] === expr || m[3] === m[1]) return null
        return { result: m[3], sign: m[2], reading: m[1] }
    }

    // One line per reading: the input, then (if any) its temperature version. printf keeps one line per reading even
    // when qalc prints nothing, so line 1 is always the temperature one.
    LatestProcess {
        id:      proc
        delay:   60
        command: expr => ["sh", "-c", 'printf "%s\\n" "$(qalc -- "$1" 2>/dev/null | tail -n 1)"; [ -n "$2" ] && printf "%s\\n" "$(qalc -- "$2" 2>/dev/null | tail -n 1)"',
                          "sh", expr, root._tempExpr(expr)]
        onAnswered: (expr, text) => {
            let lines = text.split("\n")
            let temp  = root._tempExpr(expr)
            let alt   = temp !== "" ? root._parse(lines[1], temp) : null
            root.main = root._parse(lines[0], expr)
            root.temp = alt && alt.result.includes("°") ? Object.assign(alt, { expr: temp }) : null
            root.answeredFor = expr
            root.answered()
        }
    }
}
