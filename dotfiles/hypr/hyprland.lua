-- NukaOS Hyprland Configuration Entry (Hyprland 0.57+ Lua API)
-- Obsidian-Alabaster-Gold Workstation Defaults
-- Put personal overrides in ~/.config/hypr/user-overrides.lua

----------------------------------------
---- VM / SOFTWARE RENDER DETECTION ----
----------------------------------------

local function read_first_line(path)
    local f = io.open(path, "r")
    if not f then
        return ""
    end
    local line = f:read("*l") or ""
    f:close()
    return line
end

local function detect_vm()
    if os.getenv("NUKA_VM_MODE") == "1" then return true end
    local dmi = (
        read_first_line("/sys/class/dmi/id/sys_vendor") .. " " ..
        read_first_line("/sys/class/dmi/id/product_name")
    ):lower()
    for _, marker in ipairs({ "vmware", "qemu", "kvm", "virtualbox", "innotek", "bochs", "xen", "parallels", "hyper-v" }) do
        if dmi:find(marker, 1, true) then
            return true
        end
    end
    return false
end

local IS_VM = detect_vm()
-- A guest with the compatibility pack disabled can use its accelerated GPU.
local IS_VM_OR_SW = os.getenv("LIBGL_ALWAYS_SOFTWARE") == "1"
    or os.getenv("WLR_RENDERER_ALLOW_SOFTWARE") == "1"
    or (IS_VM and os.getenv("NUKA_VM_MODE") == nil)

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
if IS_VM_OR_SW then
    -- Prevent Mesa llvmpipe / vmwgfx EGL wl_surface.attach protocol errors in Quickshell, Qt6 Quick & GTK4 apps
    hl.env("QT_QUICK_BACKEND", "software")
    hl.env("GSK_RENDERER", "cairo")
end

hl.env("GDK_BACKEND", "wayland,x11,*")
-- Allow X11 fallback for legacy SDL2 / Steam games lacking native Wayland support
hl.env("SDL_VIDEODRIVER", "wayland,x11")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Native Wayland IME (text-input-v3): never force GTK_IM_MODULE / QT_IM_MODULE
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("SDL_IM_MODULE", "fcitx")
hl.env("GLFW_IM_MODULE", "fcitx")

hl.env("XCURSOR_THEME", "Nuka-Alabaster")
hl.env("HYPRCURSOR_THEME", "Nuka-Alabaster")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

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
        -- Only games opted in via window rule `immediate = true` actually tear (SteamOS-style low-latency gaming)
        allow_tearing    = true,
        col = {
            active_border   = { colors = { "rgba(a98620ff)", "rgba(d4af37ff)", "rgba(f7e5a8ff)" }, angle = 120 },
            inactive_border = { colors = { "rgba(ffffff24)", "rgba(1c1c2333)" }, angle = 135 },
        },
    },

    decoration = {
        rounding         = 10,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = IS_VM_OR_SW and 1.0 or 0.98,
        shadow = {
            enabled       = not IS_VM_OR_SW,
            range         = 14,
            render_power  = 4,
            sharp         = false,
            offset        = { 0, 4 },
            color         = 0x55050508,
        },
        blur = {
            enabled           = not IS_VM_OR_SW,
            size              = 6,
            passes            = 2,
            new_optimizations = true,
            ignore_opacity    = true,
            popups            = true,
            vibrancy          = 0.16,
            noise             = 0.008,
            xray              = false,
        },
    },

    animations = {
        enabled = not IS_VM_OR_SW,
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
        vrr                      = IS_VM_OR_SW and 0 or 2,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        force_default_wallpaper  = 0,
        background_color         = 0xFF0B0B10,
        enable_swallow           = false,
        focus_on_activate        = true,
    },

    render = {
        -- Direct scanout only for fullscreen games on hardware GPUs (zero compositor latency); disabled in VMs
        direct_scanout = IS_VM_OR_SW and 0 or 2,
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

hl.animation({ leaf = "windows",    enabled = not IS_VM_OR_SW, speed = 2.4, bezier = "nukaEase", style = "popin 93%" })
hl.animation({ leaf = "windowsOut", enabled = not IS_VM_OR_SW, speed = 2.0, bezier = "nukaSnap", style = "popin 95%" })
hl.animation({ leaf = "border",     enabled = not IS_VM_OR_SW, speed = 3.2, bezier = "default" })
hl.animation({ leaf = "fade",       enabled = not IS_VM_OR_SW, speed = 2.4, bezier = "nukaEase" })
hl.animation({ leaf = "workspaces", enabled = not IS_VM_OR_SW, speed = 2.5, bezier = "nukaEase", style = "slide" })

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
hl.bind(mainMod .. " + B",             hl.dsp.exec_cmd("zen-browser"))
hl.bind(mainMod .. " + A",             hl.dsp.exec_cmd("nuka-ai-drawer"))
hl.bind(mainMod .. " + slash",         hl.dsp.exec_cmd("nuka-cheatsheet"))
hl.bind(mainMod .. " + F1",            hl.dsp.exec_cmd("nuka-cheatsheet"))
hl.bind(mainMod .. " + Space",         hl.dsp.exec_cmd('sh -c \'pkill -x rofi || rofi -show combi -theme "$HOME/.config/rofi/nuka.rasi"\''))
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.exec_cmd('sh -c \'pkill -x rofi || rofi -show actions -theme "$HOME/.config/rofi/nuka.rasi"\''))
hl.bind(mainMod .. " + ALT + Space",   hl.dsp.exec_cmd('sh -c \'pkill -x rofi || rofi -show files -theme "$HOME/.config/rofi/nuka.rasi"\''))
hl.bind(mainMod .. " + E",             hl.dsp.exec_cmd('command -v nuka-files-gui >/dev/null 2>&1 && nuka-files-gui || xdg-open "$HOME"'))
hl.bind(mainMod .. " + M",             hl.dsp.exec_cmd("command -v nuka-mail-gui >/dev/null 2>&1 && nuka-mail-gui || ghostty -e nuka-mail providers"))
hl.bind(mainMod .. " + comma",         hl.dsp.exec_cmd("command -v nuka-settings-gui >/dev/null 2>&1 && nuka-settings-gui || ghostty -e nuka-settings"))

-- Theme & Proxy Quick Toggles (with Unified Capsule OSD feedback)
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd('sh -c \'nuka-theme apply --toggle && nuka-osd custom theme "Theme Toggled" -1\''))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd('sh -c \'nuka-proxy mode --cycle && nuka-osd custom proxy "Proxy Mode" -1\''))

-- Window Management & System Utilities
hl.bind(mainMod .. " + Q",              hl.dsp.window.close())
hl.bind("ALT + F4",                     hl.dsp.window.close())
hl.bind(mainMod .. " + F",              hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind(mainMod .. " + SHIFT + F",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + J",              hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + L",              hl.dsp.exec_cmd("pidof hyprlock || hyprlock"))
hl.bind(mainMod .. " + V",              hl.dsp.exec_cmd('sh -c \'sel=$(cliphist list | rofi -dmenu -p "Clipboard" -theme ~/.config/rofi/nuka.rasi); [ -n "$sel" ] && printf "%s\n" "$sel" | cliphist decode | wl-copy\''))
hl.bind(mainMod .. " + SHIFT + Escape", hl.dsp.exec_cmd('ghostty --title="System Monitor" -e btop'))

-- Native Rust Capture & Screen Recording (`nuka-capture`)
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("nuka-capture shot region --bar"))
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("nuka-capture record toggle region"))
hl.bind(mainMod .. " + SHIFT + O", hl.dsp.exec_cmd("nuka-capture shot region --ocr"))
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("nuka-capture shot region --ask-ai"))
hl.bind("Print",                   hl.dsp.exec_cmd("nuka-capture shot screen"))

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

-- Media & Brightness Keys (with Unified Capsule OSD)
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("sh -c 'wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+ && nuka-osd volume'"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("sh -c 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && nuka-osd volume'"),        { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("sh -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && nuka-osd volume'"),       { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%+ && nuka-osd brightness'"),                        { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("sh -c 'brightnessctl set 5%- && nuka-osd brightness'"),                        { locked = true, repeating = true })

--------------------------------
---- WINDOWS & LAYER RULES  ----
--------------------------------

-- 1. NukaOS First-Party Apps & Overlays (matches standalone + resident `nuka-overlayd`)
hl.window_rule({
    name   = "nuka-float-dialogs",
    match  = { class = "^(nuka-oobe|nuka-settings|nuka-cheatsheet|nuka-wallpaper)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "nuka-wallpaper-size",
    match = { class = "^(nuka-wallpaper)$" },
    size  = "820 540",
})

hl.window_rule({
    name        = "nuka-glass-overlays",
    match       = { class = "^(nuka-quicklook|nuka-shot-bar|nuka-ai-drawer|nuka-overlayd)$" },
    float       = true,
    center      = true,
    border_size = 0,
})

hl.window_rule({
    name        = "nuka-approval-toast",
    match       = { class = "^(nuka-approval-ui)$" },
    float       = true,
    pin         = true,
    border_size = 0,
    move        = "monitor_w-window_w-16 44",
})

hl.window_rule({
    name        = "nuka-overlayd-approval-toast",
    match       = { class = "^(nuka-overlayd)$", title = "(?i)approval" },
    float       = true,
    pin         = true,
    border_size = 0,
    move        = "monitor_w-window_w-16 44",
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

-- 2. Desktop Portals, System Utilities, Auth Prompts & File Pickers
hl.window_rule({
    name   = "nuka-system-utilities-float",
    match  = {
        class = "^(org\\.freedesktop\\.impl\\.portal\\.desktop\\..*|xdg-desktop-portal-gtk|xdg-desktop-portal-hyprland|pavucontrol|pavucontrol-qt|org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-connection-editor|nm-applet|nwg-displays|nwg-look|fcitx5-config-qt|org\\.fcitx\\.fcitx5-config-qt|qt6ct|qt5ct|kvantummanager|gparted|org\\.gnome\\.DiskUtility|org\\.gnome\\.Calculator|qalculate-gtk|kcalc|org\\.kde\\.ark|file-roller|xarchiver|peazip|hyprpolkitagent|polkit-gnome-authentication-agent-1|gcr-prompter|pinentry.*)$",
    },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "nuka-polkit-pin",
    match = { class = "^(hyprpolkitagent|polkit-gnome-authentication-agent-1|gcr-prompter|pinentry.*)$" },
    pin   = true,
})

hl.window_rule({
    name   = "nuka-common-file-dialogs",
    match  = {
        title = "^(Open File|Open Files|Open Folder|Save File|Save As|Select File|Select Folder|Choose Files|File Upload|Export|Print|打开文件|保存文件|另存为|选择文件|选择文件夹|文件上传|打印).*$",
    },
    float  = true,
    center = true,
    size   = "920 620",
})

-- 3. Browsers: Picture-in-Picture & Utility Popups
hl.window_rule({
    name              = "nuka-browser-pip",
    match             = { title = "^(Picture-in-Picture|Picture in picture|画中画)$" },
    float             = true,
    pin               = true,
    keep_aspect_ratio = true,
    size              = "480 270",
    move              = "monitor_w-window_w-20 monitor_h-window_h-20",
})

hl.window_rule({
    name   = "nuka-browser-dialogs",
    match  = { class = "^(zen|zen-browser|firefox|chromium|google-chrome|brave-browser)$", title = "^(About .*|Extension: .*|Sign in.*|Library|Page Info.*)$" },
    float  = true,
    center = true,
})

-- 4. Communication & Chinese Desktop Apps (WeChat / QQ / Telegram / Discord / Feishu / DingTalk / Slack)
hl.window_rule({
    name   = "nuka-wechat-float",
    match  = { class = "^(wechat|WeChat)$" },
    float  = true,
})

hl.window_rule({
    name        = "nuka-wechat-popups",
    match       = { class = "^(wechat|WeChat)$", title = "^(|Menu|图片查看|Image Viewer|视频播放|文件传输|小程序.*)$" },
    float       = true,
    border_size = 0,
    no_shadow   = true,
})

hl.window_rule({
    name   = "nuka-qq-media-and-popups",
    match  = { class = "^(QQ|qq|linuxqq)$", title = "^(图片查看器|视频播放器|QQ音乐|空间|设置|登录|好友验证|转发.*)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "nuka-telegram-media-viewer",
    match  = { class = "^(org\\.telegram\\.desktop|telegramdesktop)$", title = "^(Media viewer|媒体查看器)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "nuka-im-popups",
    match  = { class = "^(discord|vesktop|Slack|feishu|Bytedance-feishu|dingtalk|com\\.alibabainc\\.dingtalk)$", title = "^(Discord Updater|Huddle|Meeting|会议|通话|图片查看|预览|Preview).*$" },
    float  = true,
    center = true,
})

-- 5. Media Viewers, Screenshot Editors, IDEs & Creative Tools
hl.window_rule({
    name   = "nuka-media-and-image-viewers",
    match  = { class = "^(nuka-player|imv|org\\.gnome\\.Loupe|eog|feh|swappy|com\\.gabm\\.satty|mpv|vlc|celluloid)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name         = "nuka-player-playback",
    match        = { class = "^(nuka-player|mpv)$" },
    idle_inhibit = "fullscreen",
})

hl.window_rule({
    name        = "nuka-jetbrains-popups",
    match       = { class = "^(jetbrains-.*)$", title = "^(win0|splash|Welcome to .*|Settings|Project Structure|Tip of the Day.*)$" },
    float       = true,
    center      = true,
    border_size = 0,
})

hl.window_rule({
    name   = "nuka-creative-tool-dialogs",
    match  = { class = "^(gimp|Gimp-.*|blender|com\\.obsproject\\.Studio|org\\.kde\\.kdenlive)$", title = "^(Preferences|Settings|Render|Export|Import|Properties|Save|Open|首选项|设置|渲染|导出).*$" },
    float  = true,
    center = true,
})

-- 6. SteamOS-Inspired Gaming & Fullscreen Rules (Low-Latency, Opt-In Tearing, Zero Compositor Overhead)
hl.window_rule({
    name   = "nuka-steam-helper-windows",
    match  = { class = "^(steam)$", title = "^(Friends List|Steam Settings|Properties|Steam Guard.*|Special Offers|News|Sign in to Steam|好友列表|Steam 设置|属性|登录 Steam).*$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name         = "nuka-games-low-latency",
    match        = {
        class = "^(steam_app_.*|gamescope|cs2|dota2|hl2_linux|Minecraft.*|.*\\.exe|lutris|heroic|rpcs3|ryujinx|dolphin-emu|retroarch)$",
    },
    immediate    = true,
    no_blur      = true,
    no_shadow    = true,
    no_anim      = true,
    rounding     = 0,
    idle_inhibit = "fullscreen",
})

-- 7. XWayland Video Bridge Stealth Rule (screen sharing helper must remain invisible & non-interactive)
hl.window_rule({
    name       = "nuka-xwaylandvideobridge-stealth",
    match      = { class = "^(xwaylandvideobridge)$" },
    opacity    = 0.0,
    no_anim    = true,
    no_focus   = true,
    no_blur    = true,
    no_shadow  = true,
    max_size   = "1 1",
})

-- Layer Rules (skip blur in VM / software renderer to avoid CPU stalls;
-- VMs use NukaOS's zero-overhead pre-downsampled 4x/8x/16x glass pyramid instead)
hl.layer_rule({
    name         = "quickshell-etched-glass",
    match        = { namespace = "^quickshell$" },
    blur         = not IS_VM_OR_SW,
    ignore_alpha = 0.20,
})

hl.layer_rule({
    name         = "rofi-liquid-glass",
    match        = { namespace = "^rofi$" },
    blur         = not IS_VM_OR_SW,
    ignore_alpha = 0.15,
    no_anim      = true,
})

hl.layer_rule({
    name         = "fcitx5-frosted-glass",
    match        = { namespace = "^(fcitx|fcitx5|input-panel)$" },
    blur         = not IS_VM_OR_SW,
    ignore_alpha = 0.15,
    no_anim      = true,
})

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("command -v nuka-polkit-agent >/dev/null 2>&1 && nuka-polkit-agent serve || /usr/lib/hyprpolkitagent")
    -- Keep resident PySide6 nuka-overlayd (~160 MiB) only on bare-metal >8 GiB hosts;
    -- VMs and <=8 GiB devices launch QuickLook / AI Drawer / Approval UI on-demand (0 MiB idle RAM).
    if not IS_VM_OR_SW then
        hl.exec_cmd("sh -c 'awk \"/MemTotal/{exit !(\\$2 > 8388608)}\" /proc/meminfo && command -v nuka-overlayd >/dev/null 2>&1 && nuka-overlayd'")
    end
    hl.exec_cmd("command -v nuka-display-profiles >/dev/null 2>&1 && nuka-display-profiles watch")
    hl.exec_cmd("nuka-wallpaper-sync")
    hl.exec_cmd("quickshell -c nuka")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("fcitx5 -d --replace")
    -- Keep cliphist watchers only; omit wl-clip-persist which races with wl-paste on window close (Super+Q deadlock)
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("command -v nuka-indexd >/dev/null 2>&1 && nuka-indexd serve")
    hl.exec_cmd("command -v nuka-contextd >/dev/null 2>&1 && nuka-contextd serve")
    hl.exec_cmd("command -v nuka-heald >/dev/null 2>&1 && nuka-heald watch")
    hl.exec_cmd("command -v nuka-schedd >/dev/null 2>&1 && nuka-schedd serve")
    hl.exec_cmd('sh -c \'[ -f "$HOME/.config/hypr/generated/colors.lua" ] || nuka-theme apply --no-reload\'')
    hl.exec_cmd('sh -c \'command -v nuka-plugin >/dev/null 2>&1 && nuka-plugin compile >/dev/null 2>&1 || true\'')
    hl.exec_cmd('sh -c \'command -v nuka-sound >/dev/null 2>&1 && nuka-sound login-unlock || true\'')
    hl.exec_cmd('sh -c \'[ -f "$HOME/.config/nuka/.oobe-done" ] || (command -v nuka-oobe-gui >/dev/null 2>&1 && nuka-oobe-gui)\'')
end)

-------------------------------------
---- GENERATED & USER OVERRIDES  ----
-------------------------------------

-- Load theme colors FIRST, then hardware overrides & compiled plugin keybinds
pcall(require, "generated.monitors")
pcall(require, "generated.colors")
pcall(require, "generated.hardware")
pcall(require, "generated.plugins-keybinds")

-- Final VM / Software-Renderer Safeguard:
-- Prevents llvmpipe/vmwgfx workspace-switch black frames (dropped legacy DRM page-flip + partial damage),
-- eliminates software-cursor freezes/warps, and disables direct scanout on virtual CRTCs.
if IS_VM_OR_SW then
    hl.config({
        decoration = {
            inactive_opacity = 1.0,
            shadow = { enabled = false },
            blur   = { enabled = false },
        },
        animations = {
            enabled = false,
        },
        cursor = {
            no_hardware_cursors = 1,
            use_cpu_buffer      = 1,
            no_warps            = true,
        },
        render = {
            direct_scanout = 0,
        },
        debug = {
            -- Full-frame redraw on virtual DRM prevents stale black areas after workspace switches
            damage_tracking = 0,
        },
        misc = {
            vrr = 0,
        },
    })
end

pcall(require, "user-overrides")
