import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 System Plugins Management Page
// Strictly obeys AGENTS.md: 2560x1440 compact density, ZERO redundant gray descriptions.
Item {
    id: root

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col
            x: 24
            y: 16
            width: Math.max(400, flick.width - 48)
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: settingsBridge.isCjkLocale ? "系统插件" : "System Plugins"
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: settingsBridge.isCjkLocale ? "重新编译" : "Recompile"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.refreshPlugins()
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: plugCol.implicitHeight

                ColumnLayout {
                    id: plugCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Repeater {
                        model: settingsBridge.pluginsList
                        delegate: ColumnLayout {
                            id: pRow
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 0

                            NukaRowDivider {
                                visible: pRow.index > 0
                                Layout.fillWidth: true
                                Layout.leftMargin: 14
                                Layout.rightMargin: 14
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 42

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    // Compact flat monochrome icon tile
                                    Rectangle {
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: settingsBridge.bgPill
                                        border.width: 1
                                        border.color: settingsBridge.borderSubtle

                                        NukaIcon {
                                            anchors.centerIn: parent
                                            iconName: "puzzle"
                                            size: 13
                                            opacity: pRow.modelData.enabled ? 0.95 : 0.45
                                        }
                                    }

                                    // Crisp Plugin Name (zero explanatory subtitle!)
                                    Text {
                                        Layout.fillWidth: true
                                        text: (settingsBridge.isCjkLocale && pRow.modelData.name_zh)
                                            ? String(pRow.modelData.name_zh)
                                            : String(pRow.modelData.name || pRow.modelData.id)
                                        color: pRow.modelData.enabled ? settingsBridge.textPrimary : settingsBridge.textMuted
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    // Primary Mount Slot Pill (e.g. `bar.island`, `dock.surface`, `bar.right`)
                                    Rectangle {
                                        visible: String(pRow.modelData.slot || "").length > 0
                                        height: 20
                                        radius: 5
                                        implicitWidth: slotTxt.implicitWidth + 12
                                        color: settingsBridge.bgPill
                                        border.width: 1
                                        border.color: settingsBridge.borderSubtle

                                        Text {
                                            id: slotTxt
                                            anchors.centerIn: parent
                                            text: String(pRow.modelData.slot || "")
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    // Version tag
                                    Text {
                                        text: "v" + String(pRow.modelData.version || "3.0.0")
                                        color: settingsBridge.textMuted
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                    }

                                    NukaSwitch {
                                        checked: Boolean(pRow.modelData.enabled)
                                        onToggled: settingsBridge.togglePlugin(String(pRow.modelData.id), checked)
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
