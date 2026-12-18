import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1280
    height: 720
    minimumWidth: 880
    minimumHeight: 540
    title: files.tr("app_title", files.langKey)
    color: files.bgWindow

    // Global keyboard shortcuts
    Shortcut {
        sequence: "Ctrl+F"
        onActivated: {
            searchInput.forceActiveFocus()
            searchInput.selectAll()
        }
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (files.searchActive) {
                searchInput.text = ""
                files.clearSearch()
            }
        }
    }
    Shortcut {
        sequence: "Alt+Left"
        onActivated: files.goBack()
    }
    Shortcut {
        sequence: "Alt+Right"
        onActivated: files.goForward()
    }
    Shortcut {
        sequence: "Alt+Up"
        onActivated: files.goUp()
    }
    Shortcut {
        sequence: "Ctrl+T"
        onActivated: files.addTab("")
    }
    Shortcut {
        sequence: "F3"
        onActivated: files.setDualPane(!files.dualPane)
    }
    Shortcut {
        sequence: "F5"
        onActivated: files.refresh()
    }
    Shortcut {
        sequence: "Space"
        enabled: !searchInput.activeFocus
        onActivated: files.openQuickLook()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── Top Toolbar (40px) ────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            color: files.bgToolbar

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                // Minimal Nuka geometric brand emblem
                Item {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24

                    Image {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        sourceSize.width: 15
                        sourceSize.height: 15
                        source: files.iconUrl("brand-mark", files.themeKey)
                    }
                }

                // Back / Forward / Up icon buttons
                Row {
                    spacing: 2

                    // Back
                    Item {
                        width: 28
                        height: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: backMa.containsMouse && files.canGoBack ? files.bgSurfaceHover : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoBack ? 0.92 : 0.28
                            source: files.iconUrl("arrow-left", files.themeKey)
                        }

                        MouseArea {
                            id: backMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: files.canGoBack
                            cursorShape: files.canGoBack ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: files.goBack()
                        }
                    }

                    // Forward
                    Item {
                        width: 28
                        height: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: fwdMa.containsMouse && files.canGoForward ? files.bgSurfaceHover : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoForward ? 0.92 : 0.28
                            source: files.iconUrl("arrow-right", files.themeKey)
                        }

                        MouseArea {
                            id: fwdMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: files.canGoForward
                            cursorShape: files.canGoForward ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: files.goForward()
                        }
                    }

                    // Up
                    Item {
                        width: 28
                        height: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: upMa.containsMouse && files.canGoUp ? files.bgSurfaceHover : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoUp ? 0.92 : 0.28
                            source: files.iconUrl("arrow-up", files.themeKey)
                        }

                        MouseArea {
                            id: upMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: files.canGoUp
                            cursorShape: files.canGoUp ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: files.goUp()
                        }
                    }
                }

                // Clickable Breadcrumb Path Bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 6
                    color: files.bgInput
                    border.width: 1
                    border.color: files.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 4

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentWidth: crumbRow.implicitWidth
                            contentHeight: height
                            flickableDirection: Flickable.HorizontalFlick

                            Row {
                                id: crumbRow
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Repeater {
                                    model: files.breadcrumbs

                                    Row {
                                        required property var modelData
                                        required property int index
                                        spacing: 2

                                        Image {
                                            visible: index > 0
                                            width: 11
                                            height: 11
                                            sourceSize.width: 11
                                            sourceSize.height: 11
                                            anchors.verticalCenter: parent.verticalCenter
                                            source: files.iconUrl("chevron-right", files.themeKey)
                                        }

                                        Item {
                                            width: crumbText.implicitWidth + 12
                                            height: 22
                                            anchors.verticalCenter: parent.verticalCenter

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 4
                                                color: crumbMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                            }

                                            Text {
                                                id: crumbText
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: modelData.isLast ? files.textPrimary : files.textSecondary
                                                font.family: files.uiFont
                                                font.pixelSize: 12
                                                font.weight: modelData.isLast ? Font.Medium : Font.Normal
                                            }

                                            MouseArea {
                                                id: crumbMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: files.navigateTo(modelData.path)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Refresh icon button inside right end of path bar
                        Item {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: refreshMa.containsMouse ? files.bgSurfaceHover : "transparent"
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                sourceSize.width: 12
                                sourceSize.height: 12
                                opacity: refreshMa.containsMouse ? 1.0 : 0.72
                                source: files.iconUrl("refresh", files.themeKey)
                            }

                            MouseArea {
                                id: refreshMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.refresh()
                            }
                        }
                    }
                }

                // Compact Search Bar (nuka-indexd instant fuzzy search)
                Rectangle {
                    Layout.preferredWidth: 256
                    Layout.preferredHeight: 28
                    radius: 6
                    color: files.bgInput
                    border.width: 1
                    border.color: searchInput.activeFocus ? files.gold : files.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 7
                        spacing: 7

                        Image {
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                            sourceSize.width: 13
                            sourceSize.height: 13
                            source: files.iconUrl("search", files.themeKey)
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            TextInput {
                                id: searchInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: files.textPrimary
                                selectionColor: files.selectionBg
                                selectedTextColor: files.selectionFg
                                font.family: files.uiFont
                                font.pixelSize: 12
                                clip: true
                                onTextChanged: files.setSearchQuery(text)
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: searchInput.text.length === 0
                                text: files.tr("search_placeholder", files.langKey)
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        Item {
                            visible: searchInput.text.length > 0
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: clearSearchMa.containsMouse ? files.bgSurfaceHover : "transparent"
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                sourceSize.width: 11
                                sourceSize.height: 11
                                source: files.iconUrl("close", files.themeKey)
                            }

                            MouseArea {
                                id: clearSearchMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    searchInput.text = ""
                                    files.clearSearch()
                                }
                            }
                        }
                    }
                }

                // Segmented View Toggles: List | Dual-Pane | Preview
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: segRow.implicitWidth + 6
                    radius: 6
                    color: files.isDark ? files.bgSurface : files.bgStatusBar
                    border.width: 1
                    border.color: files.border

                    Row {
                        id: segRow
                        anchors.centerIn: parent
                        spacing: 2

                        // List mode
                        Item {
                            width: Math.max(54, listSegRow.implicitWidth + 16)
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: !files.dualPane ? files.segmentActive : (listSegMa.containsMouse ? files.segmentHover : "transparent")
                                border.width: (!files.isDark && !files.dualPane) ? 1 : 0
                                border.color: files.border
                            }

                            Row {
                                id: listSegRow
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(!files.dualPane ? "list-gold" : "list", files.themeKey)
                                }

                                Text {
                                    text: files.tr("list", files.langKey)
                                    color: !files.dualPane ? files.textPrimary : files.textSecondary
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: !files.dualPane ? Font.Medium : Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: listSegMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.setDualPane(false)
                            }
                        }

                        // Dual-Pane mode
                        Item {
                            width: Math.max(56, dualSegRow.implicitWidth + 16)
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: files.dualPane ? files.segmentActive : (dualSegMa.containsMouse ? files.segmentHover : "transparent")
                                border.width: (!files.isDark && files.dualPane) ? 1 : 0
                                border.color: files.border
                            }

                            Row {
                                id: dualSegRow
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(files.dualPane ? "columns-gold" : "columns", files.themeKey)
                                }

                                Text {
                                    text: files.tr("dual", files.langKey)
                                    color: files.dualPane ? files.textPrimary : files.textSecondary
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: files.dualPane ? Font.Medium : Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: dualSegMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.setDualPane(true)
                            }
                        }

                        // Subtle divider between layout mode & preview toggle
                        Item {
                            width: 5
                            height: 22

                            Rectangle {
                                anchors.centerIn: parent
                                width: 1
                                height: 14
                                color: files.divider
                            }
                        }

                        // Preview toggle
                        Item {
                            width: Math.max(66, prevSegRow.implicitWidth + 16)
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: files.showPreview ? files.segmentActive : (prevSegMa.containsMouse ? files.segmentHover : "transparent")
                                border.width: (!files.isDark && files.showPreview) ? 1 : 0
                                border.color: files.border
                            }

                            Row {
                                id: prevSegRow
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(files.showPreview ? "panel-right-gold" : "panel-right", files.themeKey)
                                }

                                Text {
                                    text: files.tr("preview", files.langKey)
                                    color: files.showPreview ? files.textPrimary : files.textSecondary
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: files.showPreview ? Font.Medium : Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: prevSegMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.togglePreview()
                            }
                        }
                    }
                }
            }

            // Crisp 1px bottom toolbar divider
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: files.divider
            }
        }

        // ── Main 3-Column Body ────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ── Left Sidebar (196px) ──────────────────────────────────────────
            Rectangle {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                color: files.bgSidebar

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: 14
                    anchors.bottomMargin: 12
                    anchors.leftMargin: 12
                    anchors.rightMargin: 13
                    spacing: 16

                    // 1. Pinned Quick-Action Row (4 compact square icon buttons)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: files.tr("pinned", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: files.pinnedBookmarks

                                Item {
                                    id: pinItem
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: modelData.active ? files.goldTintBg : (pinMa.containsMouse ? files.bgSurfaceHover : files.bgSurface)
                                        border.width: 1
                                        border.color: modelData.active ? files.goldTintBorder : (pinMa.containsMouse ? files.borderHover : files.border)
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        sourceSize.width: 16
                                        sourceSize.height: 16
                                        source: files.iconUrl(modelData.active ? (modelData.icon + "-gold") : modelData.icon, files.themeKey)
                                    }

                                    MouseArea {
                                        id: pinMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: files.navigateTo(modelData.path)
                                    }

                                    ToolTip.visible: pinMa.containsMouse
                                    ToolTip.delay: 450
                                    ToolTip.text: modelData.label
                                }
                            }
                        }
                    }

                    // 2. Open Tabs Vertical List
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: files.tr("open_tabs", files.langKey)
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                            }

                            Item {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 4
                                    color: addTabMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    sourceSize.width: 12
                                    sourceSize.height: 12
                                    source: files.iconUrl("plus", files.themeKey)
                                }

                                MouseArea {
                                    id: addTabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.addTab("")
                                }
                            }
                        }

                        ListView {
                            id: tabsList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            model: files.openTabs

                            delegate: Item {
                                id: tabItem
                                required property var modelData
                                width: tabsList.width
                                height: 30

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: modelData.active ? files.tabActive : (tabMa.containsMouse ? files.tabHover : "transparent")
                                }

                                // Subtle 2px gold left bar on active tab
                                Rectangle {
                                    visible: modelData.active
                                    x: 0
                                    width: 2
                                    height: 16
                                    radius: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: files.gold
                                }

                                MouseArea {
                                    id: tabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.switchTab(modelData.index)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    Image {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        sourceSize.width: 14
                                        sourceSize.height: 14
                                        source: files.iconUrl(modelData.active ? "folder-gold" : "folder", files.themeKey)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: modelData.active ? files.textPrimary : files.textSecondary
                                        font.family: files.uiFont
                                        font.pixelSize: 12
                                        font.weight: modelData.active ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }

                                    // Tab close button (visible when > 1 tab and hovered/active)
                                    Item {
                                        visible: files.openTabs.length > 1 && (modelData.active || tabMa.containsMouse)
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 4
                                            color: closeTabMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 10
                                            height: 10
                                            sourceSize.width: 10
                                            sourceSize.height: 10
                                            opacity: closeTabMa.containsMouse ? 1.0 : 0.65
                                            source: files.iconUrl("close", files.themeKey)
                                        }

                                        MouseArea {
                                            id: closeTabMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: files.closeTab(modelData.index)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. Bottom Drives Section (NUKA_ROOT Btrfs + thin storage bar)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: files.subDivider
                        }

                        Text {
                            text: files.tr("drives", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 64

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                color: driveMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                                border.width: 1
                                border.color: files.border
                            }

                            MouseArea {
                                id: driveMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.navigateTo(files.driveInfo.mountPath)
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Image {
                                        Layout.preferredWidth: 13
                                        Layout.preferredHeight: 13
                                        sourceSize.width: 13
                                        sourceSize.height: 13
                                        source: files.iconUrl("drive", files.themeKey)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: files.driveInfo.label
                                        color: files.textPrimary
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: fsBadgeText.implicitWidth + 8
                                        Layout.preferredHeight: 16
                                        radius: 3
                                        color: files.isDark ? "#20202A" : files.bgStatusBar
                                        border.width: 1
                                        border.color: files.border

                                        Text {
                                            id: fsBadgeText
                                            anchors.centerIn: parent
                                            text: files.driveInfo.fsType
                                            color: files.textSecondary
                                            font.family: files.monoFont
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                // Sleek thin storage usage bar
                                Rectangle {
                                    id: storageTrack
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 4
                                    radius: 2
                                    color: files.trackBg

                                    Rectangle {
                                        height: parent.height
                                        width: Math.max(8, Math.round(parent.width * files.driveInfo.ratio))
                                        radius: 2
                                        color: files.gold
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: files.driveInfo.detail
                                    color: files.textMuted
                                    font.family: files.monoFont
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // 1px right sidebar divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: files.divider
                }
            }

            // ── Primary File Pane ─────────────────────────────────────────────
            FilePane {
                id: leftPane
                Layout.fillWidth: true
                Layout.fillHeight: true
                paneIndex: 0
                isActive: !files.dualPane || files.activePane === 0
                showPaneHeader: files.dualPane
                panePathLabel: files.leftPanePathShort
                rowsModel: files.leftPaneRows
                selectedPath: files.leftPaneSelectedPath
                sortKey: files.leftPaneSortKey
                sortAsc: files.leftPaneSortAsc
                itemCount: files.leftPaneItemCount
                searchActive: files.searchActive
                searchQuery: files.searchQuery
                searchEngine: files.searchEngineLabel
            }

            // ── Dual-Pane Center Divider ──────────────────────────────────────
            Rectangle {
                visible: files.dualPane
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: files.divider
            }

            // ── Secondary Split File Pane (Dual-Pane Mode) ────────────────────
            FilePane {
                id: rightPane
                visible: files.dualPane
                Layout.fillWidth: true
                Layout.fillHeight: true
                paneIndex: 1
                isActive: files.dualPane && files.activePane === 1
                showPaneHeader: true
                panePathLabel: files.rightPanePathShort
                rowsModel: files.rightPaneRows
                selectedPath: files.rightPaneSelectedPath
                sortKey: files.rightPaneSortKey
                sortAsc: files.rightPaneSortAsc
                itemCount: files.rightPaneItemCount
                searchActive: files.searchActive
                searchQuery: files.searchQuery
                searchEngine: files.searchEngineLabel
            }

            // ── Collapsible Right Preview Pane (290px) ────────────────────────
            Rectangle {
                visible: files.showPreview
                Layout.preferredWidth: 290
                Layout.fillHeight: true
                color: files.bgSidebar

                // 1px left divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    width: 1
                    color: files.divider
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 1
                    spacing: 0

                    // Preview Header (file icon, filename, badges, quick actions)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 9

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                sourceSize.width: 18
                                sourceSize.height: 18
                                source: files.iconUrl(files.preview.icon_name || "file", files.themeKey)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.name || files.tr("no_selection", files.langKey)
                                color: files.textPrimary
                                font.family: files.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }

                        // Language / Kind + Size + Lines badges
                        Row {
                            spacing: 6

                            Rectangle {
                                height: 20
                                width: langBadgeText.implicitWidth + 12
                                radius: 4
                                color: files.goldTintBg
                                border.width: 1
                                border.color: files.goldTintBorder

                                Text {
                                    id: langBadgeText
                                    anchors.centerIn: parent
                                    text: files.preview.language_hint || files.tr("file", files.langKey)
                                    color: files.goldText
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            Rectangle {
                                height: 20
                                width: sizeBadgeText.implicitWidth + 12
                                radius: 4
                                color: files.bgSurface
                                border.width: 1
                                border.color: files.border

                                Text {
                                    id: sizeBadgeText
                                    anchors.centerIn: parent
                                    text: files.preview.size_display || "—"
                                    color: files.textSecondary
                                    font.family: files.monoFont
                                    font.pixelSize: 11
                                }
                            }

                            Rectangle {
                                visible: !files.preview.is_dir && !files.preview.is_binary && (files.preview.line_count || 0) > 0
                                height: 20
                                width: linesBadgeText.implicitWidth + 12
                                radius: 4
                                color: files.bgSurface
                                border.width: 1
                                border.color: files.border

                                Text {
                                    id: linesBadgeText
                                    anchors.centerIn: parent
                                    text: (files.preview.line_count || 0) + " " + files.tr("lines", files.langKey)
                                    color: files.textMuted
                                    font.family: files.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Quick actions (Reflink Copy + Copy Path)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: !files.preview.is_dir && files.preview.hasTarget

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: copyBtnMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                                    border.width: 1
                                    border.color: copyBtnMa.containsMouse ? files.borderHover : files.border
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Image {
                                        width: 12
                                        height: 12
                                        sourceSize.width: 12
                                        sourceSize.height: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: files.iconUrl("copy", files.themeKey)
                                    }

                                    Text {
                                        text: files.tr("reflink_copy", files.langKey)
                                        color: files.textBody
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: copyBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.smartCopySelected()
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: files.preview.hasTarget

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: pathBtnMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                                    border.width: 1
                                    border.color: pathBtnMa.containsMouse ? files.borderHover : files.border
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Image {
                                        width: 12
                                        height: 12
                                        sourceSize.width: 12
                                        sourceSize.height: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: files.iconUrl("link", files.themeKey)
                                    }

                                    Text {
                                        text: files.tr("copy_path", files.langKey)
                                        color: files.textBody
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: pathBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.copySelectedPath()
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: files.subDivider
                    }

                    // Preview Body (Syntax-clean code view / Folder listing / Binary state)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 12
                            radius: 7
                            color: files.bgCode
                            border.width: 1
                            border.color: files.border

                            // Monospace line-numbered code/text preview
                            ListView {
                                id: codePreviewList
                                visible: !files.preview.is_dir && !files.preview.is_binary && files.preview.hasTarget
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                height: Math.max(18, Math.floor((parent.height - 18) / 18) * 18)
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: files.preview.code_lines || []

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    width: 5
                                    contentItem: Rectangle {
                                        radius: 2
                                        color: files.scrollbarThumb
                                    }
                                    background: Item {}
                                }

                                delegate: Item {
                                    required property var modelData
                                    width: codePreviewList.width
                                    height: 16
                                    clip: true

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Text {
                                            width: 22
                                            text: modelData.num
                                            color: files.textMuted
                                            opacity: 0.78
                                            font.family: files.monoFont
                                            font.pixelSize: 11
                                            horizontalAlignment: Text.AlignRight
                                        }

                                        Text {
                                            text: modelData.html
                                            textFormat: Text.RichText
                                            color: files.textBody
                                            font.family: files.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }

                            // Folder contents preview when a directory is selected
                            ListView {
                                id: dirPreviewList
                                visible: Boolean(files.preview.is_dir) && files.preview.hasTarget
                                anchors.fill: parent
                                anchors.margins: 8
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: files.preview.dir_children || []

                                delegate: Item {
                                    required property var modelData
                                    width: dirPreviewList.width
                                    height: 24

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: dirPrevMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 7

                                        Image {
                                            Layout.preferredWidth: 13
                                            Layout.preferredHeight: 13
                                            sourceSize.width: 13
                                            sourceSize.height: 13
                                            source: files.iconUrl(modelData.icon_name, files.themeKey)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: files.textBody
                                            font.family: files.uiFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.is_dir ? files.tr("dir_short", files.langKey) : modelData.size_display
                                            color: files.textMuted
                                            font.family: files.monoFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        id: dirPrevMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onDoubleClicked: files.activateRow(files.activePane, modelData.path)
                                    }
                                }
                            }

                            // Binary file placeholder
                            Column {
                                visible: Boolean(files.preview.is_binary)
                                anchors.centerIn: parent
                                spacing: 8

                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 24
                                    height: 24
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    opacity: 0.55
                                    source: files.iconUrl(files.preview.icon_name || "file", files.themeKey)
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: files.tr("binary_file", files.langKey) + " · " + (files.preview.size_display || "")
                                    color: files.textSecondary
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: files.subDivider
                    }

                    // Bottom Metadata Info Block (Arke-inspired clean Info rows)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.margins: 12
                        spacing: 6

                        Text {
                            text: files.tr("info", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 58
                                text: files.tr("modified", files.langKey)
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.modified_display || "—"
                                color: files.textBody
                                font.family: files.uiFont
                                font.pixelSize: 11
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 58
                                text: files.tr("location", files.langKey)
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.parent_display || "—"
                                color: files.textSecondary
                                font.family: files.monoFont
                                font.pixelSize: 11
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }
            }
        }

        // ── Slim Bottom Status Bar (26px) ─────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            color: files.bgStatusBar

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: files.divider
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12

                Text {
                    text: files.statusLeftText
                    color: files.textSecondary
                    font.family: files.uiFont
                    font.pixelSize: 11
                }

                Text {
                    visible: files.statusNotice !== ""
                    text: "·  " + files.statusNotice
                    color: files.gold
                    font.family: files.uiFont
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Item {
                    Layout.fillWidth: true
                }

                Row {
                    spacing: 6

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: files.statusOk
                    }

                    Text {
                        text: files.statusBackendText
                        color: files.textSecondary
                        font.family: files.uiFont
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}
