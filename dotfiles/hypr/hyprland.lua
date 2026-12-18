-- NukaOS Hyprland Configuration Entry (Hyprland 0.57+ Lua API)
-- Obsidian-Alabaster-Gold Workstation Defaults
-- Put personal overrides in ~/.config/hypr/user-overrides.lua

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")

hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Native Wayland IME (text-input-v3): never force GTK_IM_MODULE / QT_IM_MODULE
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("SDL_IM_MODULE", "fcitx")
hl.env("GLFW_IM_MODULE", "fcitx")

hl.env("XCURSOR_SIZE", "22")
hl.env("HYPRCURSOR_SIZE", "22")

-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in          = 6,
        gaps_out         = 10,
        border_size      = 1,
        layout           = "dwindle",
        resize_on_border = true,
        allow_tearing    = false,
        col = {
            active_border   = { colors = { "rgba(a98620ff)", "rgba(d4af37ff)", "rgba(f7e5a8ff)" }, angle = 120 },
            inactive_border = { colors = { "rgba(ffffff24)", "rgba(1c1c2333)" }, angle = 135 },
        },
    },

    decoration = {
        rounding         = 10,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.98,
        shadow = {
            enabled      = true,
            range        = 20,
            render_power = 3,
            color        = 0x66050507,
        },
        blur = {
            enabled           = true,
            size              = 5,
            passes            = 2,
            new_optimizations = true,
            xray              = false,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
        smart_split    = false,
    },

    xwayland = {
        force_zero_scaling = true,
    },

    ecosystem = {
        no_update_news  = true,
        no_donation_nag = true,
    },

    misc = {
        vrr                      = 2,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        force_default_wallpaper  = 0,
        enable_swallow           = false,
        focus_on_activate        = true,
    },

    input = {
        kb_layout     = "us",
        follow_mouse  = 1,
        sensitivity   = 0,
        accel_profile = "flat",
        repeat_rate   = 35,
        repeat_delay  = 240,
        touchpad = {
            natural_scroll        = true,
            tap_to_click          = true,
            disable_while_typing  = true,
            scroll_factor         = 0.85,
        },
    },
})

hl.curve("nukaEase", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("nukaSnap", { type = "bezier", points = { { 0.16, 1.0 }, { 0.30, 1.0 } } })

hl.animation({ leaf = "windows",    enabled = true, speed = 3,   bezier = "nukaEase", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "nukaSnap", style = "popin 94%" })
hl.animation({ leaf = "border",     enabled = true, speed = 4,   bezier = "default" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3,   bezier = "nukaEase" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3,   bezier = "nukaEase", style = "slide" })

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"

-- Core Launchers & Native NukaOS Apps
hl.bind(mainMod .. " + Return",        hl.dsp.exec_cmd("ghostty"))
hl.bind(mainMod .. " + Space",         hl.dsp.exec_cmd("rofi -show drun -theme ~/.config/rofi/nuka.rasi"))
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.exec_cmd('rofi -show actions -modi "actions:/usr/lib/nuka/rofi-actions.sh" -theme ~/.config/rofi/nuka.rasi'))
hl.bind(mainMod .. " + E",             hl.dsp.exec_cmd('command -v nuka-files-gui >/dev/null 2>&1 && nuka-files-gui || xdg-open "$HOME"'))
hl.bind(mainMod .. " + M",             hl.dsp.exec_cmd("command -v nuka-mail-gui >/dev/null 2>&1 && nuka-mail-gui || ghostty -e nuka-mail providers"))
hl.bind(mainMod .. " + comma",         hl.dsp.exec_cmd("command -v nuka-settings-gui >/dev/null 2>&1 && nuka-settings-gui || ghostty -e nuka-theme status"))

-- Theme & Proxy Quick Toggles
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("nuka-theme apply --toggle"))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("nuka-proxy mode --cycle"))

-- Window Management & System Utilities
hl.bind(mainMod .. " + Q",              hl.dsp.window.close())
hl.bind(mainMod .. " + F",              hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(mainMod .. " + SHIFT + F",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + J",              hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + L",              hl.dsp.exec_cmd("pidof hyprlock || hyprlock"))
hl.bind(mainMod .. " + V",              hl.dsp.exec_cmd('sh -c \'cliphist list | rofi -dmenu -p "Clipboard" -theme ~/.config/rofi/nuka.rasi | cliphist decode | wl-copy\''))
hl.bind(mainMod .. " + N",              hl.dsp.exec_cmd("swaync-client -t -sw"))
hl.bind(mainMod .. " + SHIFT + N",      hl.dsp.exec_cmd("swaync-client -d -sw"))
hl.bind(mainMod .. " + SHIFT + Escape", hl.dsp.exec_cmd('ghostty --title="System Monitor" -e btop'))

-- Screenshots + Satty annotation / mosaic redaction -> clipboard & ~/Pictures/Screenshots
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd('sh -c \'mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" - | satty --filename - --output-filename "$HOME/Pictures/Screenshots/nuka-$(date +%Y%m%d-%H%M%S).png" --copy-command wl-copy\''))

-- Focus Navigation
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))
hl.bind(mainMod .. " + H",     hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + K",     hl.dsp.focus({ direction = "up" }))

-- Workspaces 1..5
for i = 1, 5 do
    hl.bind(mainMod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end

-- Mouse Move / Resize
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Media & Brightness Keys
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),       { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl set 5%+"),                            { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"),                            { locked = true, repeating = true })

--------------------------------
---- WINDOWS & LAYER RULES  ----
--------------------------------

hl.window_rule({
    name   = "nuka-float-dialogs",
    match  = { class = "^(nuka-oobe|nuka-settings|nwg-displays|pavucontrol-qt|com\\.gabm\\.satty|org\\.freedesktop\\.impl\\.portal\\.desktop\\.gtk|hyprpolkitagent)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "nuka-settings-size",
    match = { class = "^(nuka-settings)$" },
    size  = "1140 700",
})

hl.window_rule({
    name  = "nuka-oobe-size",
    match = { class = "^(nuka-oobe)$" },
    size  = "920 620",
})

hl.window_rule({
    name  = "nuka-polkit-pin",
    match = { class = "^(hyprpolkitagent)$" },
    pin   = true,
})

hl.layer_rule({
    name    = "rofi-matte-no-anim",
    match   = { namespace = "^rofi$" },
    no_anim = true,
})

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("/usr/lib/hyprpolkitagent")
    hl.exec_cmd("swaybg -m fill -i /usr/share/sddm/themes/nuka/assets/wallpaper-obsidian-gold.jpg")
    hl.exec_cmd("quickshell -c nuka")
    hl.exec_cmd("swaync")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("fcitx5 -d --replace")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd('sh -c \'[ -f "$HOME/.config/hypr/generated/colors.lua" ] || nuka-theme apply --no-reload\'')
    hl.exec_cmd('sh -c \'[ -f "$HOME/.config/nuka/.oobe-done" ] || (command -v nuka-oobe-gui >/dev/null 2>&1 && nuka-oobe-gui)\'')
end)

-------------------------------------
---- GENERATED & USER OVERRIDES  ----
-------------------------------------

pcall(require, "generated.hardware")
pcall(require, "generated.monitors")
pcall(require, "generated.colors")
pcall(require, "user-overrides")
