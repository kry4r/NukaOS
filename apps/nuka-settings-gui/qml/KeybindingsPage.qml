import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openAddKeybindModal()
    signal openEditKeybindModal(var kbData)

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
            spacing: 14

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("kb.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    implicitWidth: countTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: settingsBridge.bgPill
                    border.width: 1
                    border.color: settingsBridge.borderSubtle

                    Text {
                        id: countTxt
                        anchors.centerIn: parent
                        text: String(settingsBridge.keybindingsTotalCount)
                        color: settingsBridge.textSecondary
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                Rectangle {
                    visible: settingsBridge.keybindingsModifiedCount > 0
                    implicitWidth: modTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: settingsBridge.bgGoldTint
                    border.width: 1
                    border.color: settingsBridge.borderGoldSubtle

                    Text {
                        id: modTxt
                        anchors.centerIn: parent
                        text: settingsBridge.keybindingsModifiedCount + " " + root.tr("kb.custom_badge")
                        color: settingsBridge.goldText
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("kb.reset")
                    compact: false
                    onClicked: settingsBridge.resetKeybindings()
                }

                GhostButton {
                    text: root.tr("kb.add")
                    iconName: "plus"
                    compact: false
                    onClicked: root.openAddKeybindModal()
                }

                GoldButton {
                    text: root.tr("kb.save")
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
                    placeholderText: root.tr("kb.search")
                    text: settingsBridge.keybindSearch
                    onTextEdited: function(v) { settingsBridge.setKeybindSearch(v) }
                }

                NukaSegmented {
                    itemPaddingH: 9
                    options: [
                        { label: root.tr("kb.cat_all"), value: "All" },
                        { label: root.tr("kb.cat_apps"), value: "Launchers & Apps" },
                        { label: root.tr("kb.cat_windows"), value: "Window Management" },
                        { label: root.tr("kb.cat_workspaces"), value: "Workspaces" },
                        { label: root.tr("kb.cat_system"), value: "System & Media" }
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

                    Text {
                        text: String(groupCol.modelData.category_label || groupCol.modelData.category || "").toUpperCase()
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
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
                                        implicitHeight: 42

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 12
                                            spacing: 10

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8

                                                Text {
                                                    text: kbRowWrap.modelData.display_label || kbRowWrap.modelData.label || ""
                                                    color: settingsBridge.textPrimary
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: Boolean(kbRowWrap.modelData.is_custom) || Boolean(kbRowWrap.modelData.is_modified)
                                                    width: 6
                                                    height: 6
                                                    radius: 3
                                                    color: settingsBridge.goldPrimary
                                                }

                                                Item { Layout.fillWidth: true }
                                            }

                                            // Tactile Gold / Alabaster Keycaps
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
                                                        color: isMod ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                                                        border.width: 1
                                                        border.color: isMod ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                                                        Text {
                                                            id: capText
                                                            anchors.centerIn: parent
                                                            text: tok
                                                            color: isMod ? settingsBridge.goldText : settingsBridge.textPrimary
                                                            font.family: settingsBridge.monoFont
                                                            font.pixelSize: 10
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }
                                                }
                                            }

                                            GhostButton {
                                                text: root.tr("kb.edit")
                                                iconName: "edit"
                                                compact: true
                                                implicitWidth: 62
                                                onClicked: root.openEditKeybindModal(kbRowWrap.modelData)
                                            }

                                            Item {
                                                visible: Boolean(kbRowWrap.modelData.is_custom) || Boolean(kbRowWrap.modelData.is_modified)
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 6
                                                    color: actBtnArea.containsMouse ? settingsBridge.statusDangerBg : settingsBridge.bgSelected
                                                    border.width: 1
                                                    border.color: actBtnArea.containsMouse ? settingsBridge.statusDangerBorder : settingsBridge.borderSubtle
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
                    text: root.tr("kb.no_match") + " \"" + settingsBridge.keybindSearch + "\""
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 12
                }
            }
        }
    }
}
