import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            x: 24
            y: 16
            width: Math.max(400, flick.width - 48)
            spacing: 16

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Power"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: ppdTxt.implicitWidth + 16
                    implicitHeight: 24
                    radius: 6
                    color: "#1A1A23"
                    border.width: 1
                    border.color: "#2A2A36"

                    Text {
                        id: ppdTxt
                        anchors.centerIn: parent
                        text: "power-profiles-daemon"
                        color: "#A4A4B4"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "POWER PROFILE"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Repeater {
                        model: [
                            { id: "quiet", label: "Quiet", tag: "Low Acoustic" },
                            { id: "balanced", label: "Balanced", tag: "Adaptive TDP" },
                            { id: "performance", label: "Performance", tag: "Max Boost" }
                        ]
                        delegate: Item {
                            required property var modelData
                            readonly property bool active: settingsBridge.powerState.profile === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredWidth: 100
                            implicitHeight: 68

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: active ? "#1B1914" : (profMouse.containsMouse ? "#1B1B24" : "#15151C")
                                border.width: active ? 1.5 : 1
                                border.color: active ? "#D4AF37" : "#262630"
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 4

                                Text {
                                    text: modelData.label
                                    color: active ? "#F4E096" : "#EFEFF4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    text: modelData.tag
                                    color: "#8E8E9E"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: profMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: settingsBridge.updatePower("profile", modelData.id)
                            }
                        }
                    }
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: pwrRows.implicitHeight

                ColumnLayout {
                    id: pwrRows
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 46

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: "Battery"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: settingsBridge.powerState.battery_status
                                color: "#68CE8A"
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 11
                            }
                        }
                    }

                    NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 46

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: "Screen Dim on Idle"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSelect {
                                Layout.preferredWidth: 140
                                options: [
                                    { label: "5 min", value: "5 min" },
                                    { label: "10 min", value: "10 min" },
                                    { label: "Never", value: "Never" }
                                ]
                                currentValue: settingsBridge.powerState.idle_dim
                                onSelected: function(v) { settingsBridge.updatePower("idle_dim", v) }
                            }
                        }
                    }

                    NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 46

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: "Lid Close Action"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSelect {
                                Layout.preferredWidth: 140
                                options: [
                                    { label: "Suspend", value: "Suspend" },
                                    { label: "Lock", value: "Lock" },
                                    { label: "Ignore", value: "Ignore" }
                                ]
                                currentValue: settingsBridge.powerState.lid_action
                                onSelected: function(v) { settingsBridge.updatePower("lid_action", v) }
                            }
                        }
                    }
                }
            }
        }
    }
}
