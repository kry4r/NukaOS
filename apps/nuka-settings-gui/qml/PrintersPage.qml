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
                    text: settingsBridge.isCjkLocale ? "打印机" : "Printers"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: settingsBridge.isCjkLocale ? "搜索" : "Discover"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.discoverPrinters()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "已添加" : "Configured"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(44, prnCol.implicitHeight)

                    ColumnLayout {
                        id: prnCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: (settingsBridge.printersState.printers || []).length === 0
                            Layout.fillWidth: true
                            Layout.margins: 14
                            text: settingsBridge.isCjkLocale ? "暂无打印机" : "No printers"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.printersState.printers || []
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
                                            text: modelData.name || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.state || "idle"
                                            color: settingsBridge.statusOk
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: settingsBridge.isCjkLocale ? "测试页" : "Test"
                                            compact: true
                                            onClicked: settingsBridge.printTestPage(modelData.name)
                                        }

                                        GhostButton {
                                            text: settingsBridge.isCjkLocale ? "移除" : "Remove"
                                            compact: true
                                            danger: true
                                            onClicked: settingsBridge.removePrinter(modelData.name)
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
                    text: settingsBridge.isCjkLocale ? "局域网打印机" : "Nearby"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(44, discCol.implicitHeight)

                    ColumnLayout {
                        id: discCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.printersState.discovered || []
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
                                            text: modelData.name || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.protocol || "IPP"
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }

                                        GhostButton {
                                            text: settingsBridge.isCjkLocale ? "添加" : "Add"
                                            iconName: "plus"
                                            compact: true
                                            onClicked: settingsBridge.addPrinter(modelData.name, modelData.uri)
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
                                    id: customPrnName
                                    Layout.preferredWidth: 140
                                    implicitHeight: 28
                                    placeholderText: settingsBridge.isCjkLocale ? "名称" : "Name"
                                }

                                NukaInput {
                                    id: customPrnUri
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    monospace: true
                                    placeholderText: "ipp://192.168.1.50/ipp/print"
                                }

                                GhostButton {
                                    text: settingsBridge.isCjkLocale ? "添加" : "Add"
                                    compact: true
                                    onClicked: {
                                        if (customPrnName.inputText.trim() && customPrnUri.inputText.trim()) {
                                            settingsBridge.addPrinter(customPrnName.inputText.trim(), customPrnUri.inputText.trim())
                                            customPrnName.clearInput()
                                            customPrnUri.clearInput()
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
