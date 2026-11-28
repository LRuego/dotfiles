// lib/towerLog.js
// towerd's log lines as table rows, shared by the Tower menu's log table and the dock's scripts panel.
.pragma library

// Log tags into plain words.
function message(text) {
    return text
        .replace(/^RUN_COMPLETE run time (\S+).*$/, "Triggered retry (run lasted $1)")
        .replace(/^GEM_TAPPED /, "Tapped ")
}

// entries: TowerService.logEntries. Returns { time, level: "INFO"|"WARN"|"ERROR"|"DEBUG"|"DRY", msg, stripe } per line,
// plus { divider: "Oct 17" } where the day changes. DEBUG lines only with debug; stripes follow the line number, so they
// don't shift as lines drop off. cache: the caller's own object, updated in place (never reassigned), so a row keeps its
// identity while its line stays in the list and only new lines get new delegates.
function rows(entries, debug, cache) {
    let fresh    = {}
    let out      = []
    let lastDate = null
    for (let e of entries) {
        if (e.level === "DEBUG" && !debug) continue
        if (e.date && e.date !== lastDate) {
            let key = "d:" + e.date
            fresh[key] = cache[key] ?? { divider: Qt.formatDate(new Date(`${e.date}T00:00:00`), "MMM d") }
            out.push(fresh[key])
            lastDate = e.date
        }
        let row = cache[e.seq]
        if (!row) {
            let dry = e.text.startsWith("[dry] ")
            row = { time: e.time, level: dry ? "DRY" : (e.level === "WARNING" ? "WARN" : e.level),
                    msg: message(dry ? e.text.slice(6) : e.text), stripe: e.seq % 2 === 1 }
        }
        fresh[e.seq] = row
        out.push(row)
    }
    for (let k in cache) if (!(k in fresh)) delete cache[k]
    Object.assign(cache, fresh)
    return out
}
