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

                Text {
                    text: settingsBridge.isCjkLocale ? "辅助功能" : "Accessibility"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: settingsBridge.isCjkLocale ? "视觉与动效" : "Display & Motion"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: visCol.implicitHeight

                    ColumnLayout {
                        id: visCol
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

                                Text {
                                    text: settingsBridge.isCjkLocale ? "全局字号" : "Text Scale"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "85%", value: "0.85" },
                                        { label: "100%", value: "1.00" },
                                        { label: "115%", value: "1.15" },
                                        { label: "125%", value: "1.25" },
                                        { label: "150%", value: "1.50" }
                                    ]
                                    currentValue: Number(settingsBridge.accessibilityState.font_scale || 1.0).toFixed(2)
                                    onSelected: function(v) { settingsBridge.setAccessibilityFontScale(Number(v)) }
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

                                Text {
                                    text: settingsBridge.isCjkLocale ? "高对比度" : "High Contrast"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.accessibilityState.high_contrast)
                                    onToggled: settingsBridge.setAccessibilityHighContrast(checked)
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

                                Text {
                                    text: settingsBridge.isCjkLocale ? "减弱动态效果" : "Reduce Motion"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.accessibilityState.reduce_motion)
                                    onToggled: settingsBridge.setAccessibilityReduceMotion(checked)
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
                    text: settingsBridge.isCjkLocale ? "辅助工具" : "Assistive"
                    color: settingsBridge.textSecondary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: astCol.implicitHeight

                    ColumnLayout {
                        id: astCol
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

                                Text {
                                    text: settingsBridge.isCjkLocale ? "屏幕阅读器" : "Screen Reader"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.accessibilityState.screen_reader)
                                    onToggled: settingsBridge.setAccessibilityScreenReader(checked)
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
                                spacing: 10

                                Text {
                                    text: settingsBridge.isCjkLocale ? "屏幕放大镜" : "Magnifier"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "1.5x", value: "1.5" },
                                        { label: "2.0x", value: "2.0" },
                                        { label: "3.0x", value: "3.0" }
                                    ]
                                    currentValue: Number(settingsBridge.accessibilityState.magnifier_zoom || 1.5).toFixed(1)
                                    onSelected: function(v) {
                                        settingsBridge.setAccessibilityMagnifier(Boolean(settingsBridge.accessibilityState.magnifier_enabled), Number(v))
                                    }
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.accessibilityState.magnifier_enabled)
                                    onToggled: settingsBridge.setAccessibilityMagnifier(checked, Number(settingsBridge.accessibilityState.magnifier_zoom || 1.5))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
