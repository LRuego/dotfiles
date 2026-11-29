// core/Assets.qml
pragma Singleton
import QtQuick

QtObject {
    function _resolve(path) {
        return Qt.resolvedUrl("../assets/" + path);
    }

    // UI icons: Phosphor Icons (https://phosphoricons.com), MIT; built from assets/icons/icons.tsv by scripts/build_icons.py

    // --- UTIL ---
    readonly property string packageIcon:           _resolve("icons/package-fill.svg")

    // --- UI ELEMENTS ---
    readonly property string reload:                _resolve("icons/arrow-clockwise-fill.svg")
    readonly property string caretDown:             _resolve("icons/caret-down-fill.svg")
    readonly property string caretLeft:             _resolve("icons/caret-left-fill.svg")
    readonly property string panelLeft:             _resolve("icons/sidebar-simple-fill.svg")
    readonly property string play:                  _resolve("icons/play-fill.svg")
    readonly property string settings:              _resolve("icons/gear-fill.svg")
    readonly property string flask:                 _resolve("icons/flask-fill.svg")
    readonly property string close:                 _resolve("icons/x-bold.svg")
    readonly property string power:                 _resolve("icons/power-bold.svg")
    readonly property string camera:                _resolve("icons/camera-fill.svg")

    // --- LAUNCHER TABS ---
    readonly property string appsIcon:              _resolve("icons/squares-four-fill.svg")
    readonly property string terminalIcon:          _resolve("icons/terminal-window-fill.svg")
    readonly property string folderIcon:            _resolve("icons/folder-simple-fill.svg")
    readonly property string calculatorIcon:        _resolve("icons/calculator-fill.svg")
    readonly property string globeIcon:             _resolve("icons/globe-regular.svg")
    readonly property string eyeSlashIcon:          _resolve("icons/eye-slash-fill.svg")
    readonly property string bangIcon:              _resolve("icons/exclamation-mark-fill.svg")

    // --- CLIPBOARD TABS ---
    readonly property string textIcon:              _resolve("icons/text-aa-fill.svg")
    readonly property string imageIcon:             _resolve("icons/image-fill.svg")
    readonly property string pinIcon:               _resolve("icons/push-pin-fill.svg")

    // --- LOGOS / CUSTOM ---
    readonly property string quickshell:            _resolve("app/quickshell.svg")
    readonly property string hyprland:              _resolve("app/hyprland.svg")
    readonly property string steam:                 _resolve("app/steam.svg")
    readonly property string towerEmblem:           _resolve("app/tower-emblem.svg")
    readonly property string towerEmblemRainbow:    _resolve("app/tower-emblem-rainbow.svg")
    readonly property string towerApp:              _resolve("app/tower-app.png")
    readonly property string waydroid:              _resolve("app/waydroid.svg")
    readonly property string rendApp:               _resolve("app/rendapp.png")
    readonly property string helium:                _resolve("app/helium.png")
    readonly property string towerAutoRestart:      _resolve("icons/tower/auto-restart.svg")
    readonly property string towerGem:              _resolve("icons/tower/gem.svg")
    // The game's own gem (copied from towersuite's towerlink/assets/currencies/gem.png): the dock draws it like the phone does
    readonly property string towerGemGame:          _resolve("icons/tower/gem-game.png")
    // The neon rainbow Tower (its own glow, transparent background): the dock's emblem (DockHero)
    readonly property string towerNeonRainbow:      _resolve("icons/tower/tower-neon-rainbow.png")
    readonly property string towerFlask:            _resolve("icons/tower/flask.svg")
    // The capture overlay's notification icons (NotificationService's rules, CaptureService, RecordService): a tile in
    // each mode's color with viewfinder corners, like the HUD badge
    readonly property string captureScreenshot:     _resolve("icons/capture/screenshot.svg")
    readonly property string captureText:           _resolve("icons/capture/text.svg")
    readonly property string captureColor:          _resolve("icons/capture/color.svg")
    readonly property string captureRecord:         _resolve("icons/capture/record.svg")
    readonly property string tailscaleIcon:         _resolve("app/tailscale-icon.svg")
    readonly property string tailscaleOn:           _resolve("app/tailscale-on.svg")
    readonly property string tailscaleOff:          _resolve("app/tailscale-off.svg")
    readonly property string vnc:                   _resolve("icons/monitor-arrow-up-fill.svg")
    readonly property string disconnect:            _resolve("icons/x-circle-fill.svg")

    // --- DEVICES ---
    readonly property string desktop:               _resolve("icons/devices/desktop-fill.svg")
    readonly property string server:                _resolve("icons/devices/hard-drives-fill.svg")
    readonly property string smartphone:            _resolve("icons/devices/device-mobile-fill.svg")
    readonly property string mouse:                 _resolve("icons/devices/mouse-fill.svg")
    readonly property string keyboard:              _resolve("icons/devices/keyboard-fill.svg")
    readonly property string gamepad:               _resolve("icons/devices/game-controller-fill.svg")
    readonly property string speaker:               _resolve("icons/devices/speaker-hifi-fill.svg")
    readonly property string headphones:            _resolve("icons/devices/headphones-fill.svg")
    readonly property string hardDrive:             _resolve("icons/devices/hard-drives-fill.svg")
    readonly property string eject:                 _resolve("icons/devices/eject-fill.svg")

    // --- DATE & TIME ---
    readonly property string clock:                 _resolve("icons/clock-fill.svg")
    readonly property string calendar:              _resolve("icons/calendar-dots-fill.svg")

    // --- AUDIO ---
    readonly property string volume:                _resolve("icons/speaker-none-fill.svg")
    readonly property string volumeMute:            _resolve("icons/speaker-slash-fill.svg")
    readonly property string volumeLow:             _resolve("icons/speaker-low-fill.svg")
    readonly property string volumeHigh:            _resolve("icons/speaker-high-fill.svg")
    readonly property string microphone:            _resolve("icons/microphone-fill.svg")
    readonly property string microphoneMute:        _resolve("icons/microphone-slash-fill.svg")

    // --- CONNECTIVITY ---
    readonly property string bluetooth:             _resolve("icons/bluetooth-regular.svg")
    readonly property string bluetoothConnected:    _resolve("icons/bluetooth-connected-regular.svg")
    readonly property string bluetoothOff:          _resolve("icons/bluetooth-slash-regular.svg")
    readonly property string networkOff:            _resolve("icons/plugs-fill.svg")
    readonly property string networkWired:          _resolve("icons/network-fill.svg")
    readonly property string networkWiFiHigh:       _resolve("icons/wifi-high-regular.svg")
    readonly property string networkWiFiMed:        _resolve("icons/wifi-medium-regular.svg")
    readonly property string networkWiFiLow:        _resolve("icons/wifi-low-regular.svg")
    readonly property string usb:                   _resolve("icons/devices/usb-fill.svg")

    // --- SYSTEM RESOURCES ---
    readonly property string cpu:                   _resolve("icons/devices/cpu-fill.svg")
    readonly property string ram:                   _resolve("icons/devices/memory-fill.svg")
    readonly property string gpu:                   _resolve("icons/devices/graphics-card-fill.svg")

    // --- NOTIFICATIONS ---
    readonly property string bell:                  _resolve("icons/bell-fill.svg")
    readonly property string notificationFallback:  _resolve("icons/bell-ringing-fill.svg")
}
