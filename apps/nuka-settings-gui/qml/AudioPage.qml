import QtQuick
import QtQuick.Layouts

Item {
    id: root

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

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
            spacing: 14

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("audio.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("audio.mixer")
                    iconName: "external"
                    compact: true
                    onClicked: settingsBridge.launchAudioMixer()
                }

                GhostButton {
                    text: root.tr("audio.refresh")
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.refreshAudio()
                }
            }

            // ==================== OUTPUT ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.tr("audio.sec_output")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: outCol.implicitHeight

                    ColumnLayout {
                        id: outCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("audio.output_device")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 268
                                    options: settingsBridge.audioState.output_devices || []
                                    currentValue: settingsBridge.audioState.output_device_id || ""
                                    onSelected: function(v) { settingsBridge.updateAudio("output_device", v) }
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
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("audio.output_volume")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 210
                                    from: 0
                                    to: 100
                                    stepSize: 1
                                    value: Number(settingsBridge.audioState.output_volume)
                                    onMoved: settingsBridge.updateAudio("output_volume", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 40
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.audioState.output_volume + "%"
                                    color: settingsBridge.audioState.muted
                                           ? settingsBridge.textDisabled
                                           : settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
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
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("audio.mute_output")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.audioState.muted)
                                    onToggled: settingsBridge.updateAudio("muted", checked ? "true" : "false")
                                }
                            }
                        }
                    }
                }
            }

            // ==================== INPUT ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.tr("audio.sec_input")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: inCol.implicitHeight

                    ColumnLayout {
                        id: inCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("audio.input_device")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 268
                                    options: settingsBridge.audioState.input_devices || []
                                    currentValue: settingsBridge.audioState.input_device_id || ""
                                    onSelected: function(v) { settingsBridge.updateAudio("input_device", v) }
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
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("audio.input_gain")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 210
                                    from: 0
                                    to: 100
                                    stepSize: 1
                                    value: Number(settingsBridge.audioState.input_gain)
                                    onMoved: settingsBridge.updateAudio("input_gain", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 40
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.audioState.input_gain + "%"
                                    color: settingsBridge.audioState.input_muted
                                           ? settingsBridge.textDisabled
                                           : settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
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
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("audio.mute_mic")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.audioState.input_muted)
                                    onToggled: settingsBridge.updateAudio("input_muted", checked ? "true" : "false")
                                }
                            }
                        }
                    }
                }
            }

            // ==================== SYSTEM SOUNDSCAPE ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.tr("audio.sec_soundscape")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: soundCol.implicitHeight

                    ColumnLayout {
                        id: soundCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("audio.soundscape_enabled")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.audioState.soundscape_enabled)
                                    onToggled: settingsBridge.updateAudio("soundscape_enabled", checked ? "true" : "false")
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
                                anchors.rightMargin: 16
                                spacing: 12

                                Text {
                                    text: root.tr("audio.soundscape_volume")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 186
                                    from: 0
                                    to: 100
                                    stepSize: 1
                                    enabled: Boolean(settingsBridge.audioState.soundscape_enabled)
                                    value: Number(settingsBridge.audioState.soundscape_volume)
                                    onMoved: settingsBridge.updateAudio("soundscape_volume", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.audioState.soundscape_volume + "%"
                                    color: settingsBridge.audioState.soundscape_enabled
                                           ? settingsBridge.textSecondary
                                           : settingsBridge.textDisabled
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                GhostButton {
                                    text: root.tr("audio.preview")
                                    compact: true
                                    implicitWidth: 64
                                    enabled: Boolean(settingsBridge.audioState.soundscape_enabled)
                                    onClicked: settingsBridge.previewSoundscape()
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // Signature 21-cue NukaOS Soundscape quick audition chips
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: cueFlow.implicitHeight + 18

                            Flow {
                                id: cueFlow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                anchors.topMargin: 9
                                spacing: 6

                                Repeater {
                                    model: [
                                        { id: "boot-chime",         en: "Startup",   zh: "启动" },
                                        { id: "notify-soft",        en: "Notify",    zh: "通知" },
                                        { id: "notify-important",   en: "Alert",     zh: "重要" },
                                        { id: "mail-arrive",        en: "Mail",      zh: "邮件" },
                                        { id: "ai-done",            en: "AI Done",   zh: "AI完成" },
                                        { id: "approval-prompt",    en: "Approval",  zh: "审批" },
                                        { id: "screenshot-shutter", en: "Shutter",   zh: "快门" },
                                        { id: "record-start",       en: "Rec",       zh: "录屏" },
                                        { id: "island-expand",      en: "Island",    zh: "中岛" },
                                        { id: "dock-click",         en: "Dock",      zh: "Dock" }
                                    ]
                                    delegate: GhostButton {
                                        required property var modelData
                                        text: settingsBridge.isCjkLocale ? modelData.zh : modelData.en
                                        compact: true
                                        enabled: Boolean(settingsBridge.audioState.soundscape_enabled)
                                        onClicked: settingsBridge.playSoundCue(modelData.id)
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
