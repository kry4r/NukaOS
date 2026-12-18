import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    FileDialog {
        id: wallpaperFileDialog
        title: "Select Desktop Wallpaper Image"
        nameFilters: ["Image Files (*.png *.jpg *.jpeg *.webp *.bmp)", "All files (*)"]
        onAccepted: {
            var local = settingsBridge.urlToLocalPath(selectedFile.toString())
            if (local) {
                settingsBridge.setCustomWallpaper(local)
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 22
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol
            x: 24
            y: 14
            width: Math.max(400, flick.width - 48)
            spacing: 12

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: root.tr("appearance.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GoldButton {
                    text: root.tr("appearance.apply")
                    onClicked: settingsBridge.syncSystemTheme()
                }
            }

            // -------------------- THEME POLARITY --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.tr("appearance.sec_polarity")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    // Obsidian Dark Theme Card
                    Item {
                        id: darkCard
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 146
                        readonly property bool isDarkSelected: settingsBridge.themePolarity === "dark"

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 10
                                color: "#0D0D12"
                                border.width: darkCard.isDarkSelected ? 2 : 1
                                border.color: darkCard.isDarkSelected
                                              ? settingsBridge.goldPrimary
                                              : (darkCardMouse.containsMouse
                                                 ? settingsBridge.borderStrong
                                                 : settingsBridge.borderSubtle)

                                Canvas {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        var w = width
                                        var h = height
                                        ctx.clearRect(0, 0, w, h)

                                        var r = 8
                                        ctx.beginPath()
                                        ctx.moveTo(r, 0)
                                        ctx.lineTo(w - r, 0)
                                        ctx.quadraticCurveTo(w, 0, w, r)
                                        ctx.lineTo(w, h - r)
                                        ctx.quadraticCurveTo(w, h, w - r, h)
                                        ctx.lineTo(r, h)
                                        ctx.quadraticCurveTo(0, h, 0, h - r)
                                        ctx.lineTo(0, r)
                                        ctx.quadraticCurveTo(0, 0, r, 0)
                                        ctx.closePath()
                                        ctx.save()
                                        ctx.clip()

                                        var bg = ctx.createLinearGradient(0, 0, w, h)
                                        bg.addColorStop(0, "#101016")
                                        bg.addColorStop(0.5, "#191922")
                                        bg.addColorStop(1, "#0B0B10")
                                        ctx.fillStyle = bg
                                        ctx.fillRect(0, 0, w, h)

                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.72)
                                        ctx.bezierCurveTo(w * 0.28, h * 0.32, w * 0.65, h * 0.85, w + 20, h * 0.25)
                                        ctx.lineTo(w + 20, h + 20)
                                        ctx.lineTo(-20, h + 20)
                                        ctx.closePath()
                                        var wave = ctx.createLinearGradient(0, h * 0.25, w, h)
                                        wave.addColorStop(0, "#23232F")
                                        wave.addColorStop(1, "#0E0E14")
                                        ctx.fillStyle = wave
                                        ctx.fill()

                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.72)
                                        ctx.bezierCurveTo(w * 0.28, h * 0.32, w * 0.65, h * 0.85, w + 20, h * 0.25)
                                        ctx.strokeStyle = "rgba(212, 175, 55, 0.32)"
                                        ctx.lineWidth = 1.25
                                        ctx.stroke()

                                        ctx.restore()
                                    }
                                }

                                // Mini desktop top bar
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 9
                                    height: 9
                                    radius: 4
                                    color: "#14141B"
                                    border.width: 1
                                    border.color: "#242430"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10
                                        height: 4
                                        radius: 2
                                        color: "#D4AF37"
                                    }
                                }

                                // Mini floating window
                                Rectangle {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: parent.width * 0.56
                                    height: parent.height * 0.60
                                    radius: 6
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: "#2B2B38"

                                    Rectangle {
                                        x: 8
                                        y: 10
                                        width: parent.width * 0.24
                                        height: parent.height - 18
                                        radius: 3
                                        color: "#1C1C26"
                                    }

                                    Rectangle {
                                        x: parent.width * 0.24 + 16
                                        y: 10
                                        width: parent.width * 0.62
                                        height: 9
                                        radius: 3
                                        color: "#23232F"
                                    }
                                }

                                // Centered gold active checkmark badge
                                Rectangle {
                                    visible: darkCard.isDarkSelected
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: "#D4AF37"

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "check-dark"
                                        size: 14
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.tr("appearance.obsidian_dark")
                                color: darkCard.isDarkSelected ? settingsBridge.textPrimary : settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: darkCard.isDarkSelected ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: darkCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.setThemePolarity("dark")
                        }
                    }

                    // Alabaster Light Theme Card
                    Item {
                        id: lightCard
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 146
                        readonly property bool isLightSelected: settingsBridge.themePolarity === "light"

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 10
                                color: "#ECECF0"
                                border.width: lightCard.isLightSelected ? 2 : 1
                                border.color: lightCard.isLightSelected
                                              ? settingsBridge.goldPrimary
                                              : (lightCardMouse.containsMouse
                                                 ? settingsBridge.borderStrong
                                                 : settingsBridge.borderSubtle)

                                Canvas {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        var w = width
                                        var h = height
                                        ctx.clearRect(0, 0, w, h)

                                        var r = 8
                                        ctx.beginPath()
                                        ctx.moveTo(r, 0)
                                        ctx.lineTo(w - r, 0)
                                        ctx.quadraticCurveTo(w, 0, w, r)
                                        ctx.lineTo(w, h - r)
                                        ctx.quadraticCurveTo(w, h, w - r, h)
                                        ctx.lineTo(r, h)
                                        ctx.quadraticCurveTo(0, h, 0, h - r)
                                        ctx.lineTo(0, r)
                                        ctx.quadraticCurveTo(0, 0, r, 0)
                                        ctx.closePath()
                                        ctx.save()
                                        ctx.clip()

                                        var bg = ctx.createLinearGradient(0, 0, w, h)
                                        bg.addColorStop(0, "#F6F5F8")
                                        bg.addColorStop(0.55, "#E2E1E8")
                                        bg.addColorStop(1, "#D2D1DA")
                                        ctx.fillStyle = bg
                                        ctx.fillRect(0, 0, w, h)

                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.74)
                                        ctx.bezierCurveTo(w * 0.30, h * 0.34, w * 0.64, h * 0.86, w + 20, h * 0.24)
                                        ctx.lineTo(w + 20, h + 20)
                                        ctx.lineTo(-20, h + 20)
                                        ctx.closePath()
                                        var wave = ctx.createLinearGradient(0, h * 0.25, w, h)
                                        wave.addColorStop(0, "#FFFFFF")
                                        wave.addColorStop(1, "#D8D7E0")
                                        ctx.fillStyle = wave
                                        ctx.fill()

                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.74)
                                        ctx.bezierCurveTo(w * 0.30, h * 0.34, w * 0.64, h * 0.86, w + 20, h * 0.24)
                                        ctx.strokeStyle = "rgba(179, 139, 29, 0.48)"
                                        ctx.lineWidth = 1.4
                                        ctx.stroke()

                                        ctx.restore()
                                    }
                                }

                                // Mini light top bar
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 9
                                    height: 9
                                    radius: 4
                                    color: "#FFFFFF"
                                    border.width: 1
                                    border.color: "#D8D8E2"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10
                                        height: 4
                                        radius: 2
                                        color: "#B38B1D"
                                    }
                                }

                                // Mini floating light window
                                Rectangle {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: parent.width * 0.56
                                    height: parent.height * 0.60
                                    radius: 6
                                    color: "#FFFFFF"
                                    border.width: 1
                                    border.color: "#D5D5DF"

                                    Rectangle {
                                        x: 8
                                        y: 10
                                        width: parent.width * 0.24
                                        height: parent.height - 18
                                        radius: 3
                                        color: "#F0F0F5"
                                    }

                                    Rectangle {
                                        x: parent.width * 0.24 + 16
                                        y: 10
                                        width: parent.width * 0.62
                                        height: 9
                                        radius: 3
                                        color: "#E8E8F0"
                                    }
                                }

                                Rectangle {
                                    visible: lightCard.isLightSelected
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: "#D4AF37"

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "check-dark"
                                        size: 14
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.tr("appearance.alabaster_light")
                                color: lightCard.isLightSelected ? settingsBridge.textPrimary : settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: lightCard.isLightSelected ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: lightCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.setThemePolarity("light")
                        }
                    }
                }
            }

            // -------------------- DESKTOP WALLPAPER --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.tr("appearance.sec_wallpaper")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: wpCol.implicitHeight

                    ColumnLayout {
                        id: wpCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Row 1: Wallpaper Mode
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("appearance.wallpaper_mode")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: root.tr("appearance.wallpaper_default"), value: "default" },
                                        { label: root.tr("appearance.wallpaper_custom"), value: "custom" }
                                    ]
                                    currentValue: settingsBridge.wallpaperMode
                                    itemPaddingH: 11
                                    onSelected: function(val) { settingsBridge.setWallpaperMode(val) }
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // Row 2: Image File
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 8

                                Text {
                                    text: root.tr("appearance.image_file")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    readonly property bool isCustomActive: settingsBridge.wallpaperMode === "custom"
                                                                           && settingsBridge.wallpaperCustomPath !== ""
                                    implicitWidth: Math.min(240, wpFileTxt.implicitWidth + 16)
                                    implicitHeight: 24
                                    radius: 6
                                    color: isCustomActive ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: isCustomActive ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                                    Text {
                                        id: wpFileTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        horizontalAlignment: Text.AlignHCenter
                                        text: settingsBridge.wallpaperDisplayName
                                        color: parent.isCustomActive ? settingsBridge.goldText : settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        elide: Text.ElideMiddle
                                    }
                                }

                                GhostButton {
                                    text: root.tr("appearance.choose")
                                    iconName: "import"
                                    compact: true
                                    onClicked: wallpaperFileDialog.open()
                                }

                                GhostButton {
                                    visible: settingsBridge.wallpaperMode === "custom"
                                             || settingsBridge.wallpaperCustomPath !== ""
                                    text: root.tr("appearance.reset")
                                    compact: true
                                    implicitWidth: 56
                                    onClicked: settingsBridge.resetWallpaper()
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- SURFACE & ACCENT --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.tr("appearance.sec_surface")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: surfaceCol.implicitHeight

                    ColumnLayout {
                        id: surfaceCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Accent Gold
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("appearance.accent_gold")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: accentRow.implicitWidth + 16
                                    implicitHeight: 24
                                    radius: 6
                                    color: settingsBridge.bgPill
                                    border.width: 1
                                    border.color: settingsBridge.borderSubtle

                                    RowLayout {
                                        id: accentRow
                                        anchors.centerIn: parent
                                        spacing: 7

                                        Rectangle {
                                            width: 12
                                            height: 12
                                            radius: 3
                                            color: settingsBridge.accentGold
                                            border.width: 1
                                            border.color: settingsBridge.goldBright
                                        }

                                        Text {
                                            text: settingsBridge.accentGold
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // Window Opacity
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: root.tr("appearance.window_opacity")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 186
                                    from: 70
                                    to: 100
                                    stepSize: 1
                                    value: settingsBridge.windowOpacity
                                    onMoved: settingsBridge.setWindowOpacity(Math.round(value))
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.windowOpacity + "%"
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // Corner Radius
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("appearance.corner_radius")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "8px", value: "8" },
                                        { label: "12px", value: "12" },
                                        { label: "16px", value: "16" }
                                    ]
                                    currentValue: String(settingsBridge.cornerRadius)
                                    itemPaddingH: 12
                                    onSelected: function(val) { settingsBridge.setCornerRadius(parseInt(val, 10)) }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- TOP BAR & SYSTEM --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.tr("appearance.sec_topbar")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: barCol.implicitHeight

                    ColumnLayout {
                        id: barCol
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
                                    text: root.tr("appearance.proxy_capsule")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: settingsBridge.proxyCapsuleEnabled
                                    onToggled: settingsBridge.setProxyCapsuleEnabled(checked)
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 40

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: root.tr("appearance.sync_boot")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                GhostButton {
                                    text: root.tr("appearance.sync_btn")
                                    compact: true
                                    implicitHeight: 26
                                    onClicked: settingsBridge.syncSystemTheme()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
