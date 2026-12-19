import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar

    property bool isDark: true
    property string fontFamily: "Inter"
    property color surface0: isDark ? "#0C0C10" : "#F6F6FA"
    property color goldPrimary: isDark ? "#D4AF37" : "#B38B1D"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#626270"
    property color statusOk: "#46AE6B"
    property color statusWarn: "#E2B544"
    property color statusDanger: "#D96B6B"

    property string logoUrl: ""
    property int workspacesCount: 5
    property int activeWorkspace: 1
    property string clockText: "Fri Dec 18 · 13:12"
    property bool showProxyCapsule: true
    property bool proxyConnected: true
    property string proxyMode: "Rule"
    property int proxyLatencyMs: 38
    property bool proxyPopupOpen: false
    property bool controlCenterOpen: false
    property bool notificationDrawerOpen: false
    property int notificationCount: 0
    property bool dndActive: false
    property bool hasBattery: false
    property int batteryPercent: 94
    property bool showBatteryPercent: true

    // Multi-scale 4x/8x/16x frosted glass pyramid props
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
    signal proxyCapsuleClicked()
    signal controlCenterClicked()
    signal notificationBellClicked()
    signal themeToggleClicked()

    height: 28
    radius: 8
    color: "transparent"
    border.width: 0

    // Architectural Etched Matte Glass Bar (4x/8x/16x pyramid + flat satin veil + 1px etched rim)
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
        veilOpacity: bar.isDark ? 0.73 : 0.76
        borderColor: bar.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
        topHairlineColor: bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
    }

    // ==================== LEFT: MONOCHROME NUKA LOGO + FLAT ARCHITECTURAL WORKSPACES 1..5 ====================
    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        // Clean borderless monochrome Nuka emblem launcher trigger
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

        // Crisp 1px vertical architectural separator
        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            Layout.alignment: Qt.AlignVCenter
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
        }

        // Elongated architectural Roman-numeral workspace track (I..V, gold-bordered active capsule)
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

                        width: 30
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

    // ==================== CENTER: CRISP CLOCK ====================
    Text {
        anchors.centerIn: parent
        text: bar.clockText
        color: bar.textPrimary
        font.family: bar.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
    }

    // ==================== RIGHT: PROXY (ICON + LATENCY) | UNIFORM SYSTEM TRAY ====================
    RowLayout {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        ProxyCapsule {
            visible: bar.showProxyCapsule
            isDark: bar.isDark
            fontFamily: bar.fontFamily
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

        // Crisp 1px vertical architectural separator (mirrors left logo | workspace divider)
        Rectangle {
            visible: bar.showProxyCapsule
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            Layout.alignment: Qt.AlignVCenter
            color: bar.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
        }

        // Uniform-pitch system icon cluster (exact 24px center-to-center rhythm across wifi, volume, bell, theme)
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            // Wi-Fi + Audio + optional Battery cluster (opens Control Center)
            Rectangle {
                height: 20
                width: trayRow.implicitWidth + 11
                anchors.verticalCenter: parent.verticalCenter
                radius: 6
                color: bar.controlCenterOpen
                    ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09))
                    : (trayArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

                RowLayout {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 11

                    Image {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        sourceSize: Qt.size(26, 26)
                        source: bar.isDark ? "../icons/wifi.svg" : "../icons/wifi-dark.svg"
                        opacity: 0.86
                    }

                    Image {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        sourceSize: Qt.size(26, 26)
                        source: bar.isDark ? "../icons/volume.svg" : "../icons/volume-dark.svg"
                        opacity: 0.86
                    }

                    RowLayout {
                        visible: bar.hasBattery
                        spacing: 4
                        Image {
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            sourceSize: Qt.size(28, 28)
                            source: bar.isDark ? "../icons/battery.svg" : "../icons/battery-dark.svg"
                            opacity: 0.86
                        }
                        Text {
                            visible: bar.showBatteryPercent
                            text: bar.batteryPercent + "%"
                            color: bar.textPrimary
                            font.family: bar.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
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

            // Notification Bell Trigger (24px slot -> exact 11px optical gap from volume & to theme icon)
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
                    opacity: bar.dndActive ? 0.56 : 0.88
                }

                // Tiny champagne-gold unread indicator dot
                Rectangle {
                    visible: bar.notificationCount > 0 && !bar.dndActive
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 2
                    anchors.rightMargin: 4
                    width: 5
                    height: 5
                    radius: 2.5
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

            // Theme Polarity Quick Toggle (24px slot -> matches bell & tray pitch)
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
                    source: bar.isDark ? "../icons/theme-sun.svg" : "../icons/theme-moon.svg"
                    opacity: 0.88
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
