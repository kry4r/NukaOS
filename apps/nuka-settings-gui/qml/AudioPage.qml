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
            spacing: 16

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Audio"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    implicitWidth: pwTxt.implicitWidth + 14
                    implicitHeight: 22
                    radius: 6
                    color: "#1A1A23"
                    border.width: 1
                    border.color: "#2A2A36"

                    Text {
                        id: pwTxt
                        anchors.centerIn: parent
                        text: "PipeWire · WirePlumber"
                        color: "#9A9AA8"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "Soundcard Mixer (pavucontrol-qt)"
                    iconName: "external"
                    compact: true
                    onClicked: settingsBridge.launchAudioMixer()
                }

                GhostButton {
                    text: "Refresh"
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.refreshAudio()
                }
            }

            // ==================== OUTPUT ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "OUTPUT"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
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
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Output Device"
                                    color: "#E8E8F0"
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
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Output Volume"
                                    color: "#E8E8F0"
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
                                    color: settingsBridge.audioState.muted ? "#7A7A8C" : "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Mute Output"
                                    color: "#E8E8F0"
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
                spacing: 8

                Text {
                    text: "INPUT"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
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
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Input Device"
                                    color: "#E8E8F0"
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
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Input Gain"
                                    color: "#E8E8F0"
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
                                    color: settingsBridge.audioState.input_muted ? "#7A7A8C" : "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Mute Microphone"
                                    color: "#E8E8F0"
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
        }
    }
}
