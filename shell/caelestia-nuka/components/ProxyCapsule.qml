import QtQuick
import QtQuick.Layouts

Rectangle {
    id: capsule

    property bool isDark: true
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#626270"
    property color statusOk: isDark ? "#46AE6B" : "#2E8550"
    property color statusWarn: isDark ? "#D98245" : "#B86327"
    property color statusDanger: isDark ? "#D95B5B" : "#B54545"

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

    // Exact uniform Group-A telemetry capsule metrics (matches Probes & Perf capsules 1:1)
    implicitHeight: 20
    implicitWidth: capRow.implicitWidth + 14
    radius: 6
    color: popupOpen
        ? (isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
        : (capArea.containsMouse
            ? (isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
            : (isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.045)))
    border.width: 1
    border.color: popupOpen
        ? goldPrimary
        : (isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

    Behavior on color { enabled: capsule.animateTransitions; ColorAnimation { duration: 110 } }
    Behavior on border.color { enabled: capsule.animateTransitions; ColorAnimation { duration: 110 } }

    RowLayout {
        id: capRow
        anchors.centerIn: parent
        spacing: 5

        // Uniform 13x13 architectural glyph matching every Top Bar icon
        Image {
            Layout.preferredWidth: 13
            Layout.preferredHeight: 13
            sourceSize: Qt.size(26, 26)
            source: capsule.routingActive
                ? (capsule.isDark ? "../icons/router-sage.svg" : "../icons/router-sage-dark.svg")
                : (capsule.isDark ? "../icons/router.svg" : "../icons/router-dark.svg")
            opacity: !capsule.connected ? 0.45 : (capsule.modeKey === "direct" ? 0.72 : 0.94)
            smooth: true
        }

        // Uniform 10px monospace telemetry readout
        Text {
            text: !capsule.connected
                ? "Off"
                : (capsule.modeKey === "direct"
                    ? "Direct"
                    : (capsule.latencyMs > 0 ? (capsule.latencyMs + "ms") : capsule.mode))
            color: !capsule.connected
                ? capsule.statusDanger
                : (capsule.modeKey === "direct"
                    ? capsule.textMuted
                    : (capsule.latencyMs > 250 ? capsule.statusWarn : capsule.textPrimary))
            font.family: capsule.monoFont
            font.pixelSize: 10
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
