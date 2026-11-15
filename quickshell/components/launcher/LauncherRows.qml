// components/launcher/LauncherRows.qml
import QtQuick
import Quickshell
import qs.core
import qs.services.system
import qs.services.ui.launcher

// The launcher's rows and footer hints, built from its state (tab, query, mode) and the providers' answers.
Scope {
    id: root

    required property var launcher

    readonly property string _home: Quickshell.env("HOME")

    // --- ROWS ---
    readonly property var rows: {
        let L = root.launcher
        // Closed: nothing to build (window titles and frecency would otherwise rebuild rows in the background).
        if (L.open !== true) return []
        let q = L.query.trim()

        switch (L.mode) {
        case "updates":     return [] // LauncherUpdates builds that tab
        case "fileactions": return root._fileActionRows()
        case "actions": {
            let app = L.actionsApp
            return Array.from(app.actions).map((a, i) => ({ key: "action:" + i, kind: "action", title: a.name,
                                                subtitle: app.name, icon: a.icon || app.icon, action: a }))
        }
        case "files":  return root._filesRows(q)
        case "run":    return root._runRows(q)
        case "web":    return root._webRows()
        case "hidden": return root._hiddenRows()
        case "bangs":  return root._bangsRows()
        }

        if (q === "") {
            let home = AppIndexService.homeList(8).map(root._appRow)
            return home.length > 0 ? home : [root._hint("Type to search apps", "numbers calculate   = past results   !bang searches the web")]
        }

        let out = []
        if (L.mode === "calc") {
            let expr  = L.calcExpr(q)
            let fresh = CalcProvider.answeredFor === expr
            let live  = fresh && CalcProvider.main !== null
            let temp  = CalcProvider.temp
            if (fresh && temp) out.push({ key: "calc:temp", kind: "calc", title: temp.result, glyph: "󰔏",
                                          subtitle: `${temp.sign} ${temp.reading}`, expr: temp.expr })
            if (live) out.push({ key: "calc", kind: "calc", title: CalcProvider.main.result, glyph: "󰃬",
                                 subtitle: `${CalcProvider.main.sign} ${CalcProvider.main.reading}`, expr: expr })
            let past = AppIndexService.calcList(expr, q.startsWith("=") ? 50 : 5).filter(c => !live || c.expr !== expr)
            out = out.concat(past.map(c => ({ key: "calchist:" + c.expr, kind: "calc", title: c.result, subtitle: "= " + c.expr,
                                              expr: c.expr, glyph: "󰋚", history: true })))
            if (q.startsWith("=")) return out.length > 0 ? out : [root._hint("No calculator history yet", "enter on a result copies and saves it")]
        }
        out = out.concat(root._appAndWindowRows(q))
        if (L.mode === "apps") {
            out.push({ key: "web:search", kind: "web", title: `Search the web for "${q}"`, subtitle: "web",
                       glyph: "󰖟", url: root.fill(UserConfig.launcherSearchUrl, q) })
        }
        return out
    }

    function _hint(title, subtitle) {
        return { key: "hint:" + title, kind: "hint", title: title, subtitle: subtitle, glyph: "󰍉" }
    }

    // --- APPS & WINDOWS ---
    function _appRow(app) {
        return {
            key:      "app:" + app.id,
            kind:     "app",
            title:    app.name,
            subtitle: app.genericName || app.comment,
            icon:     app.icon,
            running:  AppIndexService.isRunning(app),
            pinned:   AppIndexService.isPinned(app.id),
            app:      app
        }
    }

    // Under its app a window only needs the workspace; a title match on its own also names the app.
    function _windowRow(t, underApp) {
        let app = AppIndexService.appForWindow(t)
        let ws  = (t.workspace?.name ?? t.lastIpcObject?.workspace?.name ?? "?").replace(/^special:/, "special ")
        let who = app?.name ?? t.lastIpcObject?.class ?? ""
        return { key: "win:" + t.address, kind: "window", title: t.title || who || "Window",
                 subtitle: underApp ? `workspace ${ws}` : `${who} · workspace ${ws}`, icon: app?.icon ?? "",
                 glyph: "󰖰", indent: underApp, address: t.address, app: app }
    }

    // An app whose name starts with the query or has a word that does (fzf's looser hits don't count).
    function _nameMatches(app, q) {
        let name = app.name.toLowerCase()
        return name.startsWith(q) || name.split(/[\s\-_.]+/).some(w => w.startsWith(q))
    }

    // Apps, each of the first six with 2+ windows followed by them; windows whose title contains the query go after the
    // apps whose name matches and before fzf's looser hits.
    function _appAndWindowRows(q) {
        let named = []
        let loose = []
        let seen  = {}
        let low   = q.trim().toLowerCase()
        root.launcher.appResults.forEach((app, i) => {
            let rows = [root._appRow(app)]
            if (i < 6) {
                let wins = AppIndexService.windowsFor(app)
                for (let t of wins) seen[t.address] = true
                if (wins.length >= 2) rows = rows.concat(wins.slice(0, 6).map(t => root._windowRow(t, true)))
            }
            if (root._nameMatches(app, low)) named = named.concat(rows)
            else                             loose = loose.concat(rows)
        })
        let titled = root.launcher.mode !== "apps" ? []
                   : AppIndexService.windowsMatching(q).filter(t => !seen[t.address]).slice(0, 6).map(t => root._windowRow(t, false))
        return named.concat(titled, loose)
    }

    // --- FILES ---
    function fileRow(path) {
        let isDir = path.endsWith("/")
        let clean = isDir ? path.slice(0, -1) : path
        let cut   = clean.lastIndexOf("/")
        let dir   = clean.slice(0, cut)
        return {
            key:      "file:" + clean,
            kind:     "file",
            title:    clean.slice(cut + 1),
            subtitle: dir.startsWith(root._home) ? "~" + dir.slice(root._home.length) : dir,
            glyph:    isDir ? "󰉋" : "󰈔",
            path:     clean,
            dir:      isDir ? clean : dir,
            isDir:    isDir
        }
    }

    function _filesRows(term) {
        if (term === "") {
            let recent = AppIndexService.fileList(30)
                .filter(f => !FileSearchProvider.recentMissing.includes(f.path))
                .map(f => Object.assign(root.fileRow(f.dir ? f.path + "/" : f.path), { key: "recent:" + f.path, recent: true }))
            return recent.length > 0 ? recent : [root._hint("Type to search files in your home folder", "no hidden folders")]
        }
        // Keeps the old list until fd answers.
        if (FileSearchProvider.answeredFor === term && FileSearchProvider.results.length === 0) return [root._hint("No files found", term)]
        return FileSearchProvider.results.map(root.fileRow)
    }

    // Tab on a file: copy its path or the file, show it in yazi, a terminal there, or open it with an app for its type.
    function _fileActionRows() {
        let f    = root.launcher.fileActionsRow
        let rows = [
            { key: "fa:path",  kind: "fileaction", act: "path",  title: "Copy path",  subtitle: f.path, glyph: "󰆏" },
            { key: "fa:file",  kind: "fileaction", act: "file",  title: "Copy file",  subtitle: "paste into a file manager or browser", glyph: "󰈡" },
            { key: "fa:yazi",  kind: "fileaction", act: "yazi",  title: f.isDir ? "Open in yazi" : "Show in yazi", subtitle: "", glyph: "󰉖" },
            { key: "fa:term",  kind: "fileaction", act: "term",  title: "Terminal here", subtitle: f.dir, glyph: "" }
        ]
        if (FileActionsProvider.loadedFor !== f.path) return rows
        return rows.concat(FileActionsProvider.apps.map((x, i) => {
            let entry = DesktopEntries.byId(x.id)
            return { key: "fa:with:" + x.id, kind: "fileaction", act: "with", app: x,
                     title: `Open with ${entry?.name ?? x.id}`, subtitle: i === 0 ? "default" : x.browser ? "default browser" : "",
                     icon: entry?.icon ?? "", glyph: "󰈡" }
        }))
    }

    // --- RUN ---
    function _runRows(q) {
        let L    = root.launcher
        let past = AppIndexService.commandList(q, 30)
        let rows = past.filter(p => p.cmd !== q).map(p => ({
            key: "cmd:" + p.cmd, kind: "run", title: p.cmd, subtitle: p.term ? "terminal" : "",
            glyph: "", cmd: p.cmd, term: p.term, history: true
        }))
        if (q === "") return rows.length > 0 ? rows : [root._hint("Type a command to run", "shift+enter runs it in a terminal")]
        let same     = past.find(p => p.cmd === q)
        let missing  = RunProvider.whichFor === L.firstWord(q) && !RunProvider.whichOk
        let pathRows = L.completions().slice(0, 20).map(p => {
            let dir  = p.endsWith("/")
            let name = dir ? p.slice(0, -1) : p
            let cut  = name.lastIndexOf("/")
            return { key: "path:" + p, kind: "path", title: name.slice(cut + 1) + (dir ? "/" : ""),
                     subtitle: name.slice(0, cut + 1), glyph: dir ? "󰉋" : "󰈔", path: p,
                     cmd: L.withLastWord(p).trim() }
        })
        return [{ key: "run", kind: "run", title: q, subtitle: missing ? "not found" : same?.term ? "terminal" : "",
                  warn: missing, glyph: "", cmd: q, term: same?.term ?? false, history: !!same }].concat(pathRows, rows)
    }

    // --- HIDDEN APPS ---
    // `!hidden` lists apps hidden with ^h; Enter unhides.
    function _hiddenRows() {
        let text = root.launcher.bangParts(root.launcher.query).text.toLowerCase()
        let all  = HiddenAppsProvider.apps
        let rows = all
            .filter(a => text === "" || a.name.toLowerCase().includes(text) || a.id.toLowerCase().includes(text))
            .map(a => ({ key: "hidden:" + a.id, kind: "hidden", title: a.name,
                         subtitle: a.ours ? a.id : `${a.id} · your own entry`, icon: a.icon, glyph: "󰈉", id: a.id }))
        return rows.length > 0 ? rows : [root._hint(all.length > 0 ? "No hidden app matches" : "No hidden apps", "!hidden")]
    }

    // --- BANGS ---
    // The bangs in use: UserConfig's defaults with `!bangs` edits on top (a null edit removes a default).
    readonly property var bangs: {
        let out = Object.assign({}, UserConfig.launcherBangs)
        let edits = AppIndexService.bangEdits
        for (let k in edits) {
            if (edits[k] === null) delete out[k]
            else                   out[k] = edits[k]
        }
        return out
    }

    readonly property var _reservedBangs: ["hidden", "bangs"]

    function fill(url, text) {
        return url.replace("%s", encodeURIComponent(text))
    }

    // `!bangs key name url` adds or replaces; anything shorter filters the list.
    function _bangsRows() {
        let text = root.launcher.bangParts(root.launcher.query).text
        let add  = text.match(/^(\S+)\s+(.+?)\s+(\S+)$/)
        let rows = []
        if (add) {
            let key = add[1].replace(/^!/, "").toLowerCase()
            if (root._reservedBangs.includes(key))  rows.push(root._hint(`!${key} is taken by the launcher`, "pick another key"))
            else if (!add[3].includes("%s"))        rows.push(root._hint("The URL needs %s where the search text goes", add[3]))
            else rows.push({ key: "bangsave", kind: "bangsave", glyph: "󰐕",
                             title: `${root.bangs[key] ? "Update" : "Add"} !${key}: ${add[2]}`, subtitle: add[3],
                             bangKey: key, bangName: add[2], bangUrl: add[3] })
        }
        let low = add ? add[1].replace(/^!/, "").toLowerCase() : text.toLowerCase()
        // Exact key, then key prefix, then name match.
        let rank = k => low === "" || k === low ? 0 : k.startsWith(low) ? 1 : root.bangs[k].name.toLowerCase().includes(low) ? 2 : -1
        let list = Object.keys(root.bangs).filter(k => rank(k) >= 0).sort((a, b) => rank(a) - rank(b) || a.localeCompare(b))
            .map(k => ({ key: "bangedit:" + k, kind: "bangedit", title: `${root.bangs[k].name}  !${k}`,
                         subtitle: root.bangs[k].url, glyph: "󰖟", bangKey: k }))
        rows = rows.concat(list)
        if (rows.length === 0) rows.push(root._hint("No bang matches", "!bangs key name url-with-%s adds one"))
        return rows
    }

    // --- WEB ---
    function _webRows() {
        let query = root.launcher.query
        let parts = root.launcher.bangParts(query)
        let bang  = parts.bang
        let text  = parts.text
        let site  = root.bangs[bang]
        if (site && (text !== "" || /\s$/.test(query))) {
            if (text === "") return [root._hint(`Type to search ${site.name}`, `!${bang}`)]
            return [{ key: "web:" + bang, kind: "web", title: `Search ${site.name} for "${text}"`,
                      subtitle: `!${bang}`, glyph: "󰖟", url: root.fill(site.url, text) }]
        }
        let fill    = k => parts.suffix ? `${text} !${k}` : `!${k} ${text}`
        let matches = Object.keys(root.bangs).filter(k => k.startsWith(bang))
        let rows    = matches.map(k => ({ key: "bang:" + k, kind: "bang", title: root.bangs[k].name,
                                          subtitle: `!${k}`, glyph: "󰖟", bang: k, fill: fill(k) }))
        if ("hidden".startsWith(bang)) rows.push({ key: "bang:hidden", kind: "bang", title: "Hidden apps", subtitle: "!hidden",
                                                   glyph: "󰈉", bang: "hidden", fill: fill("hidden") })
        if ("bangs".startsWith(bang))  rows.push({ key: "bang:bangs", kind: "bang", title: "Edit bangs", subtitle: "!bangs",
                                                   glyph: "󰒓", bang: "bangs", fill: "!bangs " })
        return rows.length > 0 ? rows : [root._hint("No such bang", `!${bang}`)]
    }

    // --- FOOTER HINTS ---
    readonly property var hints: {
        let row = root.launcher.current
        switch (row?.kind) {
        case "app":
            return [["↵", row.running ? "focus" : "open"], ["⇧↵", "new"]]
                .concat(row.app.actions.length > 0 ? [["tab", "actions"]] : [])
                .concat([["^s", row.pinned ? "unpin" : "pin"]]).concat(row.pinned ? [["^⇧j/k", "move"]] : [])
                .concat([["^h", "hide"], ["esc", "close"]])
        case "action":     return [["↵", "run"], ["esc", "back"]]
        case "fileaction": return [["↵", "run"], ["esc", "back"]]
        case "calc":   return [["↵", "copy"]].concat(row.history ? [["^h", "forget"]] : []).concat([["esc", "close"]])
        case "window": return [["↵", "focus"], ["esc", "close"]]
        case "web":    return [["↵", "open in browser"], ["esc", "close"]]
        case "bang":   return [["↵", "choose"], ["esc", "close"]]
        case "hidden": return [["↵", "unhide"], ["esc", "close"]]
        case "bangedit": return [["↵", "edit"], ["^h", "delete"], ["esc", "close"]]
        case "bangsave": return [["↵", "save"], ["esc", "close"]]
        case "file":
            return [["↵", "open"], ["^↵", "open folder"], ["tab", "actions"]].concat(row.recent ? [["^h", "forget"]] : [])
                .concat([["^tab", "mode"], ["esc", "close"]])
        case "path":   return [["tab", "complete"], ["↵", "run with it"], ["⇧↵", "in terminal"], ["esc", "close"]]
        case "run":
            return [["↵", row.term ? "run in terminal" : "run"]].concat(row.term ? [] : [["⇧↵", "in terminal"]])
                .concat(root.rows.length > 1 ? [["tab", "complete"]] : [])
                .concat(row.history ? [["^h", "forget"]] : []).concat([["^tab", "mode"], ["esc", "close"]])
        default:       return [["^tab", "mode"], ["esc", "close"]]
        }
    }
}
