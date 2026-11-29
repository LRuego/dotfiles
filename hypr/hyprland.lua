
--    ██╗  ██╗██╗   ██╗██████╗ ██████╗ ██╗      █████╗ ███╗   ██╗██████╗
--    ██║  ██║╚██╗ ██╔╝██╔══██╗██╔══██╗██║     ██╔══██╗████╗  ██║██╔══██╗
--    ███████║ ╚████╔╝ ██████╔╝██████╔╝██║     ███████║██╔██╗ ██║██║  ██║
--    ██╔══██║  ╚██╔╝  ██╔═══╝ ██╔══██╗██║     ██╔══██║██║╚██╗██║██║  ██║
--    ██║  ██║   ██║   ██║     ██║  ██║███████╗██║  ██║██║ ╚████║██████╔╝
--    ╚═╝  ╚═╝   ╚═╝   ╚═╝     ╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚═╝  ╚═══╝╚═════╝
-- By: LRuego
-- --------------------------------------------------------------------------

-- Refer to the wiki for more information.
-- https://wiki.hypr.land/Configuring/Start/

-- hyprsplit (Lua library, replaces the old hyprpm plugin)
local hs = require("hyprsplit")
_G.hs = hs -- reachable from IPC dispatches (quickshell)


------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
hl.monitor({ output = "DP-2",     mode = "1920x1080", position = "0x0",    scale = 1 })
hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1920x0", scale = 1 })


---------------------
---- MY PROGRAMS ----
---------------------

local terminal          = "ghostty"
local fileManager       = "ghostty --confirm-close-surface=false -e yazi"
local backupFileManager = "nemo"


-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/Configuring/Basics/Autostart/
hl.on("hyprland.start", function()
    hl.exec_cmd("discord")
    -- hl.exec_cmd("hyprsunset")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("quickshell")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
    hl.exec_cmd("wl-paste --type text/plain --watch cliphist store") -- Plain text only: "text" also grabs browsers' UTF-16 text/x-moz-url
    hl.exec_cmd("wl-paste --type image --watch cliphist store") -- Stores only image data
end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("LANG", "en_US.UTF-8")
hl.env("QT_QPA_PLATFORM", "wayland")


-----------------------
----- PERMISSIONS -----
-----------------------

-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Permissions/
-- Please note permission changes here require a Hyprland restart and are not applied on-the-fly
-- for security reasons
hl.config({
    ecosystem = {
        no_update_news      = false,
        no_donation_nag     = false,
        enforce_permissions = false,
    },
})


-----------------------
---- LOOK AND FEEL ----
-----------------------

local accentGradient = { colors = { "rgba(7aa2f7ee)", "rgba(c0caf5ee)" }, angle = 45 }
local inactiveBorder = "rgba(595959aa)"
local gaps_out       = { top = 15, right = 20, bottom = 20, left = 20 } -- the Tower dock's room adds to one side (below)

-- Refer to https://wiki.hypr.land/Configuring/Basics/Variables/
hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = gaps_out,

        border_size = 2,

        col = {
            active_border         = accentGradient,
            inactive_border       = inactiveBorder,
            nogroup_border_active = accentGradient,
            nogroup_border        = inactiveBorder,
        },

        resize_on_border = false,

        -- Please see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 4,
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        dim_special = 0,

        shadow = {
            enabled      = true,
            range        = 1,
            render_power = 3,
            color        = "rgba(1a1a1aee)",
        },

        blur = {
            enabled  = true,
            size     = 3,
            passes   = 1,
            vibrancy = 0.1696,
        },
    },

    group = {
        drag_into_group = 1,

        col = {
            border_active          = accentGradient,
            border_inactive        = inactiveBorder,
            border_locked_active   = accentGradient,
            border_locked_inactive = inactiveBorder,
        },

        groupbar = {
            render_titles = true,
            font_size     = 10,
            height        = 12,
            text_color    = "rgba(c0caf5ee)",
            gaps_out      = 1,

            col = {
                active          = "rgba(7aa2f7ff)",
                inactive        = "rgba(24283b88)",
                locked_active   = "rgba(7aa2f7ff)",
                locked_inactive = "rgba(24283b88)",
            },
        },
    },

    animations = {
        enabled = true,
    },
})

-- Curves and animations, see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1} } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1} } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}    } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1} } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}  } })

hl.animation({ leaf = "global",           enabled = true, speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",           enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",          enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn",     enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut",    enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3,    bezier = "easeOutQuint", style = "slidevert" })
hl.animation({ leaf = "zoomFactor",       enabled = true, speed = 7,    bezier = "quick" })


---------------------
---- LAYER RULES ----
---------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/#layer-rules
hl.layer_rule({ match = { namespace = "^selection$" }, no_anim = true })

-- Capture overlay (SUPER+SHIFT+S/A/P/R, components/capture/): the frozen screen has to appear and go at once, and the
-- recording pill fades itself in
hl.layer_rule({ name = "quickshell-capture", match = { namespace = "^quickshell-capture(-rec)?$" }, no_anim = true })

-- Quickshell blur
hl.layer_rule({
    name         = "notifications-center-blur",
    match        = { namespace = "notifications-center" },
    blur         = true,
    ignore_alpha = 0.5,
})

-- Launcher (SUPER+SPACE): QML runs its own open animation
hl.layer_rule({
    name         = "quickshell-launcher-blur",
    match        = { namespace = "^quickshell-launcher$" },
    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

-- Clipboard (SUPER+V) and emoji (SUPER+.) pickers: same look as the launcher
hl.layer_rule({
    name         = "quickshell-pickers-blur",
    match        = { namespace = "^quickshell-(clipboard|emoji)$" },
    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

-- The Tower dock's menu: a frosted black panel over the game (DockMenuOverlay.qml); QML fades it in
hl.layer_rule({
    name         = "quickshell-tower-menu-blur",
    match        = { namespace = "^quickshell-tower-menu$" },
    blur         = true,
    ignore_alpha = 0.3,
    no_anim      = true,
})

-- Context menus (popups of the bar and of bar menus) are translucent like the notification center
hl.layer_rule({
    name         = "quickshell-popups-blur",
    match        = { namespace = "^quickshell(-menu)?$" },
    blur_popups  = true,
    ignore_alpha = 0.5, -- popups take the cutoff from this rule; keeps the blur inside the rounded corners
})


----------------------
---- WINDOW RULES ----
----------------------

-- See https://wiki.hypr.land/Configuring/Basics/Window-Rules/

-- Floating / Dialogs
hl.window_rule({
    name   = "hyprpolkit-dialog",
    match  = { class = "^hyprpolkitagent$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({
    name   = "system-dialog",
    match  = { title = "^(All Files|Open File|Select a File|Choose wallpaper|Open Folder|Save As|Save File|Library|File Upload).*$" },
    center = true,
    float  = true,
    group  = "deny",
})

hl.window_rule({
    name   = "save-open-dialog",
    match  = { title = "^.*wants to (save|open)$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({
    name   = "termfilechooser",
    match  = { title = "^termfilechooser$" },
    float  = true,
    center = true,
    size   = { 1100, 650 },
    group  = "deny",
})

hl.window_rule({
    name   = "xdg-desktop-portal-dialog",
    match  = { class = "^xdg-desktop-portal-gtk$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({
    name   = "browser-related-dialog",
    match  = { title = "^Untitled - Helium$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({
    name  = "misc-floats",
    match = { title = "^.*(Welcome|Shell conflicts).*$" },
    float = true,
    group = "deny",
})

hl.window_rule({
    name   = "feh",
    match  = { class = "^feh$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({ name = "openrgb",          match = { class = "^org.openrgb.OpenRGB$" }, float = true })

-- The image editor's windows (Quickshell, components/editor/EditorWindow.qml): floating, the size of a lone tile
-- (lone_tile_windows, below)
hl.window_rule({
    name   = "editor",
    match  = { class = "^org\\.quickshell$", title = "^Editor — .*$" }, -- the whole title must match
    float  = true,
})

-- Albion
hl.window_rule({
    name           = "albion-online",
    match          = { class = "^Albion-Online$" },
    fullscreen     = true,
    suppress_event = "fullscreen",
    group          = "deny",
})

-- Bitwarden (extension)
hl.window_rule({
    name              = "bitwarden",
    match             = { class = "^chrome-nngceckbapebfimnlniiiahkandclblb.*$" },
    float             = true,
    group             = "deny",
    keep_aspect_ratio = true,
    move              = { "monitor_w*0.79", "monitor_h*0.11" },
    size              = { 400, 600 },
})

-- Discord
hl.window_rule({
    name      = "discord",
    match     = { class = "^discord$" },
    workspace = "special:Discord silent",
})

-- Helium DevTools
hl.window_rule({
    name   = "helium-devtools",
    match  = { class = "^helium$", title = "^DevTools$" },
    float  = true,
    center = true,
    group  = "deny",
})

-- LibrePods
hl.window_rule({
    name  = "librepods",
    match = { title = "^LibrePods$" },
    float = true,
})

-- Lutris
hl.window_rule({
    name   = "lutris",
    match  = { class = "^net.lutris.Lutris$" },
    pseudo = true,
    size   = { 1200, 700 },
})

-- Nemo
hl.window_rule({
    name   = "nemo-dialogs",
    match  = { class = "^nemo$", title = "^.*(Properties|Preferences)$" },
    float  = true,
    center = true,
})

-- Floating terminal: launch anything as `ghostty --title=term-float -e <cmd>`
hl.window_rule({
    name   = "term-float",
    match  = { initial_title = "^term-float$" },
    float  = true,
    center = true,
    size   = { "monitor_w*0.75", "monitor_h*0.75" },
})

-- PavuControl (Volume Control)
hl.window_rule({
    name  = "pavucontrol",
    match = { class = "^(pavucontrol|org.pulseaudio.pavucontrol)$" },
    float = true,
    size  = { 600, 300 },
    move  = { "monitor_w*0.68", "monitor_h*0.026" },
    pin   = true,
})

-- Picture in Picture (PiP)
hl.window_rule({
    name              = "pip",
    match             = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float             = true,
    keep_aspect_ratio = true,
    move              = { "monitor_w*0.74", "monitor_h*0.73" },
    size              = { "monitor_w*0.25", "monitor_h*0.25" },
    pin               = true,
    group             = "deny",
    no_initial_focus  = true,
})

-- Steam

hl.window_rule({
    name   = "steam-default",
    match  = { class = "^[Ss]team$" },
    float  = true,
    center = true,
    group  = "deny",
})

hl.window_rule({
    name  = "steam-main",
    match = { class = "^[Ss]team$", title = "^Steam$", initial_title = "^Steam$" },
    float = false,
    group = "unset",
})

hl.window_rule({
    name  = "steam-friends",
    match = { class = "^[Ss]team$", title = "^Friends List$" },
    float = false,
    group = "deny",
})

-- Timeshift
hl.window_rule({
    name   = "timeshift",
    match  = { class = "^timeshift-gtk$" },
    float  = true,
    center = true,
})

-- Waydroid: full UI "Waydroid" and app windows "waydroid.<package>", opened on workspace 5 without switching to it.
-- Floating: Quickshell places it at the game's size beside the tiles (tower_layout below), so tiling never resizes it.
hl.window_rule({
    name           = "waydroid",
    match          = { class = "^[Ww]aydroid(\\..*)?$" },
    workspace      = "5 silent",
    float          = true,
    group          = "deny",
    suppress_event = "maximize",
})

-- Project Rend: beside the game on the same workspace, opened as a group so the Tower's Helium can join it (Quickshell
-- focuses Rend before starting Helium; TowerService.qml). Keep the workspace in step with towerWorkspace in UserConfig.
hl.window_rule({
    name      = "tower-rend",
    match     = { class = "^rendapp$" },
    workspace = "5 silent",
    group     = "set",
})

-- The Tower dock (Quickshell): a floating window beside the game, on its screen-edge side, never a tile (a split would
-- change Waydroid's size, and Android's screen follows it). Opens on a special workspace nobody shows; Quickshell
-- (TowerDockService.qml) moves it next to the game once the room for it is there (tower_layout below) and parks
-- it there again while the game is dragged.
hl.window_rule({
    name         = "tower-dock",
    match        = { class = "^org\\.quickshell$", title = "^Tower Dock$" },
    float        = true,
    workspace    = "special:towerdock silent",
    group        = "deny",
    border_color = "rgba(00000000) rgba(00000000)", -- Quickshell draws one border around dock and game (TowerFrame.qml)
    no_shadow    = true,
    no_blur      = true, -- the dock is transparent while it slides out
})

-- Waydroid beside the dock: no border of its own either. A tag, so taking it off brings the configured border back.
hl.window_rule({
    name         = "tower-tile",
    match        = { tag = "tower-tile" },
    border_color = "rgba(00000000) rgba(00000000)",
    no_shadow    = true, -- the shadow fills the box behind the border and would hide Quickshell's
})

-- Rend's group beside the game: no decorations (tab bar, border, shadow), so the frame goes round it too. SUPER + TAB
-- still switches the group. Only Waydroid keeps a (transparent) border: taking it off would change the game's size.
hl.window_rule({
    name     = "tower-group",
    match    = { tag = "tower-group" },
    decorate = false,
})

-- Locked tile widths: tiled windows ignore size rules, so these are resized back after every window change
local locked_widths = {
    -- Steam Friends List: 20% of its monitor
    { class = "^[Ss]team$", title = "^Friends List$", width = function(w) return math.floor(w.monitor.width * 0.2) end },
}

local function locked_width(w)
    for _, l in ipairs(locked_widths) do
        if w.class:match(l.class) and (not l.title or w.title:match(l.title)) then return l.width(w) end
    end
end

local function fix_locked_widths()
    local tiled = hl.get_windows({ floating = false })
    local per_ws = {}
    for _, w in ipairs(tiled) do
        if w.workspace then per_ws[w.workspace.id] = (per_ws[w.workspace.id] or 0) + 1 end
    end
    for _, w in ipairs(tiled) do
        -- alone on its workspace there is no split to move, so a resize would do nothing
        local alone  = not w.workspace or per_ws[w.workspace.id] < 2
        local target = not alone and w.monitor and locked_width(w)
        local delta  = target and target - w.size.x or 0
        if delta ~= 0 then
            local sel = "address:" .. w.address
            hl.dispatch(hl.dsp.window.resize({ x = delta, y = 0, relative = true, window = sel }))
            -- dwindle resizes the right-hand window the wrong way, so flip it if it moved away
            local now = hl.get_window(sel)
            if now and math.abs(target - now.size.x) > math.abs(delta) then
                hl.dispatch(hl.dsp.window.resize({ x = -2 * delta, y = 0, relative = true, window = sel }))
            end
        end
    end
end

-- One pending fix at a time, 300 ms after the change so the retile has settled
local locked_widths_pending = false

local function queue_fix_locked_widths()
    if locked_widths_pending then return end
    locked_widths_pending = true
    hl.timer(function()
        locked_widths_pending = false
        fix_locked_widths()
    end, { timeout = 300, type = "oneshot" })
end

for _, ev in ipairs({ "window.open", "window.close", "window.destroy", "window.move_to_workspace", "window.title" }) do
    hl.on(ev, queue_fix_locked_widths)
end
queue_fix_locked_widths()

-- The Tower's layout (Quickshell's TowerDockService.qml decides the side and when): Waydroid floats at the game's size
-- against one side of its workspace, the dock beside it at the screen edge, and the workspace's outer gap on that side
-- is widened to hold both, so the tiles (Rend's group, anything else) fill the rest. The game is never a tile: Android's
-- screen follows Waydroid's window, and a re-tile would resize the game.
-- tower_layout(workspace, side, dock, game, address, dock_address): side "left" | "right" ("" takes the room away);
-- dock: the dock's strip (0 while it's off); game: the game's width; address: Waydroid's, to move it to its spot (nil
-- while it's being dragged, so only the room moves); dock_address: the dock's, moved beside it in the same go. Monitor size, scale, reserved area, gaps and border are read here. Kept in a state
-- file so a reload brings the room back.
local tower_file = os.getenv("HOME") .. "/.local/state/quickshell/tower-layout"
local tower      = { workspace = nil, side = "", dock = 0, game = 0 }

-- A config value that may be a number or a { top, right, bottom, left } table.
local function tower_num(v, key)
    if type(v) == "table" then return tonumber(v[key]) or 0 end
    return tonumber(v) or 0
end

-- The game's spot and the room's gap on the workspace's monitor, or nil.
local function tower_geometry(workspace, side, dock, game)
    local ws  = workspace and hl.get_workspace(workspace)
    local mon = ws and ws.monitor
    if not mon or (side ~= "left" and side ~= "right") then return nil end
    local border   = tower_num(hl.get_config("general.border_size"))
    local seam     = 2 * tower_num(hl.get_config("general.gaps_in"), side)
    local reserved = type(mon.reserved) == "table" and mon.reserved or {}
    local width    = mon.width / mon.scale
    local height   = mon.height / mon.scale
    local top      = (reserved.top or 0) + gaps_out.top
    local edge     = (reserved[side] or 0) + gaps_out[side] + dock -- screen edge to the game's box
    local x        = side == "left" and mon.x + edge + border or mon.x + width - edge - border - game
    return {
        gap = gaps_out[side] + dock + game + 2 * border + seam,
        x   = math.floor(x),
        y   = math.floor(mon.y + top + border),
        w   = game,
        h   = math.floor(height - top - (reserved.bottom or 0) - gaps_out.bottom - 2 * border),
    }
end

local function tower_apply(workspace, side, dock, game)
    if tower.workspace and tower.workspace ~= workspace then
        hl.workspace_rule({ workspace = tostring(tower.workspace), gaps_out = gaps_out })
    end
    local geo = tower_geometry(workspace, side, dock, game)
    if workspace then
        local g = { top = gaps_out.top, right = gaps_out.right, bottom = gaps_out.bottom, left = gaps_out.left }
        if geo then g[side] = geo.gap end
        hl.workspace_rule({ workspace = tostring(workspace), gaps_out = g })
    end
    tower = { workspace = workspace, side = side, dock = dock, game = game }
    return geo
end

function tower_layout(workspace, side, dock, game, address, dock_address)
    workspace = tonumber(workspace)
    dock      = tonumber(dock) or 0
    game      = tonumber(game) or 0
    if side ~= "left" and side ~= "right" then side = "" end
    local geo
    if workspace ~= tower.workspace or side ~= tower.side or dock ~= tower.dock or game ~= tower.game then
        geo = tower_apply(workspace, side, dock, game)
        local f = io.open(tower_file, "w")
        if f then
            f:write(string.format("%s %s %d %d\n", workspace or "", side == "" and "-" or side, dock, game))
            f:close()
        end
        hl.config({ general = { gaps_out = gaps_out } }) -- same value, but it lays the visible workspaces out again
    else
        geo = tower_geometry(workspace, side, dock, game)
    end
    local win = geo and address and hl.get_window("address:" .. address)
    if win then
        local sel = "address:" .. address
        if not win.floating then hl.dispatch(hl.dsp.window.float({ window = sel, action = "enable" })) end
        -- Resize only when it's off (every resize is one for Android too), and before the move, or the move is clamped.
        if win.size.x ~= geo.w or win.size.y ~= geo.h then
            hl.dispatch(hl.dsp.window.resize({ window = sel, x = geo.w, y = geo.h }))
        end
        if win.at.x ~= geo.x or win.at.y ~= geo.y then
            hl.dispatch(hl.dsp.window.move({ window = sel, x = geo.x, y = geo.y }))
        end
    end
    -- The dock in the same go, so it lands with the game: in the room's strip at the screen-edge side of the game. Sized
    -- and placed first, then brought onto the workspace (it comes from its hidden parking one), so it appears at its spot
    -- instead of flying over from where it was.
    local bar = win and dock > 0 and dock_address and hl.get_window("address:" .. dock_address)
    if bar then
        local sel = "address:" .. dock_address
        local x   = side == "left" and geo.x - dock or geo.x + geo.w
        if bar.size.x ~= dock or bar.size.y ~= geo.h then
            hl.dispatch(hl.dsp.window.resize({ window = sel, x = dock, y = geo.h }))
        end
        hl.dispatch(hl.dsp.window.move({ window = sel, x = x, y = geo.y }))
        if not bar.workspace or bar.workspace.id ~= workspace then
            hl.dispatch(hl.dsp.window.move({ window = sel, workspace = tostring(workspace), follow = false }))
        end
    end
end

do
    local f = io.open(tower_file, "r")
    if f then
        local workspace, side, dock, game = (f:read("l") or ""):match("^(%d+) (%S+) (%d+) (%d+)$")
        f:close()
        if workspace then tower_apply(tonumber(workspace), side == "-" and "" or side, tonumber(dock), tonumber(game)) end
    end
end

-- Floating windows sized like the only tile on their workspace: the monitor less its reserved area (the bar), the
-- outer gaps (the Tower room's wider one on its workspace) and the border, read when the window opens. Size rules
-- can't compute that, so they're resized and moved once open.
local lone_tile_windows = {
    { class = "^org%.quickshell$", title = "^Editor — " }, -- the image editor (rule "editor")
    { class = "^org%.pwmt%.zathura$" }, -- rule "zathura"
}

local function lone_tile(w)
    local ws  = w.workspace and hl.get_workspace(w.workspace.id)
    local mon = (ws and ws.monitor) or w.monitor
    if not mon then return nil end
    local g = { top = gaps_out.top, right = gaps_out.right, bottom = gaps_out.bottom, left = gaps_out.left }
    if ws and tower.workspace == ws.id then
        local geo = tower_geometry(tower.workspace, tower.side, tower.dock, tower.game)
        if geo then g[tower.side] = geo.gap end
    end
    local border = tower_num(hl.get_config("general.border_size"))
    local r      = type(mon.reserved) == "table" and mon.reserved or {}
    local left, top = (r.left or 0) + g.left + border, (r.top or 0) + g.top + border
    return {
        x = math.floor(mon.x + left),
        y = math.floor(mon.y + top),
        w = math.floor(mon.width / mon.scale - left - (r.right or 0) - g.right - border),
        h = math.floor(mon.height / mon.scale - top - (r.bottom or 0) - g.bottom - border),
    }
end

hl.on("window.open", function(w)
    if not w or not w.floating then return end
    for _, l in ipairs(lone_tile_windows) do
        if w.class:match(l.class) and (not l.title or w.title:match(l.title)) then
            local box = lone_tile(w)
            if not box then return end
            local sel = "address:" .. w.address
            -- Resized before the move, or the move is clamped
            hl.dispatch(hl.dsp.window.resize({ window = sel, x = box.w, y = box.h }))
            hl.dispatch(hl.dsp.window.move({ window = sel, x = box.x, y = box.y }))
            return
        end
    end
end)

-- Waydroid-helper
hl.window_rule({
    name   = "waydroid-helper",
    match  = { title = "^waydroid-helper$" },
    float  = true,
    center = true,
})

-- Zathura: floating, the size of a lone tile (lone_tile_windows)
hl.window_rule({
    name   = "zathura",
    match  = { class = "^org.pwmt.zathura$" },
    float  = true,
})

-- Overlayed
hl.window_rule({
    name        = "overlayed",
    match       = { class = "^Overlayed$" },
    float       = true,
    pin         = true,
    no_shadow   = true,
    group       = "deny",
    border_size = 0,
})


-------------------------
---- WORKSPACE RULES ----
-------------------------

-- See https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
hl.workspace_rule({
    workspace   = "special:Discord",
    monitor     = "DP-2",
    gaps_in     = 0,
    gaps_out    = 0,
    border_size = 0,
    no_shadow   = true,
})

-- "Smart gaps" / "No gaps when only"
-- hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
-- hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })
-- hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, border_size = 0, rounding = 0 })
-- hl.window_rule({ match = { float = false, workspace = "f[1]" },   border_size = 0, rounding = 0 })


-----------------
---- LAYOUTS ----
-----------------

hl.config({
    -- See https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
    scrolling = {
        column_width             = 0.5,
        fullscreen_on_one_column = true,
        focus_fit_method         = 1,
        follow_focus             = true,
    },

    -- See https://wiki.hypr.land/Configuring/Layouts/Dwindle-Layout/
    dwindle = {
        preserve_split = true,
        smart_resizing = true,
        force_split    = 2, -- always split right/bottom, keeps hyprsplit swaps predictable
    },

    -- See https://wiki.hypr.land/Configuring/Layouts/Master-Layout/
    master = {
        new_status = "master",
    },
})


--------------
---- MISC ----
--------------

hl.config({
    misc = {
        font_family                    = "Inter Medium",
        force_default_wallpaper        = -1,   -- Set to 0 or 1 to disable the anime mascot wallpapers
        disable_hyprland_logo          = true, -- If true disables the random hyprland logo / anime girl background. :(
        disable_splash_rendering       = true,
        middle_click_paste             = false,
        exit_window_retains_fullscreen = false,
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "us",
        kb_variant = "",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        follow_mouse = 1,

        sensitivity    = 0, -- -1.0 - 1.0, 0 means no modification.
        accel_profile  = "flat",
        force_no_accel = true,

        scroll_method = "on_button_down",
        scroll_button = 274,

        touchpad = {
            natural_scroll = false,
        },
    },
})

-- See https://wiki.hypr.land/Configuring/Basics/Gestures/
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Per-device config
-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Devices/
hl.device({ name = "compx-vxe-nordicmouse-1k-dongle-2", sensitivity = 0 })
hl.device({ name = "compx-vxe-nordicmouse-1k-dongle-3", sensitivity = 0 })


-------------------
---- HYPRSPLIT ----
-------------------

hs.config({ num_workspaces = 4 })


---------------------
---- KEYBINDINGS ----
---------------------

-- See https://wiki.hypr.land/Configuring/Basics/Binds/
local mainMod = "SUPER"

local function bind(keys, dispatcher, opts)
    hl.bind(mainMod .. " + " .. keys, dispatcher, opts)
end

local function exec(cmd)
    return hl.dsp.exec_cmd(cmd)
end

-- App Launcher (Quickshell GlobalShortcut in components/launcher/Launcher.qml)
bind("SPACE", hl.dsp.global("quickshell:launcher"))

-- Reload Hyprland
bind("CTRL + R", exec("hyprctl reload"))

-- Reload Quickshell (hard reload, mirrors browser ctrl+shift+r)
bind("CTRL + SHIFT + R", exec("quickshell ipc call shell softReload"))

-- Key Passthrough (Toggle SUPER+F1 to send all keys to VM)
bind("F1", function()
    hl.dispatch(exec('notify-send -t 1500 "Passthrough Mode" "Host shortcuts DISABLED"'))
    hl.dispatch(hl.dsp.submap("passthrough"))
end)
hl.define_submap("passthrough", function()
    bind("F1", function()
        hl.dispatch(exec('notify-send -t 1500 "Passthrough Mode" "Host shortcuts ENABLED"'))
        hl.dispatch(hl.dsp.submap("reset"))
    end)
end)

-- Capture overlay (Quickshell GlobalShortcuts in components/capture/CaptureOverlay.qml): the screen freezes, then
-- click a window, the desktop (whole monitor) or drag a region; 1–4 switch modes, Tab the mode's option, Esc cancels.
bind("SHIFT + S", hl.dsp.global("quickshell:captureShot"))   -- screenshot → edit in place (Tab: save + copy)
bind("SHIFT + A", hl.dsp.global("quickshell:captureText"))   -- text or a QR code to the clipboard
bind("SHIFT + P", hl.dsp.global("quickshell:captureColor"))  -- the color under the loupe
bind("SHIFT + R", hl.dsp.global("quickshell:captureRecord")) -- record (again while recording: stop)

-- Instant Fullscreen Screenshot to Clipboard
bind("SHIFT + CTRL + S", exec([[grim - | wl-copy && notify-send -a "Screenshot" "Screenshot copied" "The whole screen, not saved"]]))

-- Main Browser
bind("B", exec([[~/.config/hypr/scripts/helium-safe-launch --profile-directory="Default"]]))

-- Browser Selector
bind("SHIFT + B", exec("~/.config/hypr/scripts/helium-safe-launch"))

-- Terminal
bind("Q", exec(terminal))

-- Exit
bind("SHIFT + ESCAPE", exec("uwsm stop"))

-- Clipboard and emoji pickers (Quickshell GlobalShortcuts in services/ui/ClipboardService.qml, EmojiService.qml)
bind("V",         hl.dsp.global("quickshell:clipboard"))
bind("SHIFT + V", hl.dsp.global("quickshell:clipboardImages"))
bind("PERIOD",    hl.dsp.global("quickshell:emoji"))

-- Messaging Workspace
bind("D",         hl.dsp.workspace.toggle_special("Discord"))
bind("SHIFT + D", hl.dsp.window.move({ workspace = "special:Discord" }))

-- Close any active special workspace
bind("escape", exec("~/.config/hypr/scripts/close_special.sh"))

-- Window
bind("W",         hl.dsp.window.close())
bind("E",         exec(fileManager))
bind("SHIFT + E", exec(backupFileManager))
bind("T",     hl.dsp.window.float({ action = "toggle" }))
bind("P",         hl.dsp.window.pseudo()) -- dwindle
bind("SHIFT + F", hl.dsp.window.fullscreen())

-- Grouping
bind("G",         hl.dsp.group.toggle())
bind("TAB",       hl.dsp.group.next())
bind("SHIFT + G", hl.dsp.window.move({ out_of_group = true }))

-- Move focus / swap windows with mainMod (+ SHIFT) + arrows or hjkl
local directions = {
    { "left",  "H", "left" },
    { "right", "L", "right" },
    { "up",    "K", "up" },
    { "down",  "J", "down" },
}
for _, d in ipairs(directions) do
    local arrow, vim, dir = d[1], d[2], d[3]
    bind(arrow,              hl.dsp.focus({ direction = dir }))
    bind(vim,                hl.dsp.focus({ direction = dir }))
    bind("SHIFT + " .. arrow, hl.dsp.window.move({ direction = dir }))
    bind("SHIFT + " .. vim,   hl.dsp.window.move({ direction = dir }))
end

-- Move/resize windows with mainMod + LMB/RMB and dragging
bind("mouse:272", hl.dsp.window.drag(),   { mouse = true })
bind("mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Volume Control / Media Keys
hl.bind("XF86AudioLowerVolume",  exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-"),        { locked = true, repeating = true })
hl.bind("XF86AudioRaiseVolume",  exec("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 10%+"), { locked = true, repeating = true })
hl.bind("XF86AudioMute",         exec("playerctl play-pause"),     { locked = true })
hl.bind("XF86MonBrightnessUp",   exec("brightnessctl set 5%+"),    { locked = true })
hl.bind("XF86MonBrightnessDown", exec("brightnessctl set 5%-"),    { locked = true })
hl.bind("XF86AudioNext",         exec("playerctl next"))
hl.bind("XF86AudioPause",        exec("playerctl pause"))
hl.bind("XF86AudioPlay",         exec("playerctl play"))
hl.bind("XF86AudioPrev",         exec("playerctl previous"))

-- Per-monitor workspaces (hyprsplit)
for i = 1, 4 do
    bind(tostring(i),             hs.dsp.focus({ workspace = i }))
    bind("SHIFT + " .. tostring(i), hs.dsp.window.move({ workspace = i, follow = true }))
end

-- Move window to the next/previous monitor
bind("CTRL + L", hl.dsp.window.move({ monitor = "+1" }))
bind("CTRL + H", hl.dsp.window.move({ monitor = "-1" }))

-- Swap the active workspaces between DP-2 and HDMI-A-1, keeping each layout
-- Native swap moves whole workspaces, then the ids are swapped back so hyprsplit numbering stays per-monitor
local function swap_monitors_keep_layout(name1, name2)
    return function()
        local m1, m2 = hl.get_monitor(name1), hl.get_monitor(name2)
        if not (m1 and m2 and m1.active_workspace and m2.active_workspace) then
            return
        end
        local id1, id2 = m1.active_workspace.id, m2.active_workspace.id
        local tmp = 999999

        hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = name1, monitor2 = name2 }))
        hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(id1), id = tmp }))
        hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(id2), id = id1 }))
        hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(tmp), id = id2 }))
    end
end

bind("S", swap_monitors_keep_layout("DP-2", "HDMI-A-1"))

-- Scroll through existing workspaces with mainMod + scroll
bind("mouse_down", hs.dsp.focus({ workspace = "m+1" }))
bind("mouse_up",   hs.dsp.focus({ workspace = "m-1" }))
