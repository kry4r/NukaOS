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
    title: "Nuka Files"
    color: "#0E0E13"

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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── Top Toolbar (40px, matte #13131A) ─────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            color: "#13131A"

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
                        source: files.iconUrl("brand-mark")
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
                            color: backMa.containsMouse && files.canGoBack ? "#1E1E28" : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoBack ? 0.92 : 0.28
                            source: files.iconUrl("arrow-left")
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
                            color: fwdMa.containsMouse && files.canGoForward ? "#1E1E28" : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoForward ? 0.92 : 0.28
                            source: files.iconUrl("arrow-right")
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
                            color: upMa.containsMouse && files.canGoUp ? "#1E1E28" : "transparent"
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize.width: 14
                            sourceSize.height: 14
                            opacity: files.canGoUp ? 0.92 : 0.28
                            source: files.iconUrl("arrow-up")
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
                    color: "#171720"
                    border.width: 1
                    border.color: "#24242E"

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
                                            source: files.iconUrl("chevron-right")
                                        }

                                        Item {
                                            width: crumbText.implicitWidth + 12
                                            height: 22
                                            anchors.verticalCenter: parent.verticalCenter

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 4
                                                color: crumbMa.containsMouse ? "#232330" : "transparent"
                                            }

                                            Text {
                                                id: crumbText
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                color: modelData.isLast ? "#ECECF1" : "#8E8E9C"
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
                                color: refreshMa.containsMouse ? "#232330" : "transparent"
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                sourceSize.width: 12
                                sourceSize.height: 12
                                opacity: refreshMa.containsMouse ? 1.0 : 0.72
                                source: files.iconUrl("refresh")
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
                    color: "#171720"
                    border.width: 1
                    border.color: searchInput.activeFocus ? "#D4AF37" : "#252532"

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
                            source: files.iconUrl("search")
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            TextInput {
                                id: searchInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#ECECF1"
                                selectionColor: "#4A3E1D"
                                selectedTextColor: "#F7E5A8"
                                font.family: files.uiFont
                                font.pixelSize: 12
                                clip: true
                                onTextChanged: files.setSearchQuery(text)
                            }

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: searchInput.text.length === 0
                                text: "Search files · nuka-indexd..."
                                color: "#686876"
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
                                color: clearSearchMa.containsMouse ? "#252533" : "transparent"
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                sourceSize.width: 11
                                sourceSize.height: 11
                                source: files.iconUrl("close")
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
                    color: "#171720"
                    border.width: 1
                    border.color: "#252532"

                    Row {
                        id: segRow
                        anchors.centerIn: parent
                        spacing: 2

                        // List mode
                        Item {
                            width: 56
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: !files.dualPane ? "#23232F" : (listSegMa.containsMouse ? "#1D1D27" : "transparent")
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(!files.dualPane ? "list-gold" : "list")
                                }

                                Text {
                                    text: "List"
                                    color: !files.dualPane ? "#ECECF1" : "#8E8E9C"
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
                            width: 58
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: files.dualPane ? "#23232F" : (dualSegMa.containsMouse ? "#1D1D27" : "transparent")
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(files.dualPane ? "columns-gold" : "columns")
                                }

                                Text {
                                    text: "Dual"
                                    color: files.dualPane ? "#ECECF1" : "#8E8E9C"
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
                                color: "#282836"
                            }
                        }

                        // Preview toggle
                        Item {
                            width: 74
                            height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: files.showPreview ? "#23232F" : (prevSegMa.containsMouse ? "#1D1D27" : "transparent")
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: files.iconUrl(files.showPreview ? "panel-right-gold" : "panel-right")
                                }

                                Text {
                                    text: "Preview"
                                    color: files.showPreview ? "#ECECF1" : "#8E8E9C"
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
                color: "#24242E"
            }
        }

        // ── Main 3-Column Body ────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ── Left Sidebar (196px, matte #111116) ───────────────────────────
            Rectangle {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                color: "#111116"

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
                            text: "PINNED"
                            color: "#6B6B78"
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
                                        color: modelData.active ? "#221D13" : (pinMa.containsMouse ? "#1E1E28" : "#171720")
                                        border.width: 1
                                        border.color: modelData.active ? "#4D401E" : (pinMa.containsMouse ? "#2E2E3C" : "#22222C")
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        sourceSize.width: 16
                                        sourceSize.height: 16
                                        source: files.iconUrl(modelData.active ? (modelData.icon + "-gold") : modelData.icon)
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
                                text: "OPEN TABS"
                                color: "#6B6B78"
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
                                    color: addTabMa.containsMouse ? "#1E1E28" : "transparent"
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    sourceSize.width: 12
                                    sourceSize.height: 12
                                    source: files.iconUrl("plus")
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
                                    color: modelData.active ? "#1E1E27" : (tabMa.containsMouse ? "#171720" : "transparent")
                                }

                                // Subtle 2px gold left bar on active tab
                                Rectangle {
                                    visible: modelData.active
                                    x: 0
                                    width: 2
                                    height: 16
                                    radius: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "#D4AF37"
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
                                        source: files.iconUrl(modelData.active ? "folder-gold" : "folder")
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: modelData.active ? "#ECECF1" : "#9B9BA8"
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
                                            color: closeTabMa.containsMouse ? "#2B2B38" : "transparent"
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 10
                                            height: 10
                                            sourceSize.width: 10
                                            sourceSize.height: 10
                                            opacity: closeTabMa.containsMouse ? 1.0 : 0.65
                                            source: files.iconUrl("close")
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
                            color: "#1F1F28"
                        }

                        Text {
                            text: "DRIVES"
                            color: "#6B6B78"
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
                                color: driveMa.containsMouse ? "#1B1B24" : "#16161E"
                                border.width: 1
                                border.color: "#22222C"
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
                                        source: files.iconUrl("drive")
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: files.driveInfo.label
                                        color: "#E4E4EC"
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: fsBadgeText.implicitWidth + 8
                                        Layout.preferredHeight: 16
                                        radius: 3
                                        color: "#20202A"
                                        border.width: 1
                                        border.color: "#2B2B38"

                                        Text {
                                            id: fsBadgeText
                                            anchors.centerIn: parent
                                            text: files.driveInfo.fsType
                                            color: "#9B9BA8"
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
                                    color: "#23232F"

                                    Rectangle {
                                        height: parent.height
                                        width: Math.max(8, Math.round(parent.width * files.driveInfo.ratio))
                                        radius: 2
                                        color: "#CFA93B"
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: files.driveInfo.detail
                                    color: "#777786"
                                    font.family: files.monoFont
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // 1px #24242E right sidebar divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: "#24242E"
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
                color: "#24242E"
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

            // ── Collapsible Right Preview Pane (290px, matte #111116) ─────────
            Rectangle {
                visible: files.showPreview
                Layout.preferredWidth: 290
                Layout.fillHeight: true
                color: "#111116"

                // 1px #24242E left divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    width: 1
                    color: "#24242E"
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
                                source: files.iconUrl(files.preview.icon_name || "file")
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.name || "No selection"
                                color: "#F2F2F6"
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
                                color: "#241F13"
                                border.width: 1
                                border.color: "#4A3E1E"

                                Text {
                                    id: langBadgeText
                                    anchors.centerIn: parent
                                    text: files.preview.language_hint || "File"
                                    color: "#E4C562"
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            Rectangle {
                                height: 20
                                width: sizeBadgeText.implicitWidth + 12
                                radius: 4
                                color: "#191923"
                                border.width: 1
                                border.color: "#262634"

                                Text {
                                    id: sizeBadgeText
                                    anchors.centerIn: parent
                                    text: files.preview.size_display || "—"
                                    color: "#A8A8B6"
                                    font.family: files.monoFont
                                    font.pixelSize: 11
                                }
                            }

                            Rectangle {
                                visible: !files.preview.is_dir && !files.preview.is_binary && (files.preview.line_count || 0) > 0
                                height: 20
                                width: linesBadgeText.implicitWidth + 12
                                radius: 4
                                color: "#191923"
                                border.width: 1
                                border.color: "#262634"

                                Text {
                                    id: linesBadgeText
                                    anchors.centerIn: parent
                                    text: (files.preview.line_count || 0) + " lines"
                                    color: "#8A8A98"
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
                                    color: copyBtnMa.containsMouse ? "#21212D" : "#171720"
                                    border.width: 1
                                    border.color: copyBtnMa.containsMouse ? "#323242" : "#242430"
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
                                        source: files.iconUrl("copy")
                                    }

                                    Text {
                                        text: "Reflink Copy"
                                        color: "#DCDCE5"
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
                                    color: pathBtnMa.containsMouse ? "#21212D" : "#171720"
                                    border.width: 1
                                    border.color: pathBtnMa.containsMouse ? "#323242" : "#242430"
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
                                        source: files.iconUrl("link")
                                    }

                                    Text {
                                        text: "Copy Path"
                                        color: "#DCDCE5"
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
                        color: "#1F1F28"
                    }

                    // Preview Body (Syntax-clean code view / Folder listing / Binary state)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 12
                            radius: 7
                            color: "#0B0B10"
                            border.width: 1
                            border.color: "#1F1F29"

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
                                        color: "#2B2B38"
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
                                            color: "#4B4B59"
                                            font.family: files.monoFont
                                            font.pixelSize: 11
                                            horizontalAlignment: Text.AlignRight
                                        }

                                        Text {
                                            text: modelData.html
                                            textFormat: Text.RichText
                                            color: "#D8D8E2"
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
                                        color: dirPrevMa.containsMouse ? "#171722" : "transparent"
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
                                            source: files.iconUrl(modelData.icon_name)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: "#D4D4DE"
                                            font.family: files.uiFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: modelData.is_dir ? "Dir" : modelData.size_display
                                            color: "#6B6B78"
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
                                    source: files.iconUrl(files.preview.icon_name || "file")
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "Binary file · " + (files.preview.size_display || "")
                                    color: "#8A8A98"
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: "#1F1F28"
                    }

                    // Bottom Metadata Info Block (Arke-inspired clean Info rows)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.margins: 12
                        spacing: 6

                        Text {
                            text: "INFO"
                            color: "#656574"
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
                                text: "Modified"
                                color: "#6E6E7C"
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.modified_display || "—"
                                color: "#B8B8C6"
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
                                text: "Location"
                                color: "#6E6E7C"
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: files.preview.parent_display || "—"
                                color: "#9A9AA8"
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

        // ── Slim Bottom Status Bar (26px, matte #0B0B0F) ──────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            color: "#0B0B0F"

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: "#20202A"
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12

                Text {
                    text: files.statusLeftText
                    color: "#8E8E9C"
                    font.family: files.uiFont
                    font.pixelSize: 11
                }

                Text {
                    visible: files.statusNotice !== ""
                    text: "·  " + files.statusNotice
                    color: "#D4AF37"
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
                        color: "#7FB88A"
                    }

                    Text {
                        text: files.statusBackendText
                        color: "#8A8A98"
                        font.family: files.uiFont
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}
