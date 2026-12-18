import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openAddVaultKeyModal()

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
            spacing: 16

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("vault.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("vault.refresh")
                    iconName: "refresh"
                    compact: false
                    onClicked: settingsBridge.refreshVault()
                }

                GoldButton {
                    text: root.tr("vault.add_key")
                    onClicked: root.openAddVaultKeyModal()
                }
            }

            // ==================== AI API KEYS ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("vault.sec_ai_keys")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(42, aiKeysCol.implicitHeight)

                    ColumnLayout {
                        id: aiKeysCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.vaultState.ai_keys || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 14
                            text: root.tr("vault.empty_ai")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.vaultState.ai_keys || []
                            delegate: ColumnLayout {
                                id: aiKeyWrap
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: aiKeyWrap.index > 0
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
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Text {
                                            text: aiKeyWrap.modelData.label || aiKeyWrap.modelData.key || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            implicitWidth: maskTxt.implicitWidth + 14
                                            implicitHeight: 20
                                            radius: 5
                                            color: settingsBridge.bgPill
                                            border.width: 1
                                            border.color: settingsBridge.borderSubtle

                                            Text {
                                                id: maskTxt
                                                anchors.centerIn: parent
                                                text: aiKeyWrap.modelData.masked || "••••••••"
                                                color: settingsBridge.textSecondary
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Item { Layout.fillWidth: true }

                                        GhostButton {
                                            text: root.tr("vault.copy")
                                            compact: true
                                            implicitWidth: 58
                                            onClicked: settingsBridge.copyVaultSecret(
                                                aiKeyWrap.modelData.namespace,
                                                aiKeyWrap.modelData.key
                                            )
                                        }

                                        Item {
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 6
                                                color: delAiMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
                                            }

                                            NukaIcon {
                                                anchors.centerIn: parent
                                                iconName: delAiMouse.containsMouse ? "trash-danger" : "trash"
                                                size: 13
                                            }

                                            MouseArea {
                                                id: delAiMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsBridge.deleteVaultSecret(
                                                    aiKeyWrap.modelData.namespace,
                                                    aiKeyWrap.modelData.key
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

            // ==================== MAIL CREDENTIALS ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("vault.sec_mail_creds")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(42, mailCol.implicitHeight)

                    ColumnLayout {
                        id: mailCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.vaultState.mail_creds || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 14
                            text: root.tr("vault.empty_mail")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.vaultState.mail_creds || []
                            delegate: ColumnLayout {
                                id: mailCredWrap
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: mailCredWrap.index > 0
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
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: mailCredWrap.modelData.label || mailCredWrap.modelData.key || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            implicitWidth: mailStatTxt.implicitWidth + 14
                                            implicitHeight: 20
                                            radius: 5
                                            color: settingsBridge.statusOkBg
                                            border.width: 1
                                            border.color: settingsBridge.statusOkBorder

                                            Text {
                                                id: mailStatTxt
                                                anchors.centerIn: parent
                                                text: mailCredWrap.modelData.backend || "Secret Service"
                                                color: settingsBridge.statusOk
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Item {
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 6
                                                color: delMailMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
                                            }

                                            NukaIcon {
                                                anchors.centerIn: parent
                                                iconName: delMailMouse.containsMouse ? "trash-danger" : "trash"
                                                size: 13
                                            }

                                            MouseArea {
                                                id: delMailMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsBridge.deleteVaultSecret(
                                                    mailCredWrap.modelData.namespace,
                                                    mailCredWrap.modelData.key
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

            // ==================== SSH & GPG KEYS ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.tr("vault.sec_ssh_gpg")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: root.tr("vault.gen_ed25519")
                        iconName: "plus"
                        compact: true
                        onClicked: settingsBridge.generateEd25519Key("", "")
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(42, sshCol.implicitHeight)

                    ColumnLayout {
                        id: sshCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.vaultState.ssh_keys || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 14
                            text: root.tr("vault.empty_ssh")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.vaultState.ssh_keys || []
                            delegate: ColumnLayout {
                                id: sshWrap
                                required property var modelData
                                required property int index
                                readonly property bool isEd25519: String(modelData.type_badge || "") === "ED25519"
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: sshWrap.index > 0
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
                                            implicitWidth: Math.max(54, sshTypeTxt.implicitWidth + 12)
                                            implicitHeight: 20
                                            radius: 5
                                            color: sshWrap.isEd25519 ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                                            border.width: 1
                                            border.color: sshWrap.isEd25519 ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                                            Text {
                                                id: sshTypeTxt
                                                anchors.centerIn: parent
                                                text: sshWrap.modelData.type_badge || "SSH"
                                                color: sshWrap.isEd25519 ? settingsBridge.goldText : settingsBridge.textSecondary
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            text: sshWrap.modelData.name || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: String(sshWrap.modelData.comment || "") !== ""
                                            text: sshWrap.modelData.comment || ""
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Item {
                                            visible: String(sshWrap.modelData.comment || "") === ""
                                            Layout.fillWidth: true
                                        }

                                        GhostButton {
                                            text: root.tr("vault.copy_pubkey")
                                            compact: true
                                            onClicked: settingsBridge.copySshPublicKey(sshWrap.modelData.name)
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
