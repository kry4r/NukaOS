import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 620
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        // Header Row (1:1 with StepProxy)
        Item {
            width: parent.width
            height: 34

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: oobeBridge.tr("net_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
                font.family: oobeBridge.uiFont
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: netBadgeRow.implicitWidth + 18
                height: 24
                radius: 12
                color: oobeBridge.networkConnected ? oobeBridge.statusOkBg : oobeBridge.bgPill
                border.width: 1
                border.color: oobeBridge.networkConnected ? oobeBridge.statusOkBorder : oobeBridge.border

                Row {
                    id: netBadgeRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: oobeBridge.networkConnected ? oobeBridge.statusOkDot : oobeBridge.textMuted
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.networkSummary
                        color: oobeBridge.networkConnected ? oobeBridge.statusOk : oobeBridge.textSecondary
                        font.family: oobeBridge.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // Top Connection Overview Card
        Rectangle {
            width: parent.width
            height: 54
            radius: 10
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 7
                    color: oobeBridge.bgPill
                    border.width: 1
                    border.color: oobeBridge.border

                    Image {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        sourceSize: Qt.size(30, 30)
                        source: oobeBridge.iconUrl("ethernet", oobeBridge.themeKey)
                        smooth: true
                    }
                }

                Text {
                    text: oobeBridge.isZh ? "有线以太网" : "Ethernet"
                    color: oobeBridge.textPrimary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: refRow.implicitWidth + 18
                    Layout.preferredHeight: 28
                    radius: 7
                    color: refMouse.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgPill
                    border.width: 1
                    border.color: oobeBridge.border

                    Row {
                        id: refRow
                        anchors.centerIn: parent
                        spacing: 6

                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12
                            sourceSize: Qt.size(24, 24)
                            source: oobeBridge.iconUrl("refresh", oobeBridge.themeKey)
                            smooth: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.isZh ? "扫描 Wi-Fi" : "Scan Wi-Fi"
                            color: oobeBridge.textBody
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: refMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: oobeBridge.refreshWifiNetworks()
                    }
                }
            }
        }

        // Wi-Fi Boxed List Card
        Rectangle {
            width: parent.width
            height: wifiCardCol.implicitHeight + 24
            radius: 10
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            Column {
                id: wifiCardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 0

                Repeater {
                    model: oobeBridge.wifiNetworks
                    delegate: Column {
                        required property var modelData
                        required property int index
                        width: parent.width
                        spacing: 0

                        Rectangle {
                            visible: index > 0
                            x: 6
                            width: parent.width - 12
                            height: 1
                            color: oobeBridge.divider
                        }

                        Item {
                            width: parent.width
                            height: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 4
                                spacing: 10

                                Image {
                                    width: 14; height: 14
                                    sourceSize: Qt.size(28, 28)
                                    source: oobeBridge.iconUrl("wifi", oobeBridge.themeKey)
                                    opacity: modelData.active ? 1.0 : 0.7
                                    smooth: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.ssid || ""
                                    color: oobeBridge.textPrimary
                                    font.family: oobeBridge.uiFont
                                    font.pixelSize: 13
                                    font.weight: modelData.active ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: String(modelData.signal || 0) + "%"
                                    color: oobeBridge.textSecondary
                                    font.family: oobeBridge.monoFont
                                    font.pixelSize: 11
                                }

                                Rectangle {
                                    Layout.preferredWidth: 78
                                    Layout.preferredHeight: 26
                                    radius: 6
                                    color: modelData.active
                                           ? oobeBridge.statusOkBg
                                           : (connArea.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgPill)
                                    border.width: 1
                                    border.color: modelData.active ? oobeBridge.statusOkBorder : oobeBridge.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.active
                                              ? (oobeBridge.isZh ? "已连接" : "Connected")
                                              : (oobeBridge.isZh ? "连接" : "Connect")
                                        color: modelData.active ? oobeBridge.statusOk : oobeBridge.textBody
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: connArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !modelData.active
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: oobeBridge.connectWifi(modelData.ssid, wifiPwdField.text)
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    x: 6
                    width: parent.width - 12
                    height: 1
                    color: oobeBridge.divider
                }

                Item {
                    width: parent.width
                    height: 46

                    TextField {
                        id: wifiPwdField
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        height: 32
                        echoMode: TextInput.Password
                        activeFocusOnTab: true
                        placeholderText: oobeBridge.isZh ? "Wi-Fi 密码" : "Passphrase"
                        color: oobeBridge.textPrimary
                        placeholderTextColor: oobeBridge.textMuted
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 12
                        background: Rectangle {
                            radius: 7
                            color: oobeBridge.bgInput
                            border.width: 1
                            border.color: wifiPwdField.activeFocus ? oobeBridge.gold : oobeBridge.border
                        }
                    }
                }
            }
        }
    }
}
