import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// NukaOS Software, Updates & Firmware Center
// Matches Settings & Wallpaper Studio architectural language:
// 34px titlebar, 192px icon sidebar with gold active indicator, crisp 1.75px SVG icons,
// high-contrast Ivory/Ink primary CTAs, ZERO redundant gray descriptions.
ApplicationWindow {
    id: win
    visible: true
    width: 1080
    height: 660
    minimumWidth: 880
    minimumHeight: 540
    title: store.isZh ? "软件中心" : "Software"
    color: store.pal.bgWindow

    function txt(en, zh) {
        return store.isZh ? zh : en
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ==================== 34px ARCHITECTURAL TITLE BAR ====================
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            color: store.pal.bgTitlebar

            Text {
                anchors.centerIn: parent
                text: win.txt("Software", "软件中心")
                color: store.pal.textSecondary
                font.family: store.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                    width: 24; height: 22; radius: 5
                    color: thMa.containsMouse ? store.pal.bgHover : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: 13; height: 13
                        sourceSize: Qt.size(26, 26)
                        source: store.iconUrl(store.isDark ? "theme-sun" : "theme-moon", false, store.isDark)
                        smooth: true
                    }
                    MouseArea {
                        id: thMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: store.toggleTheme()
                    }
                }

                Rectangle {
                    width: 24; height: 22; radius: 5
                    color: clMa.containsMouse ? store.pal.crimsonBg : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: store.pal.textPrimary
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: clMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.close()
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 1; color: store.pal.divider
            }
        }

        // ==================== SPLIT BODY: 192px SIDEBAR + STAGE ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Left Sidebar (192px — 1:1 with Settings & Wallpaper Studio)
            Rectangle {
                Layout.preferredWidth: 192
                Layout.fillHeight: true
                color: store.pal.bgSidebar

                Rectangle {
                    anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right
                    width: 1; color: store.pal.divider
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    // Compact Search Box
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 7
                        color: store.pal.bgInput
                        border.width: 1
                        border.color: searchInput.activeFocus ? store.pal.accentGold : store.pal.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 8
                            spacing: 7

                            Image {
                                width: 13; height: 13
                                sourceSize: Qt.size(26, 26)
                                source: store.iconUrl("search", false, store.isDark)
                                smooth: true
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                activeFocusOnTab: true
                                color: store.pal.textPrimary
                                font.family: store.uiFont
                                font.pixelSize: 11
                                selectByMouse: true
                                clip: true
                                text: store.searchQuery
                                onTextEdited: store.setSearchQuery(text)

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !searchInput.text && !searchInput.activeFocus
                                    text: win.txt("Search...", "搜索...")
                                    color: store.pal.textMuted
                                    font.family: store.uiFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    // Catalog Categories
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: [
                                { id: "discover", icon: "discover", en: "Discover", zh: "探索" },
                                { id: "installed", icon: "installed", en: "Installed", zh: "已安装" },
                                { id: "development", icon: "dev", en: "Development", zh: "开发工具" },
                                { id: "media", icon: "media", en: "Media & 3D", zh: "影音与设计" },
                                { id: "office", icon: "office", en: "Office", zh: "办公" },
                                { id: "containers", icon: "containers", en: "Containers", zh: "容器" }
                            ]
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: store.activeTab === "apps" && store.category === modelData.id
                                Layout.fillWidth: true
                                implicitHeight: 32
                                activeFocusOnTab: true

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: active ? store.pal.bgSelected : (catMa.containsMouse ? store.pal.bgHover : "transparent")
                                    border.width: active ? 1 : 0
                                    border.color: active ? store.pal.border : "transparent"
                                }

                                Rectangle {
                                    visible: active
                                    x: 0; anchors.verticalCenter: parent.verticalCenter
                                    width: 3; height: 16; radius: 1.5
                                    color: store.pal.accentGold
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 9
                                    spacing: 9

                                    Image {
                                        width: 14; height: 14
                                        sourceSize: Qt.size(28, 28)
                                        source: store.iconUrl(modelData.icon, active, store.isDark)
                                        smooth: true
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: win.txt(modelData.en, modelData.zh)
                                        color: active ? store.pal.textPrimary : store.pal.textSecondary
                                        font.family: store.uiFont
                                        font.pixelSize: 12
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    Text {
                                        text: String(store.categoryCounts[modelData.id] || 0)
                                        color: store.pal.textMuted
                                        font.family: store.monoFont
                                        font.pixelSize: 10
                                    }
                                }

                                MouseArea {
                                    id: catMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: store.setCategory(modelData.id)
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 2
                        height: 1
                        color: store.pal.divider
                    }

                    Text {
                        Layout.leftMargin: 10
                        text: win.txt("System", "系统维护")
                        color: store.pal.textSecondary
                        font.family: store.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    // System Updates & Firmware Navigation
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: [
                                { id: "updates", icon: "pkg-update", en: "Updates", zh: "系统更新", badge: store.pendingUpdateCount, warn: false },
                                { id: "firmware", icon: "chip", en: "Firmware", zh: "硬件固件", badge: store.firmwareUpdateCount, warn: true }
                            ]
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: store.activeTab === modelData.id
                                Layout.fillWidth: true
                                implicitHeight: 32
                                activeFocusOnTab: true

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: active ? store.pal.bgSelected : (sysMa.containsMouse ? store.pal.bgHover : "transparent")
                                    border.width: active ? 1 : 0
                                    border.color: active ? store.pal.border : "transparent"
                                }

                                Rectangle {
                                    visible: active
                                    x: 0; anchors.verticalCenter: parent.verticalCenter
                                    width: 3; height: 16; radius: 1.5
                                    color: store.pal.accentGold
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 9
                                    spacing: 9

                                    Image {
                                        width: 14; height: 14
                                        sourceSize: Qt.size(28, 28)
                                        source: store.iconUrl(modelData.icon, active, store.isDark)
                                        smooth: true
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: win.txt(modelData.en, modelData.zh)
                                        color: active ? store.pal.textPrimary : store.pal.textSecondary
                                        font.family: store.uiFont
                                        font.pixelSize: 12
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    Rectangle {
                                        visible: modelData.badge > 0
                                        implicitWidth: Math.max(20, bTxt.implicitWidth + 10)
                                        implicitHeight: 18
                                        radius: 9
                                        color: modelData.warn ? store.pal.amberBg : store.pal.bgPill
                                        border.width: 1
                                        border.color: modelData.warn ? store.pal.amberBorder : store.pal.border

                                        Text {
                                            id: bTxt
                                            anchors.centerIn: parent
                                            text: String(modelData.badge)
                                            color: modelData.warn ? store.pal.amber : store.pal.textPrimary
                                            font.family: store.monoFont
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }

                                MouseArea {
                                    id: sysMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: store.setActiveTab(modelData.id)
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }

            // ==================== RIGHT CONTENT STAGE ====================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: stageFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: stageCol.implicitHeight + 32
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: stageCol
                        x: 24
                        y: 16
                        width: Math.max(460, stageFlick.width - 48)
                        spacing: 14

                        // -------------------- Page Header Row --------------------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: store.activeTab === "apps"
                                      ? win.txt("Applications", "应用程序")
                                      : (store.activeTab === "updates"
                                         ? win.txt("System Updates", "系统更新")
                                         : win.txt("Hardware Firmware", "硬件固件"))
                                color: store.pal.textPrimary
                                font.family: store.uiFont
                                font.pixelSize: 19
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            // Ghost Refresh Button with crisp SVG icon
                            Rectangle {
                                implicitWidth: refRow.implicitWidth + 18
                                implicitHeight: 28
                                radius: 7
                                color: refMa.containsMouse ? store.pal.bgHover : store.pal.bgSurface
                                border.width: 1
                                border.color: store.pal.border

                                Row {
                                    id: refRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Image {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 12; height: 12
                                        sourceSize: Qt.size(24, 24)
                                        source: store.iconUrl("refresh", false, store.isDark)
                                        smooth: true
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: win.txt("Refresh", "刷新")
                                        color: store.pal.textPrimary
                                        font.family: store.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: refMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: store.refreshAll()
                                }
                            }

                            // Primary Ivory/Ink CTA on Updates & Firmware tabs
                            Rectangle {
                                visible: (store.activeTab === "updates" && store.pendingUpdateCount > 0)
                                         || (store.activeTab === "firmware" && store.firmwareUpdateCount > 0)
                                implicitWidth: updAllTxt.implicitWidth + 24
                                implicitHeight: 28
                                radius: 7
                                color: updAllMa.containsMouse ? store.pal.primaryBtnHover : store.pal.primaryBtnBg

                                Text {
                                    id: updAllTxt
                                    anchors.centerIn: parent
                                    text: win.txt("Update All", "全部更新")
                                    color: store.pal.primaryBtnFg
                                    font.family: store.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                MouseArea {
                                    id: updAllMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: store.activeTab === "updates" ? store.applySystemUpdates() : store.applyFirmwareUpdates()
                                }
                            }
                        }

                        // ==================== TAB 1: APPS GRID (ZERO SUBTITLES) ====================
                        GridLayout {
                            visible: store.activeTab === "apps"
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 12
                            rowSpacing: 12

                            Repeater {
                                model: store.filteredApps
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    Layout.preferredHeight: 74
                                    radius: 10
                                    color: appMa.containsMouse ? store.pal.bgSurfaceAlt : store.pal.bgSurface
                                    border.width: 1
                                    border.color: appMa.containsMouse ? store.pal.borderStrong : store.pal.border

                                    MouseArea {
                                        id: appMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 12

                                        // Architectural 38x38 flat SVG icon tile
                                        Rectangle {
                                            Layout.preferredWidth: 38
                                            Layout.preferredHeight: 38
                                            radius: 9
                                            color: store.pal.bgPill
                                            border.width: 1
                                            border.color: store.pal.border

                                            Image {
                                                anchors.centerIn: parent
                                                width: 18; height: 18
                                                sourceSize: Qt.size(36, 36)
                                                source: store.iconUrl(modelData.icon || "containers", true, store.isDark)
                                                smooth: true
                                            }
                                        }

                                        // Title + Single high-entropy telemetry line ONLY
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: store.pal.textPrimary
                                                font.family: store.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: "v" + modelData.version + " · " + modelData.size + " · " + modelData.source
                                                color: store.pal.textMuted
                                                font.family: store.monoFont
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Crisp Install / Installed CTA
                                        Rectangle {
                                            Layout.preferredWidth: 78
                                            Layout.preferredHeight: 28
                                            radius: 7
                                            color: modelData.installed
                                                   ? store.pal.sageBg
                                                   : (btnMa.containsMouse ? store.pal.primaryBtnHover : store.pal.primaryBtnBg)
                                            border.width: modelData.installed ? 1 : 0
                                            border.color: store.pal.sageBorder

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.installed ? win.txt("Installed", "已安装") : win.txt("Install", "安装")
                                                color: modelData.installed ? store.pal.sage : store.pal.primaryBtnFg
                                                font.family: store.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }

                                            MouseArea {
                                                id: btnMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: store.toggleAppInstall(modelData.id, modelData.source, modelData.installed)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ==================== TAB 2: UPDATES (STRUCTURED ROWS) ====================
                        Rectangle {
                            visible: store.activeTab === "updates"
                            Layout.fillWidth: true
                            implicitHeight: Math.max(56, updListCol.implicitHeight)
                            radius: 10
                            color: store.pal.bgSurface
                            border.width: 1
                            border.color: store.pal.border

                            ColumnLayout {
                                id: updListCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Item {
                                    visible: store.updateRows.length === 0
                                    Layout.fillWidth: true
                                    implicitHeight: 56

                                    Text {
                                        anchors.centerIn: parent
                                        text: win.txt("System is up to date", "系统已是最新")
                                        color: store.pal.sage
                                        font.family: store.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                }

                                Repeater {
                                    model: store.updateRows
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Rectangle {
                                            visible: index > 0
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                            height: 1
                                            color: store.pal.divider
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 44

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10

                                                Rectangle {
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26
                                                    radius: 6
                                                    color: store.pal.bgPill
                                                    border.width: 1
                                                    border.color: store.pal.border

                                                    Image {
                                                        anchors.centerIn: parent
                                                        width: 13; height: 13
                                                        sourceSize: Qt.size(26, 26)
                                                        source: store.iconUrl("pkg-update", false, store.isDark)
                                                        smooth: true
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: store.pal.textPrimary
                                                    font.family: store.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: modelData.current + "  →  " + modelData.target
                                                    color: store.pal.textSecondary
                                                    font.family: store.monoFont
                                                    font.pixelSize: 11
                                                }

                                                Rectangle {
                                                    implicitWidth: srcTag.implicitWidth + 12
                                                    implicitHeight: 20
                                                    radius: 5
                                                    color: store.pal.bgPill
                                                    border.width: 1
                                                    border.color: store.pal.border

                                                    Text {
                                                        id: srcTag
                                                        anchors.centerIn: parent
                                                        text: modelData.source
                                                        color: store.pal.textMuted
                                                        font.family: store.monoFont
                                                        font.pixelSize: 10
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ==================== TAB 3: FIRMWARE (STRUCTURED ROWS) ====================
                        Rectangle {
                            visible: store.activeTab === "firmware"
                            Layout.fillWidth: true
                            implicitHeight: Math.max(56, fwListCol.implicitHeight)
                            radius: 10
                            color: store.pal.bgSurface
                            border.width: 1
                            border.color: store.pal.border

                            ColumnLayout {
                                id: fwListCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Repeater {
                                    model: store.firmwareDevices
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Rectangle {
                                            visible: index > 0
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                            height: 1
                                            color: store.pal.divider
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 46

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10

                                                Rectangle {
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26
                                                    radius: 6
                                                    color: store.pal.bgPill
                                                    border.width: 1
                                                    border.color: store.pal.border

                                                    Image {
                                                        anchors.centerIn: parent
                                                        width: 13; height: 13
                                                        sourceSize: Qt.size(26, 26)
                                                        source: store.iconUrl("chip", modelData.has_update, store.isDark)
                                                        smooth: true
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: store.pal.textPrimary
                                                    font.family: store.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    text: modelData.version
                                                    color: modelData.has_update ? store.pal.amber : store.pal.textMuted
                                                    font.family: store.monoFont
                                                    font.pixelSize: 11
                                                }

                                                Rectangle {
                                                    implicitWidth: fwBtnTxt.implicitWidth + 18
                                                    implicitHeight: 24
                                                    radius: 6
                                                    color: modelData.has_update ? store.pal.primaryBtnBg : store.pal.sageBg
                                                    border.width: modelData.has_update ? 0 : 1
                                                    border.color: store.pal.sageBorder

                                                    Text {
                                                        id: fwBtnTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.has_update ? win.txt("Update", "更新") : win.txt("Current", "最新")
                                                        color: modelData.has_update ? store.pal.primaryBtnFg : store.pal.sage
                                                        font.family: store.uiFont
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        enabled: Boolean(modelData.has_update)
                                                        cursorShape: modelData.has_update ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                        onClicked: store.applyFirmwareUpdates()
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
            }
        }
    }
}
