import QtQuick
import QtQuick.Layouts

Rectangle {
    id: cc

    property bool isDark: true
    property string fontFamily: "Inter"
    property color goldPrimary: "#D4AF37"
    property color textPrimary: "#F2F2F4"
    property color textMuted: "#8A8A98"

    property int volumePercent: 72
    property int brightnessPercent: 85
    property string powerProfile: "Balanced"

    signal powerProfileSelected(string profile)
    signal themeToggleRequested()

    width: 248
    implicitHeight: ccCol.implicitHeight + 22
    radius: 11
    color: isDark ? "#111116" : "#F8F8FA"
    border.width: 1
    border.color: isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.12)

    ColumnLayout {
        id: ccCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 11
        spacing: 10

        // Volume slider row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Audio"; color: cc.textPrimary; font.family: cc.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                Item { Layout.fillWidth: true }
                Text { text: cc.volumePercent + "%"; color: cc.textMuted; font.family: cc.fontFamily; font.pixelSize: 11 }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                radius: 2.5
                color: cc.isDark ? "#262630" : "#DCDCE4"
                Rectangle {
                    width: parent.width * (cc.volumePercent / 100.0)
                    height: parent.height
                    radius: 2.5
                    color: cc.goldPrimary
                }
            }
        }

        // Brightness slider row
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Brightness"; color: cc.textPrimary; font.family: cc.fontFamily; font.pixelSize: 11; font.weight: Font.Medium }
                Item { Layout.fillWidth: true }
                Text { text: cc.brightnessPercent + "%"; color: cc.textMuted; font.family: cc.fontFamily; font.pixelSize: 11 }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                radius: 2.5
                color: cc.isDark ? "#262630" : "#DCDCE4"
                Rectangle {
                    width: parent.width * (cc.brightnessPercent / 100.0)
                    height: parent.height
                    radius: 2.5
                    color: cc.goldPrimary
                }
            }
        }

        // Power Profile segmented row
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 7
            color: cc.isDark ? "#0A0A0E" : "#ECECF1"

            RowLayout {
                anchors.fill: parent
                anchors.margins: 2
                spacing: 2

                Repeater {
                    model: ["Quiet", "Balanced", "Perf"]
                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool active: cc.powerProfile === modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        radius: 5
                        color: active ? cc.goldPrimary : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: active ? "#0B0B0E" : cc.textMuted
                            font.family: cc.fontFamily
                            font.pixelSize: 11
                            font.weight: active ? Font.DemiBold : Font.Medium
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.powerProfileSelected(modelData)
                        }
                    }
                }
            }
        }
    }
}
