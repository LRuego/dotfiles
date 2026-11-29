// lib/colorFormat.js
// A picked color as text, for the capture overlay's color mode (services/ui/capture/CaptureService.qml,
// components/capture/CaptureHud.qml): hex, rgb() or hsl(), as CSS writes them.
.pragma library

var formats = ["hex", "rgb", "hsl"]

// r, g, b: 0–255
function format(r, g, b, fmt) {
    if (fmt === "rgb") return `rgb(${r}, ${g}, ${b})`
    if (fmt === "hsl") {
        let h = hsl(r, g, b)
        return `hsl(${h[0]}, ${h[1]}%, ${h[2]}%)`
    }
    return "#" + [r, g, b].map(v => v.toString(16).padStart(2, "0")).join("")
}

// [hue 0–359, saturation %, lightness %], rounded
function hsl(r, g, b) {
    r /= 255; g /= 255; b /= 255
    let max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2, h = 0, s = 0
    if (max !== min) {
        let d = max - min
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
        h = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4
        h *= 60
    }
    return [Math.round(h) % 360, Math.round(s * 100), Math.round(l * 100)]
}
