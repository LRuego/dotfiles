// services/ui/ServiceNotices.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.core
import qs.services.network
import qs.services.system
import qs.services.tower

// Quickshell's own notifications about its services: the system and network services only emit what happened, and
// the wording, icons and timeouts live here, so nothing below services/ui imports it.
Singleton {
    id: root

    function _post(options) {
        NotificationService.notify(Object.assign({ transient: true }, options))
    }

    Connections {
        target: HyprlandService
        function onConfigReloaded() {
            root._post({ source: "Hyprland", title: "Configuration reloaded", icon: Assets.hyprland, timeout: 2500 })
        }
    }

    // --- USB ---
    Connections {
        target: UsbService
        function onDeviceConnected(d) {
            root._post({ source: "USB", title: "Hardware connected", body: `${d.name} (port ${d.key})`, icon: "dialog-information" })
        }
        function onDeviceDisconnected(d) {
            root._post({ source: "USB", title: "Hardware disconnected", body: `${d.name} (port ${d.key})`, icon: "dialog-warning" })
        }
        function onStorageConnected(d) {
            root._post({ source: "USB", title: "Storage connected", body: `${d.label} (${d.size})` + (d.port ? " · port " + d.port : ""),
                         icon: "drive-removable-media" })
        }
        function onStorageUnplugged(d) {
            root._post({ source: "USB", title: "Storage removed", body: `${d.label} (${d.size}) was unplugged without ejecting`,
                         icon: "dialog-warning" })
        }
        function onEjectStarted(label) {
            root._post({ source: "USB", title: "Ejecting", body: `Safely unmounting ${label}...`, icon: "dialog-information" })
        }
        // The result stays in history (not transient).
        function onEjectFinished(label, ok, error) {
            if (ok) NotificationService.notify({ source: "USB", title: "Safe to Remove", body: `${label} can now be unplugged.`, icon: "dialog-information" })
            else    NotificationService.notify({ source: "USB", title: `Couldn't eject ${label}`, body: error, icon: "dialog-error" })
        }
    }

    // --- VNC ---
    Connections {
        target: VncService
        function onAddressCopied(endpoint) {
            root._post({ source: "VNC", title: "Address copied", body: endpoint, icon: Assets.vnc, timeout: 1500 })
        }
        function onViewerConnected(who) {
            root._post({ source: "VNC", title: "Viewer connected", body: who, icon: Assets.vnc, timeout: 3000 })
        }
        function onViewerDisconnected() {
            root._post({ source: "VNC", title: "Viewer disconnected", icon: Assets.vnc, timeout: 2000 })
        }
        function onCommandFailed(command, error) {
            root._post({ source: "VNC", title: "Command failed", body: `${command}: ${error}`, icon: Assets.vnc, timeout: 4000 })
        }
        function onCaptureSaveFailed() {
            root._post({ source: "VNC", title: "Couldn't save the capture setting", icon: Assets.vnc, timeout: 4000 })
        }
    }

    // --- TAILSCALE ---
    Connections {
        target: TailscaleService
        // Stays in history: the link is still needed after the popup.
        function onLoginNeeded(url) {
            NotificationService.notify({ source: "Tailscale", title: "Login needed", body: "Click to open " + url,
                                         icon: Assets.tailscaleIcon, timeout: 15000, onClick: () => Qt.openUrlExternally(url) })
        }
        function onSwitchFailed(connecting, message) {
            root._post({ source: "Tailscale", title: connecting ? "Couldn't connect" : "Couldn't disconnect", body: message,
                         icon: Assets.tailscaleIcon, timeout: 5000 })
        }
        function onSwitchTimedOut() {
            root._post({ source: "Tailscale", title: "No answer", body: "tailscale didn't respond within 10 s",
                         icon: Assets.tailscaleIcon, timeout: 5000 })
        }
    }

    // --- UPDATES ---
    Connections {
        target: UpdateService
        function onJobReported(ok) {
            NotificationService.notify({ source: "Updates", icon: Assets.packageIcon,
                                         title: UpdateService.jobTitle + (ok ? ": done" : ": failed"),
                                         body: ok ? "" : UpdateService.jobLog.slice(-3).join("\n"),
                                         onClick: () => UpdateService.requestOpen() })
        }
    }

    // --- THE TOWER ---
    Connections {
        target: TowerService
        function onDaemonChanged(active) {
            root._post({ source: "The Tower", title: active ? "Service started" : "Service stopped", icon: Assets.theTower, timeout: 1500 })
        }
        function onSequenceFailed(fix, reason) {
            root._post({ source: "The Tower", title: (fix ? "Layout fix" : "Launch") + " failed", body: reason,
                         icon: Assets.theTower, timeout: 4000 })
        }
        function onSequenceDone(fix, workspace, warning) {
            root._post({ source: "The Tower", title: fix ? "Layout fixed" : `Ready on workspace ${workspace}`, body: warning,
                         icon: Assets.theTower, timeout: 2500 })
        }
        function onServiceToggleFailed(action, error) {
            root._post({ source: "The Tower", title: `Couldn't ${action} ${TowerService.serviceName}`, body: error,
                         icon: Assets.theTower, timeout: 4000 })
        }
    }
}
