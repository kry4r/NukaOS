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
                    text: settingsBridge.isCjkLocale ? "用户与指纹" : "Users & Fingerprint"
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
                    onClicked: settingsBridge.refreshUsers()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "本机账户" : "Accounts"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: usersCol.implicitHeight

                    ColumnLayout {
                        id: usersCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.usersState.users || []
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
                                    implicitHeight: 42

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Rectangle {
                                            width: 24
                                            height: 24
                                            radius: 12
                                            color: settingsBridge.bgSelected
                                            border.width: 1
                                            border.color: modelData.active ? settingsBridge.goldPrimary : settingsBridge.borderSubtle

                                            Text {
                                                anchors.centerIn: parent
                                                text: String(modelData.username || "U").substring(0, 1).toUpperCase()
                                                color: settingsBridge.textPrimary
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.username || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: modelData.admin
                                                  ? (settingsBridge.isCjkLocale ? "管理员" : "Admin")
                                                  : (settingsBridge.isCjkLocale ? "标准" : "Standard")
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        Rectangle {
                                            visible: Boolean(modelData.active)
                                            implicitWidth: curLbl.implicitWidth + 12
                                            implicitHeight: 20
                                            radius: 5
                                            color: settingsBridge.statusOkBg
                                            border.width: 1
                                            border.color: settingsBridge.statusOkBorder

                                            Text {
                                                id: curLbl
                                                anchors.centerIn: parent
                                                text: settingsBridge.isCjkLocale ? "当前" : "Active"
                                                color: settingsBridge.statusOk
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 10
                                            }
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

                                NukaInput {
                                    id: newUserInput
                                    Layout.preferredWidth: 152
                                    implicitHeight: 28
                                    monospace: true
                                    placeholderText: settingsBridge.isCjkLocale ? "新用户名" : "New user"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "添加" : "Add"
                                    iconName: "plus"
                                    compact: true
                                    onClicked: {
                                        if (newUserInput.inputText.trim().length > 0) {
                                            settingsBridge.createLocalUser(newUserInput.inputText.trim(), true)
                                            newUserInput.clearInput()
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                NukaInput {
                                    id: newPassInput
                                    Layout.preferredWidth: 152
                                    implicitHeight: 28
                                    passwordMode: true
                                    placeholderText: settingsBridge.isCjkLocale ? "新密码" : "New password"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "更改密码" : "Update"
                                    compact: true
                                    onClicked: {
                                        if (newPassInput.inputText.length >= 6) {
                                            settingsBridge.changeCurrentPassword(newPassInput.inputText)
                                            newPassInput.clearInput()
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
                    text: settingsBridge.isCjkLocale ? "指纹" : "Fingerprint"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: fpCol.implicitHeight

                    ColumnLayout {
                        id: fpCol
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
                                    text: settingsBridge.isCjkLocale ? "指纹识别" : "Fingerprint Sensor"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: settingsBridge.usersState.fprint_available
                                          ? (settingsBridge.isCjkLocale ? "就绪" : "Ready")
                                          : (settingsBridge.isCjkLocale ? "未检测到" : "Unavailable")
                                    color: settingsBridge.usersState.fprint_available ? settingsBridge.statusOk : settingsBridge.textMuted
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                GoldButton {
                                    text: settingsBridge.isCjkLocale ? "录入指纹" : "Enroll"
                                    implicitHeight: 28
                                    onClicked: settingsBridge.enrollFingerprint("right-index-finger")
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "清除" : "Clear"
                                    compact: true
                                    danger: true
                                    onClicked: settingsBridge.clearFingerprints()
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
                                anchors.rightMargin: 14
                                spacing: 8

                                Text {
                                    text: settingsBridge.isCjkLocale ? "已录入" : "Enrolled"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    readonly property var flist: settingsBridge.usersState.enrolled_fingers || []
                                    text: flist.length > 0 ? flist.join(", ") : (settingsBridge.isCjkLocale ? "无" : "None")
                                    color: settingsBridge.textSecondary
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
