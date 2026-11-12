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
    property bool dnd:            false

    // --- APP RULES ---
    // Add entries here to customize per-app notification behavior.
    // match:     matched against appName and summary (case-insensitive)
    // transient: if true, shows popup but never stores in history
    // icon:      overrides the resolved icon (use "" to keep default routing)
    // action:    Lua dispatcher expression run on click, before the app's own default action
    property var appRules: []

    Component.onCompleted: {
        appRules = [
            { match: "satty", transient: true, icon: "satty" },
            { match: "discord", icon: "discord", action: 'hl.dsp.workspace.toggle_special("Discord")' },
        ]
        mkdirProcess.running = true
    }

    // --- STATE ---
    property ListModel popupList:     ListModel {}
    property ListModel historyList:   ListModel {}
    property bool      centerVisible: false
    property int       unreadCount:   0
    property string    _homeDir:      Quickshell.env("HOME") || ""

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
        if (centerVisible) {
            unreadCount = 0;
            for (let key in root._popupTimers) root._stopPopupTimer(key);
            root.popupList.clear();
        }
    }

    // --- PERSISTENCE ---
    property string _historyPath: _homeDir + "/.local/share/quickshell/notifications.json"

    Process {
        id:      mkdirProcess
        command: ["mkdir", "-p", root._homeDir + "/.local/share/quickshell"]
        onExited: historyFile.reload()
    }

    FileView {
        id:   historyFile
        path: root._historyPath

        onLoaded: {
            try {
                let entries = JSON.parse(historyFile.text());
                root.historyList.clear();
                for (let i = 0; i < entries.length; i++)
                    root.historyList.append(root._loadEntry(entries[i]));
                root.unreadCount = root.historyList.count;
            } catch (e) {
                console.log("[NotificationService] Failed to parse history file:", e);
            }
        }

        onLoadFailed: (error) => {
            console.log("[NotificationService] History file not found, creating fresh.");
            historyFile.setText("[]");
        }
    }

    // Loaded entries carry no live id (0 never matches one); savedId only re-links a notification carried over a reload; the old one-message-per-app shape becomes a single message
    function _loadEntry(e) {
        let hasDefault = root._resolveHasDefault(e.appName);
        let src = Array.isArray(e.messages) && e.messages.length > 0 ? e.messages : [e];
        let messages = src.map(m => ({
            "summary":    String(m.summary ?? ""),
            "body":       String(m.body ?? ""),
            "icon":       String(m.icon ?? ""),
            "image":      String(m.image ?? ""),
            "notifId":    0,
            "savedId":    Number(m.id ?? 0),
            "time":       Number(m.time ?? 0),
            "hasDefault": hasDefault
        }));
        let top = messages[0];
        return {
            "appName":    String(e.appName),
            "summary":    top.summary,
            "body":       top.body,
            "icon":       String(e.icon ?? top.icon),
            "image":      top.image,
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
        onTriggered: root._saveHistory()
    }

    function _saveHistory() {
        let entries = [];
        for (let i = 0; i < historyList.count; i++) {
            let item = historyList.get(i);
            let messages = [];
            for (let j = 0; j < item.messages.count; j++) {
                let m = item.messages.get(j);
                messages.push({ "id": m.notifId || m.savedId, "summary": m.summary, "body": m.body, "icon": m.icon, "image": m.image, "time": m.time });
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
                && (root._homeDir === "" || n.image.startsWith(root._homeDir) || n.image.startsWith("file://" + root._homeDir))) {
            previewImage = n.image;
        }

        // 2. Local path in body text (e.g. Satty: 'Saved to "/home/..."'); must start a word so URLs never match
        if (previewImage === "") {
            let bodyStr = String(n.body);
            let match   = bodyStr.match(/"(\/[^"]+\.(?:jpg|jpeg|png|gif|webp|svg|ppm))"/i)
                       || bodyStr.match(/(?:^|\s)(\/[^\s"]+\.(?:jpg|jpeg|png|gif|webp|svg|ppm))/i);
            if (match && (root._homeDir === "" || match[1].startsWith(root._homeDir + "/")))
                previewImage = match[1];
        }

        // 3. image-path hint
        if (previewImage === "" && n.hints) {
            let hintPath = n.hints["image-path"] || n.hints["image_path"];
            if (hintPath && typeof hintPath === "string") {
                hintPath = hintPath.replace(/\s+\(\d+\s+bytes\)\s*$/, "");
                if (!hintPath.startsWith("image://qsimage")
                        && (hintPath.startsWith("/") || hintPath.startsWith("file://"))
                        && (root._homeDir === "" || hintPath.startsWith(root._homeDir) || hintPath.startsWith("file://" + root._homeDir))) {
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
    function _ruleFor(n) {
        let app = n.appName ? String(n.appName).toLowerCase() : "";
        let sum = n.summary ? String(n.summary).toLowerCase() : "";
        for (let r = 0; r < root.appRules.length; r++) {
            let m = root.appRules[r].match.toLowerCase();
            if (app.includes(m) || sum.includes(m)) return root.appRules[r];
        }
        return null;
    }

    function _resolveHasDefault(appName) {
        let rawApp = String(appName).toLowerCase();
        for (let r = 0; r < root.appRules.length; r++) {
            let rule = root.appRules[r];
            if (rule.action && rawApp.includes(rule.match.toLowerCase()))
                return true;
        }
        return false;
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
            "urgency":    Number(n.urgency)
        };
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
                for (let k of ["summary", "body", "image", "hasDefault"]) {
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
        if (!found) popupList.append(Object.assign({ "count": 1 }, data));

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
        if (optAppName) {
            let rawApp = optAppName.toLowerCase();
            for (let r = 0; r < root.appRules.length; r++) {
                let rule = root.appRules[r];
                if (rawApp.includes(rule.match.toLowerCase()) && rule.action) {
                    HyprlandService.dispatch(rule.action);
                    break;
                }
            }
        }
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
        root.unreadCount++;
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
            historyList.set(i, {
                "summary":    msg.summary,
                "body":       msg.body,
                "image":      msg.image,
                "notifId":    msg.notifId,
                "count":      row.messages.count,
                "time":       msg.time,
                "hasDefault": hasDefault
            });
            if (i > 0) historyList.move(i, 0, 1);
            root._dismissLive(dropped);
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
            "notifId":    msg.notifId,
            "count":      1,
            "time":       msg.time,
            "hasDefault": hasDefault,
            "messages":   [msg]
        });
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
        saveDebounce.restart();
    }

    function dismissHistory(appName) {
        for (let i = 0; i < historyList.count; i++) {
            if (historyList.get(i).appName === appName) {
                root._dismissLive(root._rowIds(i));
                historyList.remove(i);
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
                    "notifId":    top.notifId,
                    "count":      row.messages.count,
                    "time":       top.time,
                    "hasDefault": row.hasDefault
                });
            }
            saveDebounce.restart();
            return;
        }
    }

    // --- PUBLIC API ---
    // onClick: optional function run when the popup or its history card is clicked (this session only).
    function notify(summary, body, icon, timeout, image, isTransient, onClick) {
        timeout     = timeout     !== undefined ? timeout     : root.defaultTimeout;
        image       = image       !== undefined ? image       : "";
        isTransient = isTransient !== undefined ? isTransient : false;

        let id   = --root._internalId;
        if (typeof onClick === "function") root._internalActions[id] = onClick;
        let data = {
            "summary":    String(summary),
            "body":       String(body),
            "icon":       String(icon),
            "image":      String(image),
            "hasDefault": typeof onClick === "function",
            "urgency":    1
        };

        if (!root.dnd) root._showPopup(Object.assign({ "appName": "Quickshell", "notifId": id }, data), timeout);
        if (!isTransient) root._addToHistory("Quickshell", {
            "summary":    data.summary,
            "body":       data.body,
            "icon":       data.icon,
            "image":      data.image,
            "notifId":    id,
            "savedId":    0,
            "time":       Date.now(),
            "hasDefault": data.hasDefault
        });
    }

    // Click handlers for internal notifications, by their (negative) id.
    property var _internalActions: ({})
}
