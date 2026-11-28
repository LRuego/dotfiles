// lib/packageTable.js
// Column layout shared by the launcher packages tab's header and rows (PackageTableHeader, PackageTableRow), so they
// line up.
.pragma library

var left    = 30 // room for the mark dot and the selection bar
var right   = 18
var spacing = 14

// columns: [{ width (0: takes what's left) }] -> [{ x, w }] across a row `total` wide.
function layout(columns, total) {
    var fixed = 0
    var flex  = 0
    for (var i = 0; i < columns.length; i++) {
        if (columns[i].width > 0) fixed += columns[i].width
        else flex++
    }
    var free = Math.max(0, total - left - right - spacing * (columns.length - 1) - fixed)
    var out  = []
    var x    = left
    for (var j = 0; j < columns.length; j++) {
        var w = columns[j].width > 0 ? columns[j].width : free / Math.max(1, flex)
        out.push({ x: x, w: w })
        x += w + spacing
    }
    return out
}
