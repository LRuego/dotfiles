// services/ui/NotificationService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.core
import qs.services.system

Item {
    id: root

    // --- CONFIG ---
    property int  defaultTimeout: 5000
    property int  minRemaining:   500
    property int  historyMax:     100
    property int  messagesMax:    20
    property int  popupsMax:      5
    property bool dnd:            false

    // --- APP RULES ---
    // Add entries here to customize per-app notification behavior.
    // match:     matched against the app name and its desktop-entry hint (case-insensitive), never the summary
    // transient: if true, shows popup but never stores in history
    // icon:      overrides the resolved icon (use "" to keep default routing)
    // action:    Lua dispatcher expression run on click, before the app's own default action
    property var appRules: []

    Component.onCompleted: {
        appRules = [
            { match: "satty", transient: true, icon: "satty" },
            // The capture overlay (scripts/capture.sh and ocr.sh send through notify-send, whose -i never reaches
            // appIcon, so the icon comes from here). Recordings stay in history, to find the file later.
            { match: "text extraction", transient: true, icon: Assets.captureText },
            { match: "screenshot", transient: true, icon: Assets.captureScreenshot },
            { match: "color picker", transient: true, icon: Assets.captureColor },
            { match: "screen recording", icon: Assets.captureRecord },
            { match: "discord", icon: "discord", action: 'hl.dsp.workspace.toggle_special("Discord")' },
        ]
        mkdirProcess.running = true
    }

    // --- UNREAD ---
    // Unread = history messages newer than the last time the center was open. That time is kept across reloads.
    readonly property string _seenPath: Paths.state + "/notifications-seen"
    property real lastSeen: 0

    function _recountUnread() {
        let n = 0;
        for (let i = 0; i < historyList.count; i++) {
            let msgs = historyList.get(i).messages;
            for (let j = 0; j < msgs.count; j++) if (msgs.get(j).time > root.lastSeen) n++;
        }
        root.unreadCount = n;
    }

    function _markSeen() {
        root.lastSeen = Date.now();
        seenFile.setText(String(root.lastSeen));
        root._recountUnread();
    }

    FileView {
        id:          seenFile
        path:        root._seenPath
        printErrors: false
        onLoaded: {
            root.lastSeen = Number(text().trim()) || 0;
            root._recountUnread();
        }
    }

    // --- STATE ---
    property ListModel popupList:     ListModel {}
    property ListModel historyList:   ListModel {}
    property bool      centerVisible: false
    property int       unreadCount:   0
    // Live D-Bus notifications by id: { n, ruleAction }
    property var _live:        ({})
    // Popup timers by appName: { timer, remaining, startedAt }
    property var _popupTimers: ({})
    // Internal notify() ids count down so they never collide with D-Bus ids
    property int _internalId:  0

    onCenterVisibleChanged: {
        // The press that closed the center was on its bar button, whose click is now toggling it back open
        if (centerVisible && FocusService.justClickedAway("notification-center")) {
            centerVisible = false;
            return;
        }
        // Opening and closing both count as seeing everything, so messages that came in while it was open aren't unread.
        root._markSeen();
        if (centerVisible) {
            for (let key in root._popupTimers) root._stopPopupTimer(key);
            root.popupList.clear();
        }
    }

    // Bumped every minute while the center is open, so relative times ("5m ago") keep up.
    property int minuteTick: 0

    Timer {
        interval:    60000
        running:     root.centerVisible
        repeat:      true
        onTriggered: root.minuteTick++
    }

    // --- PERSISTENCE ---
    property string _historyPath: Paths.share + "/notifications.json"

    // The history file is only opened once its folder exists, so it loads exactly once.
    property bool _historyReady: false
    property bool _loadFailed:   false

    Process {
        id:      mkdirProcess
        command: ["mkdir", "-p", Paths.share, Paths.state]
        onExited: root._historyReady = true
    }

    FileView {
        id:          historyFile
        path:        root._historyReady ? root._historyPath : ""
        printErrors: false

        onLoaded: {
            let entries;
            try {
                entries = JSON.parse(historyFile.text());
                if (!Array.isArray(entries)) throw new Error("not a list");
            } catch (e) {
                // Saving over it would wipe the history: keep a copy and stop saving this session.
                root._loadFailed = true;
                console.warn("[NotificationService] notifications.json is unreadable; kept a .bad copy, not saving until fixed:", e);
                Quickshell.execDetached(["cp", root._historyPath, root._historyPath + ".bad-" + Date.now()]);
                return;
            }
            root.historyList.clear();
            // One bad entry is skipped; the rest still load.
            for (let i = 0; i < entries.length; i++) {
                try {
                    root.historyList.append(root._loadEntry(entries[i]));
                } catch (e) {
                    console.warn("[NotificationService] skipped a broken history entry:", e);
                }
            }
            root._recountUnread();
        }

        onLoadFailed: (error) => {
            if (error === FileViewError.FileNotFound) {
                historyFile.setText("[]");
                return;
            }
            root._loadFailed = true;
            console.warn("[NotificationService] couldn't read notifications.json, not saving until fixed:", error);
        }
    }

    // Loaded entries carry no live id (0 never matches one); savedId only re-links a notification carried over a reload; the old one-message-per-app shape becomes a single message
    function _loadEntry(e) {
        if (!e || typeof e.appName !== "string") throw new Error("no appName");
        let hasDefault = root._resolveHasDefault(e.appName);
        let src = Array.isArray(e.messages) && e.messages.length > 0 ? e.messages : [e];
        let messages = src.map(m => ({
            "summary":    String(m.summary ?? ""),
            "body":       String(m.body ?? ""),
            "icon":       String(m.icon ?? ""),
            "image":      String(m.image ?? ""),
            "filePath":   root._cleanPath(m.filePath),
            "notifId":    0,
            "savedId":    Number(m.id ?? 0),
            "time":       Number(m.time ?? 0),
            "hasDefault": hasDefault
        }));
        let top = messages[0];
        // An app rule's icon wins over the saved one: a group made before its rule existed keeps a stale icon otherwise
        let ruleIcon = root._rule(e.appName, "")?.icon ?? "";
        return {
            "appName":    e.appName,
            "summary":    top.summary,
            "body":       top.body,
            "icon":       ruleIcon !== "" ? ruleIcon : String(e.icon ?? top.icon),
            "image":      top.image,
            "filePath":   top.filePath,
            "notifId":    0,
            "count":      messages.length,
            "time":       top.time,
            "hasDefault": hasDefault,
            "messages":   messages
        };
    }

    // Debounced save — batches rapid writes into one disk operation
    Timer {
        id:       saveDebounce
        interval: 500
        repeat:   false
        onTriggered: if (!root._loadFailed) root._saveHistory()
    }

    function _saveHistory() {
        let entries = [];
        for (let i = 0; i < historyList.count; i++) {
            let item = historyList.get(i);
            let messages = [];
            for (let j = 0; j < item.messages.count; j++) {
                let m = item.messages.get(j);
                messages.push({ "id": m.notifId || m.savedId, "summary": m.summary, "body": m.body, "icon": m.icon, "image": m.image,
                                "filePath": m.filePath, "time": m.time });
            }
            entries.push({ "appName": item.appName, "icon": item.icon, "messages": messages });
        }
        historyFile.setText(JSON.stringify(entries, null, 2));
    }

    // --- TIMER COMPONENT ---
    Component {
        id: timerComponent
        Timer {
            property string appName: ""
            onTriggered: root._popupTimeout(appName)
        }
    }

    // --- ICON RESOLVER ---
    function _resolveIcon(n, rule) {
        let rawAppIcon = (n.appIcon && typeof n.appIcon === "string") ? n.appIcon : "";
        let rawAppName = n.appName ? String(n.appName).toLowerCase() : "";

        if (rule?.icon !== undefined && rule.icon !== "")
            return rule.icon;

        if (rawAppIcon.startsWith("image://quickshell") || rawAppIcon === "") {
            if (rawAppName === "tailscale" || rawAppName === "tailscale-drop")
                return Assets.tailscaleIcon;
            if (rawAppName !== "" && rawAppName !== "notify-send")
                return rawAppName;
            return "";
        }

        return rawAppIcon;
    }

    // --- IMAGE RESOLVER ---
    function _resolveImage(n) {
        let previewImage = "";

        // 1. D-Bus image field
        if (n.image
                && typeof n.image === "string"
                && n.image !== ""
                && !n.image.startsWith("image://qsimage")
                && (n.image.startsWith("/") || n.image.startsWith("file://"))
                && n.image.match(/\.(jpg|jpeg|png|gif|webp|svg|ppm)$/i)
                && (Paths.home === "" || n.image.startsWith(Paths.home) || n.image.startsWith("file://" + Paths.home))) {
            previewImage = n.image;
        }

        // 2. Local path in body text (e.g. Satty: 'Saved to "/home/..."'); must start a word so URLs never match
        if (previewImage === "") {
            let bodyStr = String(n.body);
            let match   = bodyStr.match(/"(\/[^"]+\.(?:jpg|jpeg|png|gif|webp|svg|ppm))"/i)
                       || bodyStr.match(/(?:^|\s)(\/[^\s"]+\.(?:jpg|jpeg|png|gif|webp|svg|ppm))/i);
            if (match && (Paths.home === "" || match[1].startsWith(Paths.home + "/")))
                previewImage = match[1];
        }

        // 3. image-path hint
        if (previewImage === "" && n.hints) {
            let hintPath = n.hints["image-path"] || n.hints["image_path"];
            if (hintPath && typeof hintPath === "string") {
                hintPath = hintPath.replace(/\s+\(\d+\s+bytes\)\s*$/, "");
                if (!hintPath.startsWith("image://qsimage")
                        && (hintPath.startsWith("/") || hintPath.startsWith("file://"))
                        && (Paths.home === "" || hintPath.startsWith(Paths.home) || hintPath.startsWith("file://" + Paths.home))) {
                    previewImage = hintPath;
                }
            }
        }

        // 4. Encode spaces in file paths for QQuickImage
        if (previewImage !== "")
            previewImage = previewImage.replace(/ /g, "%20");

        return previewImage;
    }

    // --- RULES ---
    // One matcher for every use: the app name or the desktop-entry hint, never the summary (a browser
    // notification that mentions "discord" isn't Discord).
    function _rule(appName, desktopEntry) {
        let app   = String(appName ?? "").toLowerCase();
        let entry = String(desktopEntry ?? "").toLowerCase();
        for (let r = 0; r < root.appRules.length; r++) {
            let m = root.appRules[r].match.toLowerCase();
            if (app.includes(m) || (entry !== "" && entry.includes(m))) return root.appRules[r];
        }
        return null;
    }

    function _ruleFor(n) {
        return root._rule(n.appName, n.desktopEntry);
    }

    function _resolveHasDefault(appName) {
        return !!root._rule(appName, "")?.action;
    }

    function _defaultAction(n) {
        let actions = n.actions || [];
        for (let i = 0; i < actions.length; i++)
            if (actions[i].identifier === "default") return actions[i];
        return null;
    }

    // Display fields for a live notification
    function _fieldsFor(n) {
        let rule = root._ruleFor(n);
        return {
            "summary":    String(n.summary),
            "body":       String(n.body),
            "icon":       root._resolveIcon(n, rule),
            "image":      root._resolveImage(n),
            "hasDefault": root._defaultAction(n) !== null || !!rule?.action,
            "urgency":    Number(n.urgency),
            "filePath":   root._filePath(n)
        };
    }

    // A file the notification is about, for the copy/open icons; "" otherwise. Taildrop sends a received file as
    // x-taildrop-path, our own scripts a saved one as x-quickshell-file (scripts/capture.sh).
    function _filePath(n) {
        let p = n.hints?.["x-taildrop-path"] ?? n.hints?.["x-quickshell-file"];
        return typeof p === "string" && p.startsWith("/") ? root._cleanPath(p) : "";
    }

    // Drops the " (1958012 bytes)" tailscale appends to a received file's path (older script versions passed it on).
    function _cleanPath(p) {
        return String(p ?? "").replace(/\s+\(\d+\s+bytes\)\s*$/, "");
    }

    // --- SERVER ---
    NotificationServer {
        id: server

        imageSupported:       false
        actionIconsSupported: false
        actionsSupported:     true

        onNotification: n => {
            n.tracked = true;
            let id = Number(n.id);

            // Carried over from before a Quickshell reload: track it again silently and re-link its history entry
            if (n.lastGeneration) {
                root._live[id] = { "n": n, "ruleAction": root._ruleFor(n)?.action ?? "" };
                root._watch(id, n);
                root._relink(id, String(n.summary));
                return;
            }

            // Replacement of a live notification: refresh in place, never count it as new
            let existing = root._live[id];
            if (existing) {
                if (existing.n !== n) {
                    existing.n = n;
                    root._watch(id, n);
                }
                root._refresh(id);
                return;
            }

            let rule = root._ruleFor(n);
            root._live[id] = { "n": n, "ruleAction": rule?.action ?? "" };
            root._watch(id, n);

            let f        = root._fieldsFor(n);
            let appName  = n.appName ? String(n.appName).charAt(0).toUpperCase() + String(n.appName).slice(1) : "Unknown";
            let critical = n.urgency === NotificationUrgency.Critical;
            let ms       = critical ? 0 : (n.expireTimeout > 0 ? n.expireTimeout : (n.expireTimeout === 0 ? 0 : root.defaultTimeout));

            if (!(n.transient || n.hints?.["transient"] || rule?.transient)) {
                root._addToHistory(appName, {
                    "summary":    f.summary,
                    "body":       f.body,
                    "icon":       f.icon,
                    "image":      f.image,
                    "filePath":   f.filePath,
                    "notifId":    id,
                    "savedId":    0,
                    "time":       Date.now(),
                    "hasDefault": f.hasDefault
                });
            }

            if (root.dnd && !critical) return;
            root._showPopup(Object.assign({ "appName": appName, "notifId": id }, f), ms);
        }
    }

    // Follow in-place updates and closes for one live notification
    function _watch(id, n) {
        let refresh = () => root._refresh(id);
        n.summaryChanged.connect(refresh);
        n.bodyChanged.connect(refresh);
        n.appIconChanged.connect(refresh);
        n.imageChanged.connect(refresh);
        n.closed.connect(reason => {
            if (root._live[id]?.n !== n) return;
            delete root._live[id];
            root.removeFromPopup(id);
        });
    }

    // Ids restart after a full restart, so the summary has to match too.
    function _relink(id, summary) {
        for (let i = 0; i < historyList.count; i++) {
            let row = historyList.get(i);
            for (let j = 0; j < row.messages.count; j++) {
                let m = row.messages.get(j);
                if (m.savedId !== id || m.summary !== summary) continue;
                row.messages.setProperty(j, "notifId", id);
                if (j === 0) historyList.setProperty(i, "notifId", id);
                return;
            }
        }
    }

    function _refresh(id) {
        let rec = root._live[id];
        if (!rec) return;
        let f = root._fieldsFor(rec.n);
        for (let i = 0; i < popupList.count; i++) {
            if (popupList.get(i).notifId === id) {
                for (let k in f) popupList.setProperty(i, k, f[k]);
                break;
            }
        }
        for (let i = 0; i < historyList.count; i++) {
            let row = historyList.get(i);
            for (let j = 0; j < row.messages.count; j++) {
                if (row.messages.get(j).notifId !== id) continue;
                for (let k of ["summary", "body", "image", "hasDefault", "filePath"]) {
                    row.messages.setProperty(j, k, f[k]);
                    if (j === 0) historyList.setProperty(i, k, f[k]);
                }
                saveDebounce.restart();
                return;
            }
        }
    }

    // --- POPUPS ---
    // Shows or merges the popup for data.appName; ms <= 0 keeps it until dismissed
    function _showPopup(data, ms) {
        if (root.centerVisible) return;
        let appName = data.appName;
        let found = false;
        for (let i = 0; i < popupList.count; i++) {
            let item = popupList.get(i);
            if (item.appName === appName) {
                for (let k in data) popupList.setProperty(i, k, data[k]);
                popupList.setProperty(i, "count", item.count + 1);
                found = true;
                break;
            }
        }
        if (!found) {
            // At most popupsMax stack; the oldest makes room.
            while (popupList.count >= root.popupsMax) {
                root._stopPopupTimer(popupList.get(0).appName);
                popupList.remove(0);
            }
            popupList.append(Object.assign({ "count": 1 }, data));
        }

        root._stopPopupTimer(appName);
        if (ms > 0) {
            let t = timerComponent.createObject(root, { "appName": appName, "interval": ms });
            root._popupTimers[appName] = { "timer": t, "remaining": ms, "startedAt": Date.now() };
            t.start();
        }
    }

    function _stopPopupTimer(appName) {
        let entry = root._popupTimers[appName];
        if (!entry) return;
        entry.timer.stop();
        entry.timer.destroy();
        delete root._popupTimers[appName];
    }

    // Timeout only hides the popup; the notification stays live in the center
    function _popupTimeout(appName) {
        root._stopPopupTimer(appName);
        for (let i = 0; i < popupList.count; i++) {
            if (popupList.get(i).appName === appName) {
                popupList.remove(i);
                return;
            }
        }
    }

    function removeFromPopup(id) {
        for (let i = 0; i < popupList.count; i++) {
            if (popupList.get(i).notifId === id) {
                root._stopPopupTimer(popupList.get(i).appName);
                popupList.remove(i);
                return;
            }
        }
    }

    // --- HOVER PAUSE/RESUME ---
    function pauseTimer(appName) {
        let entry = root._popupTimers[appName];
        if (entry && entry.timer.running) {
            entry.remaining -= Date.now() - entry.startedAt;
            entry.timer.stop();
        }
    }

    function resumeTimer(appName) {
        let entry = root._popupTimers[appName];
        if (entry && !entry.timer.running) {
            entry.timer.interval = Math.max(root.minRemaining, entry.remaining);
            entry.startedAt = Date.now();
            entry.timer.start();
        }
    }

    // --- ACTION INVOCATION ---
    function invokeDefault(id, optAppName) {
        let internal = root._internalActions[id];
        if (internal) {
            internal();
            root.removeFromPopup(id);
            return;
        }
        let rec = root._live[id];
        if (rec) {
            if (rec.ruleAction) HyprlandService.dispatch(rec.ruleAction);
            let action = root._defaultAction(rec.n);
            if (action) action.invoke();
            if (rec.n.resident) root.removeFromPopup(id);
            else root.dismiss(id);
            return;
        }

        // Not live (closed, or from before a restart): fall back to the app rule
        let rule = optAppName ? root._rule(optAppName, "") : null;
        if (rule?.action) HyprlandService.dispatch(rule.action);
        root.removeFromPopup(id);
    }

    function dismiss(id) {
        root.removeFromPopup(id);
        let rec = root._live[id];
        if (rec) rec.n.dismiss();
    }

    function _dismissLive(ids) {
        for (let i = 0; i < ids.length; i++) {
            let rec = root._live[ids[i]];
            if (rec) rec.n.dismiss();
        }
    }

    // --- HISTORY ---
    function _addToHistory(appName, msg) {
        let hasDefault = msg.hasDefault || root._resolveHasDefault(appName);
        for (let i = 0; i < historyList.count; i++) {
            let row = historyList.get(i);
            if (row.appName !== appName) continue;
            row.messages.insert(0, msg);
            let dropped = [];
            while (row.messages.count > root.messagesMax) {
                dropped.push(row.messages.get(row.messages.count - 1).notifId);
                row.messages.remove(row.messages.count - 1);
            }
            // The group takes its newest message's icon, so it follows an app's (or a rule's) change of icon.
            historyList.set(i, Object.assign(msg.icon !== "" ? { "icon": msg.icon } : {}, {
                "summary":    msg.summary,
                "body":       msg.body,
                "image":      msg.image,
                "filePath":   msg.filePath,
                "notifId":    msg.notifId,
                "count":      row.messages.count,
                "time":       msg.time,
                "hasDefault": hasDefault
            }));
            if (i > 0) historyList.move(i, 0, 1);
            root._dismissLive(dropped);
            root._recountUnread();
            saveDebounce.restart();
            return;
        }
        if (historyList.count >= root.historyMax) {
            root._dismissLive(root._rowIds(historyList.count - 1));
            historyList.remove(historyList.count - 1);
        }
        historyList.insert(0, {
            "appName":    appName,
            "summary":    msg.summary,
            "body":       msg.body,
            "icon":       msg.icon,
            "image":      msg.image,
            "filePath":   msg.filePath,
            "notifId":    msg.notifId,
            "count":      1,
            "time":       msg.time,
            "hasDefault": hasDefault,
            "messages":   [msg]
        });
        root._recountUnread();
        saveDebounce.restart();
    }

    function _rowIds(index) {
        let ids = [];
        let messages = historyList.get(index).messages;
        for (let j = 0; j < messages.count; j++) ids.push(messages.get(j).notifId);
        return ids;
    }

    function clearHistory() {
        root._dismissLive(Object.keys(root._live).map(Number));
        historyList.clear();
        root._recountUnread();
        saveDebounce.restart();
    }

    function dismissHistory(appName) {
        for (let i = 0; i < historyList.count; i++) {
            if (historyList.get(i).appName === appName) {
                root._dismissLive(root._rowIds(i));
                historyList.remove(i);
                root._recountUnread();
                saveDebounce.restart();
                return;
            }
        }
    }

    // Removes one message from an app's card; the card goes when its last message does
    function dismissMessage(appName, index) {
        for (let i = 0; i < historyList.count; i++) {
            let row = historyList.get(i);
            if (row.appName !== appName) continue;
            if (index < 0 || index >= row.messages.count) return;
            root._dismissLive([row.messages.get(index).notifId]);
            row.messages.remove(index);
            if (row.messages.count === 0) {
                historyList.remove(i);
            } else {
                let top = row.messages.get(0);
                historyList.set(i, {
                    "summary":    top.summary,
                    "body":       top.body,
                    "image":      top.image,
                    "filePath":   top.filePath,
                    "notifId":    top.notifId,
                    "count":      row.messages.count,
                    "time":       top.time,
                    "hasDefault": row.hasDefault
                });
            }
            root._recountUnread();
            saveDebounce.restart();
            return;
        }
    }

    // --- PUBLIC API ---
    // Quickshell's own notifications. Options:
    //   source:    who it's from ("VNC", "The Tower", "USB"...): its app name, so each source gets its own popup and card
    //   title, body, icon, image
    //   file:      a file it's about: the card gets the copy/open icons (as for Taildrop)
    //   timeout:   ms (default defaultTimeout; 0 keeps it until dismissed)
    //   transient: popup only, not saved to history
    //   onClick:   function run when the popup or its card is clicked (this session only)
    function notify(o) {
        let source  = o.source ?? "Quickshell";
        let timeout = o.timeout ?? root.defaultTimeout;
        let id      = --root._internalId;
        if (typeof o.onClick === "function") root._internalActions[id] = o.onClick;
        let data = {
            "summary":    String(o.title ?? source),
            "body":       String(o.body ?? ""),
            "icon":       String(o.icon ?? ""),
            "image":      String(o.image ?? ""),
            "filePath":   String(o.file ?? ""),
            "hasDefault": typeof o.onClick === "function",
            "urgency":    1
        };

        if (!root.dnd) root._showPopup(Object.assign({ "appName": source, "notifId": id }, data), timeout);
        if (!o.transient) root._addToHistory(source, {
            "summary":    data.summary,
            "body":       data.body,
            "icon":       data.icon,
            "image":      data.image,
            "filePath":   data.filePath,
            "notifId":    id,
            "savedId":    0,
            "time":       Date.now(),
            "hasDefault": data.hasDefault
        });
    }

    // --- FILE ACTIONS (Taildrop) ---
    // The path is always passed as an argument, never spliced into a shell string.
    function isImage(path) {
        return /\.(png|jpe?g|gif|webp|svg)$/i.test(path);
    }

    function openFolder(path) {
        Quickshell.execDetached(["xdg-open", path.slice(0, path.lastIndexOf("/")) || "/"]);
    }

    function openFile(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }

    // Click handlers for internal notifications, by their (negative) id.
    property var _internalActions: ({})
}
