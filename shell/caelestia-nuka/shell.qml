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
                isDark: Palette.isDark
                fontFamily: Palette.fontSans
                surface0: Palette.surface0
                goldPrimary: Palette.goldPrimary
                textPrimary: Palette.textPrimary
                textMuted: Palette.textMuted
                statusOk: Palette.statusOk
                statusWarn: Palette.statusWarn
                statusDanger: Palette.statusDanger
                logoUrl: Palette.isDark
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
                showBatteryPercent: !!root.shellConfig.showBatteryPercent

                onLauncherClicked: root.runDetached(["rofi", "-show", "drun", "-theme", Quickshell.env("HOME") + "/.config/rofi/nuka.rasi"])
                onWorkspaceSelected: function(ws) { Hyprland.dispatch("workspace " + ws) }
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
            isDark: Palette.isDark
            fontFamily: Palette.fontSans
            monoFont: Palette.fontMono
            goldPrimary: Palette.goldPrimary
            textPrimary: Palette.textPrimary
            textMuted: Palette.textMuted
            statusOk: Palette.statusOk
            statusWarn: Palette.statusWarn
            statusDanger: Palette.statusDanger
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
            isDark: Palette.isDark
            fontFamily: Palette.fontSans
            goldPrimary: Palette.goldPrimary
            textPrimary: Palette.textPrimary
            textMuted: Palette.textMuted
            onPowerProfileSelected: function(prof) {
                var map = { "Quiet": "power-saver", "Balanced": "balanced", "Perf": "performance" }
                root.runDetached(["powerprofilesctl", "set", map[prof] || "balanced"])
            }
            onThemeToggleRequested: root.runDetached(["nuka-theme", "apply", "--toggle"])
        }
    }
}
