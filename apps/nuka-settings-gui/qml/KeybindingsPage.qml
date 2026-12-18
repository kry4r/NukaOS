import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openAddKeybindModal()
    signal openEditKeybindModal(var kbData)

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
            spacing: 14

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Keybindings"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    implicitWidth: countTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: "#1A1A23"
                    border.width: 1
                    border.color: "#2A2A36"

                    Text {
                        id: countTxt
                        anchors.centerIn: parent
                        text: settingsBridge.keybindingsTotalCount + " bindings"
                        color: "#9A9AA8"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    visible: settingsBridge.keybindingsModifiedCount > 0
                    implicitWidth: modTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: "#221E15"
                    border.width: 1
                    border.color: "#524420"

                    Text {
                        id: modTxt
                        anchors.centerIn: parent
                        text: settingsBridge.keybindingsModifiedCount + " override" + (settingsBridge.keybindingsModifiedCount > 1 ? "s" : "")
                        color: "#E4C565"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "Reset Defaults"
                    compact: false
                    onClicked: settingsBridge.resetKeybindings()
                }

                GhostButton {
                    text: "Add Binding"
                    iconName: "plus"
                    compact: false
                    onClicked: root.openAddKeybindModal()
                }

                GoldButton {
                    text: "Save & Reload"
                    onClicked: settingsBridge.applyKeybindings()
                }
            }

            // Live Filter + Category Bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                NukaInput {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    leadingIcon: "search"
                    placeholderText: "Filter shortcuts, keys, or commands..."
                    text: settingsBridge.keybindSearch
                    onTextChanged: settingsBridge.setKeybindSearch(text)
                }

                NukaSegmented {
                    itemPaddingH: 9
                    options: [
                        { label: "All", value: "All" },
                        { label: "Apps", value: "Launchers & Apps" },
                        { label: "Windows", value: "Window Management" },
                        { label: "Workspaces", value: "Workspaces" },
                        { label: "System", value: "System & Media" }
                    ]
                    currentValue: settingsBridge.keybindCategory
                    onSelected: function(v) { settingsBridge.setKeybindCategory(v) }
                }
            }

            // Grouped Keybindings Sections
            Repeater {
                model: settingsBridge.keybindingGroups
                delegate: ColumnLayout {
                    id: groupCol
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: String(groupCol.modelData.category || "").toUpperCase()
                            color: "#8A8A9A"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        Text {
                            text: String(groupCol.modelData.count || 0)
                            color: "#666676"
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 10
                        }

                        Item { Layout.fillWidth: true }
                    }

                    NukaBoxedGroup {
                        Layout.fillWidth: true
                        implicitHeight: groupRows.implicitHeight

                        ColumnLayout {
                            id: groupRows
                            anchors.left: parent.left
                            anchors.right: parent.right
                            spacing: 0

                            Repeater {
                                model: groupCol.modelData.items || []
                                delegate: ColumnLayout {
                                    id: kbRowWrap
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: 0

                                    NukaRowDivider {
                                        visible: kbRowWrap.index > 0
                                        Layout.fillWidth: true
                                        Layout.leftMargin: 14
                                        Layout.rightMargin: 14
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 44

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 15
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            // Action Label + Modified/Custom marker
                                            RowLayout {
                                                Layout.minimumWidth: 196
                                                Layout.preferredWidth: 196
                                                Layout.maximumWidth: 196
                                                spacing: 6

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: kbRowWrap.modelData.label || ""
                                                    color: "#EFEFF4"
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: Boolean(kbRowWrap.modelData.is_custom) || Boolean(kbRowWrap.modelData.is_modified)
                                                    implicitWidth: badgeTxt.implicitWidth + 10
                                                    implicitHeight: 17
                                                    radius: 4
                                                    color: "#221E15"
                                                    border.width: 1
                                                    border.color: "#524420"

                                                    Text {
                                                        id: badgeTxt
                                                        anchors.centerIn: parent
                                                        text: kbRowWrap.modelData.is_custom ? "Custom" : "Edited"
                                                        color: "#E4C565"
                                                        font.family: settingsBridge.uiFont
                                                        font.pixelSize: 9
                                                        font.weight: Font.Medium
                                                    }
                                                }
                                            }

                                            // Command / Dispatcher preview
                                            Text {
                                                Layout.fillWidth: true
                                                text: kbRowWrap.modelData.command || ""
                                                color: "#7E7E90"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                            }

                                            // Tactile Keycaps
                                            RowLayout {
                                                spacing: 4

                                                Repeater {
                                                    model: kbRowWrap.modelData.combo_tokens || []
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        readonly property string tok: String(modelData)
                                                        readonly property bool isMod: tok === "SUPER" || tok === "SHIFT" || tok === "CTRL" || tok === "ALT"
                                                        implicitWidth: Math.max(24, capText.implicitWidth + 12)
                                                        implicitHeight: 22
                                                        radius: 5
                                                        color: isMod ? "#201C14" : "#1C1C26"
                                                        border.width: 1
                                                        border.color: isMod ? "#4E411E" : "#2F2F3E"

                                                        Text {
                                                            id: capText
                                                            anchors.centerIn: parent
                                                            text: tok
                                                            color: isMod ? "#E4C565" : "#EFEFF4"
                                                            font.family: settingsBridge.monoFont
                                                            font.pixelSize: 10
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }
                                                }
                                            }

                                            // Edit button
                                            GhostButton {
                                                text: "Edit"
                                                iconName: "edit"
                                                compact: true
                                                implicitWidth: 62
                                                onClicked: root.openEditKeybindModal(kbRowWrap.modelData)
                                            }

                                            // Delete (custom) or Revert (edited default)
                                            Item {
                                                visible: Boolean(kbRowWrap.modelData.is_custom) || Boolean(kbRowWrap.modelData.is_modified)
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 6
                                                    color: actBtnArea.containsMouse ? "#281D21" : "#1B1B24"
                                                    border.width: 1
                                                    border.color: actBtnArea.containsMouse ? "#5A2F35" : "#2A2A36"
                                                }

                                                NukaIcon {
                                                    anchors.centerIn: parent
                                                    iconName: kbRowWrap.modelData.is_custom ? "trash-danger" : "refresh"
                                                    size: 13
                                                }

                                                MouseArea {
                                                    id: actBtnArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (kbRowWrap.modelData.is_custom) {
                                                            settingsBridge.deleteKeybind(kbRowWrap.modelData.id)
                                                        } else {
                                                            settingsBridge.revertKeybind(kbRowWrap.modelData.id)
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
            }

            // Empty search state
            NukaBoxedGroup {
                visible: settingsBridge.keybindingGroups.length === 0
                Layout.fillWidth: true
                implicitHeight: 56

                Text {
                    anchors.centerIn: parent
                    text: "No shortcuts match \"" + settingsBridge.keybindSearch + "\""
                    color: "#7E7E90"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 12
                }
            }

            // Footer Persistence Telemetry Strip
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 38

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: "#D4AF37"
                    }

                    Text {
                        text: "Managed Block"
                        color: "#B4B4C2"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Text {
                        text: "~/.config/hypr/user-overrides.lua"
                        color: "#7E7E90"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 11
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "Hyprland 0.57+ Lua API"
                        color: "#7E7E90"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
