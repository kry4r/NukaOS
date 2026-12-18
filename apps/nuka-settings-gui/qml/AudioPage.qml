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

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Audio"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: pwTxt.implicitWidth + 16
                    implicitHeight: 24
                    radius: 6
                    color: "#1A1A23"
                    border.width: 1
                    border.color: "#2A2A36"

                    Text {
                        id: pwTxt
                        anchors.centerIn: parent
                        text: "PipeWire · WirePlumber"
                        color: "#A4A4B4"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                    }
                }
            }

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
                                    Layout.preferredWidth: 240
                                    options: [
                                        { label: "Built-in Audio Analog Stereo", value: "Built-in Audio Analog Stereo" },
                                        { label: "USB-C Reference DAC", value: "USB-C Reference DAC" },
                                        { label: "HDMI / DisplayPort Audio", value: "HDMI / DisplayPort Audio" }
                                    ]
                                    currentValue: settingsBridge.audioState.output_device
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
                                    Layout.preferredWidth: 200
                                    from: 0
                                    to: 100
                                    stepSize: 1
                                    value: Number(settingsBridge.audioState.output_volume)
                                    onMoved: settingsBridge.updateAudio("output_volume", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.audioState.output_volume + "%"
                                    color: "#D2D2DE"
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
                                    Layout.preferredWidth: 240
                                    options: [
                                        { label: "Digital Microphone Array", value: "Digital Microphone Array" },
                                        { label: "USB Studio Microphone", value: "USB Studio Microphone" }
                                    ]
                                    currentValue: settingsBridge.audioState.input_device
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
                                    Layout.preferredWidth: 200
                                    from: 0
                                    to: 100
                                    stepSize: 1
                                    value: Number(settingsBridge.audioState.input_gain)
                                    onMoved: settingsBridge.updateAudio("input_gain", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 38
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.audioState.input_gain + "%"
                                    color: "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
