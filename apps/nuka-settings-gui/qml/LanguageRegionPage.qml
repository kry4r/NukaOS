import QtQuick
import QtQuick.Layouts

Item {
    id: root

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    property string selectedLang: settingsBridge.languageState.lang || "en_US.UTF-8"

    Connections {
        target: settingsBridge
        function onLanguageChanged() {
            root.selectedLang = settingsBridge.languageState.lang || "en_US.UTF-8"
        }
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
            spacing: 16

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("lang.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }
            }

            // ==================== SYSTEM LANGUAGE ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("lang.sec_language")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: langCol.implicitHeight

                    ColumnLayout {
                        id: langCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 48

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14
                                spacing: 10

                                Text {
                                    text: root.tr("lang.display_language")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 248
                                    implicitHeight: 30
                                    options: settingsBridge.languageState.lang_options || []
                                    currentValue: root.selectedLang
                                    onSelected: function(v) { root.selectedLang = v }
                                }

                                GoldButton {
                                    text: root.tr("lang.apply")
                                    implicitHeight: 30
                                    onClicked: settingsBridge.applyLanguage(root.selectedLang)
                                }
                            }
                        }
                    }
                }
            }

            // ==================== REGION & TIMEZONE ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("lang.sec_region")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: regCol.implicitHeight

                    ColumnLayout {
                        id: regCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 44

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 14

                                Text {
                                    text: root.tr("lang.timezone")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 248
                                    monospace: true
                                    options: settingsBridge.languageState.timezone_options || []
                                    currentValue: settingsBridge.languageState.timezone || "Asia/Shanghai"
                                    onSelected: function(v) { settingsBridge.updateSystemTimezone(v) }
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
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("lang.clock_24h")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.languageState.clock_24h)
                                    onToggled: settingsBridge.setClock24h(checked)
                                }
                            }
                        }
                    }
                }
            }

            // ==================== INPUT METHODS (FCITX5) ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.tr("lang.sec_ime")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: root.tr("lang.reload_ime")
                        iconName: "refresh"
                        compact: true
                        onClicked: settingsBridge.reloadFcitx5()
                    }

                    GhostButton {
                        text: root.tr("lang.fcitx5_settings")
                        iconName: "external"
                        compact: true
                        onClicked: settingsBridge.openFcitx5Config()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: imeCol.implicitHeight

                    ColumnLayout {
                        id: imeCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: settingsBridge.languageState.ime_rows || []
                            delegate: ColumnLayout {
                                id: imeRowWrap
                                required property var modelData
                                required property int index
                                readonly property bool isOn: Boolean(modelData.enabled)
                                readonly property string glyphStr: String(modelData.glyph || "")
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: imeRowWrap.index > 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    Layout.rightMargin: 14
                                }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 44

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12

                                        // Uniform 26x26 rounded glyph badge
                                        Rectangle {
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            radius: 6
                                            color: imeRowWrap.isOn
                                                   ? settingsBridge.bgGoldTint
                                                   : settingsBridge.bgPill
                                            border.width: 1
                                            border.color: imeRowWrap.isOn
                                                          ? settingsBridge.borderGoldSubtle
                                                          : settingsBridge.borderSubtle

                                            Text {
                                                anchors.centerIn: parent
                                                text: imeRowWrap.glyphStr
                                                color: imeRowWrap.isOn
                                                       ? settingsBridge.goldText
                                                       : settingsBridge.textMuted
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: imeRowWrap.glyphStr.length > 1 ? 10 : 12
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            text: imeRowWrap.modelData.label || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaSwitch {
                                            checked: imeRowWrap.isOn
                                            onToggled: settingsBridge.toggleFcitx5Im(imeRowWrap.modelData.id, checked)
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
