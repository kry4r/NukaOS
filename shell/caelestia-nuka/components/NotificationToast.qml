import QtQuick
import QtQuick.Layouts

Rectangle {
    id: toast

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F5F5FA" : "#14141A"
    property color textSecondary: isDark ? "#C6C6D4" : "#444452"
    property color textMuted: isDark ? "#9696A8" : "#666676"
    property color statusOk: "#3FA665"
    property color statusDanger: isDark ? "#E07272" : "#C44E4E"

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

    width: 332
    implicitHeight: toastCol.implicitHeight + 24
    radius: 14
    color: "transparent"

    // Luminous Crystalline Translucent Glass notification card (airy frosted sheen, high-contrast ink)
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
        weight4: 0.24
        weight8: 0.42
        pyramidOpacity: toast.glassPyramidOpacity
        veilColor: toast.isDark ? "#151520" : "#FFFFFF"
        veilOpacity: toast.isDark ? 0.56 : 0.62
        borderColor: toast.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.88)
        topHairlineColor: toast.isDark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.96)
    }

    // Subtle outer crystal hairline in light mode so translucent white glass stays crisp over bright wallpapers
    Rectangle {
        anchors.fill: parent
        radius: toast.radius
        color: "transparent"
        border.width: 1
        border.color: toast.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.14, 0.10)
    }

    // Delicate inner luminous sheen gradient for airy crystal depth
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, toast.radius - 1)
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: toast.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.36)
            }
            GradientStop {
                position: 0.45
                color: "transparent"
            }
            GradientStop {
                position: 1.0
                color: toast.isDark ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(0.92, 0.93, 0.97, 0.14)
            }
        }
    }

    // Refined 2.5px semantic left accent pill cleanly inset inside rounded glass
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        width: 2.5
        radius: 1.5
        color: toast.accentColor()
        opacity: 0.92
    }

    ColumnLayout {
        id: toastCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        anchors.topMargin: 12
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: toast.summary
                color: toast.isDark ? "#F5F5FA" : "#14141A"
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

            // Minimal translucent close chip
            Rectangle {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                radius: 6
                color: closeArea.containsMouse
                    ? (toast.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.08, 0.08, 0.14, 0.09))
                    : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: closeArea.containsMouse
                        ? (toast.isDark ? "#F5F5FA" : "#14141A")
                        : toast.textMuted
                    font.family: toast.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toast.dismissed(toast.notificationId)
                }
            }
        }

        Text {
            visible: toast.body.length > 0
            Layout.fillWidth: true
            text: toast.body
            color: toast.isDark ? "#C6C6D4" : "#444452"
            font.family: toast.fontFamily
            font.pixelSize: 12
            lineHeight: 1.32
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 6
            spacing: 8

            Item { Layout.fillWidth: true }

            // High-contrast champagne-gold / obsidian CTA pill (never white-on-white)
            Rectangle {
                visible: toast.actionLabel.length > 0
                implicitHeight: 26
                implicitWidth: Math.max(66, actionTxt.implicitWidth + 22)
                radius: 8
                color: actionArea.containsMouse
                    ? (toast.isDark ? "#E4C45A" : "#262630")
                    : (toast.isDark ? "#D4AF37" : "#18181F")
                border.width: 1
                border.color: toast.isDark ? Qt.rgba(1, 0.94, 0.72, 0.35) : Qt.rgba(0, 0, 0, 0.14)

                Text {
                    id: actionTxt
                    anchors.centerIn: parent
                    text: toast.actionLabel
                    color: toast.isDark ? "#100E08" : "#FAF9F6"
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

            // Luminous crystal ghost Dismiss pill
            Rectangle {
                implicitHeight: 26
                implicitWidth: Math.max(62, dismissTxt.implicitWidth + 20)
                radius: 8
                color: dismissArea.containsMouse
                    ? (toast.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.88))
                    : (toast.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.62))
                border.width: 1
                border.color: toast.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.08, 0.08, 0.14, 0.14)

                Text {
                    id: dismissTxt
                    anchors.centerIn: parent
                    text: toast.t("Dismiss", "忽略")
                    color: toast.isDark ? "#E6E6F0" : "#22222C"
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
