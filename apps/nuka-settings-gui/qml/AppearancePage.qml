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

    FileDialog {
        id: avatarFileDialog
        title: root.tr("appearance.avatar")
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.bmp)"]
        onAccepted: settingsBridge.setLoginPicture(selectedFile.toString())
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

            // -------------------- DESKTOP WALLPAPER (VISUAL GALLERY + LIVE PREVIEW) --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.tr("appearance.sec_wallpaper")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: root.tr("appearance.choose")
                        iconName: "import"
                        compact: true
                        onClicked: wallpaperFileDialog.open()
                    }

                    GhostButton {
                        visible: settingsBridge.wallpaperMode !== "default"
                                 || settingsBridge.wallpaperCustomPath !== ""
                        text: root.tr("appearance.reset")
                        compact: true
                        implicitWidth: 56
                        onClicked: settingsBridge.resetWallpaper()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: wpGalleryCol.implicitHeight + 24

                    ColumnLayout {
                        id: wpGalleryCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        spacing: 10

                        // Visual 4-card Wallpaper Picker Row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Repeater {
                                model: [
                                    { id: "default",   labelKey: "appearance.wallpaper_default",  url: settingsBridge.isDark ? settingsBridge.obsidianWallpaperUrl : settingsBridge.alabasterWallpaperUrl, split: true },
                                    { id: "obsidian",  labelKey: "appearance.obsidian_dark",      url: settingsBridge.obsidianWallpaperUrl,  split: false },
                                    { id: "alabaster", labelKey: "appearance.alabaster_light",    url: settingsBridge.alabasterWallpaperUrl, split: false },
                                    { id: "custom",    labelKey: "appearance.wallpaper_custom",   url: settingsBridge.customWallpaperUrl,    split: false }
                                ]
                                delegate: Item {
                                    id: wpTile
                                    required property var modelData
                                    readonly property bool selected: settingsBridge.wallpaperMode === modelData.id
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    implicitHeight: 96

                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 5

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 8
                                            clip: true
                                            color: settingsBridge.bgCard
                                            border.width: wpTile.selected ? 2 : 1
                                            border.color: wpTile.selected
                                                          ? settingsBridge.goldPrimary
                                                          : (wpTileMa.containsMouse ? settingsBridge.borderStrong : settingsBridge.borderSubtle)

                                            // Adaptive Split Preview (Obsidian left + Alabaster right)
                                            Item {
                                                visible: wpTile.modelData.split
                                                anchors.fill: parent
                                                anchors.margins: wpTile.selected ? 2 : 1

                                                Item {
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.left: parent.left
                                                    width: parent.width * 0.5
                                                    clip: true

                                                    Image {
                                                        anchors.fill: parent
                                                        source: settingsBridge.obsidianWallpaperUrl
                                                        fillMode: Image.PreserveAspectCrop
                                                        smooth: true
                                                        asynchronous: false
                                                    }
                                                }

                                                Item {
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.right: parent.right
                                                    width: parent.width * 0.5
                                                    clip: true

                                                    Image {
                                                        anchors.fill: parent
                                                        source: settingsBridge.alabasterWallpaperUrl
                                                        fillMode: Image.PreserveAspectCrop
                                                        smooth: true
                                                        asynchronous: false
                                                    }
                                                }

                                                Rectangle {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    width: 1
                                                    color: settingsBridge.goldPrimary
                                                    opacity: 0.7
                                                }
                                            }

                                            // Standard Image Preview Thumbnail
                                            Image {
                                                visible: !wpTile.modelData.split && String(wpTile.modelData.url || "").length > 0
                                                anchors.fill: parent
                                                anchors.margins: wpTile.selected ? 2 : 1
                                                source: !wpTile.modelData.split ? String(wpTile.modelData.url || "") : ""
                                                fillMode: Image.PreserveAspectCrop
                                                smooth: true
                                                asynchronous: false
                                            }

                                            // Empty Custom Tile Placeholder (+)
                                            ColumnLayout {
                                                visible: wpTile.modelData.id === "custom" && String(wpTile.modelData.url || "").length === 0
                                                anchors.centerIn: parent
                                                spacing: 3

                                                NukaIcon {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    iconName: "plus"
                                                    size: 16
                                                    opacity: 0.72
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: root.tr("appearance.choose")
                                                    color: settingsBridge.textMuted
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 10
                                                }
                                            }

                                            // Active Gold Check Badge
                                            Rectangle {
                                                visible: wpTile.selected
                                                anchors.right: parent.right
                                                anchors.bottom: parent.bottom
                                                anchors.margins: 6
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: "#D4AF37"

                                                NukaIcon {
                                                    anchors.centerIn: parent
                                                    iconName: "check-dark"
                                                    size: 10
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: root.tr(wpTile.modelData.labelKey)
                                            color: wpTile.selected ? settingsBridge.textPrimary : settingsBridge.textMuted
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: wpTile.selected ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: wpTileMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (wpTile.modelData.id === "custom" && settingsBridge.wallpaperCustomPath === "") {
                                                wallpaperFileDialog.open()
                                            } else {
                                                settingsBridge.setWallpaperMode(wpTile.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Compact Active File Caption Row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("appearance.image_file")
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: settingsBridge.wallpaperDisplayName
                                color: settingsBridge.textSecondary
                                font.family: settingsBridge.monoFont
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }
            }

            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 56
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12
                    Image {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        sourceSize: Qt.size(76, 76)
                        source: settingsBridge.avatarUrl
                        fillMode: Image.PreserveAspectFit
                        cache: false
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.tr("appearance.avatar")
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        color: settingsBridge.textPrimary
                    }
                    GhostButton {
                        text: root.tr("appearance.reset")
                        enabled: !settingsBridge.avatarBusy
                        onClicked: settingsBridge.setLoginPicture("")
                    }
                    GhostButton {
                        text: root.tr("appearance.choose")
                        enabled: !settingsBridge.avatarBusy
                        onClicked: avatarFileDialog.open()
                    }
                }
            }

            // -------------------- DUAL POINTER THEME (NUKA-ALABASTER / NUKA-OBSIDIAN) --------------------
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 44
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    Text {
                        text: settingsBridge.isCjkLocale ? "鼠标指针主题" : "Pointer Theme"
                        color: settingsBridge.textPrimary
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    NukaSegmented {
                        options: [
                            { value: "auto",      label: settingsBridge.isCjkLocale ? "随主题反转" : "Auto" },
                            { value: "alabaster", label: settingsBridge.isCjkLocale ? "白 · Alabaster" : "White" },
                            { value: "obsidian",  label: settingsBridge.isCjkLocale ? "黑 · Obsidian" : "Black" }
                        ]
                        currentValue: settingsBridge.cursorThemeMode
                        onSelected: function(v) { settingsBridge.setCursorThemeMode(v) }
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
