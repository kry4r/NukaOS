import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 Top-Bar Wallpaper Quick-Switch Frosted Popover (Enhanced Pro Edition)
// - Anchored directly beneath the Top Bar Wallpaper icon
// - Paired Obsidian Dark / Alabaster Light active slots that also toggle apply target polarity
// - 3x2 crisp 16:9 gallery grid with resolution badges, favorite stars, active gold checkmarks
// - One-click Random, Next, and full 3-pane Wallpaper Studio launcher
// - Follows AGENTS.md: 2560x1440 compact density, zero redundant gray explanatory subtitles.
Item {
    id: root

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#5E5E6C"

    property string activeFilter: "all" // "all" | "dark" | "light" | "fav"
    property string targetMode: isDark ? "dark" : "light" // "dark" | "light" | "both"
    property string darkWallpaperUrl: ""
    property string lightWallpaperUrl: ""
    property bool slideshowEnabled: false
    property int slideshowMins: 30
    property var wallpapers: []

    signal wallpaperSelected(string path, string mode)
    signal favoriteToggled(string path)
    signal nextWallpaperRequested()
    signal randomWallpaperRequested()
    signal openStudioRequested()

    width: 404
    implicitWidth: 404
    implicitHeight: mainCol.implicitHeight + 24
    height: implicitHeight

    function filteredWallpapers() {
        var list = root.wallpapers || []
        if (root.activeFilter === "all") return list
        var out = []
        for (var i = 0; i < list.length; i++) {
            var w = list[i]
            if (root.activeFilter === "fav" && w.favorite) out.push(w)
            else if (root.activeFilter === "dark" && w.tone === "dark") out.push(w)
            else if (root.activeFilter === "light" && w.tone === "light") out.push(w)
        }
        return out
    }

    NukaGlassSurface {
        anchors.fill: parent
        isDark: root.isDark
        radius: 12
        veilColor: root.isDark ? "#0F0F15" : "#F8F7F4"
        veilOpacity: root.isDark ? 0.90 : 0.93
        borderColor: root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.78)
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        // ==================== HEADER & COMPACT FILTERS ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.lang === "zh" ? "壁纸" : "Wallpaper"
                color: root.textPrimary
                font.family: root.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            Row {
                spacing: 3
                Repeater {
                    model: [
                        { id: "all",   en: "All",   zh: "全部" },
                        { id: "dark",  en: "Dark",  zh: "暗色" },
                        { id: "light", en: "Light", zh: "亮色" },
                        { id: "fav",   en: "Fav",   zh: "收藏" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: root.activeFilter === modelData.id
                        height: 21
                        width: fltText.implicitWidth + 12
                        radius: 5
                        color: active
                            ? (root.isDark ? "#EAEAF0" : "#18181F")
                            : (fltArea.containsMouse
                                ? (root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
                                : (root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.04)))
                        Text {
                            id: fltText; anchors.centerIn: parent
                            text: root.lang === "zh" ? modelData.zh : modelData.en
                            color: active ? (root.isDark ? "#121218" : "#FFFFFF") : root.textMuted
                            font.family: root.fontFamily
                            font.pixelSize: 10
                            font.weight: active ? Font.DemiBold : Font.Medium
                        }
                        MouseArea {
                            id: fltArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeFilter = modelData.id
                        }
                    }
                }
            }

            // Launch 3-Pane Wallpaper Studio
            Rectangle {
                height: 21; radius: 5
                width: stuLbl.implicitWidth + 12
                color: stuMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                Text {
                    id: stuLbl; anchors.centerIn: parent
                    text: root.lang === "zh" ? "工作室 ↗" : "Studio ↗"
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 10
                }
                MouseArea {
                    id: stuMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.openStudioRequested()
                }
            }
        }

        // ==================== PAIRED DARK / LIGHT TARGET SLOTS ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            Repeater {
                model: [
                    { mode: "dark",  labelEn: "Obsidian Dark",   labelZh: "暗色绑定", url: root.darkWallpaperUrl },
                    { mode: "light", labelEn: "Alabaster Light", labelZh: "亮色绑定", url: root.lightWallpaperUrl }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isTarget: root.targetMode === modelData.mode || root.targetMode === "both"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 120
                    height: 44
                    radius: 8
                    color: root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.76)
                    border.width: isTarget ? 1.5 : 1
                    border.color: isTarget
                        ? root.goldPrimary
                        : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 5
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 54
                            Layout.fillHeight: true
                            radius: 5
                            clip: true
                            color: modelData.mode === "dark" ? "#111118" : "#ECEBE6"
                            Image {
                                anchors.fill: parent
                                source: String(modelData.url || "")
                                fillMode: Image.PreserveAspectCrop
                                smooth: true
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.lang === "zh" ? modelData.labelZh : modelData.labelEn
                            color: isTarget ? root.textPrimary : root.textMuted
                            font.family: root.fontFamily
                            font.pixelSize: 10
                            font.weight: isTarget ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.targetMode = modelData.mode
                    }
                }
            }
        }

        // ==================== 3×2 COMPACT 16:9 GALLERY ====================
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: root.filteredWallpapers().slice(0, 6)
                delegate: Rectangle {
                    id: wpCard
                    required property var modelData
                    readonly property bool isActive: root.targetMode === "light"
                        ? !!modelData.active_light
                        : !!modelData.active_dark

                    Layout.fillWidth: true
                    Layout.preferredWidth: 112
                    implicitHeight: 72
                    radius: 8
                    clip: true
                    color: modelData.tone === "light" ? "#ECEBE6" : "#14141C"
                    border.width: wpCard.isActive ? 2 : 1
                    border.color: wpCard.isActive
                        ? root.goldPrimary
                        : (wpMa.containsMouse
                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0.08, 0.08, 0.12, 0.28))
                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)))

                    Image {
                        anchors.fill: parent
                        anchors.margins: wpCard.isActive ? 2 : 1
                        source: String(wpCard.modelData.url || "")
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                    }

                    // Active gold check badge
                    Rectangle {
                        visible: wpCard.isActive
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 5
                        width: 14; height: 14; radius: 7
                        color: root.goldPrimary
                        Text {
                            anchors.centerIn: parent
                            text: "✓"
                            color: "#121218"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }

                    // Bottom crisp scrim: title + favorite star
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 20
                        color: Qt.rgba(0.04, 0.04, 0.07, 0.68)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 5
                            spacing: 3

                            Text {
                                Layout.fillWidth: true
                                text: String(wpCard.modelData.title || wpCard.modelData.name || "")
                                color: "#F2F2F6"
                                font.family: root.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                text: wpCard.modelData.favorite ? "★" : "☆"
                                color: wpCard.modelData.favorite ? "#D4AF37" : "#D2D2DC"
                                font.pixelSize: 10
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.favoriteToggled(String(wpCard.modelData.path || ""))
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: wpMa
                        anchors.fill: parent
                        anchors.bottomMargin: 20
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.wallpaperSelected(String(wpCard.modelData.path || ""), root.targetMode)
                    }
                }
            }
        }

        // ==================== FOOTER ACTION ROW ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.slideshowEnabled
                    ? ((root.lang === "zh" ? "轮播 " : "Cycle ") + root.slideshowMins + "m")
                    : (root.lang === "zh" ? "手动" : "Manual")
                color: root.textMuted
                font.family: root.monoFont
                font.pixelSize: 10
            }

            // Target Both quick toggle
            Rectangle {
                height: 20; radius: 5
                width: bothLbl.implicitWidth + 12
                color: root.targetMode === "both"
                    ? (root.isDark ? "#EAEAF0" : "#18181F")
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.04))
                border.width: 1
                border.color: root.targetMode === "both"
                    ? root.goldPrimary
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                Text {
                    id: bothLbl; anchors.centerIn: parent
                    text: root.lang === "zh" ? "双色联动" : "Link Both"
                    color: root.targetMode === "both" ? (root.isDark ? "#121218" : "#FFFFFF") : root.textMuted
                    font.family: root.fontFamily
                    font.pixelSize: 10
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: root.targetMode = (root.targetMode === "both") ? (root.isDark ? "dark" : "light") : "both"
                }
            }

            Item { Layout.fillWidth: true }

            // Random shuffle pick
            Rectangle {
                height: 22; radius: 6
                width: rndLbl.implicitWidth + 14
                color: rndMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09)
                Text {
                    id: rndLbl; anchors.centerIn: parent
                    text: root.lang === "zh" ? "⇄ 随机" : "⇄ Random"
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: rndMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.randomWallpaperRequested()
                }
            }

            // Next wallpaper
            Rectangle {
                height: 22; radius: 6
                width: nextLbl.implicitWidth + 14
                color: nextMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09)
                Text {
                    id: nextLbl; anchors.centerIn: parent
                    text: root.lang === "zh" ? "下一张" : "Next"
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextWallpaperRequested()
                }
            }
        }
    }
}
