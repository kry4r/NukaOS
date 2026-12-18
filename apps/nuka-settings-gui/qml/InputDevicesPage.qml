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
            y: 14
            width: Math.max(400, flick.width - 48)
            spacing: 12

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Input & Devices"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GoldButton {
                    text: "Apply & Reload"
                    onClicked: settingsBridge.applyInputSettings()
                }
            }

            // ==================== KEYBOARD ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "KEYBOARD"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: kbCol.implicitHeight

                    ColumnLayout {
                        id: kbCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Keyboard Layout"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSelect {
                                    Layout.preferredWidth: 196
                                    options: settingsBridge.inputState.layout_options || []
                                    currentValue: settingsBridge.inputState.kb_layout || "us"
                                    onSelected: function(v) { settingsBridge.updateInput("kb_layout", v) }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Repeat Rate"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 200
                                    from: 20
                                    to: 60
                                    stepSize: 1
                                    value: Number(settingsBridge.inputState.repeat_rate)
                                    onMoved: settingsBridge.updateInput("repeat_rate", String(Math.round(value)))
                                    onPressedChanged: if (!pressed) settingsBridge.applyInputSettings()
                                }

                                Text {
                                    Layout.preferredWidth: 50
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.inputState.repeat_rate + " /s"
                                    color: "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Repeat Delay"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 200
                                    from: 150
                                    to: 500
                                    stepSize: 10
                                    value: Number(settingsBridge.inputState.repeat_delay)
                                    onMoved: settingsBridge.updateInput("repeat_delay", String(Math.round(value)))
                                    onPressedChanged: if (!pressed) settingsBridge.applyInputSettings()
                                }

                                Text {
                                    Layout.preferredWidth: 50
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.inputState.repeat_delay + " ms"
                                    color: "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }

            // ==================== TOUCHPAD & MOUSE ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "TOUCHPAD & MOUSE"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: tpCol.implicitHeight

                    ColumnLayout {
                        id: tpCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Natural Scroll"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.inputState.natural_scroll)
                                    onToggled: settingsBridge.updateInput("natural_scroll", checked ? "true" : "false")
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Tap-to-Click"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.inputState.tap_to_click)
                                    onToggled: settingsBridge.updateInput("tap_to_click", checked ? "true" : "false")
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Disable While Typing"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.inputState.disable_while_typing)
                                    onToggled: settingsBridge.updateInput("disable_while_typing", checked ? "true" : "false")
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Acceleration Profile"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "Flat", value: "flat" },
                                        { label: "Adaptive", value: "adaptive" }
                                    ]
                                    currentValue: settingsBridge.inputState.accel_profile || "flat"
                                    onSelected: function(v) { settingsBridge.updateInput("accel_profile", v) }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Pointer Sensitivity"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 200
                                    from: -100
                                    to: 100
                                    stepSize: 5
                                    value: Number(settingsBridge.inputState.sensitivity_int)
                                    onMoved: settingsBridge.updateInput("sensitivity_int", String(Math.round(value)))
                                    onPressedChanged: if (!pressed) settingsBridge.applyInputSettings()
                                }

                                Text {
                                    Layout.preferredWidth: 50
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.inputState.sensitivity_display || "0.00"
                                    color: "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }

            // ==================== BLUETOOTH ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "BLUETOOTH"
                        color: "#8A8A9A"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.9
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Scan"
                        iconName: "refresh"
                        compact: true
                        onClicked: settingsBridge.scanBluetooth()
                    }

                    GhostButton {
                        text: "Open Manager"
                        iconName: "external"
                        compact: true
                        onClicked: settingsBridge.openBluetoothManager()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: btCol.implicitHeight

                    ColumnLayout {
                        id: btCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Adapter Power Row
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 48

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 12

                                NukaIcon {
                                    iconName: settingsBridge.inputState.bluetooth_powered ? "bluetooth-gold" : "bluetooth"
                                    size: 17
                                }

                                ColumnLayout {
                                    spacing: 1

                                    Text {
                                        text: "Bluetooth Adapter"
                                        color: "#EFEFF4"
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        text: settingsBridge.inputState.bluetooth_adapter || ""
                                        color: "#7E7E90"
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: settingsBridge.inputState.bluetooth_summary || ""
                                    color: settingsBridge.inputState.bluetooth_powered ? "#68CE8A" : "#8A8A9A"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.inputState.bluetooth_powered)
                                    enabled: Boolean(settingsBridge.inputState.bluetooth_available)
                                    onToggled: settingsBridge.toggleBluetoothPower(checked)
                                }
                            }
                        }

                        // Paired Devices
                        Repeater {
                            model: settingsBridge.inputState.bluetooth_devices || []
                            delegate: ColumnLayout {
                                id: devWrap
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 39

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: devWrap.modelData.name || ""
                                            color: "#EFEFF4"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Rectangle {
                                            implicitWidth: kindTxt.implicitWidth + 10
                                            implicitHeight: 18
                                            radius: 4
                                            color: "#1B1B24"
                                            border.width: 1
                                            border.color: "#2A2A36"

                                            Text {
                                                id: kindTxt
                                                anchors.centerIn: parent
                                                text: devWrap.modelData.kind || "Device"
                                                color: "#9A9AA8"
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 9
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Text {
                                            text: devWrap.modelData.mac || ""
                                            color: "#6C6C7C"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                        }

                                        Item { Layout.fillWidth: true }

                                        Rectangle {
                                            implicitWidth: connTxt.implicitWidth + 14
                                            implicitHeight: 20
                                            radius: 5
                                            color: devWrap.modelData.connected ? "#15261D" : "#1A1A23"
                                            border.width: 1
                                            border.color: devWrap.modelData.connected ? "#2C563E" : "#2A2A36"

                                            Text {
                                                id: connTxt
                                                anchors.centerIn: parent
                                                text: devWrap.modelData.connected ? "Connected" : "Paired"
                                                color: devWrap.modelData.connected ? "#68CE8A" : "#8E8E9E"
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        GhostButton {
                                            text: devWrap.modelData.connected ? "Disconnect" : "Connect"
                                            compact: true
                                            implicitWidth: 78
                                            enabled: Boolean(settingsBridge.inputState.bluetooth_powered)
                                            onClicked: settingsBridge.toggleBluetoothDevice(
                                                devWrap.modelData.mac,
                                                !Boolean(devWrap.modelData.connected)
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        // Empty Devices Row
                        ColumnLayout {
                            visible: (settingsBridge.inputState.bluetooth_devices || []).length === 0
                            Layout.fillWidth: true
                            spacing: 0

                            NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 42

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 16
                                    text: "No paired Bluetooth devices — click Scan or Open Manager"
                                    color: "#767686"
                                    font.family: settingsBridge.uiFont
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
