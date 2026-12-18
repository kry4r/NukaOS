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

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Displays"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "Visual Layout (nwg-displays)"
                    iconName: "external"
                    compact: true
                    onClicked: settingsBridge.launchDisplayTool()
                }

                GhostButton {
                    text: "Detect"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.detectDisplays()
                }
            }

            // Multi-monitor switcher strip (shown when 2+ monitors are connected)
            RowLayout {
                visible: (settingsBridge.displaysState.monitors || []).length > 1
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: settingsBridge.displaysState.monitors || []
                    delegate: Item {
                        id: monTab
                        required property var modelData
                        readonly property bool active: modelData.name === settingsBridge.displaysState.monitor_name
                        Layout.fillWidth: true
                        Layout.preferredWidth: 120
                        implicitHeight: 54

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: monTab.active ? "#1B1914" : (monArea.containsMouse ? "#1B1B24" : "#15151C")
                            border.width: monTab.active ? 1.5 : 1
                            border.color: monTab.active ? "#D4AF37" : "#262630"
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            NukaIcon {
                                iconName: monTab.active ? "display-gold" : "display"
                                size: 16
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: monTab.modelData.name || ""
                                    color: monTab.active ? "#F4E096" : "#EFEFF4"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    text: (monTab.modelData.resolution_display || "") + " @ " + (monTab.modelData.refresh || "") + "Hz"
                                    color: "#8E8E9E"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                }
                            }
                        }

                        MouseArea {
                            id: monArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.selectMonitor(monTab.modelData.name)
                        }
                    }
                }
            }

            // Active Display Banner
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 58

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    NukaIcon {
                        iconName: "display-gold"
                        size: 18
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: (settingsBridge.displaysState.monitor_name || "") + "  ·  "
                                  + (settingsBridge.displaysState.resolution_display || "") + " @ "
                                  + (settingsBridge.displaysState.refresh_display || "")
                            color: "#F2F2F4"
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        Text {
                            visible: (settingsBridge.displaysState.description || "") !== ""
                            text: settingsBridge.displaysState.description || ""
                            color: "#7E7E90"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        visible: Boolean(settingsBridge.displaysState.primary)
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

            // Display Properties Card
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
                                Layout.preferredWidth: 168
                                monospace: true
                                options: settingsBridge.displaysState.resolution_options || []
                                currentValue: settingsBridge.displaysState.resolution || ""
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
                                visible: (settingsBridge.displaysState.refresh_options || []).length <= 4
                                options: settingsBridge.displaysState.refresh_options || []
                                currentValue: settingsBridge.displaysState.refresh || ""
                                onSelected: function(v) { settingsBridge.updateDisplay("refresh", v) }
                            }

                            NukaSelect {
                                visible: (settingsBridge.displaysState.refresh_options || []).length > 4
                                Layout.preferredWidth: 140
                                monospace: true
                                options: settingsBridge.displaysState.refresh_options || []
                                currentValue: settingsBridge.displaysState.refresh || ""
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
                                    { label: "1.0×", value: "1.0" },
                                    { label: "1.25×", value: "1.25" },
                                    { label: "1.5×", value: "1.5" },
                                    { label: "1.75×", value: "1.75" },
                                    { label: "2.0×", value: "2.0" }
                                ]
                                currentValue: settingsBridge.displaysState.scale || "1.0"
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
                                text: "Rotation"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "0°", value: "0" },
                                    { label: "90°", value: "1" },
                                    { label: "180°", value: "2" },
                                    { label: "270°", value: "3" }
                                ]
                                currentValue: settingsBridge.displaysState.transform || "0"
                                onSelected: function(v) { settingsBridge.updateDisplay("transform", v) }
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

            // Persistence Telemetry Strip
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 38

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: "#D4AF37"
                    }

                    Text {
                        text: "Live Hyprland Sync"
                        color: "#B4B4C2"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Text {
                        text: "~/.config/hypr/generated/monitors.lua"
                        color: "#7E7E90"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 11
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "hyprctl reload"
                        color: "#7E7E90"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
