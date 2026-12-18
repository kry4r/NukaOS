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

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("system.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("system.refresh")
                    iconName: "refresh"
                    compact: false
                    onClicked: settingsBridge.refreshSystemInfo()
                }

                GoldButton {
                    text: root.tr("system.create_snapshot")
                    onClicked: settingsBridge.createSnapshot()
                }
            }

            // Hardware Identity Grid
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 10

                Repeater {
                    model: [
                        { k: "OS", v: settingsBridge.systemState.os_name || "" },
                        { k: "Kernel", v: settingsBridge.systemState.kernel || "" },
                        { k: "CPU", v: settingsBridge.systemState.cpu || "" },
                        { k: "GPU", v: settingsBridge.systemState.gpu || "" }
                    ]
                    delegate: NukaBoxedGroup {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 52

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 8
                            anchors.bottomMargin: 8
                            spacing: 2

                            Text {
                                text: modelData.k
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: modelData.v
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }

            // Identity & Regional
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("system.sec_identity")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: regCol.implicitHeight

                    ColumnLayout {
                        id: regCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Hostname
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: root.tr("system.hostname")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaInput {
                                    id: hostnameField
                                    Layout.preferredWidth: 196
                                    implicitHeight: 28
                                    monospace: true
                                    text: settingsBridge.systemState.hostname || ""
                                    placeholderText: "nuka-workstation"
                                }

                                GhostButton {
                                    text: root.tr("system.apply")
                                    compact: true
                                    implicitWidth: 58
                                    onClicked: settingsBridge.updateSystemHostname(hostnameField.text)
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Timezone
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14

                                Text {
                                    text: root.tr("system.timezone")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 262
                                    monospace: true
                                    options: settingsBridge.systemState.timezone_options || []
                                    currentValue: settingsBridge.systemState.timezone || "Asia/Shanghai"
                                    onSelected: function(v) { settingsBridge.updateSystemTimezone(v) }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // System Locale
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14

                                Text {
                                    text: root.tr("system.locale")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 262
                                    options: settingsBridge.systemState.locale_options || []
                                    currentValue: settingsBridge.systemState.locale || "en_US.UTF-8"
                                    onSelected: function(v) { settingsBridge.updateSystemLocale(v) }
                                }
                            }
                        }
                    }
                }
            }

            // Bootable Snapshots
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("system.sec_snapshots")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: snapCol.implicitHeight

                    ColumnLayout {
                        id: snapCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.systemState.snapshots || []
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
                                    implicitHeight: 44

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: "#" + modelData.id
                                            color: settingsBridge.goldText
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            Layout.preferredWidth: 34
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.timestamp
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: root.tr("system.restore")
                                            compact: true
                                            implicitWidth: 68
                                            onClicked: settingsBridge.restoreSnapshot(modelData.id)
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            visible: (settingsBridge.systemState.snapshots || []).length === 0
                            Layout.fillWidth: true
                            implicitHeight: 44

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                text: "No Snapper snapshots found"
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            // System Guard Status
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 44

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    NukaIcon {
                        iconName: "shield-gold"
                        size: 16
                    }

                    Text {
                        text: root.tr("system.guard")
                        color: settingsBridge.textPrimary
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        implicitWidth: guardPillTxt.implicitWidth + 14
                        implicitHeight: 20
                        radius: 5
                        color: settingsBridge.systemState.guard_active
                               ? settingsBridge.statusOkBg
                               : settingsBridge.bgPill
                        border.width: 1
                        border.color: settingsBridge.systemState.guard_active
                                      ? settingsBridge.statusOkBorder
                                      : settingsBridge.borderSubtle

                        Text {
                            id: guardPillTxt
                            anchors.centerIn: parent
                            text: settingsBridge.systemState.guard_status || "Active"
                            color: settingsBridge.systemState.guard_active
                                   ? settingsBridge.statusOk
                                   : settingsBridge.textSecondary
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
}
