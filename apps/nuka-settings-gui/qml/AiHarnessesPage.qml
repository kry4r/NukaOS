import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openProfileEditor(var harnessData)

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    function authFill(tone) {
        if (tone === "green") return settingsBridge.statusOkBg
        if (tone === "gold") return settingsBridge.bgGoldTint
        return settingsBridge.bgPill
    }

    function authBorder(tone) {
        if (tone === "green") return settingsBridge.statusOkBorder
        if (tone === "gold") return settingsBridge.borderGoldSubtle
        return settingsBridge.borderSubtle
    }

    function authText(tone) {
        if (tone === "green") return settingsBridge.statusOk
        if (tone === "gold") return settingsBridge.goldText
        return settingsBridge.textSecondary
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 24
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
                    text: root.tr("ai.title")
                    color: settingsBridge.textPrimary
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
                    text: root.tr("ai.scan")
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
                            text: root.tr("ai.total_tokens") + " (" + settingsBridge.usageWindowDays + "D)"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Text {
                            text: settingsBridge.totalTokensDisplay
                            color: settingsBridge.textPrimary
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
                            text: root.tr("ai.estimated_cost")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Text {
                            text: settingsBridge.totalCostDisplay
                            color: settingsBridge.textPrimary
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
                            text: root.tr("ai.local_harnesses")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: settingsBridge.activeHarnessesDisplay
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 21
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: settingsBridge.installedHarnessesCount > 0
                                       ? settingsBridge.goldPrimary
                                       : settingsBridge.textDisabled
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // -------------------- Detected Harnesses Table --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.tr("ai.detected_harnesses")
                        color: settingsBridge.textPrimary
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    NukaSegmented {
                        options: [
                            { label: root.tr("ai.installed") + " (" + settingsBridge.installedHarnessesCount + ")", value: "installed" },
                            { label: root.tr("ai.all") + " (" + settingsBridge.totalHarnessesCount + ")", value: "all" }
                        ]
                        currentValue: settingsBridge.showAllHarnesses ? "all" : "installed"
                        itemPaddingH: 9
                        onSelected: function(val) {
                            settingsBridge.setShowAllHarnesses(val === "all")
                        }
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(76, harnessCol.implicitHeight)

                    ColumnLayout {
                        id: harnessCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Table Header Bar
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 30

                            Rectangle {
                                x: 1
                                y: 1
                                width: parent.width - 2
                                height: parent.height - 1
                                radius: 9
                                color: settingsBridge.bgCard
                            }
                            Rectangle {
                                x: 1
                                y: 12
                                width: parent.width - 2
                                height: parent.height - 12
                                color: settingsBridge.bgCard
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Text {
                                    Layout.minimumWidth: 146
                                    Layout.maximumWidth: 146
                                    Layout.preferredWidth: 146
                                    text: "Harness"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 114
                                    Layout.maximumWidth: 114
                                    Layout.preferredWidth: 114
                                    text: "Auth"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    text: "Model"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 136
                                    Layout.maximumWidth: 136
                                    Layout.preferredWidth: 136
                                    text: "Usage (" + settingsBridge.usageWindowDays + "D)"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 152
                                    Layout.maximumWidth: 152
                                    Layout.preferredWidth: 152
                                    text: "Profile"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Item {
                                    Layout.minimumWidth: 62
                                    Layout.maximumWidth: 62
                                    Layout.preferredWidth: 62
                                }
                            }

                            NukaRowDivider {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 1
                                anchors.rightMargin: 1
                            }
                        }

                        Text {
                            visible: settingsBridge.aiHarnesses.length === 0
                            Layout.fillWidth: true
                            Layout.margins: 16
                            text: "No locally installed AI harnesses detected."
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }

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
                                    implicitHeight: 46
                                    opacity: modelData.installed ? 1.0 : 0.58

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        Text {
                                            Layout.minimumWidth: 146
                                            Layout.maximumWidth: 146
                                            Layout.preferredWidth: 146
                                            text: modelData.label
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Item {
                                            Layout.minimumWidth: 114
                                            Layout.maximumWidth: 114
                                            Layout.preferredWidth: 114
                                            Layout.fillHeight: true

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: badgeText.implicitWidth + 14
                                                implicitHeight: 21
                                                radius: 10.5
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
                                            text: modelData.model_display
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.minimumWidth: 136
                                            Layout.maximumWidth: 136
                                            Layout.preferredWidth: 136
                                            text: modelData.metrics_display
                                            color: modelData.metrics_display === "—"
                                                   ? settingsBridge.textMuted
                                                   : settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        NukaSelect {
                                            Layout.minimumWidth: 152
                                            Layout.maximumWidth: 152
                                            Layout.preferredWidth: 152
                                            implicitHeight: 28
                                            options: modelData.profile_options
                                            currentValue: modelData.active_profile_id
                                            onSelected: function(val) {
                                                settingsBridge.selectHarnessProfile(modelData.id, val)
                                            }
                                        }

                                        GhostButton {
                                            text: root.tr("ai.edit")
                                            iconName: "edit"
                                            compact: true
                                            implicitHeight: 28
                                            implicitWidth: 62
                                            onClicked: root.openProfileEditor(modelData)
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
