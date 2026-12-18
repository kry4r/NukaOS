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

    signal launcherClicked()
    signal workspaceSelected(int idx)
    signal proxyCapsuleClicked()
    signal controlCenterClicked()
    signal notificationBellClicked()
    signal themeToggleClicked()

    height: 28
    radius: 8
    color: Qt.rgba(surface0.r, surface0.g, surface0.b, 0.94)
    border.width: 1
    border.color: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)

    // ==================== LEFT: 3D NUKA LOGO + WORKSPACES 1..5 ====================
    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // Real 3D Nuka Logo launcher trigger
        Rectangle {
            Layout.preferredWidth: 22
            Layout.preferredHeight: 20
            radius: 5
            color: logoArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"

            Image {
                anchors.centerIn: parent
                width: 16
                height: 16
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

        // Workspace pills (1..5)
        RowLayout {
            spacing: 4

            Repeater {
                model: bar.workspacesCount
                delegate: Rectangle {
                    required property int index
                    readonly property int wsId: index + 1
                    readonly property bool active: bar.activeWorkspace === wsId

                    Layout.preferredWidth: active ? 24 : 20
                    Layout.preferredHeight: 18
                    radius: 9
                    color: active
                        ? bar.goldPrimary
                        : (wsArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

                    Behavior on Layout.preferredWidth { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    Text {
                        anchors.centerIn: parent
                        text: String(wsId)
                        color: active ? (bar.isDark ? "#0B0B0E" : "#FFFFFF") : bar.textMuted
                        font.family: bar.fontFamily
                        font.pixelSize: 11
                        font.weight: active ? Font.DemiBold : Font.Medium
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

    // ==================== CENTER: CRISP CLOCK ====================
    Text {
        anchors.centerIn: parent
        text: bar.clockText
        color: bar.textPrimary
        font.family: bar.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
    }

    // ==================== RIGHT: PROXY CAPSULE + MINIMAL SYSTEM TRAY ====================
    RowLayout {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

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
            onClicked: bar.proxyCapsuleClicked()
        }

        // Wi-Fi + Audio + Battery cluster (opens Control Center)
        Rectangle {
            implicitHeight: 20
            implicitWidth: trayRow.implicitWidth + 10
            radius: 6
            color: bar.controlCenterOpen
                ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09))
                : (trayArea.containsMouse ? (bar.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")

            RowLayout {
                id: trayRow
                anchors.centerIn: parent
                spacing: 7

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

        // Subtle Notification Bell Trigger (toggles NotificationDrawer)
        Rectangle {
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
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
                anchors.rightMargin: 2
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

        // Theme Polarity Quick Toggle (Obsidian Dark <-> Alabaster Light)
        Rectangle {
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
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
