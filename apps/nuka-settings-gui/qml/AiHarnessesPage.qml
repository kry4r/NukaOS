import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openProfileEditor(var harnessData)
    signal openAddRuleModal()

    function authFill(tone) {
        if (tone === "green") return "#14271C"
        if (tone === "gold") return "#252014"
        return "#1E1E28"
    }

    function authBorder(tone) {
        if (tone === "green") return "#28583B"
        if (tone === "gold") return "#574720"
        return "#2E2E3C"
    }

    function authText(tone) {
        if (tone === "green") return "#66CC8A"
        if (tone === "gold") return "#E6C665"
        return "#A8A8B8"
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol
            x: 24
            y: 16
            width: Math.max(400, flick.width - 48)
            spacing: 14

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "AI Harnesses"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                NukaSegmented {
                    options: [
                        { label: "7D", value: "7" },
                        { label: "30D", value: "30" }
                    ]
                    currentValue: String(settingsBridge.usageWindowDays)
                    itemPaddingH: 9
                    onSelected: function(val) { settingsBridge.setUsageWindowDays(parseInt(val, 10)) }
                }

                NukaSegmented {
                    options: [
                        { label: "USD", value: "USD" },
                        { label: "CNY", value: "CNY" }
                    ]
                    currentValue: settingsBridge.currencyMode
                    itemPaddingH: 9
                    onSelected: function(val) { settingsBridge.setCurrencyMode(val) }
                }

                GoldButton {
                    text: "Scan Harnesses"
                    onClicked: settingsBridge.scanHarnesses()
                }
            }

            // -------------------- 3 KPI Cards --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    implicitHeight: 74

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 4

                        Text {
                            text: "Total Tokens (" + settingsBridge.usageWindowDays + "D)"
                            color: "#9A9AA8"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Text {
                            text: settingsBridge.totalTokensDisplay
                            color: "#F4F4F6"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 22
                            font.weight: Font.Bold
                        }
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    implicitHeight: 74

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 4

                        Text {
                            text: "Estimated Cost"
                            color: "#9A9AA8"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Text {
                            text: settingsBridge.totalCostDisplay
                            color: "#F4F4F6"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 21
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    implicitHeight: 74

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        anchors.topMargin: 12
                        anchors.bottomMargin: 12
                        spacing: 4

                        Text {
                            text: "Active Harnesses"
                            color: "#9A9AA8"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        RowLayout {
                            spacing: 8

                            Text {
                                text: settingsBridge.activeHarnessesDisplay
                                color: "#F4F4F6"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 21
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: "#D4AF37"
                            }
                        }
                    }
                }
            }

            // -------------------- Detected Harnesses --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: "Detected Harnesses"
                    color: "#EAEAF0"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: harnessCol.implicitHeight

                    ColumnLayout {
                        id: harnessCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.aiHarnesses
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
                                    implicitHeight: 45

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Text {
                                            Layout.preferredWidth: 96
                                            text: modelData.label
                                            color: "#F2F2F4"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Item {
                                            Layout.preferredWidth: 108
                                            Layout.fillHeight: true

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: badgeText.implicitWidth + 16
                                                implicitHeight: 22
                                                radius: 11
                                                color: root.authFill(modelData.auth_tone)
                                                border.width: 1
                                                border.color: root.authBorder(modelData.auth_tone)

                                                Text {
                                                    id: badgeText
                                                    anchors.centerIn: parent
                                                    text: modelData.auth_badge
                                                    color: root.authText(modelData.auth_tone)
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 100
                                            text: modelData.metrics_display
                                            color: "#B4B4C2"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        NukaSelect {
                                            Layout.minimumWidth: 132
                                            Layout.maximumWidth: 132
                                            Layout.preferredWidth: 132
                                            implicitHeight: 28
                                            options: modelData.profile_options
                                            currentValue: modelData.active_profile_id
                                            onSelected: function(val) {
                                                settingsBridge.selectHarnessProfile(modelData.id, val)
                                            }
                                        }

                                        GhostButton {
                                            text: "Edit"
                                            iconName: "edit"
                                            compact: true
                                            implicitHeight: 28
                                            implicitWidth: 60
                                            onClicked: root.openProfileEditor(modelData)
                                        }

                                        NukaSelect {
                                            Layout.minimumWidth: 212
                                            Layout.maximumWidth: 212
                                            Layout.preferredWidth: 212
                                            implicitHeight: 28
                                            monospace: true
                                            fontSize: 11
                                            options: modelData.proxy_options
                                            currentValue: modelData.pinned_proxy_node
                                            onSelected: function(val) {
                                                settingsBridge.setHarnessNode(modelData.id, val)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Custom Proxy Rules Quick Section --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Custom Proxy Rules"
                        color: "#EAEAF0"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Add Rule"
                        iconName: "plus"
                        compact: true
                        onClicked: root.openAddRuleModal()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: quickRulesCol.implicitHeight

                    ColumnLayout {
                        id: quickRulesCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.customRules.slice(0, 3)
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
                                    implicitHeight: 36

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 12

                                        Item {
                                            Layout.minimumWidth: 132
                                            Layout.maximumWidth: 132
                                            Layout.preferredWidth: 132
                                            Layout.fillHeight: true

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: rTok.implicitWidth + 12
                                                implicitHeight: 20
                                                radius: 4
                                                color: "#1D1D27"
                                                border.width: 1
                                                border.color: "#2C2C3A"

                                                Text {
                                                    id: rTok
                                                    anchors.centerIn: parent
                                                    text: modelData.match_token
                                                    color: "#C4C4D2"
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 100
                                            text: modelData.pattern
                                            color: modelData.enabled ? "#E8E8F0" : "#6F6F7E"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.minimumWidth: 156
                                            Layout.maximumWidth: 156
                                            Layout.preferredWidth: 156
                                            text: modelData.target_policy
                                            color: modelData.enabled ? "#D0D0DC" : "#6F6F7E"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        NukaSwitch {
                                            checked: modelData.enabled
                                            onToggled: settingsBridge.toggleCustomRule(modelData.id, checked)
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
