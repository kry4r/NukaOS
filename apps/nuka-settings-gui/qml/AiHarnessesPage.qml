import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openProfileEditor(var harnessData)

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
        contentHeight: contentCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol
            x: 24
            y: 16
            width: Math.max(400, flick.width - 48)
            spacing: 13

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
                            text: "Local Harnesses"
                            color: "#9A9AA8"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        RowLayout {
                            Layout.fillWidth: true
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
                                color: settingsBridge.installedHarnessesCount > 0 ? "#D4AF37" : "#555566"
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // -------------------- Detected Harnesses Table --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Detected Harnesses"
                        color: "#EAEAF0"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: settingsBridge.harnessesSubtitle
                        color: "#7E7E8E"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }

                    Item { Layout.fillWidth: true }

                    NukaSegmented {
                        options: [
                            { label: "Installed (" + settingsBridge.installedHarnessesCount + ")", value: "installed" },
                            { label: "All (" + settingsBridge.totalHarnessesCount + ")", value: "all" }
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
                            implicitHeight: 29

                            Rectangle {
                                x: 1
                                y: 1
                                width: parent.width - 2
                                height: parent.height - 1
                                radius: 9
                                color: "#1A1A23"
                            }
                            Rectangle {
                                x: 1
                                y: 12
                                width: parent.width - 2
                                height: parent.height - 12
                                color: "#1A1A23"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Text {
                                    Layout.minimumWidth: 142
                                    Layout.maximumWidth: 142
                                    Layout.preferredWidth: 142
                                    text: "Harness"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 112
                                    Layout.maximumWidth: 112
                                    Layout.preferredWidth: 112
                                    text: "Auth"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    text: "Model & Endpoint"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 136
                                    Layout.maximumWidth: 136
                                    Layout.preferredWidth: 136
                                    text: "Usage (" + settingsBridge.usageWindowDays + "D)"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 152
                                    Layout.maximumWidth: 152
                                    Layout.preferredWidth: 152
                                    text: "Profile"
                                    color: "#B6B6C4"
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
                            text: "No locally installed AI harnesses detected. Click \"Scan Harnesses\" or switch to \"All\" to inspect supported tools."
                            color: "#808090"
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
                                    implicitHeight: 50
                                    opacity: modelData.installed ? 1.0 : 0.58

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        // Harness name + local discovery source
                                        ColumnLayout {
                                            Layout.minimumWidth: 142
                                            Layout.maximumWidth: 142
                                            Layout.preferredWidth: 142
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                color: "#F2F2F4"
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.discovery_source
                                                color: "#767686"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Auth state pill
                                        Item {
                                            Layout.minimumWidth: 112
                                            Layout.maximumWidth: 112
                                            Layout.preferredWidth: 112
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

                                        // Active Model + Base URL / Endpoint
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 100
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.model_display
                                                color: "#E4E4EE"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.endpoint_display
                                                color: "#808090"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Local Session Usage & Cost
                                        Text {
                                            Layout.minimumWidth: 136
                                            Layout.maximumWidth: 136
                                            Layout.preferredWidth: 136
                                            text: modelData.metrics_display
                                            color: modelData.metrics_display === "—" ? "#6C6C7C" : "#C6C6D4"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        // Embedded Profile Switcher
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

                                        // Embedded Profile Editor trigger
                                        GhostButton {
                                            text: "Edit"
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

            // -------------------- Local Telemetry Footer Strip --------------------
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 38

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: "#D4AF37"
                    }

                    Text {
                        text: "Local Log Telemetry"
                        color: "#D8D8E4"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "~/.claude/projects · ~/.codex/sessions · ~/.gemini/tmp"
                        color: "#7E7E8E"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "Profiles: ~/.config/nuka/ai-profiles.toml"
                        color: "#8A8A9A"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
