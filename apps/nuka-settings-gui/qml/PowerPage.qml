import QtQuick
import QtQuick.Layouts

Item {
    id: root

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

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

                Text {
                    text: root.tr("power.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("power.sec_profile")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Repeater {
                        model: [
                            { id: "quiet", label: root.tr("power.quiet") },
                            { id: "balanced", label: root.tr("power.balanced") },
                            { id: "performance", label: root.tr("power.performance") }
                        ]
                        delegate: Item {
                            required property var modelData
                            readonly property bool active: settingsBridge.powerState.profile === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredWidth: 100
                            implicitHeight: 48

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: active
                                       ? settingsBridge.bgSegActive
                                       : (profMouse.containsMouse ? settingsBridge.bgHover : settingsBridge.bgSurface)
                                border.width: 1
                                border.color: active ? settingsBridge.borderStrong : settingsBridge.borderSubtle
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: active ? settingsBridge.switchTrackOn : settingsBridge.borderStrong
                                }

                                Text {
                                    text: modelData.label
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 13
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }

                                Item { Layout.fillWidth: true }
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
                        implicitHeight: 42

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: root.tr("power.battery")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: settingsBridge.powerState.battery_status
                                color: settingsBridge.statusOk
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 11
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
                            anchors.rightMargin: 16

                            Text {
                                text: root.tr("power.charge_limit")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                itemPaddingH: 10
                                options: [
                                    { label: "60%", value: "60" },
                                    { label: "80%", value: "80" },
                                    { label: "100%", value: "100" }
                                ]
                                currentValue: settingsBridge.powerState.charge_limit || "80"
                                onSelected: function(v) { settingsBridge.setBatteryLimit(v) }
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
                            anchors.rightMargin: 16

                            Text {
                                text: root.tr("power.idle_dim")
                                color: settingsBridge.textPrimary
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
                        implicitHeight: 42

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16

                            Text {
                                text: root.tr("power.lid_action")
                                color: settingsBridge.textPrimary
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

            // ==================== DYNAMIC SCHEDULER (nuka-schedd) ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("power.sec_scheduler")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: schedRows.implicitHeight

                    ColumnLayout {
                        id: schedRows
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Row 1: Window-Aware Auto Scheduling
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("power.sched_enabled")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.powerState.scheduler_enabled)
                                    onToggled: settingsBridge.updatePower("scheduler_enabled", checked ? "true" : "false")
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 2: Active Strategy status pill
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("power.sched_strategy")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property string tone: String(settingsBridge.powerState.scheduler_strategy_tone || "gold")
                                    implicitWidth: stratTxt.implicitWidth + 16
                                    implicitHeight: 22
                                    radius: 6
                                    color: tone === "ok"
                                           ? settingsBridge.statusOkBg
                                           : (tone === "gold" ? settingsBridge.bgGoldTint : settingsBridge.bgPill)
                                    border.width: 1
                                    border.color: tone === "ok"
                                                  ? settingsBridge.statusOkBorder
                                                  : (tone === "gold" ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle)

                                    Text {
                                        id: stratTxt
                                        anchors.centerIn: parent
                                        text: settingsBridge.powerState.scheduler_strategy || "Auto · Balanced"
                                        color: parent.tone === "ok"
                                               ? settingsBridge.statusOk
                                               : (parent.tone === "gold" ? settingsBridge.goldText : settingsBridge.textMuted)
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 3: CPU Scheduler (sched-ext)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("power.sched_cpu")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    itemPaddingH: 10
                                    options: [
                                        { label: "Auto", value: "auto" },
                                        { label: "EEVDF", value: "eevdf" },
                                        { label: "LAVD", value: "scx_lavd" },
                                        { label: "BPFLand", value: "scx_bpfland" }
                                    ]
                                    currentValue: settingsBridge.powerState.sched_ext || "auto"
                                    onSelected: function(v) { settingsBridge.updatePower("sched_ext", v) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
