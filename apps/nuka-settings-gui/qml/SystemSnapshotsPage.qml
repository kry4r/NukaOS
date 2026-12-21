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

            // System Updates (Direct pacman / nuka-update)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("system.sec_updates")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: 48

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            text: root.tr("system.updates")
                            color: settingsBridge.textPrimary
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        Rectangle {
                            readonly property bool okState: Boolean(settingsBridge.systemState.update_ok)
                            implicitWidth: updPillTxt.implicitWidth + 14
                            implicitHeight: 20
                            radius: 5
                            color: okState ? settingsBridge.statusOkBg : settingsBridge.bgGoldTint
                            border.width: 1
                            border.color: okState ? settingsBridge.statusOkBorder : settingsBridge.borderGoldSubtle

                            Text {
                                id: updPillTxt
                                anchors.centerIn: parent
                                text: settingsBridge.systemState.update_status || "Up to date"
                                color: parent.okState ? settingsBridge.statusOk : settingsBridge.goldText
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        Item { Layout.fillWidth: true }

                        GhostButton {
                            text: root.tr("system.check_updates")
                            iconName: "refresh"
                            compact: true
                            onClicked: settingsBridge.checkSystemUpdates()
                        }

                        GoldButton {
                            text: root.tr("system.update_now")
                            implicitHeight: 28
                            onClicked: settingsBridge.applySystemUpdates()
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
                                    onClicked: settingsBridge.updateSystemHostname(hostnameField.inputText)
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
                                text: root.tr("system.no_snapshots")
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            // @home Personal Data Snapshots & Encrypted External/Remote Backup (Issue #15)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: settingsBridge.isCjkLocale ? "@home 快照与备份" : "@home Backup"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: homeBakCol.implicitHeight

                    ColumnLayout {
                        id: homeBakCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Row 1: @home Periodic Read-Only Snapshots Toggle
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 10

                                Text {
                                    text: settingsBridge.isCjkLocale ? "@home 定时只读快照" : "@home Periodic Snapshots"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Text {
                                    text: (settingsBridge.systemState.home_snapshot_count || 0) + " · " + (settingsBridge.systemState.home_free_gib || "—")
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                }

                                Item { Layout.fillWidth: true }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "立即快照" : "Snapshot Now"
                                    compact: true
                                    onClicked: settingsBridge.createHomeSnapshot()
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.systemState.home_snapshots_enabled)
                                    onToggled: settingsBridge.toggleHomeSnapshots(checked)
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 2: Restore Personal File from @home Snapshot
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: settingsBridge.isCjkLocale ? "恢复误删路径" : "Restore Path"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                NukaInput {
                                    id: restoreSnapIdField
                                    Layout.preferredWidth: 62
                                    implicitHeight: 28
                                    monospace: true
                                    placeholderText: "#ID"
                                }

                                NukaInput {
                                    id: restoreRelPathField
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    monospace: true
                                    placeholderText: "Documents/notes.md"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "恢复" : "Restore"
                                    compact: true
                                    onClicked: settingsBridge.restoreHomeSnapshotPath(restoreSnapIdField.inputText, restoreRelPathField.inputText)
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 3: Encrypted External / Remote Backup (Restic / Borg)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: settingsBridge.isCjkLocale ? "加密增量备份 (Restic/Borg)" : "Encrypted Backup (Restic/Borg)"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                NukaInput {
                                    id: backupRepoField
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    monospace: true
                                    text: settingsBridge.systemState.backup_repo || ""
                                    placeholderText: "/run/media/disk/nuka-backup or sftp:user@host:/bak"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "初始化" : "Init"
                                    compact: true
                                    onClicked: settingsBridge.initEncryptedBackup(backupRepoField.inputText)
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "立即备份" : "Backup"
                                    compact: true
                                    onClicked: settingsBridge.runEncryptedBackup(backupRepoField.inputText)
                                }
                            }
                        }
                    }
                }
            }

            // Security & Portable Config Sync
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("system.sec_security")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: secCol.implicitHeight

                    ColumnLayout {
                        id: secCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Row 1: System Guard
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 10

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

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 2: Secure Boot (sbctl)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: root.tr("system.secure_boot")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property bool okState: Boolean(settingsBridge.systemState.secure_boot_ok)
                                    implicitWidth: sbPillTxt.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 5
                                    color: okState ? settingsBridge.statusOkBg : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: okState ? settingsBridge.statusOkBorder : settingsBridge.borderSubtle

                                    Text {
                                        id: sbPillTxt
                                        anchors.centerIn: parent
                                        text: settingsBridge.systemState.secure_boot_status || "Disabled"
                                        color: parent.okState ? settingsBridge.statusOk : settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }

                                GhostButton {
                                    text: root.tr("system.enroll")
                                    compact: true
                                    implicitWidth: 62
                                    onClicked: settingsBridge.enrollSecureBoot()
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 3: TPM2 Auto-Unlock
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: root.tr("system.tpm2")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property bool okState: Boolean(settingsBridge.systemState.tpm2_ok)
                                    implicitWidth: tpmPillTxt.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 5
                                    color: okState ? settingsBridge.statusOkBg : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: okState ? settingsBridge.statusOkBorder : settingsBridge.borderSubtle

                                    Text {
                                        id: tpmPillTxt
                                        anchors.centerIn: parent
                                        text: settingsBridge.systemState.tpm2_status || "Not Configured"
                                        color: parent.okState ? settingsBridge.statusOk : settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }

                                GhostButton {
                                    text: root.tr("system.enroll")
                                    compact: true
                                    implicitWidth: 62
                                    onClicked: settingsBridge.enrollTpm2()
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Row 4: Portable Config Sync (nuka-sync)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: root.tr("system.config_sync")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property bool okState: Boolean(settingsBridge.systemState.sync_ok)
                                    implicitWidth: syncPillTxt.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 5
                                    color: okState ? settingsBridge.statusOkBg : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: okState ? settingsBridge.statusOkBorder : settingsBridge.borderSubtle

                                    Text {
                                        id: syncPillTxt
                                        anchors.centerIn: parent
                                        text: settingsBridge.systemState.sync_status || "Local Export"
                                        color: parent.okState ? settingsBridge.statusOk : settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }

                                GhostButton {
                                    text: root.tr("system.sync_export")
                                    compact: true
                                    implicitWidth: 62
                                    onClicked: settingsBridge.exportConfigSync()
                                }

                                GhostButton {
                                    text: root.tr("system.sync_now")
                                    compact: true
                                    implicitWidth: 58
                                    onClicked: settingsBridge.runConfigSync()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
