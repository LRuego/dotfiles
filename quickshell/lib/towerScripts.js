// lib/towerScripts.js
// How the Tower menus word a script (Auto-Run, Auto-Gem), shared by the bar's Tower menu and the dock's menu so they
// always say the same thing. script: { part (TowerService.run / .gem), counters: [{ name, label }], about }.
.pragma library

function count(part, scope, name) {
    return part?.counts?.[scope]?.[name] ?? 0
}

// "Bob 2  |  Ad Claim 1" for one scope (today / lifetime).
function countsLine(script, scope) {
    return script.counters.map(c => `${c.label} ${count(script.part, scope, c.name)}`).join("  |  ")
}

// A row's detail line; never repeats the badge.
function detail(script, daemonActive) {
    let p = script.part
    if (p.error) return p.error
    if (p.state === "busy") return p.detail || "Working" // includes a manual run while off
    if (p.enabled && p.state !== "idle") return p.detail || "Working"
    if (p.enabled) return `Today: ${countsLine(script, "today")}`
    if (!daemonActive) return "Service stopped"
    let anyToday = script.counters.some(c => count(p, "today", c.name) > 0)
    return anyToday ? `Today: ${countsLine(script, "today")}` : script.about
}

// A row's badge: { text, kind: "hint" | "error" | "warning" | "" }; the caller picks the colours. On/off is the icon's
// colour, so it has no badge.
function badge(part, shiftHeld) {
    if (shiftHeld)                return { text: "›",       kind: "hint" }
    if (part.error)               return { text: "Error",   kind: "error" }
    if (part.state === "waiting") return { text: "Waiting", kind: "warning" }
    return { text: "", kind: "" }
}

// A script page's subtitle: state only (the counts have their own rows).
function subtitle(part) {
    if (part.error) return `Error: ${part.error}`
    if (part.state === "busy" || part.state === "waiting") return part.detail || "Working"
    if (!part.enabled) return "Inactive"
    let started = part.counts?.sessionStarted ? Qt.formatDateTime(new Date(part.counts.sessionStarted * 1000), "MMM d, h:mm AP") : "?"
    return `Started ${started}`
}
