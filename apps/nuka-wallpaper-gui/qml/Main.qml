import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

// NukaOS v3.0 Wallpaper Studio Pro (3-Pane Architectural Workstation Layout)
// Faithfully implements docs/design/v3-evolution/04-wallpaper-studio-pro-dark.jpg
// Follows AGENTS.md: 2560x1440 compact density, solid-tone matte frost, 1:1 Dark/Light parity,
// high-contrast ivory/ink primary buttons, restrained champagne-gold <= 5%, zero gray subtitles.
ApplicationWindow {
    id: win
    visible: true
    width: 1060
    height: 640
    minimumWidth: 880
    minimumHeight: 540
    title: wpBridge.isZh ? "壁纸工作室" : "Wallpaper Studio"
    color: wpBridge.isDark ? "#0D0D12" : "#F5F4F0"

    readonly property color bgSidebar: wpBridge.isDark ? "#101016" : "#F3F2EE"
    readonly property color bgCanvas: wpBridge.isDark ? "#0D0D12" : "#FAF9F6"
    readonly property color bgInspector: wpBridge.isDark ? "#101016" : "#F3F2EE"
    readonly property color bgControl: wpBridge.isDark ? "#181822" : "#FFFFFF"
    readonly property color bgHover: wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06)
    readonly property color borderSubtle: wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
    readonly property color textPrimary: wpBridge.isDark ? "#F2F2F4" : "#121216"
    readonly property color textMuted: wpBridge.isDark ? "#8A8A98" : "#5E5E6C"
    readonly property color goldPrimary: wpBridge.isDark ? "#D4AF37" : "#9C7614"
    readonly property color sageGreen: wpBridge.isDark ? "#46AE6B" : "#2E8550"

    readonly property var currentEntry: wpBridge.selectedEntry || ({})

    function iconUrl(name) {
        if (!wpBridge.iconBase) return ""
        return wpBridge.iconBase + name + (wpBridge.isDark ? ".svg" : "-dark.svg")
    }

    FileDialog {
        id: importDialog
        title: wpBridge.isZh ? "导入壁纸" : "Import Wallpaper"
        nameFilters: ["Images (*.jpg *.jpeg *.png *.webp *.bmp)", "All files (*)"]
        onAccepted: {
            var local = wpBridge.urlToLocalPath(selectedFile.toString())
            if (local) wpBridge.importWallpaper(local)
        }
    }

    FolderDialog {
        id: folderDialog
        title: wpBridge.isZh ? "添加壁纸目录" : "Add Wallpaper Folder"
        onAccepted: {
            var local = wpBridge.urlToLocalPath(selectedFolder.toString())
            if (local) wpBridge.addFolder(local)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ==================== SLIM 34px ARCHITECTURAL TITLE BAR ====================
        Rectangle {
            Layout.fillWidth: true
            height: 34
            color: wpBridge.isDark ? "#0F0F15" : "#F1F0EC"

            Text {
                anchors.centerIn: parent
                text: wpBridge.isZh ? "壁纸工作室" : "Wallpaper Studio"
                color: win.textPrimary
                font.family: wpBridge.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Theme quick-toggle
                Rectangle {
                    width: 24; height: 22; radius: 5
                    color: thMa.containsMouse ? win.bgHover : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        sourceSize: Qt.size(24, 24)
                        source: win.iconUrl(wpBridge.isDark ? "theme-sun" : "theme-moon")
                    }
                    MouseArea {
                        id: thMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: wpBridge.toggleTheme()
                    }
                }

                // Architectural close button
                Rectangle {
                    width: 24; height: 22; radius: 5
                    color: closeMa.containsMouse ? Qt.rgba(0.85, 0.35, 0.35, 0.22) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: win.textPrimary
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: closeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: win.close()
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 1; color: win.borderSubtle
            }
        }

        // ==================== 3-PANE WORKSTATION BODY ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ==================== LEFT SIDEBAR (188px) ====================
            Rectangle {
                Layout.preferredWidth: 188
                Layout.fillHeight: true
                color: win.bgSidebar

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    // Compact Search Input
                    Rectangle {
                        Layout.fillWidth: true
                        height: 28
                        radius: 7
                        color: win.bgControl
                        border.width: 1
                        border.color: searchField.activeFocus ? win.goldPrimary : win.borderSubtle

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Image {
                                width: 12; height: 12
                                sourceSize: Qt.size(24, 24)
                                source: win.iconUrl("search")
                                opacity: 0.72
                            }

                            TextInput {
                                id: searchField
                                Layout.fillWidth: true
                                color: win.textPrimary
                                font.family: wpBridge.uiFont
                                font.pixelSize: 11
                                selectByMouse: true
                                clip: true
                                onTextChanged: wpBridge.setSearchQuery(text)

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !searchField.text && !searchField.activeFocus
                                    text: wpBridge.isZh ? "搜索壁纸..." : "Search"
                                    color: win.textMuted
                                    font.family: wpBridge.uiFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    // Category Navigation with 2px Gold Active Indicator
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: [
                                { id: "all",       en: "All",       zh: "全部", icon: "grid" },
                                { id: "official",  en: "Official",  zh: "官方", icon: "wallpaper" },
                                { id: "favorites", en: "Favorites", zh: "收藏", icon: "star" },
                                { id: "dark",      en: "Dark",      zh: "暗色", icon: "theme-moon" },
                                { id: "light",     en: "Light",     zh: "亮色", icon: "theme-sun" },
                                { id: "custom",    en: "Custom",    zh: "自定义", icon: "folder" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: wpBridge.activeFilter === modelData.id
                                Layout.fillWidth: true
                                height: 30
                                radius: 7
                                color: active
                                    ? (wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                                    : (navMa.containsMouse ? win.bgHover : "transparent")

                                // 2px Champagne Gold left selection bar
                                Rectangle {
                                    visible: active
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 2; height: 14; radius: 1
                                    color: win.goldPrimary
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 9
                                    spacing: 8

                                    Image {
                                        width: 13; height: 13
                                        sourceSize: Qt.size(26, 26)
                                        source: win.iconUrl(modelData.icon)
                                        opacity: active ? 1.0 : 0.72
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: wpBridge.isZh ? modelData.zh : modelData.en
                                        color: active ? win.textPrimary : win.textMuted
                                        font.family: wpBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    Text {
                                        text: String(wpBridge.counts[modelData.id] || 0)
                                        color: active ? win.textPrimary : win.textMuted
                                        font.family: wpBridge.monoFont
                                        font.pixelSize: 10
                                    }
                                }

                                MouseArea {
                                    id: navMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: wpBridge.setFilter(modelData.id)
                                }
                            }
                        }
                    }

                    // Watched Folders Section
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: win.borderSubtle
                    }

                    Text {
                        text: wpBridge.isZh ? "监听目录" : "FOLDERS"
                        color: win.textMuted
                        font.family: wpBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Repeater {
                            model: wpBridge.folders
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 24
                                spacing: 7
                                Image {
                                    width: 12; height: 12
                                    sourceSize: Qt.size(24, 24)
                                    source: win.iconUrl("folder")
                                    opacity: 0.75
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: String(modelData.label || "")
                                    color: win.textMuted
                                    font.family: wpBridge.uiFont
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 24
                            radius: 6
                            color: addFMa.containsMouse ? win.bgHover : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 2
                                spacing: 6
                                Text { text: "+"; color: win.textMuted; font.pixelSize: 12; font.weight: Font.Medium }
                                Text {
                                    text: wpBridge.isZh ? "添加目录" : "Add Folder"
                                    color: win.textMuted
                                    font.family: wpBridge.uiFont
                                    font.pixelSize: 11
                                }
                            }
                            MouseArea {
                                id: addFMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: folderDialog.open()
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Paired Dark / Light Active Polarity Strip (Bottom of Sidebar)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: win.borderSubtle
                    }

                    Text {
                        text: wpBridge.isZh ? "暗色 / 亮色绑定" : "Dark / Light"
                        color: win.textMuted
                        font.family: wpBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7

                        Repeater {
                            model: [
                                { id: "dark",  en: "Dark",  zh: "暗色", url: wpBridge.darkWallpaperUrl },
                                { id: "light", en: "Light", zh: "亮色", url: wpBridge.lightWallpaperUrl }
                            ]
                            delegate: ColumnLayout {
                                required property var modelData
                                readonly property bool isCurrentPolarity: (modelData.id === "dark") === wpBridge.isDark
                                Layout.fillWidth: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: 7
                                    clip: true
                                    color: modelData.id === "dark" ? "#12121A" : "#ECEBE6"
                                    border.width: isCurrentPolarity ? 1.5 : 1
                                    border.color: isCurrentPolarity ? win.goldPrimary : win.borderSubtle

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: isCurrentPolarity ? 1.5 : 1
                                        source: String(modelData.url || "")
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                    }

                                    Rectangle {
                                        visible: isCurrentPolarity
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 4
                                        width: 8; height: 8; radius: 4
                                        color: win.goldPrimary
                                    }

                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: wpBridge.setTargetMode(modelData.id)
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: wpBridge.isZh ? modelData.zh : modelData.en
                                    color: isCurrentPolarity ? win.textPrimary : win.textMuted
                                    font.family: wpBridge.uiFont
                                    font.pixelSize: 10
                                    font.weight: isCurrentPolarity ? Font.DemiBold : Font.Normal
                                }
                            }
                        }
                    }
                }

                // Right vertical divider
                Rectangle {
                    anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
                    width: 1; color: win.borderSubtle
                }
            }

            // ==================== CENTER GALLERY PANE ====================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: win.bgCanvas

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 14

                    // Top Action Strip: Resolution pill | Random | spacer | + Import
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            height: 28; radius: 7
                            width: resLbl.implicitWidth + 18
                            color: win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Text {
                                id: resLbl; anchors.centerIn: parent
                                text: String(win.currentEntry.resolution || "2560×1440")
                                color: win.textPrimary
                                font.family: wpBridge.monoFont
                                font.pixelSize: 11
                            }
                        }

                        Rectangle {
                            height: 28; radius: 7
                            width: rndRow.implicitWidth + 18
                            color: rndMa.containsMouse ? win.bgHover : win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Row {
                                id: rndRow; anchors.centerIn: parent; spacing: 6
                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12; height: 12
                                    sourceSize: Qt.size(24, 24)
                                    source: win.iconUrl("shuffle")
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: wpBridge.isZh ? "随机" : "Random"
                                    color: win.textPrimary
                                    font.family: wpBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }
                            MouseArea {
                                id: rndMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.pickRandom()
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // + Import High-Contrast Neutral Primary Button
                        Rectangle {
                            height: 28; radius: 7
                            width: impLbl.implicitWidth + 22
                            color: wpBridge.isDark
                                ? (impMa.containsMouse ? "#FFFFFF" : "#EAEAF0")
                                : (impMa.containsMouse ? "#282834" : "#18181F")
                            Text {
                                id: impLbl; anchors.centerIn: parent
                                text: wpBridge.isZh ? "+ 导入" : "+ Import"
                                color: wpBridge.isDark ? "#121218" : "#FFFFFF"
                                font.family: wpBridge.uiFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: impMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: importDialog.open()
                            }
                        }
                    }

                    // 3-Column 16:9 Architectural Wallpaper Grid
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: galleryGrid.implicitHeight + 8
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        GridLayout {
                            id: galleryGrid
                            width: parent.width
                            columns: 3
                            columnSpacing: 14
                            rowSpacing: 16

                            Repeater {
                                model: wpBridge.entries
                                delegate: ColumnLayout {
                                    id: tileWrap
                                    required property var modelData
                                    readonly property bool isSelected: wpBridge.selectedPath === String(modelData.path || "")
                                    readonly property bool isActiveCurrent: wpBridge.isDark
                                        ? !!modelData.active_dark
                                        : !!modelData.active_light

                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 168
                                    spacing: 6

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 110
                                        radius: 9
                                        clip: true
                                        color: modelData.tone === "light" ? "#ECEBE6" : "#14141C"
                                        border.width: tileWrap.isSelected ? 2 : 1
                                        border.color: tileWrap.isSelected
                                            ? win.goldPrimary
                                            : (tileMa.containsMouse
                                                ? (wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(0.08, 0.08, 0.12, 0.30))
                                                : win.borderSubtle)

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: tileWrap.isSelected ? 2 : 1
                                            source: String(tileWrap.modelData.url || "")
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                        }

                                        // Active checkmark badge (top-right)
                                        Rectangle {
                                            visible: tileWrap.isActiveCurrent || tileWrap.isSelected
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 7
                                            width: 18; height: 18; radius: 9
                                            color: win.goldPrimary
                                            Text {
                                                anchors.centerIn: parent
                                                text: "✓"
                                                color: "#121218"
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                            }
                                        }

                                        // Favorite star toggle (bottom-left)
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 7
                                            width: 20; height: 20; radius: 5
                                            color: Qt.rgba(0.06, 0.06, 0.09, 0.62)
                                            visible: !!tileWrap.modelData.favorite || tileMa.containsMouse
                                            Text {
                                                anchors.centerIn: parent
                                                text: tileWrap.modelData.favorite ? "★" : "☆"
                                                color: tileWrap.modelData.favorite ? "#D4AF37" : "#E8E8F0"
                                                font.pixelSize: 11
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: wpBridge.toggleFavorite(String(tileWrap.modelData.path || ""))
                                            }
                                        }

                                        // Resolution micro-tag (bottom-right)
                                        Rectangle {
                                            visible: tileWrap.isSelected || tileMa.containsMouse
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 7
                                            height: 17; radius: 4
                                            width: tileResLbl.implicitWidth + 10
                                            color: Qt.rgba(0.06, 0.06, 0.09, 0.72)
                                            Text {
                                                id: tileResLbl; anchors.centerIn: parent
                                                text: String(tileWrap.modelData.resolution || "2560×1440")
                                                color: "#F0F0F5"
                                                font.family: wpBridge.monoFont
                                                font.pixelSize: 9
                                            }
                                        }

                                        MouseArea {
                                            id: tileMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wpBridge.selectWallpaper(String(tileWrap.modelData.path || ""))
                                            onDoubleClicked: wpBridge.applyWallpaper(
                                                String(tileWrap.modelData.path || ""),
                                                wpBridge.isDark ? "dark" : "light"
                                            )
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: String(tileWrap.modelData.title || tileWrap.modelData.name || "")
                                        color: tileWrap.isSelected ? win.textPrimary : win.textMuted
                                        font.family: wpBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: tileWrap.isSelected ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ==================== RIGHT LIVE INSPECTOR PANE (278px) ====================
            Rectangle {
                Layout.preferredWidth: 278
                Layout.fillHeight: true
                color: win.bgInspector

                // Left vertical divider
                Rectangle {
                    anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.left: parent.left
                    width: 1; color: win.borderSubtle
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 11

                    // ---- Live Miniature NukaOS Desktop Preview ----
                    Rectangle {
                        Layout.fillWidth: true
                        height: 146
                        radius: 10
                        clip: true
                        color: "#111118"
                        border.width: 1
                        border.color: win.borderSubtle

                        Image {
                            anchors.fill: parent
                            source: String(win.currentEntry.url || wpBridge.darkWallpaperUrl || "")
                            fillMode: wpBridge.fitMode === "fit"
                                ? Image.PreserveAspectFit
                                : (wpBridge.fitMode === "center" ? Image.Pad : Image.PreserveAspectCrop)
                            smooth: true
                        }

                        // Miniature NukaOS Top Bar inside preview
                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                            anchors.margins: 6
                            height: 14; radius: 5
                            color: wpBridge.isDark ? Qt.rgba(0.06, 0.06, 0.09, 0.84) : Qt.rgba(0.97, 0.96, 0.95, 0.88)
                            border.width: 1
                            border.color: wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)

                            // Mini workspace dots (left)
                            Row {
                                anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                spacing: 3
                                Rectangle { width: 10; height: 4; radius: 2; color: win.goldPrimary }
                                Rectangle { width: 4; height: 4; radius: 2; color: win.textMuted; opacity: 0.6 }
                                Rectangle { width: 4; height: 4; radius: 2; color: win.textMuted; opacity: 0.4 }
                            }

                            // Mini media island pill (center)
                            Text {
                                anchors.centerIn: parent
                                text: "19:42"
                                color: win.textPrimary
                                font.family: wpBridge.monoFont
                                font.pixelSize: 8
                            }

                            // Mini telemetry dots (right)
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                spacing: 3
                                Rectangle { width: 4; height: 4; radius: 2; color: win.sageGreen }
                                Rectangle { width: 4; height: 4; radius: 2; color: win.textMuted }
                                Rectangle { width: 4; height: 4; radius: 2; color: win.textMuted }
                            }
                        }

                        // Miniature NukaOS Floating Bottom Dock inside preview
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 7
                            width: 118; height: 18; radius: 6
                            color: wpBridge.isDark ? Qt.rgba(0.06, 0.06, 0.09, 0.84) : Qt.rgba(0.97, 0.96, 0.95, 0.88)
                            border.width: 1
                            border.color: wpBridge.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)

                            Row {
                                anchors.centerIn: parent
                                spacing: 5
                                Repeater {
                                    model: wpBridge.isDark
                                        ? ["#D4AF37", "#5B8DEF", "#46AE6B", "#EAEAF0", "#D98245", "#8A8A98", "#EAEAF0"]
                                        : ["#9C7614", "#3B6BC4", "#2E8550", "#262632", "#B86327", "#5E5E6C", "#262632"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 10; height: 10; radius: 3
                                        color: modelData
                                        opacity: 0.88
                                    }
                                }
                            }
                        }
                    }

                    // Crisp Monospace File Metadata Strip (Zero redundant prose)
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: String(win.currentEntry.filename || "nuka-obsidian.jpg")
                            + "  ·  " + String(win.currentEntry.resolution || "2560×1440")
                            + "  ·  " + String(win.currentEntry.size_text || "0.4 MB")
                        color: win.textMuted
                        font.family: wpBridge.monoFont
                        font.pixelSize: 10
                        elide: Text.ElideMiddle
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.borderSubtle }

                    // ---- Row 1: Monitor Target ----
                    RowLayout {
                        Layout.fillWidth: true
                        height: 30
                        Text {
                            Layout.fillWidth: true
                            text: wpBridge.isZh ? "显示器" : "Monitor"
                            color: win.textPrimary
                            font.family: wpBridge.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            height: 26; radius: 7
                            width: monRow.implicitWidth + 6
                            color: win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Row {
                                id: monRow; anchors.centerIn: parent; spacing: 2
                                Repeater {
                                    model: wpBridge.monitors
                                    delegate: Rectangle {
                                        required property string modelData
                                        readonly property bool sel: wpBridge.selectedMonitor === modelData
                                        height: 20; radius: 5
                                        width: ml.implicitWidth + 12
                                        color: sel ? (wpBridge.isDark ? "#2A2A38" : "#E4E2DA") : "transparent"
                                        Text {
                                            id: ml; anchors.centerIn: parent
                                            text: modelData
                                            color: sel ? win.textPrimary : win.textMuted
                                            font.family: wpBridge.monoFont
                                            font.pixelSize: 10
                                            font.weight: sel ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: wpBridge.setMonitor(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.borderSubtle }

                    // ---- Row 2: Fit Mode ----
                    RowLayout {
                        Layout.fillWidth: true
                        height: 30
                        Text {
                            Layout.fillWidth: true
                            text: wpBridge.isZh ? "填充" : "Fit"
                            color: win.textPrimary
                            font.family: wpBridge.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            height: 26; radius: 7
                            width: fitRow.implicitWidth + 6
                            color: win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Row {
                                id: fitRow; anchors.centerIn: parent; spacing: 2
                                Repeater {
                                    model: [
                                        { id: "fill",   en: "Fill",   zh: "填充" },
                                        { id: "fit",    en: "Fit",    zh: "适应" },
                                        { id: "center", en: "Center", zh: "居中" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: wpBridge.fitMode === modelData.id
                                        height: 20; radius: 5
                                        width: fl.implicitWidth + 12
                                        color: sel ? (wpBridge.isDark ? "#2A2A38" : "#E4E2DA") : "transparent"
                                        Text {
                                            id: fl; anchors.centerIn: parent
                                            text: wpBridge.isZh ? modelData.zh : modelData.en
                                            color: sel ? win.textPrimary : win.textMuted
                                            font.family: wpBridge.uiFont
                                            font.pixelSize: 10
                                            font.weight: sel ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: wpBridge.setFitMode(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.borderSubtle }

                    // ---- Row 3: Transition ----
                    RowLayout {
                        Layout.fillWidth: true
                        height: 30
                        Text {
                            Layout.fillWidth: true
                            text: wpBridge.isZh ? "过渡" : "Transition"
                            color: win.textPrimary
                            font.family: wpBridge.uiFont
                            font.pixelSize: 12
                        }
                        Rectangle {
                            height: 26; radius: 7
                            width: trRow.implicitWidth + 6
                            color: win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Row {
                                id: trRow; anchors.centerIn: parent; spacing: 2
                                Repeater {
                                    model: [
                                        { id: "fade", en: "Fade", zh: "淡入" },
                                        { id: "wipe", en: "Wipe", zh: "擦除" },
                                        { id: "grow", en: "Grow", zh: "扩散" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: wpBridge.transitionKind === modelData.id
                                        height: 20; radius: 5
                                        width: tl.implicitWidth + 12
                                        color: sel ? (wpBridge.isDark ? "#2A2A38" : "#E4E2DA") : "transparent"
                                        Text {
                                            id: tl; anchors.centerIn: parent
                                            text: wpBridge.isZh ? modelData.zh : modelData.en
                                            color: sel ? win.textPrimary : win.textMuted
                                            font.family: wpBridge.uiFont
                                            font.pixelSize: 10
                                            font.weight: sel ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: wpBridge.setTransitionKind(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.borderSubtle }

                    // ---- Row 4: Slideshow Cycle + Shuffle ----
                    RowLayout {
                        Layout.fillWidth: true
                        height: 30
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: wpBridge.isZh ? "轮播" : "Cycle"
                            color: win.textPrimary
                            font.family: wpBridge.uiFont
                            font.pixelSize: 12
                        }

                        Rectangle {
                            height: 24; radius: 6
                            width: cycLbl.implicitWidth + 16
                            color: win.bgControl
                            border.width: 1
                            border.color: wpBridge.slideshowMins > 0 ? win.goldPrimary : win.borderSubtle
                            Text {
                                id: cycLbl; anchors.centerIn: parent
                                text: wpBridge.slideshowMins > 0 ? (wpBridge.slideshowMins + "m") : (wpBridge.isZh ? "关" : "Off")
                                color: win.textPrimary
                                font.family: wpBridge.monoFont
                                font.pixelSize: 10
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.cycleSlideshow()
                            }
                        }

                        Text {
                            text: wpBridge.isZh ? "随机" : "Shuffle"
                            color: win.textMuted
                            font.family: wpBridge.uiFont
                            font.pixelSize: 11
                        }

                        // Compact Architectural Pill Switch (Neutral / Sage)
                        Rectangle {
                            width: 34; height: 18; radius: 9
                            color: wpBridge.shuffleEnabled
                                ? win.sageGreen
                                : (wpBridge.isDark ? "#262632" : "#DCDAD2")
                            Rectangle {
                                x: wpBridge.shuffleEnabled ? 18 : 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14; radius: 7
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.toggleShuffle()
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: win.borderSubtle }

                    // ---- Row 5: Lockscreen Sync ----
                    RowLayout {
                        Layout.fillWidth: true
                        height: 30

                        Text {
                            Layout.fillWidth: true
                            text: wpBridge.isZh ? "同步锁屏" : "Lockscreen Sync"
                            color: win.textPrimary
                            font.family: wpBridge.uiFont
                            font.pixelSize: 12
                        }

                        Rectangle {
                            width: 34; height: 18; radius: 9
                            color: wpBridge.syncLockscreen
                                ? win.sageGreen
                                : (wpBridge.isDark ? "#262632" : "#DCDAD2")
                            Rectangle {
                                x: wpBridge.syncLockscreen ? 18 : 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14; radius: 7
                                color: "#FFFFFF"
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.toggleLockscreenSync()
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // ---- Bottom Action Buttons: Apply Dark | Apply Light | Both ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32; radius: 7
                            color: wpBridge.isDark
                                ? (adMa.containsMouse ? "#FFFFFF" : "#EAEAF0")
                                : (adMa.containsMouse ? win.bgHover : win.bgControl)
                            border.width: wpBridge.isDark ? 0 : 1
                            border.color: win.borderSubtle
                            Text {
                                anchors.centerIn: parent
                                text: wpBridge.isZh ? "应用暗色" : "Apply Dark"
                                color: wpBridge.isDark ? "#121218" : win.textPrimary
                                font.family: wpBridge.uiFont
                                font.pixelSize: 11
                                font.weight: wpBridge.isDark ? Font.DemiBold : Font.Medium
                            }
                            MouseArea {
                                id: adMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.applyWallpaper(wpBridge.selectedPath, "dark")
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32; radius: 7
                            color: !wpBridge.isDark
                                ? (alMa.containsMouse ? "#282834" : "#18181F")
                                : (alMa.containsMouse ? win.bgHover : win.bgControl)
                            border.width: !wpBridge.isDark ? 0 : 1
                            border.color: win.borderSubtle
                            Text {
                                anchors.centerIn: parent
                                text: wpBridge.isZh ? "应用亮色" : "Apply Light"
                                color: !wpBridge.isDark ? "#FFFFFF" : win.textPrimary
                                font.family: wpBridge.uiFont
                                font.pixelSize: 11
                                font.weight: !wpBridge.isDark ? Font.DemiBold : Font.Medium
                            }
                            MouseArea {
                                id: alMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.applyWallpaper(wpBridge.selectedPath, "light")
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 54
                            height: 32; radius: 7
                            color: abMa.containsMouse ? win.bgHover : win.bgControl
                            border.width: 1; border.color: win.borderSubtle
                            Text {
                                anchors.centerIn: parent
                                text: wpBridge.isZh ? "双色" : "Both"
                                color: win.textPrimary
                                font.family: wpBridge.uiFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: abMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: wpBridge.applyWallpaper(wpBridge.selectedPath, "both")
                            }
                        }
                    }
                }
            }
        }
    }
}
