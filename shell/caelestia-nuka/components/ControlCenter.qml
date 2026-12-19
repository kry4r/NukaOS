import QtQuick
import QtQuick.Layouts

Rectangle {
    id: cc

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#A2A2B0" : "#575763"
    property color statusOk: "#46AE6B"
    property color statusDanger: "#D96B6B"

    // Refined secondary accent palette (Muted Sage-Jade & Cool Titanium-Slate Blue)
    readonly property color sageAccent: isDark ? "#56A888" : "#2D7A5E"
    readonly property color sageBgTop: isDark ? Qt.rgba(0.098, 0.160, 0.138, 0.90) : Qt.rgba(0.914, 0.961, 0.941, 0.94)
    readonly property color sageBgBot: isDark ? Qt.rgba(0.078, 0.125, 0.110, 0.93) : Qt.rgba(0.878, 0.941, 0.914, 0.96)
    readonly property color sageBorder: isDark ? "#2D594B" : "#9ACBB7"

    readonly property color slateAccent: isDark ? "#6D94B8" : "#3C648A"
    readonly property color slateBgTop: isDark ? Qt.rgba(0.098, 0.133, 0.176, 0.90) : Qt.rgba(0.922, 0.949, 0.976, 0.94)
    readonly property color slateBgBot: isDark ? Qt.rgba(0.078, 0.106, 0.145, 0.93) : Qt.rgba(0.886, 0.925, 0.961, 0.96)
    readonly property color slateBorder: isDark ? "#2E455E" : "#A3BDD6"

    // Productized NukaOS v2.0 live states
    property bool proxyConnected: true
    property string proxyMode: "Rule"
    property bool mcpActive: true
    property string aiStatus: "ACP Ready"
    property string schedulerProfile: "Auto"

    // Utility toggles & sliders
    property bool wifiEnabled: true
    property bool bluetoothEnabled: true
    property bool dndActive: false
    property int volumePercent: 72
    property bool volumeMuted: false
    property int brightnessPercent: 85

    signal proxyTileClicked()
    signal mcpToggleRequested()
    signal aiAssistantClicked()
    signal schedulerCycleRequested(string nextProfile)
    signal wifiToggleRequested()
    signal bluetoothToggleRequested()
    signal dndToggleRequested()
    signal themeToggleRequested()
    signal volumeChanged(int pct)
    signal volumeMuteToggled()
    signal brightnessChanged(int pct)

    function t(en, zh) {
        return cc.lang === "zh" ? zh : en
    }

    function localizedProxyMode() {
        if (!cc.proxyConnected) return t("Offline", "离线")
        var m = String(cc.proxyMode || "Rule").toLowerCase()
        if (m === "global") return t("Global", "全局")
        if (m === "direct") return t("Direct", "直连")
        return t("Rule", "规则")
    }

    function localizedScheduler() {
        var p = String(cc.schedulerProfile || "Auto").toLowerCase()
        if (p === "perf" || p === "performance") return t("Perf", "性能")
        if (p === "quiet" || p === "power-saver") return t("Quiet", "静音")
        return t("Auto", "自动")
    }

    function nextSchedulerProfile() {
        var p = String(cc.schedulerProfile || "Auto").toLowerCase()
        if (p === "auto" || p === "balanced") return "Perf"
        if (p === "perf" || p === "performance") return "Quiet"
        return "Auto"
    }

    function isSchedulerPerf() {
        var p = String(cc.schedulerProfile || "Auto").toLowerCase()
        return p === "perf" || p === "performance"
    }

    function localizedAiStatus() {
        if (cc.lang !== "zh") return cc.aiStatus || "ACP Ready"
        var s = String(cc.aiStatus || "ACP Ready")
        if (s.toLowerCase() === "acp ready") return "ACP 就绪"
        if (s.toLowerCase() === "offline") return "离线"
        return s
    }

    function isAiReady() {
        var s = String(cc.aiStatus || "").toLowerCase()
        return s.length > 0 && s !== "offline"
    }

    // Multi-scale 4x/8x/16x frosted glass pyramid props
    property string glassMip4Url: ""
    property string glassMip8Url: ""
    property string glassMip16Url: ""
    property real glassStageWidth: 1280
    property real glassStageHeight: 720
    property real glassOffsetX: 944
    property real glassOffsetY: 46
    property real glassPyramidOpacity: 1.0

    width: 324
    implicitHeight: ccCol.implicitHeight + 28
    radius: 12
    color: "transparent"

    // Architectural Etched Matte Glass shell (4x/8x/16x Gaussian pyramid + bottom-up progressive grounding)
    NukaGlassSurface {
        anchors.fill: parent
        isDark: cc.isDark
        mip4Url: cc.glassMip4Url
        mip8Url: cc.glassMip8Url
        mip16Url: cc.glassMip16Url
        stageWidth: cc.glassStageWidth
        stageHeight: cc.glassStageHeight
        offsetX: cc.glassOffsetX
        offsetY: cc.glassOffsetY
        radius: cc.radius
        weight4: 0.14
        weight8: 0.34
        pyramidOpacity: cc.glassPyramidOpacity
        veilColor: cc.isDark ? "#0D0D13" : "#F7F6F3"
        veilOpacity: cc.isDark ? 0.75 : 0.77
        borderColor: cc.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: cc.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
        progressiveBottom: true
        progressiveHeightRatio: 0.32
        progressiveStrength: 0.16
    }

    // Reusable 2x2 tile delegate: calm elevated matte + subtle Sage-Jade / Titanium-Slate secondary accent
    component QuickTile: Item {
        id: tile

        property string titleText: ""
        property string statusText: ""
        property string iconNeutralLight: ""
        property string iconNeutralDark: ""
        property string iconAccentDarkBg: ""
        property string iconAccentLightBg: ""
        property bool active: false
        property string accentTone: "sage" // "sage" | "slate"
        property bool showStatusDot: false
        property color statusDotColor: cc.sageAccent

        signal clicked()

        readonly property bool isSage: accentTone === "sage"
        readonly property color resolvedAccent: isSage ? cc.sageAccent : cc.slateAccent

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 84

        // Neutral matte inactive surface
        Rectangle {
            anchors.fill: parent
            radius: 12
            visible: !tile.active
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: cc.isDark
                        ? (tileArea.containsMouse ? Qt.rgba(0.22, 0.225, 0.26, 0.72) : Qt.rgba(0.175, 0.180, 0.212, 0.66))
                        : (tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.94) : Qt.rgba(1, 1, 1, 0.82))
                }
                GradientStop {
                    position: 1.0
                    color: cc.isDark
                        ? (tileArea.containsMouse ? Qt.rgba(0.155, 0.160, 0.19, 0.78) : Qt.rgba(0.125, 0.128, 0.156, 0.74))
                        : (tileArea.containsMouse ? Qt.rgba(0.945, 0.948, 0.97, 0.95) : Qt.rgba(0.935, 0.938, 0.96, 0.88))
                }
            }
            border.width: 1
            border.color: cc.isDark
                ? (tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                : (tileArea.containsMouse ? Qt.rgba(0, 0, 0, 0.15) : Qt.rgba(0, 0, 0, 0.09))
        }

        // Active calm elevated matte + subtle Sage-Jade surface
        Rectangle {
            anchors.fill: parent
            radius: 12
            visible: tile.active && tile.isSage
            gradient: Gradient {
                GradientStop { position: 0.0; color: cc.sageBgTop }
                GradientStop { position: 1.0; color: cc.sageBgBot }
            }
            border.width: 1
            border.color: cc.sageBorder

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 11
                color: tileArea.containsMouse
                    ? (cc.isDark ? Qt.rgba(0.34, 0.66, 0.53, 0.10) : Qt.rgba(0.18, 0.48, 0.37, 0.06))
                    : "transparent"
            }
        }

        // Active calm elevated matte + subtle Titanium-Slate Blue surface
        Rectangle {
            anchors.fill: parent
            radius: 12
            visible: tile.active && !tile.isSage
            gradient: Gradient {
                GradientStop { position: 0.0; color: cc.slateBgTop }
                GradientStop { position: 1.0; color: cc.slateBgBot }
            }
            border.width: 1
            border.color: cc.slateBorder

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 11
                color: tileArea.containsMouse
                    ? (cc.isDark ? Qt.rgba(0.43, 0.58, 0.72, 0.10) : Qt.rgba(0.24, 0.39, 0.54, 0.06))
                    : "transparent"
            }
        }

        // Crisp subtle indicator dot with soft halo ring
        Item {
            visible: tile.showStatusDot
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 9
            anchors.rightMargin: 9
            width: 12
            height: 12

            Rectangle {
                anchors.centerIn: parent
                width: 12
                height: 12
                radius: 6
                color: Qt.rgba(tile.statusDotColor.r, tile.statusDotColor.g, tile.statusDotColor.b, cc.isDark ? 0.24 : 0.18)
            }

            Rectangle {
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: tile.statusDotColor
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 13
            anchors.rightMargin: 12
            anchors.topMargin: 12
            anchors.bottomMargin: 11
            spacing: 0

            Image {
                Layout.preferredWidth: 21
                Layout.preferredHeight: 21
                sourceSize: Qt.size(42, 42)
                source: tile.active
                    ? (cc.isDark ? tile.iconAccentDarkBg : tile.iconAccentLightBg)
                    : (cc.isDark ? tile.iconNeutralLight : tile.iconNeutralDark)
                fillMode: Image.PreserveAspectFit
                smooth: true
                opacity: 0.95
            }

            Item { Layout.fillHeight: true }

            Text {
                Layout.fillWidth: true
                text: tile.titleText
                color: cc.textPrimary
                font.family: cc.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 2
                text: tile.statusText
                color: tile.active ? tile.resolvedAccent : cc.textMuted
                font.family: cc.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    // Reusable interactive brushed-gold linear slider capsule
    component SliderCapsule: Rectangle {
        id: sliderRow

        property string iconSource: ""
        property int value: 72
        property int minValue: 0
        property bool iconClickable: false

        signal valueEdited(int pct)
        signal iconClicked()

        function updateFromX(mouseX) {
            var ratio = Math.max(0.0, Math.min(1.0, mouseX / Math.max(1, trackBg.width)))
            var pct = Math.round(ratio * 100)
            if (pct < sliderRow.minValue) pct = sliderRow.minValue
            if (pct !== sliderRow.value) {
                // Emit signal without imperatively overwriting `sliderRow.value` so the QML binding stays intact
                sliderRow.valueEdited(pct)
            }
        }

        Layout.fillWidth: true
        Layout.preferredHeight: 34
        radius: 10
        color: cc.isDark ? Qt.rgba(0.165, 0.170, 0.200, 0.64) : Qt.rgba(1, 1, 1, 0.82)
        border.width: 1
        border.color: cc.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 12
            spacing: 10

            Item {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 24

                Image {
                    anchors.centerIn: parent
                    width: 15
                    height: 15
                    sourceSize: Qt.size(30, 30)
                    source: sliderRow.iconSource
                    opacity: 0.88
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: sliderRow.iconClickable
                    cursorShape: sliderRow.iconClickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: sliderRow.iconClicked()
                }
            }

            Item {
                id: trackHitbox
                Layout.fillWidth: true
                Layout.preferredHeight: 26

                Rectangle {
                    id: trackBg
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 5
                    radius: 2.5
                    color: cc.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.11)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(sliderRow.value > 0 ? 5 : 0, parent.width * (Math.max(0, Math.min(100, sliderRow.value)) / 100.0))
                        radius: 2.5
                        color: cc.isDark ? "#DCE1EC" : "#2D3240"
                    }

                    // Crisp elevated circular slider thumb
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (Math.max(0, Math.min(100, sliderRow.value)) / 100.0) - width / 2))
                        width: 13
                        height: 13
                        radius: 6.5
                        color: "#FFFFFF"
                        border.width: 1
                        border.color: cc.isDark ? "#4A5266" : "#B8BECC"
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: function(mouse) { sliderRow.updateFromX(mouse.x) }
                    onPositionChanged: function(mouse) {
                        if (pressed) sliderRow.updateFromX(mouse.x)
                    }
                }
            }

            Text {
                Layout.preferredWidth: 34
                horizontalAlignment: Text.AlignRight
                text: sliderRow.value + "%"
                color: cc.textPrimary
                font.family: cc.monoFont
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }
    }

    ColumnLayout {
        id: ccCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        // ==================== 2x2 PRODUCTIZED NUKAOS QUICK TILES ====================
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 10

            // 1. Mihomo TUN -> Muted Sage-Jade when active
            QuickTile {
                titleText: "Mihomo TUN"
                statusText: cc.localizedProxyMode()
                iconNeutralLight: "../icons/router.svg"
                iconNeutralDark: "../icons/router-dark.svg"
                iconAccentDarkBg: "../icons/router-sage.svg"
                iconAccentLightBg: "../icons/router-sage-dark.svg"
                active: cc.proxyConnected
                accentTone: "sage"
                showStatusDot: true
                statusDotColor: cc.proxyConnected ? cc.sageAccent : cc.statusDanger
                onClicked: cc.proxyTileClicked()
            }

            // 2. Nuka MCP -> Muted Sage-Jade when active
            QuickTile {
                titleText: "Nuka MCP"
                statusText: cc.mcpActive ? cc.t("Active", "运行中") : cc.t("Paused", "已暂停")
                iconNeutralLight: "../icons/mcp-chip.svg"
                iconNeutralDark: "../icons/mcp-chip-dark.svg"
                iconAccentDarkBg: "../icons/mcp-chip-sage.svg"
                iconAccentLightBg: "../icons/mcp-chip-sage-dark.svg"
                active: cc.mcpActive
                accentTone: "sage"
                showStatusDot: cc.mcpActive
                statusDotColor: cc.sageAccent
                onClicked: cc.mcpToggleRequested()
            }

            // 3. AI Assistant -> Cool Titanium-Slate Blue when ready
            QuickTile {
                titleText: cc.t("AI Assistant", "AI 助手")
                statusText: cc.localizedAiStatus()
                iconNeutralLight: "../icons/sparkles.svg"
                iconNeutralDark: "../icons/sparkles-dark.svg"
                iconAccentDarkBg: "../icons/sparkles-slate.svg"
                iconAccentLightBg: "../icons/sparkles-slate-dark.svg"
                active: cc.isAiReady()
                accentTone: "slate"
                showStatusDot: cc.isAiReady()
                statusDotColor: cc.slateAccent
                onClicked: cc.aiAssistantClicked()
            }

            // 4. Scheduler -> Calm neutral in Auto/Quiet, Cool Titanium-Slate in Perf
            QuickTile {
                titleText: cc.t("Scheduler", "性能调度")
                statusText: cc.localizedScheduler()
                iconNeutralLight: "../icons/gauge.svg"
                iconNeutralDark: "../icons/gauge-dark.svg"
                iconAccentDarkBg: "../icons/gauge-slate.svg"
                iconAccentLightBg: "../icons/gauge-slate-dark.svg"
                active: cc.isSchedulerPerf()
                accentTone: "slate"
                showStatusDot: cc.isSchedulerPerf()
                statusDotColor: cc.slateAccent
                onClicked: cc.schedulerCycleRequested(cc.nextSchedulerProfile())
            }
        }

        // ==================== COMPACT UTILITY PILL ROW ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Left paired pill: Wi-Fi (Sage-Jade active) | Bluetooth (Titanium-Slate active)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 32
                radius: 10
                color: cc.isDark ? Qt.rgba(0.165, 0.170, 0.200, 0.64) : Qt.rgba(1, 1, 1, 0.82)
                border.width: 1
                border.color: cc.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 3
                    anchors.rightMargin: 3
                    spacing: 0

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 62
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 8
                        color: wifiArea.containsMouse
                            ? (cc.isDark ? Qt.rgba(0.34, 0.66, 0.53, 0.14) : Qt.rgba(0.18, 0.48, 0.37, 0.10))
                            : "transparent"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                sourceSize: Qt.size(24, 24)
                                source: cc.wifiEnabled
                                    ? (cc.isDark ? "../icons/wifi-sage.svg" : "../icons/wifi-sage-dark.svg")
                                    : (cc.isDark ? "../icons/wifi.svg" : "../icons/wifi-dark.svg")
                                opacity: cc.wifiEnabled ? 0.96 : 0.42
                            }
                            Text {
                                text: "Wi-Fi"
                                color: cc.wifiEnabled ? cc.textPrimary : cc.textMuted
                                font.family: cc.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: wifiArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.wifiToggleRequested()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 14
                        Layout.alignment: Qt.AlignVCenter
                        color: cc.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 8
                        color: btArea.containsMouse
                            ? (cc.isDark ? Qt.rgba(0.43, 0.58, 0.72, 0.14) : Qt.rgba(0.24, 0.39, 0.54, 0.10))
                            : "transparent"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                sourceSize: Qt.size(24, 24)
                                source: cc.bluetoothEnabled
                                    ? (cc.isDark ? "../icons/bluetooth-slate.svg" : "../icons/bluetooth-slate-dark.svg")
                                    : (cc.isDark ? "../icons/bluetooth.svg" : "../icons/bluetooth-dark.svg")
                                opacity: cc.bluetoothEnabled ? 0.96 : 0.42
                            }
                            Text {
                                text: cc.t("Bluetooth", "蓝牙")
                                color: cc.bluetoothEnabled ? cc.textPrimary : cc.textMuted
                                font.family: cc.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: btArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.bluetoothToggleRequested()
                        }
                    }
                }
            }

            // Right paired pill: DND | Light/Dark Mode
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 32
                radius: 10
                color: cc.isDark ? Qt.rgba(0.165, 0.170, 0.200, 0.64) : Qt.rgba(1, 1, 1, 0.82)
                border.width: 1
                border.color: cc.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 3
                    anchors.rightMargin: 3
                    spacing: 0

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 56
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 8
                        color: cc.dndActive
                            ? (cc.isDark ? Qt.rgba(0.43, 0.58, 0.72, 0.22) : Qt.rgba(0.24, 0.39, 0.54, 0.14))
                            : (dndArea.containsMouse ? (cc.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                sourceSize: Qt.size(24, 24)
                                source: cc.dndActive
                                    ? (cc.isDark ? "../icons/dnd-gold.svg" : "../icons/dnd-gold-dark.svg")
                                    : (cc.isDark ? "../icons/dnd.svg" : "../icons/dnd-dark.svg")
                                opacity: cc.dndActive ? 1.0 : 0.78
                            }
                            Text {
                                text: cc.t("DND", "勿扰")
                                color: cc.dndActive ? cc.goldPrimary : cc.textPrimary
                                font.family: cc.fontFamily
                                font.pixelSize: 10
                                font.weight: cc.dndActive ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: dndArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.dndToggleRequested()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 14
                        Layout.alignment: Qt.AlignVCenter
                        color: cc.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        radius: 8
                        color: themePillArea.containsMouse
                            ? (cc.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06))
                            : "transparent"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                sourceSize: Qt.size(24, 24)
                                source: cc.isDark ? "../icons/theme-sun-gold.svg" : "../icons/theme-moon-gold-dark.svg"
                                opacity: 0.90
                            }
                            Text {
                                text: cc.isDark ? cc.t("Light Mode", "浅色") : cc.t("Dark Mode", "深色")
                                color: cc.textPrimary
                                font.family: cc.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: themePillArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.themeToggleRequested()
                        }
                    }
                }
            }
        }

        // ==================== INTERACTIVE VOLUME SLIDER ====================
        SliderCapsule {
            iconSource: (cc.volumeMuted || cc.volumePercent <= 0)
                ? (cc.isDark ? "../icons/volume-mute.svg" : "../icons/volume-mute-dark.svg")
                : (cc.isDark ? "../icons/volume.svg" : "../icons/volume-dark.svg")
            value: cc.volumeMuted ? 0 : cc.volumePercent
            minValue: 0
            iconClickable: true
            onIconClicked: cc.volumeMuteToggled()
            onValueEdited: function(pct) {
                cc.volumeChanged(pct)
            }
        }

        // ==================== INTERACTIVE BRIGHTNESS SLIDER ====================
        SliderCapsule {
            iconSource: cc.isDark ? "../icons/brightness.svg" : "../icons/brightness-dark.svg"
            value: cc.brightnessPercent
            minValue: 5
            onValueEdited: function(pct) {
                cc.brightnessChanged(pct)
            }
        }
    }
}
