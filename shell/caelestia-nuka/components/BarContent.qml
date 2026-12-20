import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar

    property bool isDark: true
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color surface0: isDark ? "#0C0C10" : "#F6F6FA"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#626270"
    property color statusOk: isDark ? "#46AE6B" : "#2E8550"
    property color statusWarn: isDark ? "#D98245" : "#B86327"
    property color statusDanger: isDark ? "#D95B5B" : "#B54545"

    property string logoUrl: ""
    property int workspacesCount: 5
    property int activeWorkspace: 1
    property string clockText: "Fri Dec 18 · 19:42"
    property string shortClockText: "19:42"

    // Plugin-mounted Dynamic Media Island Center Pill
    property bool showMediaIsland: true
    property bool mediaHasActive: false
    property bool mediaPlaying: false
    property string mediaTitle: ""
    property bool mediaIslandOpen: false

    // Plugin-mounted Right Bar Status Pills
    property bool showProxyCapsule: true
    property bool proxyConnected: true
    property string proxyMode: "Rule"
    property int proxyLatencyMs: 38
    property bool proxyPopupOpen: false

    property bool showKanbanPill: true
    property int kanbanOpenCount: 0
    property bool kanbanOpen: false

    property bool showProbesPill: true
    property int probesOnline: 0
    property int probesTotal: 0
    property bool probesOpen: false

    property bool showPerfPill: true
    property int perfCpuPercent: 0
    property bool perfOpen: false

    property bool showWallpaperButton: true
    property bool wallpaperOpen: false

    // Active screen-recording capsule (`nuka-capture`)
    property bool recordingActive: false
    property string recordingElapsed: "00:00"

    property bool controlCenterOpen: false
    property bool notificationDrawerOpen: false
    property int notificationCount: 0
    property bool dndActive: false
    property bool hasBattery: false
    property int batteryPercent: 94
    property bool showBatteryPercent: true

    // Multi-scale glass compatibility props
    property string glassMip4Url: ""
    property string glassMip8Url: ""
    property string glassMip16Url: ""
    property real glassStageWidth: 1280
    property real glassStageHeight: 720
    property real glassOffsetX: 12
    property real glassOffsetY: 8
    property real glassPyramidOpacity: 1.0
    property bool animateTransitions: true

    signal launcherClicked()
    signal workspaceSelected(int idx)
    signal mediaIslandClicked()
    signal recordingStopClicked()
    signal proxyCapsuleClicked()
    signal kanbanPillClicked()
    signal probesPillClicked()
    signal perfPillClicked()
    signal wallpaperButtonClicked()
    signal controlCenterClicked()
    signal notificationBellClicked()
    signal themeToggleClicked()

    height: 28
    radius: 8
    color: "transparent"
    border.width: 0

    // Architectural Etched Matte Glass Bar
    NukaGlassSurface {
        anchors.fill: parent
        isDark: bar.isDark
        mip4Url: bar.glassMip4Url
        mip8Url: bar.glassMip8Url
        mip16Url: bar.glassMip16Url
        stageWidth: bar.glassStageWidth
        stageHeight: bar.glassStageHeight
        offsetX: bar.glassOffsetX
        offsetY: bar.glassOffsetY
        radius: bar.radius
        weight4: 0.22
        weight8: 0.38
        pyramidOpacity: bar.glassPyramidOpacity
        veilColor: bar.isDark ? "#0C0C11" : "#F7F6F3"
        veilOpacity: bar.isDark ? 0.78 : 0.82
        borderColor: bar.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
        topHairlineColor: bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
    }

    // ==================== LEFT: MONOCHROME NUKA LOGO + WORKSPACES I..V ====================
    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        Rectangle {
            Layout.preferredWidth: 22
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter
            radius: 5
            color: logoArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06)) : "transparent"

            Image {
                anchors.centerIn: parent
                width: 15
                height: 15
                sourceSize: Qt.size(48, 48)
                source: bar.logoUrl
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            MouseArea {
                id: logoArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.launcherClicked()
            }
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            Layout.alignment: Qt.AlignVCenter
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
        }

        Rectangle {
            Layout.preferredHeight: 20
            Layout.preferredWidth: wsRow.implicitWidth + 4
            Layout.alignment: Qt.AlignVCenter
            radius: 6.5
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.045)
            border.width: 1
            border.color: bar.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.08, 0.08, 0.12, 0.06)

            readonly property var romanLabels: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

            Row {
                id: wsRow
                anchors.centerIn: parent
                spacing: 2

                Repeater {
                    model: bar.workspacesCount
                    delegate: Rectangle {
                        required property int index
                        readonly property int wsId: index + 1
                        readonly property bool active: bar.activeWorkspace === wsId
                        readonly property string romanText: (index < parent.parent.romanLabels.length)
                            ? parent.parent.romanLabels[index]
                            : String(wsId)

                        width: 28
                        height: 18
                        radius: 5
                        color: active
                            ? (bar.isDark ? Qt.rgba(0.831, 0.686, 0.216, 0.13) : "#FFFFFF")
                            : (wsArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0.08, 0.08, 0.12, 0.06)) : "transparent")
                        border.width: active ? 1 : 0
                        border.color: active ? bar.goldPrimary : "transparent"

                        Behavior on color { enabled: bar.animateTransitions; ColorAnimation { duration: 110 } }
                        Behavior on border.color { enabled: bar.animateTransitions; ColorAnimation { duration: 110 } }

                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -0.5
                            text: romanText
                            color: active ? (bar.isDark ? "#F3DC8B" : "#1C1C22") : bar.textMuted
                            font.family: bar.fontFamily
                            font.pixelSize: 10
                            font.letterSpacing: 0.4
                            font.weight: active ? Font.DemiBold : Font.Medium
                            renderType: Text.NativeRendering
                        }

                        MouseArea {
                            id: wsArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.workspaceSelected(wsId)
                        }
                    }
                }
            }
        }
    }

    // ==================== CENTER: DYNAMIC MEDIA ISLAND PILL OR CRISP CLOCK ====================
    Rectangle {
        id: mediaPill
        visible: bar.showMediaIsland && bar.mediaHasActive
        anchors.centerIn: parent
        height: 20
        width: Math.min(220, mediaPillRow.implicitWidth + 16)
        radius: 6
        color: bar.mediaIslandOpen
            ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
            : (mediaPillMa.containsMouse
                ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06))
                : (bar.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.04)))
        border.width: bar.mediaIslandOpen ? 1 : 0
        border.color: bar.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.08, 0.08, 0.12, 0.14)

        RowLayout {
            id: mediaPillRow
            anchors.centerIn: parent
            spacing: 6

            Image {
                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                sourceSize: Qt.size(20, 20)
                source: bar.isDark
                    ? (bar.mediaPlaying ? "../icons/pause.svg" : "../icons/play.svg")
                    : (bar.mediaPlaying ? "../icons/pause-dark.svg" : "../icons/play-dark.svg")
                opacity: 0.90
            }

            Text {
                Layout.maximumWidth: 180
                text: bar.mediaTitle
                color: bar.textPrimary
                font.family: bar.fontFamily
                font.pixelSize: 10
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: mediaPillMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: bar.mediaIslandClicked()
        }
    }

    Text {
        visible: !(bar.showMediaIsland && bar.mediaHasActive)
        anchors.centerIn: parent
        text: bar.clockText
        color: bar.textPrimary
        font.family: bar.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
    }

    // ==================== RIGHT: UNIFORM-PITCH 3-GROUP ARCHITECTURAL TRAY ====================
    RowLayout {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        // ==================== GROUP A: LIVE TELEMETRY CAPSULES (REC | PROXY | PROBES | PERF) ====================
        // Uniform capsule spec: h=20, r=6, 1px border, icon=13x13, icon-text gap=5, mono 10px, pad=7px
        Rectangle {
            visible: bar.recordingActive
            Layout.preferredHeight: 20
            Layout.preferredWidth: recRow.implicitWidth + 14
            Layout.alignment: Qt.AlignVCenter
            radius: 6
            color: bar.isDark ? Qt.rgba(0.851, 0.357, 0.357, 0.18) : Qt.rgba(0.710, 0.271, 0.271, 0.12)
            border.width: 1
            border.color: bar.statusDanger

            Row {
                id: recRow; anchors.centerIn: parent; spacing: 5
                Rectangle { width: 6; height: 6; radius: 3; anchors.verticalCenter: parent.verticalCenter; color: bar.statusDanger }
                Text {
                    text: "REC " + bar.recordingElapsed
                    color: bar.statusDanger
                    font.family: bar.monoFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: bar.recordingStopClicked()
            }
        }

        ProxyCapsule {
            visible: bar.showProxyCapsule
            isDark: bar.isDark
            fontFamily: bar.fontFamily
            monoFont: bar.monoFont
            goldPrimary: bar.goldPrimary
            textPrimary: bar.textPrimary
            textMuted: bar.textMuted
            statusOk: bar.statusOk
            statusWarn: bar.statusWarn
            statusDanger: bar.statusDanger
            connected: bar.proxyConnected
            mode: bar.proxyMode
            latencyMs: bar.proxyLatencyMs
            popupOpen: bar.proxyPopupOpen
            animateTransitions: bar.animateTransitions
            onClicked: bar.proxyCapsuleClicked()
        }

        Rectangle {
            visible: bar.showProbesPill
            Layout.preferredHeight: 20
            Layout.preferredWidth: prRow.implicitWidth + 14
            Layout.alignment: Qt.AlignVCenter
            radius: 6
            color: bar.probesOpen
                ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                : (prMa.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07)) : (bar.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.045)))
            border.width: 1
            border.color: bar.probesOpen ? bar.goldPrimary : (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

            RowLayout {
                id: prRow; anchors.centerIn: parent; spacing: 5
                Image {
                    Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize: Qt.size(26, 26)
                    source: bar.isDark ? "../icons/server.svg" : "../icons/server-dark.svg"
                    opacity: 0.90; smooth: true
                }
                Text {
                    text: bar.probesOnline + "/" + bar.probesTotal
                    color: bar.probesTotal > 0 && bar.probesOnline === bar.probesTotal ? bar.statusOk : bar.textPrimary
                    font.family: bar.monoFont
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    renderType: Text.NativeRendering
                }
            }
            MouseArea { id: prMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.probesPillClicked() }
        }

        Rectangle {
            visible: bar.showPerfPill
            Layout.preferredHeight: 20
            Layout.preferredWidth: pfRow.implicitWidth + 14
            Layout.alignment: Qt.AlignVCenter
            radius: 6
            color: bar.perfOpen
                ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                : (pfMa.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07)) : (bar.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.045)))
            border.width: 1
            border.color: bar.perfOpen ? bar.goldPrimary : (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

            RowLayout {
                id: pfRow; anchors.centerIn: parent; spacing: 5
                Image {
                    Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize: Qt.size(26, 26)
                    source: bar.isDark ? "../icons/activity.svg" : "../icons/activity-dark.svg"
                    opacity: 0.90; smooth: true
                }
                Text {
                    text: bar.perfCpuPercent + "%"
                    color: bar.textPrimary
                    font.family: bar.monoFont
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    renderType: Text.NativeRendering
                }
            }
            MouseArea { id: pfMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.perfPillClicked() }
        }

        // Architectural Divider A | B (symmetric 3px extra margin + 5px layout spacing = 8px optical breath)
        Rectangle {
            visible: (bar.showKanbanPill || bar.showWallpaperButton)
                && (bar.showProxyCapsule || bar.showProbesPill || bar.showPerfPill || bar.recordingActive)
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            Layout.leftMargin: 3
            Layout.rightMargin: 3
            Layout.alignment: Qt.AlignVCenter
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        }

        // ==================== GROUP B: WORKSTATION QUICK POPOVERS (KANBAN | WALLPAPER) ====================
        // Exact 24x20 uniform icon slots matching Group C Bell & Theme rhythm
        Row {
            visible: bar.showKanbanPill || bar.showWallpaperButton
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Rectangle {
                visible: bar.showKanbanPill
                width: bar.kanbanOpenCount > 0 ? (kbRow.implicitWidth + 12) : 24
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: bar.kanbanOpen
                    ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                    : (kbMa.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06)) : "transparent")
                border.width: bar.kanbanOpen ? 1 : 0
                border.color: bar.goldPrimary

                RowLayout {
                    id: kbRow; anchors.centerIn: parent; spacing: 4
                    Image {
                        Layout.preferredWidth: 13; Layout.preferredHeight: 13; sourceSize: Qt.size(26, 26)
                        source: bar.isDark ? "../icons/kanban.svg" : "../icons/kanban-dark.svg"
                        opacity: 0.90; smooth: true
                    }
                    Text {
                        visible: bar.kanbanOpenCount > 0
                        text: String(bar.kanbanOpenCount)
                        color: bar.textPrimary
                        font.family: bar.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }
                }
                MouseArea { id: kbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.kanbanPillClicked() }
            }

            Rectangle {
                visible: bar.showWallpaperButton
                width: 24
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: bar.wallpaperOpen
                    ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                    : (wpBtnMa.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06)) : "transparent")
                border.width: bar.wallpaperOpen ? 1 : 0
                border.color: bar.goldPrimary

                Image {
                    anchors.centerIn: parent
                    width: 13; height: 13; sourceSize: Qt.size(26, 26)
                    source: bar.isDark ? "../icons/wallpaper.svg" : "../icons/wallpaper-dark.svg"
                    opacity: 0.90; smooth: true
                }
                MouseArea { id: wpBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bar.wallpaperButtonClicked() }
            }
        }

        // Architectural Divider B | C
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            Layout.leftMargin: 3
            Layout.rightMargin: 3
            Layout.alignment: Qt.AlignVCenter
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        }

        // ==================== GROUP C: IMMUTABLE CORE OS SYSTEM TRAY ====================
        // Uniform 13x13 icons, exact 8px internal pitch, exact 4px button slot pitch
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Rectangle {
                height: 20
                width: trayRow.implicitWidth + 10
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: bar.controlCenterOpen
                    ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09))
                    : (trayArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

                RowLayout {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 8

                    Image {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        sourceSize: Qt.size(26, 26)
                        source: bar.isDark ? "../icons/wifi.svg" : "../icons/wifi-dark.svg"
                        opacity: 0.90; smooth: true
                    }

                    Image {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        sourceSize: Qt.size(26, 26)
                        source: bar.isDark ? "../icons/volume.svg" : "../icons/volume-dark.svg"
                        opacity: 0.90; smooth: true
                    }

                    RowLayout {
                        visible: bar.hasBattery
                        spacing: 4
                        Image {
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                            sourceSize: Qt.size(26, 26)
                            source: bar.isDark ? "../icons/battery.svg" : "../icons/battery-dark.svg"
                            opacity: 0.90; smooth: true
                        }
                        Text {
                            visible: bar.showBatteryPercent
                            text: bar.batteryPercent + "%"
                            color: bar.textPrimary
                            font.family: bar.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            renderType: Text.NativeRendering
                        }
                    }

                    Text {
                        visible: bar.showMediaIsland && bar.mediaHasActive
                        text: bar.shortClockText
                        color: bar.textPrimary
                        font.family: bar.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        renderType: Text.NativeRendering
                    }
                }

                MouseArea {
                    id: trayArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.controlCenterClicked()
                }
            }

            Rectangle {
                width: 24
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: bar.notificationDrawerOpen
                    ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09))
                    : (bellArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

                Image {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    sourceSize: Qt.size(26, 26)
                    source: bar.dndActive
                        ? (bar.isDark ? "../icons/bell-off.svg" : "../icons/bell-off-dark.svg")
                        : (bar.isDark ? "../icons/bell.svg" : "../icons/bell-dark.svg")
                    opacity: bar.dndActive ? 0.56 : 0.90; smooth: true
                }

                Rectangle {
                    visible: bar.notificationCount > 0 && !bar.dndActive
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 2
                    anchors.rightMargin: 4
                    width: 4
                    height: 4
                    radius: 2
                    color: bar.goldPrimary
                }

                MouseArea {
                    id: bellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.notificationBellClicked()
                }
            }

            Rectangle {
                width: 24
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: themeArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"

                Image {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    sourceSize: Qt.size(26, 26)
                    source: bar.isDark ? "../icons/theme-sun.svg" : "../icons/theme-moon-dark.svg"
                    opacity: 0.90; smooth: true
                }

                MouseArea {
                    id: themeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.themeToggleClicked()
                }
            }
        }
    }
}
