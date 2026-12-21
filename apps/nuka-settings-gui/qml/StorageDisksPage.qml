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
                    text: settingsBridge.isCjkLocale ? "存储与磁盘" : "Storage & Disks"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "TRIM"
                    compact: true
                    onClicked: settingsBridge.runFstrimNow()
                }

                GhostButton {
                    text: settingsBridge.isCjkLocale ? "刷新" : "Refresh"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.refreshStorage()
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 54

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Btrfs /"
                            color: settingsBridge.textPrimary
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: (settingsBridge.storageState.btrfs_used_gib || "0 GiB")
                                  + " / " + (settingsBridge.storageState.btrfs_total_gib || "0 GiB")
                            color: settingsBridge.textSecondary
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 6
                        radius: 3
                        color: settingsBridge.bgSegTrack

                        Rectangle {
                            width: parent.width * Math.min(1.0, Math.max(0.02, Number(settingsBridge.storageState.btrfs_usage_pct || 0) / 100.0))
                            height: parent.height
                            radius: 3
                            color: Number(settingsBridge.storageState.btrfs_usage_pct || 0) >= 85
                                   ? settingsBridge.statusDanger
                                   : settingsBridge.statusOk
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "物理磁盘" : "Drives"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: drivesCol.implicitHeight

                    ColumnLayout {
                        id: drivesCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.storageState.drives || []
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
                                        spacing: 12

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.model || modelData.device || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: (modelData.size || "") + (modelData.temp_c ? (" · " + modelData.temp_c + "°C") : "")
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        Text {
                                            text: modelData.smart_status || "PASSED"
                                            color: (modelData.smart_status || "PASSED") === "PASSED" ? settingsBridge.statusOk : settingsBridge.statusWarn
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

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "分区" : "Partitions"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: partsCol.implicitHeight

                    ColumnLayout {
                        id: partsCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.storageState.partitions || []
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
                                            text: modelData.label || modelData.device || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: (modelData.mountpoint || modelData.fstype || "") + " · " + (modelData.size || "")
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        NukaSwitch {
                                            checked: Boolean(modelData.automount)
                                            onToggled: settingsBridge.togglePartitionAutomount(modelData.device, checked)
                                        }

                                        GhostButton {
                                            text: modelData.mounted
                                                  ? (settingsBridge.isCjkLocale ? "卸载" : "Unmount")
                                                  : (settingsBridge.isCjkLocale ? "挂载" : "Mount")
                                            compact: true
                                            enabled: modelData.mountpoint !== "/" && modelData.mountpoint !== "/boot"
                                            onClicked: settingsBridge.togglePartitionMount(modelData.device, !modelData.mounted)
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
