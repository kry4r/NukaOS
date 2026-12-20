import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import "theme"
import "components"

ShellRoot {
    id: root

    readonly property string runtimeNukaDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nuka"
    readonly property string glassPyramidBase: {
        var variant = NukaPalette.isDark ? "obsidian" : "alabaster"
        return "file:///usr/share/nuka/wallpapers/glass/" + variant
    }
    readonly property string glassMip4Url: glassPyramidBase + "/mip4.jpg"
    readonly property string glassMip8Url: glassPyramidBase + "/mip8.jpg"
    readonly property string glassMip16Url: glassPyramidBase + "/mip16.jpg"
    readonly property bool isVmMode: Quickshell.env("LIBGL_ALWAYS_SOFTWARE") === "1"
        || Quickshell.env("WLR_RENDERER_ALLOW_SOFTWARE") === "1"
        || Quickshell.env("QT_QUICK_BACKEND") === "software"
    readonly property real glassPyramidOpacity: isVmMode ? 0.95 : 0.45
    readonly property string uiLang: {
        var envLang = String(Quickshell.env("LC_ALL") || Quickshell.env("LANG") || "").toLowerCase()
        return envLang.indexOf("zh") >= 0 ? "zh" : "en"
    }
    readonly property string uiFont: String(NukaPalette.fontSans || "Inter").split(",")[0].trim()
    readonly property string monoFont: String(NukaPalette.fontMono || "JetBrains Mono").split(",")[0].trim()

    // Runtime shell config hot-reloaded via Quickshell FileView
    property var shellConfig: ({
        barHeight: 28,
        workspacesCount: 5,
        showProxyCapsule: true,
        showBatteryPercent: true,
        clockFormat: "ddd MMM d · HH:mm"
    })

    // Live Mihomo proxy state streamed from `nuka-proxy status --watch --json`
    property bool proxyConnected: false
    property string proxyMode: "Rule"
    property int proxyLatencyMs: 0
    property string proxyActiveGroup: ""
    property string proxySelectedGroup: ""
    property string proxyNode: ""
    property var proxyNodes: []
    property var proxyGroups: ({})
    property var proxyGroupOrder: []
    property var proxyGroupNodesMap: ({})
    property string proxyGroupsJsonBuf: ""

    // Unified HUD & v3.0 Plugin Panel visibility
    property bool proxyPopupVisible: false
    property bool controlCenterVisible: false
    property bool notificationDrawerVisible: false
    property bool mediaIslandVisible: false
    property bool kanbanVisible: false
    property bool probesVisible: false
    property bool perfVisible: false
    property bool wallpaperPopoverVisible: false

    // Live Plugin Registry (`~/.config/nuka/plugins-registry.json` compiled by `nuka-plugin compile`)
    property var enabledPluginsMap: ({
        "nuka-media-island": true,
        "nuka-dock": true,
        "nuka-kanban": true,
        "nuka-probes": true,
        "nuka-perf": true,
        "nuka-wallpaper": true,
        "nuka-proxy-hud": true,
        "nuka-ai-hud": true,
        "nuka-capture-hud": true
    })

    function pluginEnabled(pluginId) {
        return root.enabledPluginsMap[pluginId] !== false
    }

    function closeAllPopups() {
        root.proxyPopupVisible = false
        root.controlCenterVisible = false
        root.notificationDrawerVisible = false
        root.mediaIslandVisible = false
        root.kanbanVisible = false
        root.probesVisible = false
        root.perfVisible = false
        root.wallpaperPopoverVisible = false
    }

    function togglePluginPanel(panelId) {
        var wasOpen = false
        if (panelId === "media-island") wasOpen = root.mediaIslandVisible
        else if (panelId === "kanban") wasOpen = root.kanbanVisible
        else if (panelId === "probes") wasOpen = root.probesVisible
        else if (panelId === "perf") wasOpen = root.perfVisible
        else if (panelId === "wallpaper") wasOpen = root.wallpaperPopoverVisible
        else if (panelId === "proxy") wasOpen = root.proxyPopupVisible
        closeAllPopups()
        if (wasOpen) {
            if (panelId === "media-island") root.runDetached(["nuka-sound", "island-collapse"])
            return
        }
        if (panelId === "media-island") {
            root.mediaIslandVisible = true
            root.runDetached(["nuka-sound", "island-expand"])
        } else if (panelId === "kanban") {
            root.kanbanVisible = true
            root.refreshKanban()
        } else if (panelId === "probes") {
            root.probesVisible = true
        } else if (panelId === "perf") {
            root.perfVisible = true
        } else if (panelId === "wallpaper") {
            root.wallpaperPopoverVisible = true
            root.refreshWallpapers()
        } else if (panelId === "proxy") {
            root.proxyPopupVisible = true
            root.refreshProxyGroups()
        }
    }

    // Live v3.0 Plugin Data Feeds
    property string mediaActiveId: ""
    property var mediaPlayers: []
    readonly property var mediaActivePlayer: {
        if (!mediaPlayers || mediaPlayers.length === 0) return null
        for (var i = 0; i < mediaPlayers.length; i++) {
            if (mediaPlayers[i].id === mediaActiveId) return mediaPlayers[i]
        }
        return mediaPlayers[0]
    }

    property var kanbanTasks: []
    property bool kanbanGhConnected: false
    property bool kanbanGlConnected: false
    property int kanbanOpenCount: 0
    property string kanbanJsonBuf: ""

    property int probesOnline: 0
    property int probesTotal: 0
    property var probesServers: []

    property real perfCpuPercent: 0
    property real perfCpuTempC: 0
    property real perfRamUsedGib: 0
    property real perfRamTotalGib: 32
    property real perfRamPercent: 0
    property real perfGpuPercent: 0
    property real perfGpuTempC: 0
    property real perfNetRxMbs: 0
    property real perfNetTxMbs: 0
    property string perfSchedulerMode: "Auto · EEVDF"
    property var perfCpuHistory: []
    property var perfRamHistory: []
    property var perfGpuHistory: []
    property var perfNetHistory: []
    property var perfTopProcesses: []

    property var wallpaperEntries: []
    property string wallpaperDarkUrl: "file:///usr/share/nuka/wallpapers/nuka-obsidian.jpg"
    property string wallpaperLightUrl: "file:///usr/share/nuka/wallpapers/nuka-alabaster.jpg"
    property bool wallpaperSlideshow: false
    property int wallpaperSlideshowMins: 30
    property string wallpaperJsonBuf: ""

    property bool recordingActive: false
    property int recordingStartedUnix: 0
    property string recordingElapsedText: "00:00"
    property string shortClockText: Qt.formatDateTime(new Date(), "HH:mm")

    // Productized NukaOS v2.0 live states
    property bool mcpActive: true
    property string aiStatus: "ACP Ready"
    property string schedulerProfile: "Auto"
    property bool wifiEnabled: true
    property bool bluetoothEnabled: true
    property bool dndActive: false
    property int volumePercent: 72
    property bool volumeMuted: false
    property int brightnessPercent: 85

    property bool batteryProbed: false
    property bool hasBattery: false
    property int batteryPercent: 0
    property string clockText: Qt.formatDateTime(new Date(), shellConfig.clockFormat || "ddd MMM d · HH:mm")
    readonly property bool clockHasSeconds: String(shellConfig.clockFormat || "ddd MMM d · HH:mm").indexOf("s") >= 0

    // Bottom Floating Capsule OSD state
    property bool osdBootstrapped: false
    property bool osdVisible: false
    property string osdKind: "volume"
    property int osdValue: 72
    property bool osdShowBar: true
    property string osdLabel: ""
    property string osdValueText: ""

    // Native notification server history + live floating toasts
    property int notifSeq: 0
    property var notificationHistory: []
    property var activeToasts: []
    property var liveNotifications: ({})

    function runDetached(cmd) {
        Quickshell.execDetached(cmd)
    }

    function showOsd(kind, value, showBar, label, valueText) {
        root.osdKind = kind || "volume"
        root.osdValue = Math.max(0, Math.min(100, Number(value || 0)))
        root.osdShowBar = showBar !== false
        root.osdLabel = label || ""
        root.osdValueText = valueText || ""
        root.osdVisible = true
        osdHideTimer.restart()
    }

    function normalizeSchedulerProfile(raw) {
        var s = String(raw || "").toLowerCase().trim()
        if (s === "perf" || s === "performance" || s === "gaming-render" || s === "local-llm") return "Perf"
        if (s === "quiet" || s === "power-saver" || s === "battery-focus") return "Quiet"
        return "Auto"
    }

    function dismissToastOnly(id) {
        var next = []
        for (var i = 0; i < root.activeToasts.length; i++) {
            if (root.activeToasts[i].id !== id) next.push(root.activeToasts[i])
        }
        root.activeToasts = next
    }

    function dismissNotificationById(id) {
        dismissToastOnly(id)
        var nextHist = []
        for (var i = 0; i < root.notificationHistory.length; i++) {
            if (root.notificationHistory[i].id !== id) nextHist.push(root.notificationHistory[i])
        }
        root.notificationHistory = nextHist

        var live = root.liveNotifications[id]
        if (live) {
            try { live.dismiss() } catch (e) {}
            var copy = Object.assign({}, root.liveNotifications)
            delete copy[id]
            root.liveNotifications = copy
        }
    }

    function clearAllNotifications() {
        for (var key in root.liveNotifications) {
            try { root.liveNotifications[key].dismiss() } catch (e) {}
        }
        root.liveNotifications = ({})
        root.activeToasts = []
        root.notificationHistory = []
    }

    function triggerNotificationAction(id, actionKey) {
        var live = root.liveNotifications[id]
        if (live && live.actions) {
            for (var i = 0; i < live.actions.length; i++) {
                var act = live.actions[i]
                if (act.identifier === actionKey) {
                    try { act.invoke() } catch (e) {}
                    dismissToastOnly(id)
                    return
                }
            }
            if ((actionKey === "default" || !actionKey) && live.actions.length > 0) {
                try { live.actions[0].invoke() } catch (e) {}
                dismissToastOnly(id)
                return
            }
        }
        if (actionKey === "ask-ai") {
            root.runDetached(["sh", "-c", "command -v nuka-ai-drawer >/dev/null 2>&1 && nuka-ai-drawer || true"])
        }
        dismissToastOnly(id)
    }

    // Ensure $XDG_RUNTIME_DIR/nuka runtime files exist so FileView inotify attaches cleanly
    Process {
        id: runtimeInit
        command: [
            "sh", "-c",
            "mkdir -p \"$1\" && [ -f \"$1/osd.json\" ] || printf '' > \"$1/osd.json\"; [ -f \"$1/schedd-state.json\" ] || printf '{}' > \"$1/schedd-state.json\"; [ -f \"$1/panel-toggle\" ] || printf '' > \"$1/panel-toggle\"; [ -f \"$1/capture-recording.json\" ] || printf '{\"active\":false}' > \"$1/capture-recording.json\"; command -v nuka-plugin >/dev/null 2>&1 && [ ! -f \"$HOME/.config/nuka/plugins-registry.json\" ] && nuka-plugin compile >/dev/null 2>&1 || true",
            "_", root.runtimeNukaDir
        ]
        running: true
        onExited: {
            if (!root.osdBootstrapped) osdWatcher.reload()
            scheddWatcher.reload()
            pluginRegistryWatcher.reload()
            panelToggleWatcher.reload()
            recordingWatcher.reload()
        }
    }

    // Reactive v3.0 Plugin Registry Watcher (`~/.config/nuka/plugins-registry.json`)
    FileView {
        id: pluginRegistryWatcher
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/nuka/plugins-registry.json"
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: function() {}
        onLoaded: {
            var raw = (text() || "").trim()
            if (raw.length === 0) return
            try {
                var data = JSON.parse(raw)
                var list = data.plugins || []
                if (list.length > 0) {
                    var next = {}
                    for (var i = 0; i < list.length; i++) {
                        next[String(list[i].id || "")] = !!list[i].enabled
                    }
                    root.enabledPluginsMap = next
                }
            } catch (e) {}
        }
    }

    // Keybind Panel-Toggle IPC Watcher (`$XDG_RUNTIME_DIR/nuka/panel-toggle`)
    property bool panelToggleBootstrapped: false
    FileView {
        id: panelToggleWatcher
        path: root.runtimeNukaDir + "/panel-toggle"
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: function() {}
        onLoaded: {
            var raw = (text() || "").trim()
            if (!root.panelToggleBootstrapped) {
                root.panelToggleBootstrapped = true
                return
            }
            if (raw.length === 0) return
            var target = raw.split(":")[0].trim()
            if (target.length > 0) root.togglePluginPanel(target)
        }
    }

    // Live Screen Recording State Watcher (`$XDG_RUNTIME_DIR/nuka/capture-recording.json`)
    FileView {
        id: recordingWatcher
        path: root.runtimeNukaDir + "/capture-recording.json"
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: function() {}
        onLoaded: {
            var raw = (text() || "").trim()
            if (raw.length === 0) return
            try {
                var st = JSON.parse(raw)
                root.recordingActive = !!st.active
                root.recordingStartedUnix = Number(st.started_unix || 0)
            } catch (e) {}
        }
    }

    Timer {
        interval: 1000
        running: root.recordingActive
        repeat: true
        onTriggered: {
            var secs = Math.max(0, Math.floor(Date.now() / 1000) - root.recordingStartedUnix)
            var m = Math.floor(secs / 60)
            var s = secs % 60
            root.recordingElapsedText = (m < 10 ? "0" + m : "" + m) + ":" + (s < 10 ? "0" + s : "" + s)
        }
    }

    // Live Plugin Stream: `nuka-media watch` (Dynamic Media Island)
    Process {
        id: mediaWatcher
        command: ["nuka-media", "watch", "--interval-ms", "1000"]
        running: root.pluginEnabled("nuka-media-island")
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var data = JSON.parse(line)
                    root.mediaActiveId = String(data.active_id || "")
                    root.mediaPlayers = data.players || []
                } catch (e) {}
            }
        }
    }

    // Live Plugin Stream: `nuka-perf watch` (Performance Monitor HUD)
    Process {
        id: perfWatcher
        command: ["nuka-perf", "watch", "--interval-ms", "1500"]
        running: root.pluginEnabled("nuka-perf")
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var d = JSON.parse(line)
                    root.perfCpuPercent = Number(d.cpu_percent || 0)
                    root.perfCpuTempC = Number(d.cpu_temp_c || 0)
                    root.perfRamUsedGib = Number(d.ram_used_gib || 0)
                    root.perfRamTotalGib = Number(d.ram_total_gib || 32)
                    root.perfRamPercent = Number(d.ram_percent || 0)
                    root.perfGpuPercent = Number(d.gpu_percent || 0)
                    root.perfGpuTempC = Number(d.gpu_temp_c || 0)
                    root.perfNetRxMbs = Number(d.net_rx_mbs || 0)
                    root.perfNetTxMbs = Number(d.net_tx_mbs || 0)
                    if (d.scheduler_mode) root.perfSchedulerMode = String(d.scheduler_mode)
                    root.perfCpuHistory = d.cpu_history || []
                    root.perfRamHistory = d.ram_history || []
                    root.perfGpuHistory = d.gpu_history || []
                    root.perfNetHistory = d.net_history || []
                    root.perfTopProcesses = d.top_processes || []
                } catch (e) {}
            }
        }
    }

    // Live Plugin Stream: `nuka-probe watch` (Server Telemetry Probes)
    Process {
        id: probeWatcher
        command: ["nuka-probe", "watch", "--interval-ms", "4000"]
        running: root.pluginEnabled("nuka-probes")
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var d = JSON.parse(line)
                    root.probesOnline = Number(d.online_count || 0)
                    root.probesTotal = Number(d.total_count || 0)
                    root.probesServers = d.servers || []
                } catch (e) {}
            }
        }
    }

    // On-demand + Periodic Refresh: `nuka-kanban list --json`
    function refreshKanban() {
        if (!kanbanProbe.running) {
            root.kanbanJsonBuf = ""
            kanbanProbe.running = true
        }
    }

    Process {
        id: kanbanProbe
        command: ["nuka-kanban", "list", "--json"]
        running: root.pluginEnabled("nuka-kanban")
        stdout: SplitParser {
            onRead: function(line) { root.kanbanJsonBuf += line + "\n" }
        }
        onExited: function(code) {
            if (code !== 0 || !root.kanbanJsonBuf.trim()) return
            try {
                var b = JSON.parse(root.kanbanJsonBuf)
                var tasks = b.tasks || []
                root.kanbanTasks = tasks
                root.kanbanGhConnected = !!(b.github && b.github.authenticated)
                root.kanbanGlConnected = !!(b.gitlab && b.gitlab.authenticated)
                var open = 0
                for (var i = 0; i < tasks.length; i++) {
                    if (tasks[i].column !== "done") open++
                }
                root.kanbanOpenCount = open
            } catch (e) {}
        }
    }

    Timer {
        interval: 60000
        running: root.pluginEnabled("nuka-kanban")
        repeat: true
        onTriggered: root.refreshKanban()
    }

    // On-demand Refresh: `nuka-wallpaper list --json` (Top-Bar Wallpaper Popover)
    function refreshWallpapers() {
        if (!wallpaperProbe.running) {
            root.wallpaperJsonBuf = ""
            wallpaperProbe.running = true
        }
    }

    Process {
        id: wallpaperProbe
        command: ["nuka-wallpaper", "list", "--json"]
        running: false
        stdout: SplitParser {
            onRead: function(line) { root.wallpaperJsonBuf += line + "\n" }
        }
        onExited: function(code) {
            if (code !== 0 || !root.wallpaperJsonBuf.trim()) return
            try {
                var cat = JSON.parse(root.wallpaperJsonBuf)
                if (cat.dark_wallpaper) root.wallpaperDarkUrl = "file://" + String(cat.dark_wallpaper)
                if (cat.light_wallpaper) root.wallpaperLightUrl = "file://" + String(cat.light_wallpaper)
                if (cat.slideshow) {
                    root.wallpaperSlideshow = !!cat.slideshow.enabled
                    root.wallpaperSlideshowMins = Number(cat.slideshow.interval_mins || 30)
                }
                var raw = cat.entries || []
                var mapped = []
                for (var i = 0; i < raw.length; i++) {
                    var e = raw[i]
                    mapped.push({
                        path: String(e.path || ""),
                        url: "file://" + String(e.path || ""),
                        name: String(e.name || ""),
                        tone: String(e.tone || "dark"),
                        favorite: !!e.favorite,
                        active_dark: !!e.active_dark,
                        active_light: !!e.active_light
                    })
                }
                root.wallpaperEntries = mapped
            } catch (e) {}
        }
    }

    FileView {
        id: configWatcher
        path: Quickshell.shellDir + "/shell-config.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.shellConfig = JSON.parse(text())
            } catch (e) {
                console.warn("Invalid shell-config.json:", e)
            }
        }
    }

    // Watch $XDG_RUNTIME_DIR/nuka/osd.json emitted by nuka-osd / media / theme / proxy hotkeys
    FileView {
        id: osdWatcher
        path: root.runtimeNukaDir + "/osd.json"
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: function() {}
        onLoaded: {
            var raw = (text() || "").trim()
            if (!root.osdBootstrapped) {
                root.osdBootstrapped = true
                return
            }
            if (raw.length === 0) return
            try {
                var data = JSON.parse(raw)
                var kind = String(data.kind || data.icon || data.type || "volume")
                if (kind === "volume-muted") kind = "mute"
                var muted = !!data.muted
                if (muted && kind === "volume") kind = "mute"
                var val = data.value !== undefined ? Number(data.value) : (data.percent !== undefined ? Number(data.percent) : 0)
                var showBar = data.show_bar !== undefined
                    ? !!data.show_bar
                    : (data.showBar !== undefined ? !!data.showBar : (kind === "volume" || kind === "mute" || kind === "brightness"))
                var label = String(data.label || "")
                var valueText = String(data.value_text || data.text || "")
                if (kind === "volume" || kind === "mute") {
                    root.volumeMuted = muted || kind === "mute"
                    if (!muted) root.volumePercent = Math.max(0, Math.min(100, Math.round(val)))
                } else if (kind === "brightness") {
                    root.brightnessPercent = Math.max(5, Math.min(100, Math.round(val)))
                }
                root.showOsd(kind, Math.round(val), showBar, label, valueText)
            } catch (e) {}
        }
    }

    // Watch $XDG_RUNTIME_DIR/nuka/schedd-state.json for active dynamic scheduler profile
    FileView {
        id: scheddWatcher
        path: root.runtimeNukaDir + "/schedd-state.json"
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: function() {}
        onLoaded: {
            var raw = (text() || "").trim()
            if (raw.length === 0) return
            try {
                var data = JSON.parse(raw)
                var prof = data.profile || data.power_profile || data.active_profile || data.mode
                if (prof) root.schedulerProfile = root.normalizeSchedulerProfile(prof)
            } catch (e) {}
        }
    }

    // Native Quickshell Desktop Notification Server (org.freedesktop.Notifications)
    NotificationServer {
        id: notifServer
        actionsSupported: true
        bodySupported: true

        onNotification: function(notification) {
            notification.tracked = true
            var id = "n-" + (++root.notifSeq)
            var isCritical = notification.urgency === NotificationUrgency.Critical
            var appLower = String(notification.appName || "").toLowerCase()
            var sev = isCritical ? "critical" : (appLower.indexOf("ok") >= 0 ? "ok" : "normal")

            var actLabel = ""
            var actKey = "default"
            if (notification.actions && notification.actions.length > 0) {
                actLabel = String(notification.actions[0].text || "")
                actKey = String(notification.actions[0].identifier || "default")
            }

            var cleanBody = String(notification.body || "").replace(/\s+/g, " ").trim()
            var entry = {
                id: id,
                summary: String(notification.summary || notification.appName || "NukaOS"),
                body: cleanBody,
                severity: sev,
                actionLabel: actLabel,
                actionKey: actKey,
                time: Qt.formatDateTime(new Date(), "HH:mm"),
                expiresAt: Date.now() + (isCritical ? 10000 : 6000)
            }

            var nextHistory = [entry].concat(root.notificationHistory).slice(0, 40)
            var keptIds = {}
            for (var hi = 0; hi < nextHistory.length; hi++) {
                keptIds[nextHistory[hi].id] = true
            }
            var nextLive = {}
            for (var existingId in root.liveNotifications) {
                if (keptIds[existingId]) {
                    nextLive[existingId] = root.liveNotifications[existingId]
                }
            }
            nextLive[id] = notification
            root.liveNotifications = nextLive
            root.notificationHistory = nextHistory

            if (!root.dndActive || isCritical) {
                root.activeToasts = [entry].concat(root.activeToasts).slice(0, 3)
            }
            if (!root.dndActive) {
                root.runDetached(["nuka-sound", isCritical ? "error-low" : "notify-soft"])
            }
        }
    }

    // Expire floating toasts cleanly without dismissing history
    Timer {
        interval: 1000
        running: root.activeToasts.length > 0
        repeat: true
        onTriggered: {
            var now = Date.now()
            var kept = []
            for (var i = 0; i < root.activeToasts.length; i++) {
                if ((root.activeToasts[i].expiresAt || 0) > now) {
                    kept.push(root.activeToasts[i])
                }
            }
            if (kept.length !== root.activeToasts.length) {
                root.activeToasts = kept
            }
        }
    }

    Timer {
        id: osdHideTimer
        interval: 1500
        repeat: false
        onTriggered: root.osdVisible = false
    }

    Timer {
        id: proxyWatcherRestart
        interval: 3000
        repeat: false
        onTriggered: proxyWatcher.running = true
    }

    Process {
        id: proxyWatcher
        command: ["nuka-proxy", "status", "--watch", "--json"]
        running: true
        onExited: {
            root.proxyConnected = false
            proxyWatcherRestart.restart()
        }
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var data = JSON.parse(line)
                    var wasConnected = root.proxyConnected
                    root.proxyConnected = !!data.connected
                    if (data.mode && String(data.mode).toLowerCase() !== "offline") {
                        root.proxyMode = String(data.mode)
                    }
                    root.proxyLatencyMs = Number(data.latency_ms || 0)
                    root.proxyActiveGroup = data.active_group || ""
                    root.proxyNode = data.active_node || ""
                    if (data.nodes) root.proxyNodes = data.nodes
                    if (data.groups) root.proxyGroups = data.groups
                    if (data.group_order) root.proxyGroupOrder = data.group_order
                    if (root.proxyConnected && (!wasConnected || Object.keys(root.proxyGroupNodesMap).length === 0)) {
                        root.refreshProxyGroups()
                    }
                } catch (e) {}
            }
        }
    }

    function refreshProxyGroups() {
        if (!proxyGroupsProbe.running) {
            root.proxyGroupsJsonBuf = ""
            proxyGroupsProbe.running = true
        }
    }

    Process {
        id: proxyGroupsProbe
        command: ["nuka-proxy", "groups", "--json"]
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                root.proxyGroupsJsonBuf += line + "\n"
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0 || !root.proxyGroupsJsonBuf.trim()) return
            try {
                var data = JSON.parse(root.proxyGroupsJsonBuf)
                var delays = data.node_delays || {}
                var types = data.node_types || {}
                var groups = data.groups || []
                var nodesMap = {}
                var order = []
                var sels = Object.assign({}, root.proxyGroups)
                for (var i = 0; i < groups.length; i++) {
                    var g = groups[i]
                    var gName = String(g.name || "")
                    if (!gName) continue
                    order.push(gName)
                    if (g.now) sels[gName] = String(g.now)
                    var all = g.all || []
                    var cards = []
                    for (var j = 0; j < all.length; j++) {
                        var n = String(all[j])
                        cards.push({
                            name: n,
                            delay: Number(delays[n] || 0),
                            proxy_type: String(types[n] || ""),
                            tag: ""
                        })
                    }
                    nodesMap[gName] = cards
                }
                if (order.length > 0) root.proxyGroupOrder = order
                root.proxyGroups = sels
                root.proxyGroupNodesMap = nodesMap
            } catch (e) {}
        }
    }

    // Lightweight state probe for MCP/DND flags, volume, brightness, radios, AI readiness
    Process {
        id: hudStateProbe
        command: [
            "sh", "-c",
            "dir=\"$1\"; " +
            "mcp=1; [ -f \"$dir/mcp.disabled\" ] && mcp=0; " +
            "dnd=0; [ -f \"$dir/dnd.on\" ] && dnd=1; " +
            "vol=72; mute=0; " +
            "if command -v wpctl >/dev/null 2>&1; then " +
            "  out=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true); " +
            "  case \"$out\" in *MUTED*) mute=1 ;; esac; " +
            "  v=$(printf '%s' \"$out\" | awk '{printf \"%d\", ($2+0)*100}'); [ -n \"$v\" ] && vol=$v; " +
            "fi; " +
            "bri=85; " +
            "if command -v brightnessctl >/dev/null 2>&1; then " +
            "  b=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4; exit}'); [ -n \"$b\" ] && bri=$b; " +
            "fi; " +
            "wifi=1; if command -v nmcli >/dev/null 2>&1; then [ \"$(timeout 1 nmcli radio wifi 2>/dev/null || true)\" = 'disabled' ] && wifi=0; fi; " +
            "bt=0; if systemctl is-active --quiet bluetooth 2>/dev/null && command -v bluetoothctl >/dev/null 2>&1; then bt=1; timeout 1 bluetoothctl show 2>/dev/null | grep -q 'Powered: no' && bt=0; fi; " +
            "ai='ACP Ready'; command -v orca >/dev/null 2>&1 && ! command -v nuka-ai-drawer >/dev/null 2>&1 && ai='Orca'; " +
            "printf '{\"mcp\":%s,\"dnd\":%s,\"vol\":%s,\"mute\":%s,\"bri\":%s,\"wifi\":%s,\"bt\":%s,\"ai\":\"%s\"}\\n' \"$mcp\" \"$dnd\" \"$vol\" \"$mute\" \"$bri\" \"$wifi\" \"$bt\" \"$ai\"",
            "_", root.runtimeNukaDir
        ]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var s = JSON.parse(line)
                    root.mcpActive = !!s.mcp
                    root.dndActive = !!s.dnd
                    root.volumePercent = Math.max(0, Math.min(100, Number(s.vol || 0)))
                    root.volumeMuted = !!s.mute
                    root.brightnessPercent = Math.max(5, Math.min(100, Number(s.bri || 85)))
                    root.wifiEnabled = !!s.wifi
                    root.bluetoothEnabled = !!s.bt
                    if (s.ai) root.aiStatus = String(s.ai)
                } catch (e) {}
            }
        }
    }

    Process {
        id: batteryProbe
        command: ["sh", "-c", "for b in /sys/class/power_supply/BAT*; do [ -r \"$b/capacity\" ] && cat \"$b/capacity\" && exit 0; done; echo NONE"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var t = (line || "").trim()
                root.batteryProbed = true
                if (t === "NONE" || t.length === 0) {
                    root.hasBattery = false
                } else {
                    var pct = parseInt(t, 10)
                    if (!isNaN(pct)) {
                        root.hasBattery = true
                        root.batteryPercent = Math.max(0, Math.min(100, pct))
                    }
                }
            }
        }
    }

    // Only poll battery on machines that actually have a battery (zero periodic forks on desktops/VMs)
    Timer {
        interval: 30000
        running: root.hasBattery
        repeat: true
        onTriggered: batteryProbe.running = true
    }

    // Minute-aligned clock timer when seconds aren't shown (60x fewer wakeups than 1s polling)
    Timer {
        id: clockTimer
        interval: root.clockHasSeconds ? 1000 : Math.max(250, 60000 - (Date.now() % 60000) + 50)
        running: true
        repeat: true
        onTriggered: {
            var now = new Date()
            root.clockText = Qt.formatDateTime(now, root.shellConfig.clockFormat || "ddd MMM d · HH:mm")
            root.shortClockText = Qt.formatDateTime(now, "HH:mm")
            if (!root.clockHasSeconds) {
                clockTimer.interval = Math.max(250, 60000 - (now.getTime() % 60000) + 50)
            }
        }
    }

    // ==================== TOP BAR (28px, ALL SCREENS) ====================
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: barWindow
            required property var modelData
            screen: modelData
            anchors {
                top: true
                left: true
                right: true
            }
            margins {
                top: 6
                left: 10
                right: 10
            }
            implicitHeight: root.shellConfig.barHeight || 28
            color: "transparent"

            BarContent {
                anchors.fill: parent
                isDark: NukaPalette.isDark
                fontFamily: root.uiFont
                surface0: NukaPalette.surface0
                goldPrimary: NukaPalette.goldPrimary
                textPrimary: NukaPalette.textPrimary
                textMuted: NukaPalette.textMuted
                statusOk: NukaPalette.statusOk
                statusWarn: NukaPalette.statusWarn
                statusDanger: NukaPalette.statusDanger
                logoUrl: NukaPalette.isDark
                    ? "file:///usr/share/nuka/logo/nuka-logo-flat-dark.svg"
                    : "file:///usr/share/nuka/logo/nuka-logo-flat-light.svg"
                workspacesCount: root.shellConfig.workspacesCount || 5
                activeWorkspace: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
                clockText: root.clockText
                shortClockText: root.shortClockText
                monoFont: root.monoFont
                showMediaIsland: root.pluginEnabled("nuka-media-island")
                mediaHasActive: root.mediaPlayers && root.mediaPlayers.length > 0
                mediaPlaying: !!(root.mediaActivePlayer && root.mediaActivePlayer.status === "playing")
                mediaTitle: root.mediaActivePlayer ? String(root.mediaActivePlayer.title || "") : ""
                mediaIslandOpen: root.mediaIslandVisible
                showProxyCapsule: !!root.shellConfig.showProxyCapsule && root.pluginEnabled("nuka-proxy-hud")
                proxyConnected: root.proxyConnected
                proxyMode: root.proxyMode
                proxyLatencyMs: root.proxyLatencyMs
                proxyPopupOpen: root.proxyPopupVisible
                showKanbanPill: root.pluginEnabled("nuka-kanban")
                kanbanOpenCount: root.kanbanOpenCount
                kanbanOpen: root.kanbanVisible
                showProbesPill: root.pluginEnabled("nuka-probes")
                probesOnline: root.probesOnline
                probesTotal: root.probesTotal
                probesOpen: root.probesVisible
                showPerfPill: root.pluginEnabled("nuka-perf")
                perfCpuPercent: Math.round(root.perfCpuPercent)
                perfOpen: root.perfVisible
                showWallpaperButton: root.pluginEnabled("nuka-wallpaper")
                wallpaperOpen: root.wallpaperPopoverVisible
                recordingActive: root.recordingActive
                recordingElapsed: root.recordingElapsedText
                controlCenterOpen: root.controlCenterVisible
                notificationDrawerOpen: root.notificationDrawerVisible
                notificationCount: root.notificationHistory.length
                dndActive: root.dndActive
                hasBattery: root.hasBattery
                batteryPercent: root.batteryPercent
                showBatteryPercent: !!root.shellConfig.showBatteryPercent
                glassMip4Url: root.glassMip4Url
                glassMip8Url: root.glassMip8Url
                glassMip16Url: root.glassMip16Url
                glassStageWidth: (barWindow.screen && barWindow.screen.width > 0) ? barWindow.screen.width : 1920
                glassStageHeight: (barWindow.screen && barWindow.screen.height > 0) ? barWindow.screen.height : 1080
                glassOffsetX: 10
                glassOffsetY: 6
                glassPyramidOpacity: root.glassPyramidOpacity
                animateTransitions: !root.isVmMode

                onLauncherClicked: root.runDetached([
                    "sh", "-c",
                    "pkill -x rofi || rofi -show combi -theme \"$HOME/.config/rofi/nuka.rasi\""
                ])
                onWorkspaceSelected: function(ws) {
                    var n = Math.max(1, Math.floor(Number(ws) || 1))
                    var current = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
                    root.closeAllPopups()
                    if (n === current) return
                    root.runDetached(["nuka-sound", "workspace-switch"])
                    Hyprland.dispatch("hl.dsp.focus({ workspace = " + n + " })")
                }
                onMediaIslandClicked: root.togglePluginPanel("media-island")
                onRecordingStopClicked: root.runDetached(["nuka-capture", "record", "stop"])
                onProxyCapsuleClicked: root.togglePluginPanel("proxy")
                onKanbanPillClicked: root.togglePluginPanel("kanban")
                onProbesPillClicked: root.togglePluginPanel("probes")
                onPerfPillClicked: root.togglePluginPanel("perf")
                onWallpaperButtonClicked: root.togglePluginPanel("wallpaper")
                onControlCenterClicked: {
                    var was = root.controlCenterVisible
                    root.closeAllPopups()
                    root.controlCenterVisible = !was
                    if (root.controlCenterVisible) hudStateProbe.running = true
                }
                onNotificationBellClicked: {
                    var was = root.notificationDrawerVisible
                    root.closeAllPopups()
                    root.notificationDrawerVisible = !was
                }
                onThemeToggleClicked: root.runDetached(["nuka-theme", "apply", "--toggle"])
            }
        }
    }

    // ==================== FLOATING PROXY QUICK POPUP ====================
    PanelWindow {
        visible: root.proxyPopupVisible
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 88
        }
        implicitWidth: proxyPop.width
        implicitHeight: proxyPop.implicitHeight
        color: "transparent"

        ProxyPopup {
            id: proxyPop
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            statusOk: NukaPalette.statusOk
            statusWarn: NukaPalette.statusWarn
            statusDanger: NukaPalette.statusDanger
            connected: root.proxyConnected
            currentMode: root.proxyMode
            activeGroup: root.proxySelectedGroup || root.proxyActiveGroup
            groupSelections: root.proxyGroups
            groupOrder: root.proxyGroupOrder
            groupNodesMap: root.proxyGroupNodesMap
            nodes: root.proxyNodes
            glassMip4Url: root.glassMip4Url
            glassMip8Url: root.glassMip8Url
            glassMip16Url: root.glassMip16Url
            glassPyramidOpacity: root.glassPyramidOpacity
            onModeSelected: function(mode) {
                root.proxyMode = mode
                root.runDetached(["nuka-proxy", "mode", mode.toLowerCase()])
                root.showOsd("proxy", 0, false, "Mihomo Core", mode)
            }
            onGroupSelected: function(groupName) {
                root.proxySelectedGroup = groupName
                root.refreshProxyGroups()
            }
            onGroupNodeSelected: function(groupName, nodeName) {
                var updated = Object.assign({}, root.proxyGroups)
                updated[groupName] = nodeName
                root.proxyGroups = updated
                root.runDetached(["nuka-proxy", "switch", groupName, nodeName])
            }
            onStartCoreRequested: {
                root.runDetached([
                    "sh", "-c",
                    "if command -v pkexec >/dev/null 2>&1 && command -v nuka-guardd >/dev/null 2>&1; then pkexec nuka-guardd service nuka-mihomo.service start; else nuka-settings-gui --tab proxy; fi"
                ])
                root.showOsd("proxy", 0, false, "Mihomo Core", root.uiLang === "zh" ? "正在启动..." : "Starting...")
            }
            onOpenRulesRequested: {
                root.proxyPopupVisible = false
                root.runDetached(["nuka-settings-gui", "--tab", "proxy"])
            }
        }
    }

    // ==================== UNIFIED LIQUID GLASS CONTROL CENTER ====================
    PanelWindow {
        visible: root.controlCenterVisible
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 10
        }
        implicitWidth: ccPop.width
        implicitHeight: ccPop.implicitHeight
        color: "transparent"

        ControlCenter {
            id: ccPop
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            statusOk: NukaPalette.statusOk
            statusDanger: NukaPalette.statusDanger
            proxyConnected: root.proxyConnected
            proxyMode: root.proxyMode
            mcpActive: root.mcpActive
            aiStatus: root.aiStatus
            schedulerProfile: root.schedulerProfile
            wifiEnabled: root.wifiEnabled
            bluetoothEnabled: root.bluetoothEnabled
            dndActive: root.dndActive
            volumePercent: root.volumePercent
            volumeMuted: root.volumeMuted
            brightnessPercent: root.brightnessPercent
            glassMip4Url: root.glassMip4Url
            glassMip8Url: root.glassMip8Url
            glassMip16Url: root.glassMip16Url
            glassPyramidOpacity: root.glassPyramidOpacity

            onProxyTileClicked: {
                root.controlCenterVisible = false
                root.proxyPopupVisible = true
            }

            onMcpToggleRequested: {
                root.mcpActive = !root.mcpActive
                root.runDetached([
                    "sh", "-c",
                    "mkdir -p \"$1\" && if [ \"$2\" = '1' ]; then rm -f \"$1/mcp.disabled\"; else touch \"$1/mcp.disabled\"; fi",
                    "_", root.runtimeNukaDir, root.mcpActive ? "1" : "0"
                ])
                root.showOsd("mcp", 0, false, "Nuka MCP", root.mcpActive ? "Active" : "Paused")
            }

            onAiAssistantClicked: {
                root.controlCenterVisible = false
                root.runDetached([
                    "sh", "-c",
                    "if command -v nuka-ai-drawer >/dev/null 2>&1; then nuka-ai-drawer; elif command -v nuka-orca-bridge >/dev/null 2>&1; then nuka-orca-bridge open; fi"
                ])
            }

            onSchedulerCycleRequested: function(nextProfile) {
                root.schedulerProfile = nextProfile
                var map = { "Quiet": "power-saver", "Auto": "balanced", "Perf": "performance" }
                root.runDetached(["powerprofilesctl", "set", map[nextProfile] || "balanced"])
                root.showOsd("scheduler", 0, false, "Scheduler", nextProfile)
            }

            onWifiToggleRequested: {
                root.wifiEnabled = !root.wifiEnabled
                root.runDetached(["nmcli", "radio", "wifi", root.wifiEnabled ? "on" : "off"])
            }

            onBluetoothToggleRequested: {
                root.bluetoothEnabled = !root.bluetoothEnabled
                root.runDetached(["bluetoothctl", "power", root.bluetoothEnabled ? "on" : "off"])
            }

            onDndToggleRequested: {
                root.dndActive = !root.dndActive
                root.runDetached([
                    "sh", "-c",
                    "mkdir -p \"$1\" && if [ \"$2\" = '1' ]; then touch \"$1/dnd.on\"; else rm -f \"$1/dnd.on\"; fi",
                    "_", root.runtimeNukaDir, root.dndActive ? "1" : "0"
                ])
                root.showOsd("dnd", 0, false, "DND", root.dndActive ? "On" : "Off")
            }

            onThemeToggleRequested: {
                root.runDetached(["nuka-theme", "apply", "--toggle"])
                root.showOsd("theme", 0, false, "Theme", NukaPalette.isDark ? "Light" : "Dark")
            }

            onVolumeChanged: function(pct) {
                root.volumeMuted = false
                root.volumePercent = pct
                root.runDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
                root.runDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", (pct / 100.0).toFixed(2)])
                root.showOsd("volume", pct, true, "", pct + "%")
            }

            onVolumeMuteToggled: {
                root.volumeMuted = !root.volumeMuted
                root.runDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
                root.showOsd(root.volumeMuted ? "mute" : "volume", root.volumeMuted ? 0 : root.volumePercent, true, "", (root.volumeMuted ? 0 : root.volumePercent) + "%")
            }

            onBrightnessChanged: function(pct) {
                root.brightnessPercent = pct
                root.runDetached(["brightnessctl", "set", pct + "%"])
                root.showOsd("brightness", pct, true, "", pct + "%")
            }
        }
    }

    // ==================== NOTIFICATION HISTORY DRAWER ====================
    PanelWindow {
        visible: root.notificationDrawerVisible
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 10
        }
        implicitWidth: notifDrawer.width
        implicitHeight: notifDrawer.implicitHeight
        color: "transparent"

        NotificationDrawer {
            id: notifDrawer
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            statusOk: NukaPalette.statusOk
            statusDanger: NukaPalette.statusDanger
            notifications: root.notificationHistory
            onClearAllRequested: root.clearAllNotifications()
            onDismissNotification: function(id) { root.dismissNotificationById(id) }
            onActionTriggered: function(id, key) { root.triggerNotificationAction(id, key) }
        }
    }

    // ==================== FLOATING NOTIFICATION TOAST STACK ====================
    PanelWindow {
        visible: root.activeToasts.length > 0 && !root.notificationDrawerVisible
        exclusionMode: ExclusionMode.Ignore
        aboveWindows: true
        anchors {
            top: true
            right: true
        }
        margins {
            top: root.controlCenterVisible ? (40 + ccPop.implicitHeight + 10) : 40
            right: 10
        }
        implicitWidth: 332
        implicitHeight: toastStack.implicitHeight
        color: "transparent"

        ColumnLayout {
            id: toastStack
            width: 332
            spacing: 10

            Repeater {
                model: root.activeToasts
                delegate: NotificationToast {
                    required property var modelData
                    isDark: NukaPalette.isDark
                    lang: root.uiLang
                    fontFamily: root.uiFont
                    monoFont: root.monoFont
                    goldPrimary: NukaPalette.goldPrimary
                    textPrimary: NukaPalette.textPrimary
                    textMuted: NukaPalette.textMuted
                    statusOk: NukaPalette.statusOk
                    statusDanger: NukaPalette.statusDanger
                    notificationId: String(modelData.id || "")
                    summary: String(modelData.summary || "")
                    body: String(modelData.body || "")
                    severity: String(modelData.severity || "normal")
                    actionLabel: String(modelData.actionLabel || "")
                    actionKey: String(modelData.actionKey || "default")
                    glassMip4Url: root.glassMip4Url
                    glassMip8Url: root.glassMip8Url
                    glassMip16Url: root.glassMip16Url
                    glassPyramidOpacity: root.glassPyramidOpacity
                    onActionClicked: function(id, key) { root.triggerNotificationAction(id, key) }
                    onDismissed: function(id) { root.dismissNotificationById(id) }
                }
            }
        }
    }

    // ==================== PLUGIN: DYNAMIC MEDIA ISLAND ====================
    PanelWindow {
        visible: root.mediaIslandVisible && root.pluginEnabled("nuka-media-island")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
        }
        margins {
            top: 34
        }
        implicitWidth: mediaIsland.width
        implicitHeight: mediaIsland.implicitHeight
        color: "transparent"

        MediaIsland {
            id: mediaIsland
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            activeId: root.mediaActiveId
            players: root.mediaPlayers
            onPlayPauseClicked: function(pid) { root.runDetached(["nuka-media", "play-pause", "-p", pid]) }
            onNextClicked: function(pid) { root.runDetached(["nuka-media", "next", "-p", pid]) }
            onPreviousClicked: function(pid) { root.runDetached(["nuka-media", "previous", "-p", pid]) }
            onShuffleClicked: function(pid) { root.runDetached(["nuka-media", "shuffle", "-p", pid]) }
            onSeekRequested: function(pid, sec) { root.runDetached(["nuka-media", "seek", String(sec), "-p", pid]) }
            onSourceSelected: function(pid) {
                root.mediaActiveId = pid
                root.runDetached(["nuka-media", "select", pid])
            }
        }
    }

    // ==================== PLUGIN: SYSTEM KANBAN BOARD ====================
    PanelWindow {
        visible: root.kanbanVisible && root.pluginEnabled("nuka-kanban")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 12
        }
        implicitWidth: kanbanPanel.width
        implicitHeight: kanbanPanel.height
        color: "transparent"

        KanbanPanel {
            id: kanbanPanel
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            githubConnected: root.kanbanGhConnected
            gitlabConnected: root.kanbanGlConnected
            tasks: root.kanbanTasks
            onAddTaskRequested: function(title) {
                root.runDetached(["sh", "-c", "nuka-kanban add \"$1\" >/dev/null 2>&1", "_", title])
                kanbanRefreshDelay.restart()
            }
            onMoveTaskRequested: function(id, col) {
                root.runDetached(["nuka-kanban", "move", id, col])
                kanbanRefreshDelay.restart()
            }
            onOpenTaskRequested: function(id) { root.runDetached(["nuka-kanban", "open", id]) }
            onSyncRequested: {
                root.runDetached(["nuka-kanban", "sync"])
                kanbanRefreshDelay.restart()
            }
            onCloseRequested: root.kanbanVisible = false
        }
    }

    Timer {
        id: kanbanRefreshDelay
        interval: 750
        repeat: false
        onTriggered: root.refreshKanban()
    }

    // ==================== PLUGIN: SERVER PROBES MONITOR ====================
    PanelWindow {
        visible: root.probesVisible && root.pluginEnabled("nuka-probes")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 12
        }
        implicitWidth: probePanel.width
        implicitHeight: probePanel.implicitHeight
        color: "transparent"

        ServerProbePanel {
            id: probePanel
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            onlineCount: root.probesOnline
            totalCount: root.probesTotal
            servers: root.probesServers
            onAddServerRequested: function(name, ep, tok, reg) {
                var args = ["nuka-probe", "add", name, ep, "--token", tok]
                if (reg && reg.length > 0) args.push("--region", reg)
                root.runDetached(args)
            }
            onCopyCfDeployRequested: function(name, reg, tok) {
                root.runDetached(["sh", "-c", "nuka-probe deploy-cmd --name \"$1\" --region \"$2\" --token \"$3\" --cf-tunnel | wl-copy && notify-send -a 'Nuka Probes' 'CF Tunnel Deploy Command Copied' \"$1\"", "_", name, reg, tok])
            }
        }
    }

    // ==================== PLUGIN: PERFORMANCE MONITOR HUD ====================
    PanelWindow {
        visible: root.perfVisible && root.pluginEnabled("nuka-perf")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 12
        }
        implicitWidth: perfPanel.width
        implicitHeight: perfPanel.implicitHeight
        color: "transparent"

        PerfMonitorPanel {
            id: perfPanel
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            cpuPercent: root.perfCpuPercent
            cpuTempC: root.perfCpuTempC
            ramUsedGib: root.perfRamUsedGib
            ramTotalGib: root.perfRamTotalGib
            ramPercent: root.perfRamPercent
            gpuPercent: root.perfGpuPercent
            gpuTempC: root.perfGpuTempC
            netRxMbs: root.perfNetRxMbs
            netTxMbs: root.perfNetTxMbs
            schedulerMode: root.perfSchedulerMode
            cpuHistory: root.perfCpuHistory
            ramHistory: root.perfRamHistory
            gpuHistory: root.perfGpuHistory
            netHistory: root.perfNetHistory
            topProcesses: root.perfTopProcesses
            onOpenBtopRequested: {
                root.perfVisible = false
                root.runDetached(["ghostty", "--title=System Monitor", "-e", "btop"])
            }
        }
    }

    // ==================== PLUGIN: WALLPAPER QUICK SWITCHER POPOVER ====================
    PanelWindow {
        visible: root.wallpaperPopoverVisible && root.pluginEnabled("nuka-wallpaper")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            right: true
        }
        margins {
            top: 40
            right: 12
        }
        implicitWidth: wpPop.width
        implicitHeight: wpPop.implicitHeight
        color: "transparent"

        WallpaperPopover {
            id: wpPop
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            darkWallpaperUrl: root.wallpaperDarkUrl
            lightWallpaperUrl: root.wallpaperLightUrl
            slideshowEnabled: root.wallpaperSlideshow
            slideshowMins: root.wallpaperSlideshowMins
            wallpapers: root.wallpaperEntries
            onWallpaperSelected: function(path, mode) {
                root.runDetached(["nuka-wallpaper", "apply", path, "--mode", mode])
                wpRefreshDelay.restart()
            }
            onFavoriteToggled: function(path) {
                root.runDetached(["nuka-wallpaper", "favorite", path])
                wpRefreshDelay.restart()
            }
            onNextWallpaperRequested: {
                root.runDetached(["nuka-wallpaper", "next", "--mode", NukaPalette.isDark ? "dark" : "light"])
                wpRefreshDelay.restart()
            }
            onRandomWallpaperRequested: {
                root.runDetached(["nuka-wallpaper", "next", "--random", "--mode", NukaPalette.isDark ? "dark" : "light"])
                wpRefreshDelay.restart()
            }
            onOpenStudioRequested: {
                root.wallpaperPopoverVisible = false
                root.runDetached(["nuka-wallpaper-gui"])
            }
        }
    }

    Timer {
        id: wpRefreshDelay
        interval: 450
        repeat: false
        onTriggered: root.refreshWallpapers()
    }

    // ==================== PLUGIN: BOTTOM ARCHITECTURAL NUKA DOCK ====================
    PanelWindow {
        visible: root.pluginEnabled("nuka-dock")
        exclusionMode: ExclusionMode.Ignore
        anchors {
            bottom: true
        }
        margins {
            bottom: 8
        }
        implicitWidth: nukaDock.width
        implicitHeight: nukaDock.height
        color: "transparent"

        NukaDock {
            id: nukaDock
            isDark: NukaPalette.isDark
            lang: root.uiLang
            fontFamily: root.uiFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            animateTransitions: !root.isVmMode
            showKanban: root.pluginEnabled("nuka-kanban")
            showProbes: root.pluginEnabled("nuka-probes")
            showPerf: root.pluginEnabled("nuka-perf")
            showCapture: root.pluginEnabled("nuka-capture-hud")
            showWallpaper: root.pluginEnabled("nuka-wallpaper")
            onItemActivated: function(itemId, kind) {
                root.runDetached(["nuka-sound", "dock-click"])
                if (itemId === "launcher") {
                    root.runDetached(["sh", "-c", "pkill -x rofi || rofi -show combi -theme \"$HOME/.config/rofi/nuka.rasi\""])
                } else if (itemId === "files") {
                    root.runDetached(["nuka-files-gui"])
                } else if (itemId === "terminal") {
                    root.runDetached(["ghostty"])
                } else if (itemId === "browser") {
                    root.runDetached(["zen-browser"])
                } else if (itemId === "mail") {
                    root.runDetached(["nuka-mail-gui"])
                } else if (itemId === "player") {
                    root.runDetached(["nuka-player-gui"])
                } else if (itemId === "settings") {
                    root.runDetached(["nuka-settings-gui"])
                } else if (itemId === "kanban" || itemId === "probes" || itemId === "perf") {
                    root.togglePluginPanel(itemId)
                } else if (itemId === "capture") {
                    root.runDetached(["nuka-capture", "shot", "region", "--bar"])
                } else if (itemId === "wallpaper") {
                    root.runDetached(["nuka-wallpaper-gui"])
                }
            }
        }
    }

    // ==================== BOTTOM FLOATING CAPSULE OSD ====================
    PanelWindow {
        visible: root.osdVisible
        exclusionMode: ExclusionMode.Ignore
        aboveWindows: true
        anchors {
            bottom: true
        }
        margins {
            bottom: root.pluginEnabled("nuka-dock") ? 68 : 34
        }
        implicitWidth: osdCap.width
        implicitHeight: osdCap.height
        color: "transparent"

        OsdCapsule {
            id: osdCap
            isDark: NukaPalette.isDark
            fontFamily: root.uiFont
            monoFont: root.monoFont
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            kind: root.osdKind
            value: root.osdValue
            showBar: root.osdShowBar
            label: root.osdLabel
            valueText: root.osdValueText
            glassMip4Url: root.glassMip4Url
            glassMip8Url: root.glassMip8Url
            glassMip16Url: root.glassMip16Url
            glassPyramidOpacity: root.glassPyramidOpacity
        }
    }
}
