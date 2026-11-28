// core/DockTheme.qml
pragma Singleton
import QtQuick

// The Tower dock's own theme, separate from the desktop's (Theme, ThemeState: Tokyo Night): Project Rend's "Dark", the
// theme of Rend beside the game, so the dock, its frame and its menu match Rend. Every tower component reads its colors
// and fonts from here. Source: Rend's app.asar, dist-services/types/theme.js, DEFAULT_THEMES.dark; re-check there if
// Rend restyles. Rend's --radius is .5rem (8 px).
QtObject {
    // --- FONTS ---
    readonly property string font:     "Inter"                   // Rend's text font
    readonly property string fontMono: "JetBrainsMono Nerd Font" // numbers, times, log columns
    readonly property string fontIcons: "FiraMono Nerd Font"     // Nerd Font glyphs on the dock's buttons

    // --- REND TOKENS ---
    readonly property color background:      "#000000"
    readonly property color card:            "#0c0d10"
    readonly property color popover:         "#16171c"
    readonly property color foreground:      "#fafafa"
    readonly property color mutedForeground: "#a1a1aa"
    readonly property color border:          "#202128"
    readonly property color accent:          "#2c2d35" // hover/pressed surfaces
    readonly property color primary:         "#6e18ff"
    readonly property color primaryLight:    "#645bfc"
    readonly property color ring:            "#7c3aed"
    readonly property color success:         "#1ee2a5"
    readonly property color destructive:     "#ef4444"
    readonly property color highlight:       "#f97316"
    readonly property color modules:         "#f5cd0b" // module shard amber

    // --- WHAT THE DOCK USES THEM FOR ---
    readonly property color dim:     Qt.rgba(0.631, 0.631, 0.667, 0.5) // mutedForeground at half: things switched off
    readonly property color live:    success
    readonly property color run:     success      // Auto-Run
    readonly property color gem:     "#d946ef"    // Auto-Gem: hot pink (towerlink's), not a Rend token
    readonly property color warning: modules      // waiting, stale, recovering; a lab slot's speed (4×)
    readonly property color lab:     success      // lab progress (rings, bars), as Rend's Current Labs
    readonly property color error:   destructive
}
