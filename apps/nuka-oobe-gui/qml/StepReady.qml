import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 576
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -2
        spacing: 22

        // ==================== CENTERED HEADER ====================
        Column {
            width: parent.width
            spacing: 10

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 36
                height: 36
                radius: 18
                color: "#221D11"
                border.width: 1
                border.color: "#695724"

                Image {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    sourceSize: Qt.size(34, 34)
                    source: oobeBridge.iconUrl("check-gold")
                    smooth: true
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "Ready for Work"
                color: "#F4F4F6"
                font.family: oobeBridge.uiFont
                font.pixelSize: 24
                font.weight: Font.Bold
            }
        }

        // ==================== 2-COLUMN WORKSTATION SHORTCUT GRID ====================
        Grid {
            width: parent.width
            columns: 2
            columnSpacing: 12
            rowSpacing: 10

            Repeater {
                model: oobeBridge.shortcuts
                delegate: Rectangle {
                    required property var modelData
                    width: 282
                    height: 46
                    radius: 9
                    color: "#181822"
                    border.width: 1
                    border.color: "#282834"

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 15
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.action
                        color: "#EAEAF0"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 13
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: modText.implicitWidth + 14
                            height: 24
                            radius: 5
                            color: "#111118"
                            border.width: 1
                            border.color: "#303042"

                            Text {
                                id: modText
                                anchors.centerIn: parent
                                text: modelData.mod
                                color: "#D2D2DE"
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+"
                            color: "#6E6E80"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 11
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(26, keyText.implicitWidth + 14)
                            height: 24
                            radius: 5
                            color: "#111118"
                            border.width: 1
                            border.color: "#303042"

                            Text {
                                id: keyText
                                anchors.centerIn: parent
                                text: modelData.key
                                color: "#F2F2F6"
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }

        // ==================== 1-ROW READY STATUS STRIP ====================
        Rectangle {
            width: parent.width
            height: 44
            radius: 9
            color: "#181822"
            border.width: 1
            border.color: "#282834"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 0

                // Segment 1: Theme
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 196
                    Layout.fillHeight: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 7

                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            sourceSize: Qt.size(26, 26)
                            source: oobeBridge.iconUrl("check-green")
                            smooth: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Theme"
                            color: "#8E8E9E"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.themeDisplayName
                            color: "#F0F0F4"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: "#262634"
                }

                // Segment 2: nuka-mcp
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 162
                    Layout.fillHeight: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 7

                        Image {
                            visible: oobeBridge.registerMcpEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            sourceSize: Qt.size(26, 26)
                            source: oobeBridge.iconUrl("check-green")
                            smooth: true
                        }

                        Rectangle {
                            visible: !oobeBridge.registerMcpEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: "#6E6E80"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "nuka-mcp"
                            color: "#8E8E9E"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.registerMcpEnabled ? "Ready" : "Off"
                            color: oobeBridge.registerMcpEnabled ? "#F0F0F4" : "#9090A0"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: "#262634"
                }

                // Segment 3: Proxy Capsule
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 184
                    Layout.fillHeight: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 7

                        Image {
                            visible: oobeBridge.proxyCapsuleEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            sourceSize: Qt.size(26, 26)
                            source: oobeBridge.iconUrl("check-green")
                            smooth: true
                        }

                        Rectangle {
                            visible: !oobeBridge.proxyCapsuleEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: "#6E6E80"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Proxy Capsule"
                            color: "#8E8E9E"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.proxyCapsuleEnabled ? "Ready" : "Off"
                            color: oobeBridge.proxyCapsuleEnabled ? "#F0F0F4" : "#9090A0"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }
}
