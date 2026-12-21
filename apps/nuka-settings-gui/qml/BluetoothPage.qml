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
            spacing: 15

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: settingsBridge.isCjkLocale ? "蓝牙" : "Bluetooth"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: settingsBridge.bluetoothState.scanning
                          ? (settingsBridge.isCjkLocale ? "扫描中..." : "Scanning...")
                          : (settingsBridge.isCjkLocale ? "扫描" : "Scan")
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.scanBluetoothDevices()
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: adapterCol.implicitHeight

                ColumnLayout {
                    id: adapterCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 42

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 10

                            Text {
                                text: settingsBridge.isCjkLocale ? "蓝牙" : "Bluetooth"
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSwitch {
                                checked: Boolean(settingsBridge.bluetoothState.powered)
                                onToggled: settingsBridge.toggleBluetoothPower(checked)
                            }
                        }
                    }

                    NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 42

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 10

                            Text {
                                text: settingsBridge.isCjkLocale ? "音频模式" : "Audio Profile"
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "A2DP", value: "a2dp-sink" },
                                    { label: "HFP", value: "headset-head-unit" }
                                ]
                                currentValue: settingsBridge.bluetoothState.audio_profile || "a2dp-sink"
                                onSelected: function(v) { settingsBridge.setBluetoothAudioProfile(v) }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "设备" : "Devices"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(44, devCol.implicitHeight)

                    ColumnLayout {
                        id: devCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.bluetoothState.devices || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 14
                            text: settingsBridge.isCjkLocale ? "暂无设备" : "No devices"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.bluetoothState.devices || []
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: index > 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    Layout.rightMargin: 14
                                }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 42

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Rectangle {
                                            width: 7
                                            height: 7
                                            radius: 3.5
                                            color: modelData.connected ? settingsBridge.statusOk : settingsBridge.borderStrong
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name || modelData.mac
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: modelData.connected ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: Boolean(modelData.battery)
                                            text: String(modelData.battery || "") + "%"
                                            color: settingsBridge.statusOk
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: modelData.connected
                                                  ? (settingsBridge.isCjkLocale ? "断开" : "Disconnect")
                                                  : (modelData.paired
                                                     ? (settingsBridge.isCjkLocale ? "连接" : "Connect")
                                                     : (settingsBridge.isCjkLocale ? "配对" : "Pair"))
                                            compact: true
                                            onClicked: settingsBridge.pairOrConnectBluetooth(
                                                modelData.mac,
                                                modelData.connected ? "disconnect" : (modelData.paired ? "connect" : "pair")
                                            )
                                        }

                                        GhostButton {
                                            visible: Boolean(modelData.paired)
                                            text: settingsBridge.isCjkLocale ? "移除" : "Forget"
                                            compact: true
                                            danger: true
                                            onClicked: settingsBridge.pairOrConnectBluetooth(modelData.mac, "remove")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
