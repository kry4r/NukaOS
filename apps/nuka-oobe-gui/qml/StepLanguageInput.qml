import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 620
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 18

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: oobeBridge.tr("lang_title", oobeBridge.langKey)
            color: oobeBridge.textPrimary
            font.family: oobeBridge.uiFont
            font.pixelSize: 24
            font.weight: Font.Bold
        }

        // 2 Large Typographic Language Cards (same balanced presence as StepTheme)
        RowLayout {
            width: parent.width
            spacing: 16

            Repeater {
                model: [
                    { code: "en", glyph: "Aa", label: "English" },
                    { code: "zh", glyph: "文", label: "简体中文" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: oobeBridge.langKey === modelData.code
                    Layout.fillWidth: true
                    height: 136
                    radius: 10
                    color: selected ? (oobeBridge.isDark ? oobeBridge.bgSurface : oobeBridge.bgSelected) : oobeBridge.bgSurface
                    border.width: selected ? 1.5 : 1
                    border.color: selected ? oobeBridge.gold : (langMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border)

                    Column {
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.glyph
                            color: selected ? oobeBridge.textPrimary : oobeBridge.textSecondary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 36
                            font.weight: Font.Light
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: selected ? oobeBridge.textPrimary : oobeBridge.textSecondary
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 13
                            font.weight: selected ? Font.DemiBold : Font.Medium
                        }
                    }

                    MouseArea {
                        id: langMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: oobeBridge.setUiLanguage(modelData.code)
                    }
                }
            }
        }

        // Fcitx5 Live Input Box with Authentic Keycaps (1:1 with StepReady keycaps)
        Rectangle {
            width: parent.width
            height: 106
            radius: 10
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Fcitx5"
                        color: oobeBridge.textPrimary
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: ctrlTxt.implicitWidth + 14
                            height: 24
                            radius: 5
                            color: oobeBridge.bgKeycap
                            border.width: 1
                            border.color: oobeBridge.border

                            Text {
                                id: ctrlTxt
                                anchors.centerIn: parent
                                text: "Ctrl"
                                color: oobeBridge.textSecondary
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+"
                            color: oobeBridge.textMuted
                            font.pixelSize: 11
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: spTxt.implicitWidth + 14
                            height: 24
                            radius: 5
                            color: oobeBridge.bgKeycap
                            border.width: 1
                            border.color: oobeBridge.border

                            Text {
                                id: spTxt
                                anchors.centerIn: parent
                                text: "Space"
                                color: oobeBridge.textPrimary
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                TextField {
                    id: imeTestField
                    Layout.fillWidth: true
                    implicitHeight: 36
                    activeFocusOnTab: true
                    placeholderText: oobeBridge.isZh ? "在此输入测试..." : "Type here to test..."
                    color: oobeBridge.textPrimary
                    placeholderTextColor: oobeBridge.textMuted
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    background: Rectangle {
                        radius: 7
                        color: oobeBridge.bgInput
                        border.width: imeTestField.activeFocus ? 1.5 : 1
                        border.color: imeTestField.activeFocus ? oobeBridge.gold : oobeBridge.border
                    }
                }
            }
        }
    }
}
