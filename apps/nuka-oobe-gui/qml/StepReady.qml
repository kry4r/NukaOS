import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 620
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
                color: oobeBridge.goldTintBg
                border.width: 1
                border.color: oobeBridge.goldTintBorder

                Image {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    sourceSize: Qt.size(34, 34)
                    source: oobeBridge.iconUrl("check-gold", oobeBridge.themeKey)
                    smooth: true
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: oobeBridge.tr("ready_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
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
                    width: 304
                    height: 46
                    radius: 9
                    color: oobeBridge.bgSurface
                    border.width: 1
                    border.color: oobeBridge.border

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 15
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.action
                        color: oobeBridge.textBody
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
                            color: oobeBridge.bgKeycap
                            border.width: 1
                            border.color: oobeBridge.border

                            Text {
                                id: modText
                                anchors.centerIn: parent
                                text: modelData.mod
                                color: oobeBridge.textSecondary
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+"
                            color: oobeBridge.textMuted
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 11
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(26, keyText.implicitWidth + 14)
                            height: 24
                            radius: 5
                            color: oobeBridge.bgKeycap
                            border.width: 1
                            border.color: oobeBridge.border

                            Text {
                                id: keyText
                                anchors.centerIn: parent
                                text: modelData.key
                                color: oobeBridge.textPrimary
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }

        // ==================== 1-ROW LIVE STATUS STRIP (3 ITEMS) ====================
        Rectangle {
            width: parent.width
            height: 44
            radius: 9
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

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
                            source: oobeBridge.iconUrl("check-green", oobeBridge.themeKey)
                            smooth: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.tr("status_theme", oobeBridge.langKey)
                            color: oobeBridge.textSecondary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.themeDisplayName
                            color: oobeBridge.textPrimary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: oobeBridge.divider
                }

                // Segment 2: Proxy
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 204
                    Layout.fillHeight: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 7

                        Image {
                            visible: oobeBridge.importedClashNodes > 0 || oobeBridge.proxyTunEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            sourceSize: Qt.size(26, 26)
                            source: oobeBridge.iconUrl("check-green", oobeBridge.themeKey)
                            smooth: true
                        }

                        Rectangle {
                            visible: !(oobeBridge.importedClashNodes > 0 || oobeBridge.proxyTunEnabled)
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: oobeBridge.textMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.tr("status_proxy", oobeBridge.langKey)
                            color: oobeBridge.textSecondary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.proxyReadySummary
                            color: oobeBridge.textPrimary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: oobeBridge.divider
                }

                // Segment 3: Top Bar
                Item {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 184
                    Layout.fillHeight: true

                    Row {
                        anchors.centerIn: parent
                        spacing: 7

                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13
                            height: 13
                            sourceSize: Qt.size(26, 26)
                            source: oobeBridge.iconUrl("check-green", oobeBridge.themeKey)
                            smooth: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.tr("status_top_bar", oobeBridge.langKey)
                            color: oobeBridge.textSecondary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: oobeBridge.topBarReadySummary
                            color: oobeBridge.textPrimary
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
