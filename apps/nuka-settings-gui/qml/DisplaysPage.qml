import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    FileDialog {
        id: iccFileDialog
        title: "Select ICC / ICM Color Profile"
        nameFilters: ["ICC Color Profiles (*.icc *.icm)", "All files (*)"]
        onAccepted: {
            var local = settingsBridge.urlToLocalPath(selectedFile.toString())
            if (local) {
                settingsBridge.importIccProfile(local)
            }
        }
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
            y: 14
            width: Math.max(400, flick.width - 48)
            spacing: 11

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.tr("displays.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("displays.visual_layout")
                    iconName: "external"
                    compact: true
                    onClicked: settingsBridge.launchDisplayTool()
                }

                GhostButton {
                    text: root.tr("displays.save_profile")
                    compact: true
                    onClicked: settingsBridge.saveDisplayProfile()
                }

                GhostButton {
                    text: root.tr("displays.detect")
                    iconName: "refresh"
                    compact: true
                    onClicked: settingsBridge.detectDisplays()
                }
            }

            // Multi-monitor switcher strip (shown when 2+ monitors are connected)
            RowLayout {
                visible: (settingsBridge.displaysState.monitors || []).length > 1
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: settingsBridge.displaysState.monitors || []
                    delegate: Item {
                        id: monTab
                        required property var modelData
                        readonly property bool active: modelData.name === settingsBridge.displaysState.monitor_name
                        Layout.fillWidth: true
                        Layout.preferredWidth: 120
                        implicitHeight: 46

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: monTab.active
                                   ? settingsBridge.bgGoldTint
                                   : (monArea.containsMouse ? settingsBridge.bgHover : settingsBridge.bgSurface)
                            border.width: monTab.active ? 1.5 : 1
                            border.color: monTab.active ? settingsBridge.goldPrimary : settingsBridge.borderSubtle
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            NukaIcon {
                                iconName: monTab.active ? "display-gold" : "display"
                                size: 15
                            }

                            Text {
                                text: monTab.modelData.name || ""
                                color: monTab.active ? settingsBridge.goldText : settingsBridge.textPrimary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: (monTab.modelData.resolution_display || "") + " @ " + (monTab.modelData.refresh || "") + "Hz"
                                color: settingsBridge.textSecondary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: monArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.selectMonitor(monTab.modelData.name)
                        }
                    }
                }
            }

            // Active Display Banner (compact hardware capability badges, zero gray subtitle)
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 46

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    NukaIcon {
                        iconName: "display-gold"
                        size: 17
                    }

                    Text {
                        text: (settingsBridge.displaysState.monitor_name || "") + "  ·  "
                              + (settingsBridge.displaysState.resolution_display || "") + " @ "
                              + (settingsBridge.displaysState.refresh_display || "")
                        color: settingsBridge.textPrimary
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    // Capability Badges (shown only when supported/active)
                    RowLayout {
                        spacing: 6

                        Rectangle {
                            visible: Boolean(settingsBridge.displaysState.primary)
                            implicitWidth: priTxt.implicitWidth + 14
                            implicitHeight: 20
                            radius: 5
                            color: settingsBridge.bgGoldTint
                            border.width: 1
                            border.color: settingsBridge.borderGoldSubtle

                            Text {
                                id: priTxt
                                anchors.centerIn: parent
                                text: "Primary"
                                color: settingsBridge.goldText
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        Rectangle {
                            visible: Number(settingsBridge.displaysState.bitdepth) === 10
                            implicitWidth: bdTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 5
                            color: settingsBridge.bgPill
                            border.width: 1
                            border.color: settingsBridge.borderSubtle

                            Text {
                                id: bdTxt
                                anchors.centerIn: parent
                                text: "10-bit"
                                color: settingsBridge.textSecondary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        Rectangle {
                            visible: Boolean(settingsBridge.displaysState.hdr_supported)
                            readonly property bool hdrActive: settingsBridge.displaysState.cm === "hdr"
                            implicitWidth: hdrTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 5
                            color: hdrActive ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                            border.width: 1
                            border.color: hdrActive ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                            Text {
                                id: hdrTxt
                                anchors.centerIn: parent
                                text: "HDR"
                                color: parent.hdrActive ? settingsBridge.goldText : settingsBridge.textSecondary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        Rectangle {
                            visible: Boolean(settingsBridge.displaysState.vrr)
                            implicitWidth: vrrTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 5
                            color: settingsBridge.bgPill
                            border.width: 1
                            border.color: settingsBridge.borderSubtle

                            Text {
                                id: vrrTxt
                                anchors.centerIn: parent
                                text: "VRR"
                                color: settingsBridge.textSecondary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }

            // Display Mode Card
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: dispRows.implicitHeight

                ColumnLayout {
                    id: dispRows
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
                                text: root.tr("displays.resolution")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSelect {
                                Layout.preferredWidth: 168
                                monospace: true
                                options: settingsBridge.displaysState.resolution_options || []
                                currentValue: settingsBridge.displaysState.resolution || ""
                                onSelected: function(v) { settingsBridge.updateDisplay("resolution", v) }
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
                                text: root.tr("displays.refresh_rate")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                visible: (settingsBridge.displaysState.refresh_options || []).length <= 4
                                options: settingsBridge.displaysState.refresh_options || []
                                currentValue: settingsBridge.displaysState.refresh || ""
                                onSelected: function(v) { settingsBridge.updateDisplay("refresh", v) }
                            }

                            NukaSelect {
                                visible: (settingsBridge.displaysState.refresh_options || []).length > 4
                                Layout.preferredWidth: 140
                                monospace: true
                                options: settingsBridge.displaysState.refresh_options || []
                                currentValue: settingsBridge.displaysState.refresh || ""
                                onSelected: function(v) { settingsBridge.updateDisplay("refresh", v) }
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
                                text: root.tr("displays.hidpi_scale")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "1.0×", value: "1.0" },
                                    { label: "1.25×", value: "1.25" },
                                    { label: "1.5×", value: "1.5" },
                                    { label: "1.75×", value: "1.75" },
                                    { label: "2.0×", value: "2.0" }
                                ]
                                currentValue: settingsBridge.displaysState.scale || "1.0"
                                onSelected: function(v) { settingsBridge.updateDisplay("scale", v) }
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
                                text: root.tr("displays.rotation")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSegmented {
                                options: [
                                    { label: "0°", value: "0" },
                                    { label: "90°", value: "1" },
                                    { label: "180°", value: "2" },
                                    { label: "270°", value: "3" }
                                ]
                                currentValue: settingsBridge.displaysState.transform || "0"
                                onSelected: function(v) { settingsBridge.updateDisplay("transform", v) }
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
                                text: root.tr("displays.vrr")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Item { Layout.fillWidth: true }

                            NukaSwitch {
                                checked: Boolean(settingsBridge.displaysState.vrr)
                                onToggled: settingsBridge.updateDisplay("vrr", checked ? "true" : "false")
                            }
                        }
                    }
                }
            }

            // ==================== PANEL & COLOR PROFILE ====================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.tr("displays.sec_color")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: colorRows.implicitHeight

                    ColumnLayout {
                        id: colorRows
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // 1. Panel Backlight Brightness
                        Item {
                            visible: Boolean(settingsBridge.displaysState.brightness_available)
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("displays.brightness")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 210
                                    from: 5
                                    to: 100
                                    stepSize: 1
                                    value: Number(settingsBridge.displaysState.brightness_percent)
                                    onMoved: settingsBridge.updateDisplayBrightness(Math.round(value))
                                }

                                Text {
                                    Layout.preferredWidth: 42
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.displaysState.brightness_percent + "%"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider {
                            visible: Boolean(settingsBridge.displaysState.brightness_available)
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // 2. Color Space / Gamut
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 12

                                Text {
                                    text: root.tr("displays.color_space")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    itemPaddingH: 9
                                    options: settingsBridge.displaysState.color_mode_options || []
                                    currentValue: settingsBridge.displaysState.cm || "auto"
                                    onSelected: function(v) { settingsBridge.updateDisplay("cm", v) }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 3. Color Depth
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("displays.color_depth")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "8-bit", value: "8" },
                                        { label: "10-bit", value: "10" }
                                    ]
                                    currentValue: settingsBridge.displaysState.bitdepth_str || "8"
                                    onSelected: function(v) { settingsBridge.updateDisplay("bitdepth", v) }
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 4. ICC Color Profile (.icc / .icm)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 8

                                Text {
                                    text: root.tr("displays.icc_profile")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property bool customActive: Boolean(settingsBridge.displaysState.has_custom_icc)
                                    implicitWidth: Math.min(240, iccBadgeTxt.implicitWidth + 16)
                                    implicitHeight: 24
                                    radius: 6
                                    color: customActive ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: customActive ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                                    Text {
                                        id: iccBadgeTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        horizontalAlignment: Text.AlignHCenter
                                        text: settingsBridge.displaysState.icc_display || "Default"
                                        color: parent.customActive ? settingsBridge.goldText : settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        elide: Text.ElideMiddle
                                    }
                                }

                                GhostButton {
                                    text: "Import .icc"
                                    iconName: "import"
                                    compact: true
                                    onClicked: iccFileDialog.open()
                                }

                                GhostButton {
                                    visible: Boolean(settingsBridge.displaysState.has_custom_icc)
                                    text: "Reset"
                                    compact: true
                                    implicitWidth: 56
                                    onClicked: settingsBridge.resetIccProfile()
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 5. SDR Brightness (0.50 - 1.50)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("displays.sdr_brightness")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 210
                                    from: 50
                                    to: 150
                                    stepSize: 5
                                    value: Number(settingsBridge.displaysState.sdrbrightness_int)
                                    onMoved: settingsBridge.previewDisplayValue("sdrbrightness", String(Math.round(value)))
                                    onPressedChanged: if (!pressed) settingsBridge.updateDisplay("sdrbrightness", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 42
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.displaysState.sdrbrightness_display || "1.00"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 6. Color Saturation (0.50 - 1.50)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("displays.color_saturation")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 210
                                    from: 50
                                    to: 150
                                    stepSize: 5
                                    value: Number(settingsBridge.displaysState.sdrsaturation_int)
                                    onMoved: settingsBridge.previewDisplayValue("sdrsaturation", String(Math.round(value)))
                                    onPressedChanged: if (!pressed) settingsBridge.updateDisplay("sdrsaturation", String(Math.round(value)))
                                }

                                Text {
                                    Layout.preferredWidth: 42
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.displaysState.sdrsaturation_display || "1.00"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 7. Night Light (hyprsunset)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 38

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("displays.night_light")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    visible: Boolean(settingsBridge.displaysState.night_light)
                                    Layout.preferredWidth: 150
                                    from: 3000
                                    to: 6000
                                    stepSize: 100
                                    value: Number(settingsBridge.displaysState.night_temp || 4200)
                                    onPressedChanged: if (!pressed) settingsBridge.updateNightLight(true, Math.round(value))
                                }

                                Text {
                                    visible: Boolean(settingsBridge.displaysState.night_light)
                                    Layout.preferredWidth: 44
                                    horizontalAlignment: Text.AlignRight
                                    text: (settingsBridge.displaysState.night_temp || 4200) + "K"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.displaysState.night_light)
                                    onToggled: settingsBridge.updateNightLight(checked, Number(settingsBridge.displaysState.night_temp || 4200))
                                }
                            }
                        }

                        NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                        // 8. Virtual Headless Display (Issue #6)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 10

                                Text {
                                    text: settingsBridge.isCjkLocale ? "虚拟无头显示器" : "Virtual Headless Display"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    visible: Boolean(settingsBridge.displaysState.headless_active)
                                    text: "1920×1080"
                                    color: settingsBridge.statusOk
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }

                                NukaSwitch {
                                    checked: Boolean(settingsBridge.displaysState.headless_active)
                                    onToggled: settingsBridge.toggleHeadlessDisplay(checked, "1920x1080@60")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
