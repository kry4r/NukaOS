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
                    text: "Displays"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "Detect"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.updateDisplay("monitor_name", settingsBridge.displaysState.monitor_name)
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 54

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    NukaIcon {
                        iconName: "display-gold"
                        size: 18
                    }

                    Text {
                        text: settingsBridge.displaysState.monitor_name + "  ·  " + settingsBridge.displaysState.resolution + " @ " + settingsBridge.displaysState.refresh
                        color: "#F2F2F4"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: priTxt.implicitWidth + 14
                        implicitHeight: 20
                        radius: 5
                        color: "#221E15"
                        border.width: 1
                        border.color: "#524420"

                        Text {
                            id: priTxt
                            anchors.centerIn: parent
                            text: "Primary"
                            color: "#E4C565"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: dispRows.implicitHeight

                ColumnLayout {
                    id: dispRows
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
                                text: "Resolution"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSelect {
                                Layout.preferredWidth: 160
                                monospace: true
                                options: [
                                    { label: "2880×1800", value: "2880×1800" },
                                    { label: "2560×1600", value: "2560×1600" },
                                    { label: "1920×1200", value: "1920×1200" }
                                ]
                                currentValue: settingsBridge.displaysState.resolution
                                onSelected: function(v) { settingsBridge.updateDisplay("resolution", v) }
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
                                text: "Refresh Rate"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "60Hz", value: "60Hz" },
                                    { label: "120Hz", value: "120Hz" }
                                ]
                                currentValue: settingsBridge.displaysState.refresh
                                onSelected: function(v) { settingsBridge.updateDisplay("refresh", v) }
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
                                text: "HiDPI Scale"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "1.0×", value: "1.0×" },
                                    { label: "1.25×", value: "1.25×" },
                                    { label: "1.5×", value: "1.5×" },
                                    { label: "2.0×", value: "2.0×" }
                                ]
                                currentValue: settingsBridge.displaysState.scale
                                onSelected: function(v) { settingsBridge.updateDisplay("scale", v) }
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
                                text: "Variable Refresh Rate (VRR)"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSwitch {
                                checked: Boolean(settingsBridge.displaysState.vrr)
                                onToggled: settingsBridge.updateDisplay("vrr", checked ? "true" : "false")
                            }
                        }
                    }
                }
            }
        }
    }
}
