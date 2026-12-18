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
    property string activeNode: "Tokyo · 01"
    property bool popupOpen: false

    signal clicked()

    implicitHeight: 20
    implicitWidth: capRow.implicitWidth + 16
    radius: 10
    color: popupOpen
        ? (isDark ? "#252116" : "#EFE9D6")
        : (capArea.containsMouse
            ? (isDark ? "#202029" : "#E8E8EE")
            : (isDark ? "#15151C" : "#EFEFF4"))
    border.width: 1
    border.color: popupOpen
        ? Qt.rgba(goldPrimary.r, goldPrimary.g, goldPrimary.b, 0.55)
        : (isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.10))

    RowLayout {
        id: capRow
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            radius: 3
            color: !capsule.connected
                ? capsule.statusDanger
                : (capsule.mode.toLowerCase() === "direct"
                    ? capsule.textMuted
                    : (capsule.latencyMs > 180 ? capsule.statusWarn : capsule.statusOk))
        }

        Text {
            text: capsule.connected
                ? (capsule.mode + (capsule.latencyMs > 0 ? (" · " + capsule.latencyMs + "ms") : ""))
                : "Offline"
            color: capsule.textPrimary
            font.family: capsule.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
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
