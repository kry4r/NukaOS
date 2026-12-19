import QtQuick
import QtQuick.Layouts

Rectangle {
    id: toast

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textSecondary: isDark ? "#B8B8C4" : "#4A4A56"
    property color textMuted: isDark ? "#8A8A98" : "#626270"
    property color statusOk: "#46AE6B"
    property color statusDanger: "#D96B6B"

    property string notificationId: ""
    property string summary: "System Health · NetworkManager"
    property string body: "Service restarted automatically"
    property string severity: "normal" // "normal" | "ok" | "critical"
    property string actionLabel: ""
    property string actionKey: "default"
    property string timestampText: ""

    signal actionClicked(string notificationId, string actionKey)
    signal dismissed(string notificationId)

    function t(en, zh) {
        return toast.lang === "zh" ? zh : en
    }

    function accentColor() {
        var s = String(toast.severity || "normal").toLowerCase()
        if (s === "ok" || s === "success") return toast.statusOk
        if (s === "critical" || s === "error") return toast.statusDanger
        return toast.goldPrimary
    }

    // Multi-scale 4x/8x/16x frosted glass pyramid props
    property string glassMip4Url: ""
    property string glassMip8Url: ""
    property string glassMip16Url: ""
    property real glassStageWidth: 1280
    property real glassStageHeight: 720
    property real glassOffsetX: 944
    property real glassOffsetY: 380
    property real glassPyramidOpacity: 1.0

    width: 324
    implicitHeight: toastCol.implicitHeight + 24
    radius: 10
    color: "transparent"

    // Architectural Etched Matte Glass notification card
    NukaGlassSurface {
        anchors.fill: parent
        isDark: toast.isDark
        mip4Url: toast.glassMip4Url
        mip8Url: toast.glassMip8Url
        mip16Url: toast.glassMip16Url
        stageWidth: toast.glassStageWidth
        stageHeight: toast.glassStageHeight
        offsetX: toast.glassOffsetX
        offsetY: toast.glassOffsetY
        radius: toast.radius
        weight4: 0.14
        weight8: 0.34
        pyramidOpacity: toast.glassPyramidOpacity
        veilColor: toast.isDark ? "#0D0D13" : "#F7F6F3"
        veilOpacity: toast.isDark ? 0.77 : 0.79
        borderColor: toast.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: toast.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
    }

    // 3px semantic left accent bar cleanly inset inside rounded corners
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 1
        anchors.topMargin: 9
        anchors.bottomMargin: 9
        width: 3
        radius: 1.5
        color: toast.accentColor()
    }

    ColumnLayout {
        id: toastCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        anchors.topMargin: 12
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: toast.summary
                color: toast.textPrimary
                font.family: toast.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                visible: toast.timestampText.length > 0
                text: toast.timestampText
                color: toast.textMuted
                font.family: toast.monoFont
                font.pixelSize: 10
            }
        }

        Text {
            visible: toast.body.length > 0
            Layout.fillWidth: true
            text: toast.body
            color: toast.textSecondary
            font.family: toast.fontFamily
            font.pixelSize: 12
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 8
            spacing: 8

            Item { Layout.fillWidth: true }

            // Restrained champagne-gold compact CTA pill (shown when action exists)
            Rectangle {
                visible: toast.actionLabel.length > 0
                implicitHeight: 26
                implicitWidth: Math.max(64, actionTxt.implicitWidth + 24)
                radius: 7
                color: actionArea.containsMouse
                    ? (toast.isDark ? "#E2E4EC" : "#2A2B36")
                    : (toast.isDark ? "#F0F1F6" : "#18181F")
                border.width: 0
                border.color: toast.isDark ? Qt.rgba(0.97, 0.89, 0.65, 0.45) : Qt.rgba(0.49, 0.36, 0.05, 0.35)

                Text {
                    id: actionTxt
                    anchors.centerIn: parent
                    text: toast.actionLabel
                    color: toast.isDark ? "#0D0C08" : "#FFFFFF"
                    font.family: toast.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: actionArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toast.actionClicked(toast.notificationId, toast.actionKey)
                }
            }

            // Ghost Dismiss pill
            Rectangle {
                implicitHeight: 26
                implicitWidth: Math.max(64, dismissTxt.implicitWidth + 24)
                radius: 7
                color: dismissArea.containsMouse
                    ? (toast.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.09))
                    : (toast.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.04))
                border.width: 1
                border.color: toast.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.12)

                Text {
                    id: dismissTxt
                    anchors.centerIn: parent
                    text: toast.t("Dismiss", "忽略")
                    color: toast.isDark ? "#DCDCE4" : "#282832"
                    font.family: toast.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: dismissArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toast.dismissed(toast.notificationId)
                }
            }
        }
    }
}
