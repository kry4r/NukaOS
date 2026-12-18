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

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "System & Snapshots"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GoldButton {
                    text: "Create Snapshot"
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
                        { k: "OS", v: settingsBridge.systemState.os_name },
                        { k: "Kernel", v: settingsBridge.systemState.kernel },
                        { k: "CPU", v: settingsBridge.systemState.cpu },
                        { k: "GPU", v: settingsBridge.systemState.gpu }
                    ]
                    delegate: NukaBoxedGroup {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 54

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 9
                            anchors.bottomMargin: 9
                            spacing: 2

                            Text {
                                text: modelData.k
                                color: "#888898"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: modelData.v
                                color: "#F2F2F4"
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }

            // Bootable Btrfs Snapshots
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "BOOTABLE BTRFS SNAPSHOTS (LIMINE + SNAPPER)"
                    color: "#8A8A9A"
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
                            model: settingsBridge.systemState.snapshots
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
                                            color: "#D4AF37"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            Layout.preferredWidth: 34
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: "#EFEFF4"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.timestamp
                                            color: "#8E8E9E"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: "Restore"
                                            compact: true
                                            implicitWidth: 68
                                            onClicked: settingsBridge.restoreSnapshot(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // AI Guard Audit
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 48

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    NukaIcon {
                        iconName: "shield"
                        size: 16
                    }

                    Text {
                        text: "nuka-guardd"
                        color: "#F2F2F4"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Text {
                        text: settingsBridge.systemState.guard_status
                        color: "#68CE8A"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 11
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: settingsBridge.systemState.audit_path
                        color: "#8A8A9A"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
