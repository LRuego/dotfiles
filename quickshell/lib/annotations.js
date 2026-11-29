// lib/annotations.js
// The image editor's annotations as plain data (components/editor/Editor.qml): one object per mark on the image, in
// the image's pixel coordinates. Pure functions: making one from a drag, its bounds, hit tests, moving, the arrow's
// head, the next marker number, and the tools' keys and glyphs.
.pragma library

// --- TOOLS ---
// Keys as in satty's config (satty/config.toml), so muscle memory carries over.
var tools = [
    { tool: "pointer",   key: "p", label: "Pointer",   glyph: String.fromCodePoint(0xF01BF) }, // nf-md-cursor_default
    { tool: "crop",      key: "c", label: "Crop",      glyph: String.fromCodePoint(0xF019E) }, // nf-md-crop
    { tool: "brush",     key: "b", label: "Brush",     glyph: String.fromCodePoint(0xF00E3) }, // nf-md-brush
    { tool: "line",      key: "i", label: "Line",      glyph: String.fromCodePoint(0xF055F) }, // nf-md-vector_line
    { tool: "arrow",     key: "z", label: "Arrow",     glyph: String.fromCodePoint(0xF005C) }, // nf-md-arrow_top_right
    { tool: "rectangle", key: "r", label: "Rectangle", glyph: String.fromCodePoint(0xF0131) }, // nf-md-checkbox_blank_outline
    { tool: "ellipse",   key: "e", label: "Ellipse",   glyph: String.fromCodePoint(0xF0766) }, // nf-md-circle_outline
    { tool: "text",      key: "t", label: "Text",      glyph: String.fromCodePoint(0xF0284) }, // nf-md-format_text
    { tool: "marker",    key: "m", label: "Marker",    glyph: String.fromCodePoint(0xF0CA1) }, // nf-md-numeric_1_circle_outline
    { tool: "blur",      key: "u", label: "Blur",      glyph: String.fromCodePoint(0xF00B5) }, // nf-md-blur
    { tool: "highlight", key: "g", label: "Highlight", glyph: String.fromCodePoint(0xF0652) }  // nf-md-marker
]

var glyphs = {
    undo:    String.fromCodePoint(0xF054C), // nf-md-undo
    redo:    String.fromCodePoint(0xF044E), // nf-md-redo
    copy:    String.fromCodePoint(0xF018F), // nf-md-content_copy
    save:    String.fromCodePoint(0xF0193), // nf-md-content_save
    discard: String.fromCodePoint(0xF0156), // nf-md-close
    fill:    String.fromCodePoint(0xF0266), // nf-md-format_color_fill
    pixel:   String.fromCodePoint(0xF02C1)  // nf-md-grid (blur style: pixelate)
}

// satty's palette (satty/config.toml); the first is the default
var palette = ["#ff0000", "#7aa2f7", "#bb9af7", "#9ece6a", "#e0af68", "#f7768e", "#7dcfff", "#c0caf5"]

function toolByKey(key) {
    return tools.find(t => t.key === key) ?? null
}

// --- SIZES ---
// Small, medium, large; scaled up for big images (a 5120-wide screenshot gets thicker strokes than a 1920 one).
var strokes = [3, 5, 9]
var fonts   = [18, 26, 38]
var markers = [13, 17, 23] // radius

function factor(imageWidth) {
    return Math.max(1, imageWidth / 1920)
}

function stroke(level, imageWidth) { return strokes[level] * factor(imageWidth) }
function font(level, imageWidth)   { return fonts[level] * factor(imageWidth) }
function markerRadius(level, imageWidth) { return markers[level] * factor(imageWidth) }

// --- MAKING ---
// Two-point kinds (a drag): line, arrow, rectangle, ellipse, blur, highlight. p0, p1: {x, y}.
var dragKinds = ["line", "arrow", "rectangle", "ellipse", "blur", "highlight"]

function make(kind, style, p0, p1) {
    let a = { kind: kind, color: style.color, size: style.size, fill: !!style.fill,
              x0: p0.x, y0: p0.y, x1: p1.x, y1: p1.y }
    if (kind === "blur") a.pixel = !!style.pixel // pixelate instead of blur
    return a
}

// Shift: lines and arrows snap to 45°, boxes become squares and circles.
function constrain(kind, p0, p1) {
    let dx = p1.x - p0.x, dy = p1.y - p0.y
    if (kind === "line" || kind === "arrow") {
        let a = Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) * (Math.PI / 4), len = Math.hypot(dx, dy)
        return { x: p0.x + Math.cos(a) * len, y: p0.y + Math.sin(a) * len }
    }
    let s = Math.max(Math.abs(dx), Math.abs(dy))
    return { x: p0.x + Math.sign(dx || 1) * s, y: p0.y + Math.sign(dy || 1) * s }
}

function makeStroke(style, points) {
    return { kind: "brush", color: style.color, size: style.size, points: points }
}

function makeMarker(style, p, n) {
    return { kind: "marker", color: style.color, size: style.size, x0: p.x, y0: p.y, n: n }
}

function makeText(style, p, text) {
    return { kind: "text", color: style.color, size: style.size, x0: p.x, y0: p.y, text: text }
}

// The next marker's number: one more than the highest so far
function nextMarker(list) {
    return list.reduce((n, a) => a.kind === "marker" ? Math.max(n, a.n) : n, 0) + 1
}

// --- GEOMETRY ---
// Normalized box of a two-point annotation
function box(a) {
    return { x: Math.min(a.x0, a.x1), y: Math.min(a.y0, a.y1), w: Math.abs(a.x1 - a.x0), h: Math.abs(a.y1 - a.y0) }
}

// Bounds of any annotation, for selection and hit tests. textSize: {w, h} of a text's laid-out size.
function bounds(a, imageWidth, textSize) {
    if (a.kind === "brush") {
        let xs = a.points.map(p => p.x), ys = a.points.map(p => p.y)
        let x = Math.min(...xs), y = Math.min(...ys)
        return { x: x, y: y, w: Math.max(...xs) - x, h: Math.max(...ys) - y }
    }
    if (a.kind === "marker") {
        let r = markerRadius(a.size, imageWidth)
        return { x: a.x0 - r, y: a.y0 - r, w: 2 * r, h: 2 * r }
    }
    if (a.kind === "text") {
        let s = textSize ?? { w: 0, h: 0 }
        return { x: a.x0, y: a.y0, w: s.w, h: s.h }
    }
    return box(a)
}

// Whether (x, y) is on the annotation: near the stroke for lines, arrows and brush strokes, inside the box otherwise.
function hit(a, x, y, imageWidth, textSize) {
    let slack = stroke(a.size, imageWidth) / 2 + 6 * factor(imageWidth)
    if (a.kind === "line" || a.kind === "arrow")
        return distToSegment(x, y, a.x0, a.y0, a.x1, a.y1) <= slack
    if (a.kind === "brush") {
        for (let i = 1; i < a.points.length; i++)
            if (distToSegment(x, y, a.points[i - 1].x, a.points[i - 1].y, a.points[i].x, a.points[i].y) <= slack) return true
        return false
    }
    let b = bounds(a, imageWidth, textSize)
    if ((a.kind === "rectangle" || a.kind === "ellipse") && !a.fill) {
        // An outline: on the stroke, not inside
        let inside = x >= b.x - slack && x <= b.x + b.w + slack && y >= b.y - slack && y <= b.y + b.h + slack
        let inner = x > b.x + slack && x < b.x + b.w - slack && y > b.y + slack && y < b.y + b.h - slack
        return inside && !inner
    }
    return x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h
}

function distToSegment(px, py, ax, ay, bx, by) {
    let dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy
    let t = len2 === 0 ? 0 : Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2))
    return Math.hypot(px - (ax + t * dx), py - (ay + t * dy))
}

// A copy moved by (dx, dy)
function moved(a, dx, dy) {
    let b = Object.assign({}, a)
    if (a.points) b.points = a.points.map(p => ({ x: p.x + dx, y: p.y + dy }))
    if (a.x0 !== undefined) { b.x0 += dx; b.y0 += dy }
    if (a.x1 !== undefined) { b.x1 += dx; b.y1 += dy }
    return b
}

// The arrow's head: three points (tip, two barbs), the shaft ending at its base.
function arrowHead(a, width) {
    let angle = Math.atan2(a.y1 - a.y0, a.x1 - a.x0)
    let len = Math.min(Math.max(width * 4, 14), Math.hypot(a.x1 - a.x0, a.y1 - a.y0) * 0.6)
    let spread = Math.PI / 7
    return {
        tip:   { x: a.x1, y: a.y1 },
        left:  { x: a.x1 - len * Math.cos(angle - spread), y: a.y1 - len * Math.sin(angle - spread) },
        right: { x: a.x1 - len * Math.cos(angle + spread), y: a.y1 - len * Math.sin(angle + spread) },
        base:  { x: a.x1 - len * 0.8 * Math.cos(angle), y: a.y1 - len * 0.8 * Math.sin(angle) }
    }
}

// A copy in another space: (x, y) -> ((x - ox) * k, (y - oy) * k). The capture overlay's annotations (global logical
// coordinates) into its crop's pixels for the export; sizes follow through the export's imageWidth.
function transformed(a, ox, oy, k) {
    let b = Object.assign({}, a)
    if (a.points) b.points = a.points.map(p => ({ x: (p.x - ox) * k, y: (p.y - oy) * k }))
    if (a.x0 !== undefined) { b.x0 = (a.x0 - ox) * k; b.y0 = (a.y0 - oy) * k }
    if (a.x1 !== undefined) { b.x1 = (a.x1 - ox) * k; b.y1 = (a.y1 - oy) * k }
    return b
}

// --- REGION HANDLES ---
// The eight handles of a region (corners and edge middles): { id, x, y } at their centers. id: which edges it moves,
// "l"/"r" and "t"/"b" ("tl" a corner, "t" an edge).
function handles(r) {
    let x0 = r.x, y0 = r.y, x1 = r.x + r.width, y1 = r.y + r.height, mx = (x0 + x1) / 2, my = (y0 + y1) / 2
    return [{ id: "tl", x: x0, y: y0 }, { id: "t", x: mx, y: y0 }, { id: "tr", x: x1, y: y0 },
            { id: "r", x: x1, y: my }, { id: "br", x: x1, y: y1 }, { id: "b", x: mx, y: y1 },
            { id: "bl", x: x0, y: y1 }, { id: "l", x: x0, y: my }]
}

function handleAt(r, x, y, reach) {
    return handles(r).find(h => Math.abs(x - h.x) <= reach && Math.abs(y - h.y) <= reach) ?? null
}

// The region dragged by a handle by (dx, dy), never smaller than `min` (edges don't cross)
function resized(r, id, dx, dy, min) {
    let x0 = r.x, y0 = r.y, x1 = r.x + r.width, y1 = r.y + r.height
    if (id.includes("l")) x0 = Math.min(x0 + dx, x1 - min)
    if (id.includes("r")) x1 = Math.max(x1 + dx, x0 + min)
    if (id.includes("t")) y0 = Math.min(y0 + dy, y1 - min)
    if (id.includes("b")) y1 = Math.max(y1 + dy, y0 + min)
    return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }
}

// Deep copy for undo snapshots
function clone(list) {
    return JSON.parse(JSON.stringify(list))
}
