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
                    text: root.tr("input.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GoldButton {
                    text: root.tr("input.apply")
                    onClicked: settingsBridge.applyInputSettings()
                }
            }

            // ==================== KEYBOARD ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("input.sec_keyboard")
                    color: settingsBridge.textMuted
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
                                    text: root.tr("input.kb_layout")
                                    color: settingsBridge.textPrimary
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
                                    text: root.tr("input.repeat_rate")
                                    color: settingsBridge.textPrimary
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
                                    color: settingsBridge.textSecondary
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
                                    text: root.tr("input.repeat_delay")
                                    color: settingsBridge.textPrimary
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
                                    color: settingsBridge.textSecondary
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
                    text: root.tr("input.sec_touchpad")
                    color: settingsBridge.textMuted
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
                                    text: root.tr("input.natural_scroll")
                                    color: settingsBridge.textPrimary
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
                                    text: root.tr("input.tap_click")
                                    color: settingsBridge.textPrimary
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
                                    text: root.tr("input.dwt")
                                    color: settingsBridge.textPrimary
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
                                    text: root.tr("input.accel_profile")
                                    color: settingsBridge.textPrimary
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
                                    text: root.tr("input.sensitivity")
                                    color: settingsBridge.textPrimary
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
                                    color: settingsBridge.textSecondary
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
                        text: root.tr("input.sec_bluetooth")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.9
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: settingsBridge.bluetoothScanning ? root.tr("input.scanning") : root.tr("input.scan")
                        iconName: "refresh"
                        compact: true
                        enabled: !settingsBridge.bluetoothScanning
                        onClicked: settingsBridge.scanBluetooth()
                    }

                    GhostButton {
                        text: root.tr("input.open_manager")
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
                            implicitHeight: 42

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                NukaIcon {
                                    iconName: settingsBridge.inputState.bluetooth_powered ? "bluetooth-gold" : "bluetooth"
                                    size: 16
                                }

                                Text {
                                    text: root.tr("input.bt_adapter")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: btStateTxt.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 5
                                    color: settingsBridge.inputState.bluetooth_powered
                                           ? settingsBridge.statusOkBg
                                           : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: settingsBridge.inputState.bluetooth_powered
                                                  ? settingsBridge.statusOkBorder
                                                  : settingsBridge.borderSubtle

                                    Text {
                                        id: btStateTxt
                                        anchors.centerIn: parent
                                        text: settingsBridge.inputState.bluetooth_summary || "Off"
                                        color: settingsBridge.inputState.bluetooth_powered
                                               ? settingsBridge.statusOk
                                               : settingsBridge.textSecondary
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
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
                                    implicitHeight: 40

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: devWrap.modelData.name || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Rectangle {
                                            implicitWidth: kindTxt.implicitWidth + 12
                                            implicitHeight: 19
                                            radius: 5
                                            color: settingsBridge.bgPill
                                            border.width: 1
                                            border.color: settingsBridge.borderSubtle

                                            Text {
                                                id: kindTxt
                                                anchors.centerIn: parent
                                                text: devWrap.modelData.kind || "Device"
                                                color: settingsBridge.textSecondary
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Item { Layout.fillWidth: true }

                                        Item {
                                            readonly property bool isConn: Boolean(devWrap.modelData.connected)
                                            readonly property bool canClick: Boolean(settingsBridge.inputState.bluetooth_powered)
                                            Layout.preferredWidth: 86
                                            implicitHeight: 26

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 7
                                                color: !parent.canClick
                                                       ? settingsBridge.bgDisabled
                                                       : (parent.isConn
                                                          ? settingsBridge.statusOkBg
                                                          : (devActMouse.containsMouse
                                                             ? settingsBridge.bgHover
                                                             : settingsBridge.bgSelected))
                                                border.width: 1
                                                border.color: !parent.canClick
                                                              ? settingsBridge.borderSubtle
                                                              : (parent.isConn
                                                                 ? settingsBridge.statusOkBorder
                                                                 : (devActMouse.containsMouse
                                                                    ? settingsBridge.borderStrong
                                                                    : settingsBridge.borderSubtle))
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: parent.isConn ? root.tr("input.bt_connected") : root.tr("input.bt_connect")
                                                color: !parent.canClick
                                                       ? settingsBridge.textDisabled
                                                       : (parent.isConn
                                                          ? settingsBridge.statusOk
                                                          : settingsBridge.textPrimary)
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }

                                            MouseArea {
                                                id: devActMouse
                                                anchors.fill: parent
                                                enabled: parent.canClick
                                                hoverEnabled: true
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: settingsBridge.toggleBluetoothDevice(
                                                    devWrap.modelData.mac,
                                                    !Boolean(devWrap.modelData.connected)
                                                )
                                            }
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
                                implicitHeight: 40

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 16
                                    text: root.tr("input.bt_empty")
                                    color: settingsBridge.textMuted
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
