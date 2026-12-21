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
                    text: settingsBridge.isCjkLocale ? "隐私与防火墙" : "Privacy & Firewall"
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
                    onClicked: settingsBridge.refreshPrivacy()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "防火墙" : "Firewall"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: fwCol.implicitHeight

                    ColumnLayout {
                        id: fwCol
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
                                    text: settingsBridge.isCjkLocale ? "入站拦截" : "Inbound Firewall"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "nftables"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.privacyState.firewall_active)
                                    onToggled: settingsBridge.toggleFirewall(checked)
                                }
                            }
                        }

                        Repeater {
                            model: settingsBridge.privacyState.ports || []
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 40

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: String(modelData.proto || "tcp").toUpperCase() + " " + String(modelData.port || "")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.comment || ""
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                        }

                                        GhostButton {
                                            text: settingsBridge.isCjkLocale ? "移除" : "Remove"
                                            compact: true
                                            danger: true
                                            onClicked: settingsBridge.removeFirewallPort(modelData.proto, String(modelData.port))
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

                                NukaSegmented {
                                    id: fwProtoSeg
                                    property string selectedProto: "tcp"
                                    options: [
                                        { label: "TCP", value: "tcp" },
                                        { label: "UDP", value: "udp" }
                                    ]
                                    currentValue: selectedProto
                                    onSelected: function(v) { selectedProto = v }
                                }

                                NukaInput {
                                    id: fwPortInput
                                    Layout.preferredWidth: 108
                                    implicitHeight: 28
                                    monospace: true
                                    placeholderText: "47984-47990"
                                }

                                NukaInput {
                                    id: fwCommentInput
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    placeholderText: settingsBridge.isCjkLocale ? "备注" : "Label"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "放行" : "Allow"
                                    iconName: "plus"
                                    compact: true
                                    onClicked: {
                                        if (fwPortInput.inputText.trim()) {
                                            settingsBridge.addFirewallPort(fwProtoSeg.selectedProto, fwPortInput.inputText.trim(), fwCommentInput.inputText.trim())
                                            fwPortInput.clearInput()
                                            fwCommentInput.clearInput()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: "Thunderbolt"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(42, tbCol.implicitHeight)

                    ColumnLayout {
                        id: tbCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.privacyState.thunderbolt_devices || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 12
                            text: settingsBridge.isCjkLocale ? "无已连接设备" : "No devices"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.privacyState.thunderbolt_devices || []
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { visible: index > 0; Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 42

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            text: modelData.status || "authorized"
                                            color: modelData.status === "authorized" ? settingsBridge.statusOk : settingsBridge.statusWarn
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            visible: modelData.status !== "authorized"
                                            text: settingsBridge.isCjkLocale ? "授权" : "Authorize"
                                            compact: true
                                            onClicked: settingsBridge.authorizeThunderbolt(modelData.uuid)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "审计日志" : "Audit Log"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(42, auditCol.implicitHeight)

                    ColumnLayout {
                        id: auditCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.privacyState.audit_entries || []
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { visible: index > 0; Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 38

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: modelData.ts || ""
                                            color: settingsBridge.textMuted
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.action || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.outcome || "ok"
                                            color: modelData.outcome === "denied" ? settingsBridge.statusDanger : settingsBridge.statusOk
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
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
