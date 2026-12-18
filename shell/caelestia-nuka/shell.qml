import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "theme"
import "components"

ShellRoot {
    id: root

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
    property string proxyNode: ""
    property var proxyNodes: []
    property var proxyGroups: ({})
    property bool proxyPopupVisible: false
    property bool controlCenterVisible: false
    property bool hasBattery: false
    property int batteryPercent: 0
    property string clockText: Qt.formatDateTime(new Date(), shellConfig.clockFormat || "ddd MMM d · HH:mm")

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

    Process {
        id: proxyWatcher
        command: ["nuka-proxy", "status", "--watch", "--json"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.trim().length === 0) return
                try {
                    var data = JSON.parse(line)
                    root.proxyConnected = !!data.connected
                    root.proxyMode = data.mode || "Rule"
                    root.proxyLatencyMs = Number(data.latency_ms || 0)
                    root.proxyNode = data.active_node || ""
                    if (data.nodes) root.proxyNodes = data.nodes
                    if (data.groups) root.proxyGroups = data.groups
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

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: batteryProbe.running = true
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.clockText = Qt.formatDateTime(new Date(), root.shellConfig.clockFormat || "ddd MMM d · HH:mm")
    }

    function runDetached(cmd) {
        Quickshell.execDetached(cmd)
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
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
                fontFamily: String(NukaPalette.fontSans || "Inter").split(",")[0].trim()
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
                showProxyCapsule: !!root.shellConfig.showProxyCapsule
                proxyConnected: root.proxyConnected
                proxyMode: root.proxyMode
                proxyLatencyMs: root.proxyLatencyMs
                proxyPopupOpen: root.proxyPopupVisible
                hasBattery: root.hasBattery
                batteryPercent: root.batteryPercent
                showBatteryPercent: !!root.shellConfig.showBatteryPercent

                onLauncherClicked: root.runDetached(["rofi", "-show", "drun", "-theme", Quickshell.env("HOME") + "/.config/rofi/nuka.rasi"])
                onWorkspaceSelected: function(ws) { root.runDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + ws + " })"]) }
                onProxyCapsuleClicked: {
                    root.controlCenterVisible = false
                    root.proxyPopupVisible = !root.proxyPopupVisible
                }
                onControlCenterClicked: {
                    root.proxyPopupVisible = false
                    root.controlCenterVisible = !root.controlCenterVisible
                }
                onThemeToggleClicked: root.runDetached(["nuka-theme", "apply", "--toggle"])
            }
        }
    }

    // Floating Proxy Quick Popup anchored top-right
    PanelWindow {
        visible: root.proxyPopupVisible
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
            fontFamily: String(NukaPalette.fontSans || "Inter").split(",")[0].trim()
            monoFont: String(NukaPalette.fontMono || "JetBrains Mono").split(",")[0].trim()
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            statusOk: NukaPalette.statusOk
            statusWarn: NukaPalette.statusWarn
            statusDanger: NukaPalette.statusDanger
            connected: root.proxyConnected
            currentMode: root.proxyMode
            groupSelections: root.proxyGroups
            nodes: root.proxyNodes.length > 0 ? root.proxyNodes : [
                { name: "US-Clean · 01", delay: 112, tag: "" },
                { name: "Tokyo · 01", delay: 38, tag: "" },
                { name: "Hong Kong · 02", delay: 26, tag: "" },
                { name: "Singapore · 01", delay: 54, tag: "" },
                { name: "Auto", delay: 26, tag: "" },
                { name: "Direct", delay: 0, tag: "Local" }
            ]
            onModeSelected: function(mode) {
                root.runDetached(["nuka-proxy", "mode", mode.toLowerCase()])
            }
            onGroupNodeSelected: function(groupName, nodeName) {
                root.runDetached(["nuka-proxy", "switch", groupName, nodeName])
            }
            onOpenRulesRequested: {
                root.proxyPopupVisible = false
                root.runDetached(["nuka-settings-gui", "--tab", "proxy"])
            }
        }
    }

    // Floating Control Center anchored top-right
    PanelWindow {
        visible: root.controlCenterVisible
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
            fontFamily: String(NukaPalette.fontSans || "Inter").split(",")[0].trim()
            goldPrimary: NukaPalette.goldPrimary
            textPrimary: NukaPalette.textPrimary
            textMuted: NukaPalette.textMuted
            onPowerProfileSelected: function(prof) {
                var map = { "Quiet": "power-saver", "Balanced": "balanced", "Perf": "performance" }
                root.runDetached(["powerprofilesctl", "set", map[prof] || "balanced"])
            }
            onThemeToggleRequested: root.runDetached(["nuka-theme", "apply", "--toggle"])
        }
    }
}
