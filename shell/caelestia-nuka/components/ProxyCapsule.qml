import QtQuick
import QtQuick.Layouts

Rectangle {
    id: capsule

    property bool isDark: true
    property string fontFamily: "Inter"
    property color goldPrimary: "#D4AF37"
    property color textPrimary: "#F2F2F4"
    property color textMuted: "#8A8A98"
    property color statusOk: "#46AE6B"
    property color statusWarn: "#E2B544"
    property color statusDanger: "#D96B6B"

    // Live state fed from `nuka-proxy status --watch --json`
    property bool connected: true
    property string mode: "Rule"
    property int latencyMs: 38
    property string activeNode: ""
    property bool popupOpen: false
    property bool animateTransitions: true

    readonly property string modeKey: String(mode || "rule").toLowerCase()
    readonly property bool routingActive: connected && modeKey !== "direct"

    signal clicked()

    implicitHeight: 20
    implicitWidth: capRow.implicitWidth + 14
    radius: 6.5
    color: popupOpen
        ? (isDark ? Qt.rgba(0.831, 0.686, 0.216, 0.14) : "#FFFFFF")
        : (capArea.containsMouse
            ? (isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
            : (isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.045)))
    border.width: 1
    border.color: popupOpen
        ? goldPrimary
        : (isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

    Behavior on color { enabled: capsule.animateTransitions; ColorAnimation { duration: 110 } }
    Behavior on border.color { enabled: capsule.animateTransitions; ColorAnimation { duration: 110 } }

    RowLayout {
        id: capRow
        anchors.centerIn: parent
        spacing: 5

        // Crisp 13px SVG proxy icon matching wifi / volume / bell / theme stroke weight
        Image {
            Layout.preferredWidth: 13
            Layout.preferredHeight: 13
            sourceSize: Qt.size(26, 26)
            source: capsule.routingActive
                ? (capsule.isDark ? "../icons/router-sage.svg" : "../icons/router-sage-dark.svg")
                : (capsule.isDark ? "../icons/router.svg" : "../icons/router-dark.svg")
            opacity: !capsule.connected ? 0.45 : (capsule.modeKey === "direct" ? 0.68 : 0.94)
            smooth: true
        }

        // Compact latency / mode readout ("160ms", "Direct", "Off")
        Text {
            text: !capsule.connected
                ? "Off"
                : (capsule.modeKey === "direct"
                    ? "Direct"
                    : (capsule.latencyMs > 0 ? (capsule.latencyMs + "ms") : capsule.mode))
            color: capsule.popupOpen
                ? (capsule.isDark ? "#F3DC8B" : "#1C1C22")
                : (!capsule.connected
                    ? capsule.statusDanger
                    : (capsule.modeKey === "direct"
                        ? capsule.textMuted
                        : (capsule.latencyMs > 250 ? capsule.statusWarn : capsule.textPrimary)))
            font.family: capsule.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            renderType: Text.NativeRendering
        }
    }

    MouseArea {
        id: capArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: capsule.clicked()
    }
}
