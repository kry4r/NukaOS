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
                    text: settingsBridge.isCjkLocale ? "网络" : "Network"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: settingsBridge.isCjkLocale ? "刷新" : "Refresh"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.refreshNetwork()
                }
            }

            // Wi-Fi
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: settingsBridge.isCjkLocale ? "无线网络" : "Wi-Fi"
                        color: settingsBridge.textSecondary
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    NukaSwitch {
                        checked: Boolean(settingsBridge.networkState.wifi_enabled)
                        onToggled: settingsBridge.toggleWifiPower(checked)
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: wifiCol.implicitHeight

                    ColumnLayout {
                        id: wifiCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.networkState.wifi_networks || []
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
                                            color: modelData.active ? settingsBridge.statusOk : settingsBridge.borderStrong
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.ssid || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: modelData.active ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: String(modelData.signal || 0) + "%"
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: modelData.active
                                                  ? (settingsBridge.isCjkLocale ? "已连接" : "Connected")
                                                  : (settingsBridge.isCjkLocale ? "连接" : "Connect")
                                            compact: true
                                            enabled: !modelData.active
                                            onClicked: settingsBridge.connectWifi(modelData.ssid, wifiPassInput.inputText, false)
                                        }
                                    }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                NukaInput {
                                    id: hiddenSsidInput
                                    Layout.preferredWidth: 168
                                    implicitHeight: 28
                                    placeholderText: settingsBridge.isCjkLocale ? "隐藏网络 SSID" : "Hidden SSID"
                                }

                                NukaInput {
                                    id: wifiPassInput
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    passwordMode: true
                                    placeholderText: settingsBridge.isCjkLocale ? "密码" : "Passphrase"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "加入" : "Join"
                                    compact: true
                                    onClicked: {
                                        if (hiddenSsidInput.inputText.trim().length > 0) {
                                            settingsBridge.connectWifi(hiddenSsidInput.inputText.trim(), wifiPassInput.inputText, true)
                                            hiddenSsidInput.clearInput()
                                            wifiPassInput.clearInput()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Wired Ethernet
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "有线网络" : "Ethernet"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: wiredCol.implicitHeight

                    ColumnLayout {
                        id: wiredCol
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
                                    text: settingsBridge.networkState.wired_device || "eth0"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "DHCP", value: "auto" },
                                        { label: settingsBridge.isCjkLocale ? "静态 IP" : "Static", value: "manual" }
                                    ]
                                    currentValue: settingsBridge.networkState.wired_method || "auto"
                                    onSelected: function(v) {
                                        settingsBridge.applyWiredConfig(v, wiredIpInput.inputText, wiredDnsInput.inputText)
                                    }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: "IPv4"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                NukaInput {
                                    id: wiredIpInput
                                    Layout.preferredWidth: 168
                                    implicitHeight: 28
                                    monospace: true
                                    text: settingsBridge.networkState.wired_ip || "192.168.1.42/24"
                                    placeholderText: "192.168.1.42/24"
                                }

                                Text {
                                    text: "DNS"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                NukaInput {
                                    id: wiredDnsInput
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    monospace: true
                                    text: settingsBridge.networkState.wired_dns || "1.1.1.1, 223.5.5.5"
                                    placeholderText: "1.1.1.1"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "应用" : "Apply"
                                    compact: true
                                    onClicked: settingsBridge.applyWiredConfig(
                                        settingsBridge.networkState.wired_method || "auto",
                                        wiredIpInput.inputText,
                                        wiredDnsInput.inputText
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
