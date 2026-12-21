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
    title: files.isPickerMode ? files.pickerTitle : files.tr("app_title", files.langKey)
    color: files.bgWindow

    // Global Drag-and-Drop state shared cleanly across panes and sidebar targets
    property bool dragActive: false
    property string dragSourcePath: ""
    property string dragSourceName: ""
    property string dragSourceIcon: "file"
    property int dragSourcePane: -1
    property bool dragCopyMode: false
    property real dragX: 0
    property real dragY: 0

    function beginRowDrag(paneIdx, rowData, sceneX, sceneY, copyMode) {
        dragSourcePane = paneIdx
        dragSourcePath = rowData.path || ""
        dragSourceName = rowData.name || ""
        dragSourceIcon = rowData.icon_name || "file"
        dragCopyMode = Boolean(copyMode)
        dragX = sceneX
        dragY = sceneY
        dragActive = true
    }

    function moveRowDrag(sceneX, sceneY, copyMode) {
        if (!dragActive)
            return
        dragX = sceneX
        dragY = sceneY
        dragCopyMode = Boolean(copyMode)
    }

    function endRowDrag() {
        if (!dragActive)
            return
        dragProxy.Drag.drop()
        dragActive = false
        dragSourcePath = ""
        dragSourceName = ""
        dragSourcePane = -1
        dragCopyMode = false
        leftPane.hoveredDropFolder = ""
        rightPane.hoveredDropFolder = ""
    }

    function cancelRowDrag() {
        if (!dragActive)
            return
        dragActive = false
        dragSourcePath = ""
        dragSourceName = ""
        dragSourcePane = -1
        dragCopyMode = false
        leftPane.hoveredDropFolder = ""
        rightPane.hoveredDropFolder = ""
    }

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
            if (win.dragActive) {
                win.cancelRowDrag()
            } else if (files.searchActive) {
                searchInput.text = ""
                files.clearSearch()
            } else if (files.activePane === 0 && files.leftPaneIsArchive) {
                files.exitArchive(0)
            } else if (files.activePane === 1 && files.rightPaneIsArchive) {
                files.exitArchive(1)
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
    Shortcut {
        sequence: "Ctrl+H"
        onActivated: files.toggleHiddenFiles()
    }
    Shortcut {
        sequence: "Ctrl+Shift+N"
        onActivated: files.createNewFolder("")
    }
    Shortcut {
        sequence: "F4"
        onActivated: files.openTerminalHere()
    }
    Shortcut {
        sequence: "Delete"
        enabled: !searchInput.activeFocus
        onActivated: {
            var sel = files.activePane === 0 ? files.leftPaneSelectedPath : files.rightPaneSelectedPath
            if (sel && sel.length > 0) files.moveToTrash(sel)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── Top Toolbar (44px, Architectural Etched Matte Glass) ──────────────
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 44

            NukaGlassSurface {
                anchors.fill: parent
                isDark: files.isDark
                mip4Url: files.glassMip4Url
                mip8Url: files.glassMip8Url
                mip16Url: files.glassMip16Url
                gaussianUrl: files.glassGaussianUrl
                stageWidth: Math.max(1280, win.width)
                stageHeight: Math.max(720, win.height)
                offsetX: 0
                offsetY: 0
                radius: 0
                weight4: 0.18
                weight8: 0.36
                veilColor: files.isDark ? "#0D0D13" : "#F6F5F2"
                veilOpacity: files.isDark ? 0.76 : 0.78
                showBorder: false
                showTopHairline: false
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                // Back / Forward / Up icon buttons (clean logo-free architectural toolbar)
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

                // Clean minimal Window Close × button (works even when host captures Super)
                Item {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: winCloseMa.containsMouse ? files.statusDangerBg : "transparent"
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        sourceSize.width: 24
                        sourceSize.height: 24
                        opacity: winCloseMa.containsMouse ? 1.0 : 0.65
                        source: files.iconUrl("close", files.themeKey)
                    }

                    MouseArea {
                        id: winCloseMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.close()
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

            // ── Left Sidebar (208px, Architectural Etched Matte Glass vertical Places rail) ─
            Item {
                Layout.preferredWidth: 208
                Layout.fillHeight: true

                NukaGlassSurface {
                    anchors.fill: parent
                    isDark: files.isDark
                    mip4Url: files.glassMip4Url
                    mip8Url: files.glassMip8Url
                    mip16Url: files.glassMip16Url
                    gaussianUrl: files.glassGaussianUrl
                    stageWidth: Math.max(1280, win.width)
                    stageHeight: Math.max(720, win.height)
                    offsetX: 0
                    offsetY: 44
                    radius: 0
                    weight4: 0.14
                    weight8: 0.34
                    veilColor: files.isDark ? "#0D0D13" : "#F6F5F2"
                    veilOpacity: files.isDark ? 0.76 : 0.78
                    showBorder: false
                    showTopHairline: false
                    progressiveBottom: true
                    progressiveHeightRatio: 0.34
                    progressiveStrength: 0.18
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: 14
                    anchors.bottomMargin: 12
                    anchors.leftMargin: 10
                    anchors.rightMargin: 11
                    spacing: 14

                    // 1. Clean Vertical Places List (Home / Desktop / Documents / Downloads / Trash)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            Layout.leftMargin: 8
                            Layout.bottomMargin: 4
                            text: files.tr("pinned", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        Repeater {
                            model: files.pinnedBookmarks

                            Item {
                                id: pinItem
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 31

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: pinDrop.containsDrag
                                           ? files.dropTargetBg
                                           : (modelData.active ? files.tabActive : (pinMa.containsMouse ? files.tabHover : "transparent"))
                                    border.width: pinDrop.containsDrag ? 1 : 0
                                    border.color: files.sageAccent
                                }

                                Rectangle {
                                    visible: Boolean(modelData.active) && !pinDrop.containsDrag
                                    x: 0
                                    width: 2
                                    height: 16
                                    radius: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: files.gold
                                }

                                DropArea {
                                    id: pinDrop
                                    anchors.fill: parent

                                    onEntered: function(drag) {
                                        if (drag.hasUrls && drag.urls.length > 0) {
                                            drag.accepted = true
                                            return
                                        }
                                        var src = drag.source ? (drag.source.sourcePath || "") : ""
                                        var cp = drag.source ? Boolean(drag.source.copyMode) : false
                                        drag.accepted = Boolean(src) && files.canDrop(src, modelData.path, cp)
                                    }

                                    onDropped: function(drop) {
                                        if (drop.hasUrls && drop.urls.length > 0) {
                                            drop.accept()
                                            files.handleExternalDrop(drop.urls, modelData.path, false)
                                            return
                                        }
                                        var src = drop.source ? (drop.source.sourcePath || "") : ""
                                        var cp = drop.source ? Boolean(drop.source.copyMode) : false
                                        if (src && files.canDrop(src, modelData.path, cp)) {
                                            drop.accept()
                                            files.handleDrop(src, modelData.path, cp)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: pinMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.navigateTo(modelData.path)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 9

                                    Image {
                                        Layout.preferredWidth: 15
                                        Layout.preferredHeight: 15
                                        sourceSize.width: 30
                                        sourceSize.height: 30
                                        smooth: true
                                        source: files.iconUrl(modelData.active ? (modelData.icon + "-gold") : modelData.icon, files.themeKey)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        color: modelData.active ? files.textPrimary : files.textSecondary
                                        font.family: files.uiFont
                                        font.pixelSize: 12
                                        font.weight: modelData.active ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // Compact Trash row (click to browse Trash, drag-drop any item to move to Trash)
                        Item {
                            id: trashRowItem
                            Layout.fillWidth: true
                            Layout.preferredHeight: 31

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: trashDrop.containsDrag
                                       ? files.dropTargetBg
                                       : (files.trashInfo.active ? files.tabActive : (trashMa.containsMouse ? files.tabHover : "transparent"))
                                border.width: trashDrop.containsDrag ? 1 : 0
                                border.color: files.sageAccent
                            }

                            Rectangle {
                                visible: Boolean(files.trashInfo.active) && !trashDrop.containsDrag
                                x: 0
                                width: 2
                                height: 16
                                radius: 1
                                anchors.verticalCenter: parent.verticalCenter
                                color: files.gold
                            }

                            DropArea {
                                id: trashDrop
                                anchors.fill: parent

                                onEntered: function(drag) {
                                    if (drag.hasUrls && drag.urls.length > 0) {
                                        drag.accepted = true
                                        return
                                    }
                                    var src = drag.source ? (drag.source.sourcePath || "") : ""
                                    drag.accepted = Boolean(src) && files.canDrop(src, "__TRASH__", false)
                                }

                                onDropped: function(drop) {
                                    if (drop.hasUrls && drop.urls.length > 0) {
                                        drop.accept()
                                        files.handleExternalDrop(drop.urls, "__TRASH__", false)
                                        return
                                    }
                                    var src = drop.source ? (drop.source.sourcePath || "") : ""
                                    if (src && files.canDrop(src, "__TRASH__", false)) {
                                        drop.accept()
                                        files.handleDrop(src, "__TRASH__", false)
                                    }
                                }
                            }

                            MouseArea {
                                id: trashMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: files.navigateTrash()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                Image {
                                    Layout.preferredWidth: 14
                                    Layout.preferredHeight: 14
                                    sourceSize.width: 14
                                    sourceSize.height: 14
                                    source: files.iconUrl(files.trashInfo.active ? "trash-gold" : "trash", files.themeKey)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: files.trashInfo.label || files.tr("bm_trash", files.langKey)
                                    color: files.trashInfo.active ? files.textPrimary : files.textSecondary
                                    font.family: files.uiFont
                                    font.pixelSize: 12
                                    font.weight: files.trashInfo.active ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: (files.trashInfo.count || 0) > 0
                                    text: String(files.trashInfo.count || 0)
                                    color: files.textMuted
                                    font.family: files.monoFont
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }

                    // 2. Folder Favorites (User-pinned folders, drag-drop & quick open)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.leftMargin: 8
                                Layout.fillWidth: true
                                text: files.tr("favorites", files.langKey)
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
                                    color: addFavMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    smooth: true
                                    source: files.iconUrl("plus", files.themeKey)
                                }

                                MouseArea {
                                    id: addFavMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.toggleCurrentFolderFavorite()
                                }
                            }
                        }

                        Text {
                            visible: files.favoriteFolders.length === 0
                            Layout.leftMargin: 10
                            Layout.topMargin: 2
                            Layout.bottomMargin: 2
                            text: files.tr("favorites_empty", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 11
                            opacity: 0.72
                        }

                        Repeater {
                            model: files.favoriteFolders

                            Item {
                                id: favItem
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: favDrop.containsDrag
                                           ? files.dropTargetBg
                                           : (modelData.active ? files.tabActive : (favMa.containsMouse || favCloseMa.containsMouse ? files.tabHover : "transparent"))
                                    border.width: favDrop.containsDrag ? 1 : 0
                                    border.color: files.sageAccent
                                }

                                Rectangle {
                                    visible: Boolean(modelData.active) && !favDrop.containsDrag
                                    x: 0
                                    width: 2
                                    height: 16
                                    radius: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: files.gold
                                }

                                DropArea {
                                    id: favDrop
                                    anchors.fill: parent

                                    onEntered: function(drag) {
                                        if (drag.hasUrls && drag.urls.length > 0) {
                                            drag.accepted = true
                                            return
                                        }
                                        var src = drag.source ? (drag.source.sourcePath || "") : ""
                                        var cp = drag.source ? Boolean(drag.source.copyMode) : false
                                        drag.accepted = Boolean(src) && files.canDrop(src, modelData.path, cp)
                                    }

                                    onDropped: function(drop) {
                                        if (drop.hasUrls && drop.urls.length > 0) {
                                            drop.accept()
                                            files.handleExternalDrop(drop.urls, modelData.path, false)
                                            return
                                        }
                                        var src = drop.source ? (drop.source.sourcePath || "") : ""
                                        var cp = drop.source ? Boolean(drop.source.copyMode) : false
                                        if (src && files.canDrop(src, modelData.path, cp)) {
                                            drop.accept()
                                            files.handleDrop(src, modelData.path, cp)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: favMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.navigateTo(modelData.path)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    Image {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        sourceSize.width: 28
                                        sourceSize.height: 28
                                        smooth: true
                                        source: files.iconUrl(modelData.active ? "star-gold" : "star", files.themeKey)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        color: modelData.active ? files.textPrimary : files.textSecondary
                                        font.family: files.uiFont
                                        font.pixelSize: 12
                                        font.weight: modelData.active ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }

                                    Item {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        visible: favMa.containsMouse || favCloseMa.containsMouse

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 4
                                            color: favCloseMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 10
                                            height: 10
                                            sourceSize.width: 20
                                            sourceSize.height: 20
                                            source: files.iconUrl("close", files.themeKey)
                                        }

                                        MouseArea {
                                            id: favCloseMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: files.removeFavorite(modelData.path)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. Open Tabs Vertical List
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
                                    color: tabDrop.containsDrag
                                           ? files.dropTargetBg
                                           : (modelData.active ? files.tabActive : (tabMa.containsMouse ? files.tabHover : "transparent"))
                                    border.width: tabDrop.containsDrag ? 1 : 0
                                    border.color: files.sageAccent
                                }

                                DropArea {
                                    id: tabDrop
                                    anchors.fill: parent

                                    onEntered: function(drag) {
                                        var src = drag.source ? (drag.source.sourcePath || "") : ""
                                        var cp = drag.source ? Boolean(drag.source.copyMode) : false
                                        drag.accepted = Boolean(src) && files.canDrop(src, modelData.cwd, cp)
                                    }

                                    onDropped: function(drop) {
                                        var src = drop.source ? (drop.source.sourcePath || "") : ""
                                        var cp = drop.source ? Boolean(drop.source.copyMode) : false
                                        if (src && files.canDrop(src, modelData.cwd, cp)) {
                                            drop.accept()
                                            files.handleDrop(src, modelData.cwd, cp)
                                        }
                                    }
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

                    // 3. Bottom Drives & Mounts Section (NUKA_ROOT + Removable Drives / Remote Mounts)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: files.subDivider
                        }

                        Text {
                            text: files.tr("drives_mounts", files.langKey)
                            color: files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.9
                        }

                        // Primary system root volume card (also a drop target)
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 64

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                color: rootDriveDrop.containsDrag
                                       ? files.dropTargetBg
                                       : (driveMa.containsMouse ? files.bgSurfaceHover : files.bgSurface)
                                border.width: 1
                                border.color: rootDriveDrop.containsDrag ? files.sageAccent : files.border
                            }

                            DropArea {
                                id: rootDriveDrop
                                anchors.fill: parent

                                onEntered: function(drag) {
                                    var src = drag.source ? (drag.source.sourcePath || "") : ""
                                    var cp = drag.source ? Boolean(drag.source.copyMode) : false
                                    drag.accepted = Boolean(src) && files.canDrop(src, files.driveInfo.mountPath, cp)
                                }

                                onDropped: function(drop) {
                                    var src = drop.source ? (drop.source.sourcePath || "") : ""
                                    var cp = drop.source ? Boolean(drop.source.copyMode) : false
                                    if (src && files.canDrop(src, files.driveInfo.mountPath, cp)) {
                                        drop.accept()
                                        files.handleDrop(src, files.driveInfo.mountPath, cp)
                                    }
                                }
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

                        // Dynamically discovered removable drives & remote mounts (hidden when none attached)
                        Repeater {
                            model: files.extraMounts

                            Item {
                                id: mountCard
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: modelData.hasUsage ? 58 : 46

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: mountDrop.containsDrag
                                           ? files.dropTargetBg
                                           : (mountMa.containsMouse ? files.bgSurfaceHover : files.bgSurface)
                                    border.width: 1
                                    border.color: mountDrop.containsDrag ? files.sageAccent : files.border
                                }

                                DropArea {
                                    id: mountDrop
                                    anchors.fill: parent

                                    onEntered: function(drag) {
                                        if (drag.hasUrls && drag.urls.length > 0) {
                                            drag.accepted = true
                                            return
                                        }
                                        var src = drag.source ? (drag.source.sourcePath || "") : ""
                                        var cp = drag.source ? Boolean(drag.source.copyMode) : false
                                        drag.accepted = Boolean(src) && files.canDrop(src, modelData.mountPath, cp)
                                    }

                                    onDropped: function(drop) {
                                        if (drop.hasUrls && drop.urls.length > 0) {
                                            drop.accept()
                                            files.handleExternalDrop(drop.urls, modelData.mountPath, false)
                                            return
                                        }
                                        var src = drop.source ? (drop.source.sourcePath || "") : ""
                                        var cp = drop.source ? Boolean(drop.source.copyMode) : false
                                        if (src && files.canDrop(src, modelData.mountPath, cp)) {
                                            drop.accept()
                                            files.handleDrop(src, modelData.mountPath, cp)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: mountMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.navigateTo(modelData.mountPath)
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 5

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Image {
                                            Layout.preferredWidth: 13
                                            Layout.preferredHeight: 13
                                            sourceSize.width: 13
                                            sourceSize.height: 13
                                            source: files.iconUrl(modelData.icon || "usb", files.themeKey)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: files.textPrimary
                                            font.family: files.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        // Clean Eject / Unmount icon button
                                        Item {
                                            Layout.preferredWidth: 18
                                            Layout.preferredHeight: 18

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 4
                                                color: ejectMa.containsMouse ? files.bgSurfaceHover : "transparent"
                                            }

                                            Image {
                                                anchors.centerIn: parent
                                                width: 11
                                                height: 11
                                                sourceSize.width: 11
                                                sourceSize.height: 11
                                                opacity: ejectMa.containsMouse ? 1.0 : 0.72
                                                source: files.iconUrl("eject", files.themeKey)
                                            }

                                            MouseArea {
                                                id: ejectMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: files.unmountDrive(modelData.mountPath)
                                            }

                                            ToolTip.visible: ejectMa.containsMouse
                                            ToolTip.delay: 350
                                            ToolTip.text: files.tr("eject", files.langKey)
                                        }
                                    }

                                    Rectangle {
                                        visible: Boolean(modelData.hasUsage)
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 3
                                        radius: 2
                                        color: files.trackBg

                                        Rectangle {
                                            height: parent.height
                                            width: Math.max(6, Math.round(parent.width * (modelData.ratio || 0.05)))
                                            radius: 2
                                            color: files.sageAccent
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.detail || ""
                                        color: files.textMuted
                                        font.family: files.monoFont
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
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
                paneCwd: files.leftPaneCwd
                isArchiveView: files.leftPaneIsArchive
                archivePath: files.leftPaneArchivePath
                archiveName: files.leftPaneArchiveName
                archiveTotalCount: files.leftPaneArchiveTotalCount
                rowsModel: files.leftPaneRows
                selectedPath: files.leftPaneSelectedPath
                sortKey: files.leftPaneSortKey
                sortAsc: files.leftPaneSortAsc
                itemCount: files.leftPaneItemCount
                searchActive: files.searchActive
                searchQuery: files.searchQuery
                searchEngine: files.searchEngineLabel
                activeDragPath: win.dragSourcePath

                onDragStarted: function(paneIdx, rowData, sx, sy, copyMode) {
                    win.beginRowDrag(paneIdx, rowData, sx, sy, copyMode)
                }
                onDragMoved: function(sx, sy, copyMode) {
                    win.moveRowDrag(sx, sy, copyMode)
                }
                onDragFinished: win.endRowDrag()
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
                paneCwd: files.rightPaneCwd
                isArchiveView: files.rightPaneIsArchive
                archivePath: files.rightPaneArchivePath
                archiveName: files.rightPaneArchiveName
                archiveTotalCount: files.rightPaneArchiveTotalCount
                rowsModel: files.rightPaneRows
                selectedPath: files.rightPaneSelectedPath
                sortKey: files.rightPaneSortKey
                sortAsc: files.rightPaneSortAsc
                itemCount: files.rightPaneItemCount
                searchActive: files.searchActive
                searchQuery: files.searchQuery
                searchEngine: files.searchEngineLabel
                activeDragPath: win.dragSourcePath

                onDragStarted: function(paneIdx, rowData, sx, sy, copyMode) {
                    win.beginRowDrag(paneIdx, rowData, sx, sy, copyMode)
                }
                onDragMoved: function(sx, sy, copyMode) {
                    win.moveRowDrag(sx, sy, copyMode)
                }
                onDragFinished: win.endRowDrag()
            }

            // ── Collapsible Right Inspector Pane (280px, clean contextual card) ─
            Rectangle {
                visible: files.showPreview
                Layout.preferredWidth: 280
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

                        // Language / Kind + Size + Lines badges (clean neutral monochrome pills)
                        Row {
                            spacing: 6

                            Rectangle {
                                height: 20
                                width: langBadgeText.implicitWidth + 12
                                radius: 4
                                color: files.bgSurface
                                border.width: 1
                                border.color: files.border

                                Text {
                                    id: langBadgeText
                                    anchors.centerIn: parent
                                    text: files.preview.language_hint || files.tr("file", files.langKey)
                                    color: files.textPrimary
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
                                visible: !files.preview.is_dir && !files.preview.is_binary && !files.preview.is_image && (files.preview.line_count || 0) > 0
                                height: 20
                                width: linesBadgeText.implicitWidth + 12
                                radius: 4
                                color: files.bgSurface
                                border.width: 1
                                border.color: files.border

                                Text {
                                    id: linesBadgeText
                                    anchors.centerIn: parent
                                    text: (files.preview.line_count || 0) + " " + files.tr(files.preview.is_archive ? "archive_entries" : "lines", files.langKey)
                                    color: files.textMuted
                                    font.family: files.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Quick actions (Archive Extract actions OR Reflink Copy + Copy Path)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            // Archive: Extract Here
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: Boolean(files.preview.is_archive) && files.preview.hasTarget

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: extHereBtnMa.containsMouse ? files.goldTintHover : files.goldTintBg
                                    border.width: 1
                                    border.color: files.goldTintBorder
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
                                        source: files.iconUrl("extract", files.themeKey)
                                    }

                                    Text {
                                        text: files.tr("extract_here", files.langKey)
                                        color: files.goldText
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: extHereBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.extractArchive(files.preview.path, false)
                                }
                            }

                            // Archive: Extract to Folder
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: Boolean(files.preview.is_archive) && files.preview.hasTarget

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: extFolderBtnMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                                    border.width: 1
                                    border.color: extFolderBtnMa.containsMouse ? files.borderHover : files.border
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: files.tr("extract_to_folder", files.langKey)
                                    color: files.textBody
                                    font.family: files.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: extFolderBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.extractArchive(files.preview.path, true)
                                }
                            }

                            // Regular file: Reflink Copy
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: !files.preview.is_dir && !Boolean(files.preview.is_archive) && !Boolean(files.preview.is_virtual) && files.preview.hasTarget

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

                            // Folder: Favorite / Unfavorite button in Inspector
                            Item {
                                id: favInspBtn
                                readonly property bool isFav: Boolean(files.preview.is_dir) && files.favoriteFolders.length >= 0 && files.isFavorite(files.preview.path || "")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: Boolean(files.preview.is_dir) && !Boolean(files.preview.is_archive) && !Boolean(files.preview.is_virtual) && files.preview.hasTarget

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: favInspBtn.isFav
                                           ? files.goldTintBg
                                           : (favInspMa.containsMouse ? files.bgSurfaceHover : files.bgSurface)
                                    border.width: 1
                                    border.color: favInspBtn.isFav
                                                  ? files.gold
                                                  : (favInspMa.containsMouse ? files.borderHover : files.border)
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Image {
                                        width: 12
                                        height: 12
                                        sourceSize.width: 24
                                        sourceSize.height: 24
                                        smooth: true
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: files.iconUrl(favInspBtn.isFav ? "star-gold" : "star", files.themeKey)
                                    }

                                    Text {
                                        text: files.tr(favInspBtn.isFav ? "favorited_short" : "favorite_short", files.langKey)
                                        color: favInspBtn.isFav ? files.goldText : files.textBody
                                        font.family: files.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: favInspMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: files.toggleFavorite(files.preview.path || "")
                                }
                            }

                            // Regular file/folder: Copy Path
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                visible: !Boolean(files.preview.is_archive) && files.preview.hasTarget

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

                    // Preview Body (Syntax-clean code view / Folder listing / Calm empty folder state)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        readonly property bool isEmptyDirPreview: Boolean(files.preview.is_dir)
                            && (!files.preview.dir_children || files.preview.dir_children.length === 0)

                        // Calm centered empty-folder placeholder (never a giant blank white rectangle)
                        ColumnLayout {
                            visible: parent.isEmptyDirPreview || !files.preview.hasTarget
                            anchors.centerIn: parent
                            spacing: 8

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                sourceSize.width: 64
                                sourceSize.height: 64
                                opacity: 0.42
                                smooth: true
                                source: files.iconUrl(files.preview.icon_name || "folder", files.themeKey)
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: files.preview.hasTarget ? files.tr("empty_folder", files.langKey) : files.tr("no_selection", files.langKey)
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 12
                            }
                        }

                        Rectangle {
                            visible: !parent.isEmptyDirPreview && files.preview.hasTarget
                            anchors.fill: parent
                            anchors.margins: 12
                            radius: 8
                            color: files.bgCode
                            border.width: 1
                            border.color: files.border

                            // Monospace line-numbered code/text preview
                            ListView {
                                id: codePreviewList
                                visible: !files.preview.is_dir && !files.preview.is_binary && !Boolean(files.preview.is_image) && !Boolean(files.preview.is_archive) && files.preview.hasTarget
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

                            // Image preview when an image file is selected
                            Image {
                                visible: Boolean(files.preview.is_image) && (files.preview.image_url || "") !== ""
                                anchors.fill: parent
                                anchors.margins: 12
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                cache: true
                                smooth: true
                                source: Boolean(files.preview.is_image) ? (files.preview.image_url || "") : ""
                            }

                            // Archive contents preview when a .zip/.tar*/.7z is selected
                            ListView {
                                id: archivePreviewList
                                visible: Boolean(files.preview.is_archive) && files.preview.hasTarget
                                anchors.fill: parent
                                anchors.margins: 8
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: files.preview.archive_entries || []

                                delegate: Item {
                                    required property var modelData
                                    width: archivePreviewList.width
                                    height: 24

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: archPrevMa.containsMouse ? files.bgSurfaceHover : "transparent"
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
                                        id: archPrevMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onDoubleClicked: files.openArchive(files.activePane, files.preview.path)
                                    }
                                }
                            }

                            // Binary file placeholder
                            Column {
                                visible: Boolean(files.preview.is_binary) && !Boolean(files.preview.is_image) && !Boolean(files.preview.is_archive)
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
                                    text: files.tr(Boolean(files.preview.is_virtual) ? "archive_readonly" : "binary_file", files.langKey) + " · " + (files.preview.size_display || "")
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
                            visible: Boolean(files.preview.mode_rwx)
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 58
                                text: files.isZh ? "权限" : "Perms"
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (files.preview.mode_rwx || "") + (files.preview.mode_octal ? (" · " + files.preview.mode_octal) : "")
                                color: files.textBody
                                font.family: files.monoFont
                                font.pixelSize: 10
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            visible: Boolean(files.preview.symlink_target)
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 58
                                text: files.isZh ? "软链接" : "Target"
                                color: files.textMuted
                                font.family: files.uiFont
                                font.pixelSize: 11
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "→ " + (files.preview.symlink_target || "")
                                color: files.goldText
                                font.family: files.monoFont
                                font.pixelSize: 10
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideMiddle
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

        // ── Native XDG FileChooser Picker Action Bar (visible only in --picker-mode) ──
        Rectangle {
            visible: files.isPickerMode
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            color: files.bgToolbar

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
                spacing: 10

                Rectangle {
                    visible: files.pickerFilterLabel !== ""
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: filterTagTxt.implicitWidth + 14
                    radius: 6
                    color: files.bgSurface
                    border.width: 1
                    border.color: files.border

                    Text {
                        id: filterTagTxt
                        anchors.centerIn: parent
                        text: files.pickerFilterLabel
                        color: files.textSecondary
                        font.family: files.monoFont
                        font.pixelSize: 10
                    }
                }

                TextField {
                    id: pickerSaveField
                    visible: files.pickerMode === "save-file"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    text: files.pickerSaveName
                    placeholderText: files.isZh ? "输入保存文件名..." : "Filename..."
                    color: files.textPrimary
                    placeholderTextColor: files.textMuted
                    font.family: files.monoFont
                    font.pixelSize: 12
                    leftPadding: 10
                    rightPadding: 10
                    onTextEdited: files.setPickerSaveName(text)
                    onAccepted: files.confirmPickerSelection(text)
                    background: Rectangle {
                        radius: 6
                        color: files.bgInput
                        border.width: 1
                        border.color: pickerSaveField.activeFocus ? files.gold : files.border
                    }
                }

                Text {
                    visible: files.pickerMode !== "save-file"
                    Layout.fillWidth: true
                    text: files.pickerMode === "open-files"
                        ? (files.pickerSelectedCount + (files.isZh ? " 个文件已选" : " file(s) selected"))
                        : (files.pickerMode === "open-dir"
                            ? files.leftPaneCwd
                            : (files.leftPaneSelectedPath || files.leftPaneCwd))
                    color: files.textSecondary
                    font.family: files.monoFont
                    font.pixelSize: 11
                    elide: Text.ElideMiddle
                }

                // Cancel button (neutral architectural button)
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: cancelBtnTxt.implicitWidth + 24
                    radius: 6
                    color: cancelPickerMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                    border.width: 1
                    border.color: files.border

                    Text {
                        id: cancelBtnTxt
                        anchors.centerIn: parent
                        text: files.isZh ? "取消" : "Cancel"
                        color: files.textPrimary
                        font.family: files.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: cancelPickerMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.cancelPicker()
                    }
                }

                // Confirm button (high-contrast monochrome Ivory/Ink per AGENTS.md)
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: confirmBtnTxt.implicitWidth + 28
                    radius: 6
                    color: files.isDark
                        ? (confirmPickerMa.containsMouse ? "#FFFFFF" : "#EAEAF0")
                        : (confirmPickerMa.containsMouse ? "#282834" : "#18181F")

                    Text {
                        id: confirmBtnTxt
                        anchors.centerIn: parent
                        text: files.pickerMode === "save-file"
                            ? (files.isZh ? "保存" : "Save")
                            : (files.pickerMode === "open-dir"
                                ? (files.isZh ? "选择此目录" : "Select Folder")
                                : (files.isZh ? "打开" : "Open"))
                        color: files.isDark ? "#101016" : "#FFFFFF"
                        font.family: files.uiFont
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: confirmPickerMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.confirmPickerSelection(pickerSaveField.text)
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
            }
        }
    }

    // Floating matte drag pill tracking cursor across panes and sidebar targets
    Item {
        id: dragProxy
        z: 1000
        visible: win.dragActive
        x: win.dragX
        y: win.dragY
        width: 1
        height: 1

        property string sourcePath: win.dragSourcePath
        property string sourceName: win.dragSourceName
        property int sourcePane: win.dragSourcePane
        property bool copyMode: win.dragCopyMode

        Drag.active: win.dragActive
        Drag.dragType: Drag.Internal
        Drag.keys: ["nuka-file"]
        Drag.hotSpot.x: 0
        Drag.hotSpot.y: 0
        Drag.source: dragProxy

        Rectangle {
            x: 12
            y: 12
            width: Math.min(232, dragPillRow.implicitWidth + 18)
            height: 28
            radius: 6
            color: files.bgSurface
            border.width: 1
            border.color: win.dragCopyMode ? files.sageAccent : files.borderHover

            RowLayout {
                id: dragPillRow
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 7

                Image {
                    Layout.preferredWidth: 13
                    Layout.preferredHeight: 13
                    sourceSize.width: 13
                    sourceSize.height: 13
                    source: files.iconUrl(win.dragSourceIcon, files.themeKey)
                }

                Text {
                    Layout.maximumWidth: 140
                    text: win.dragSourceName
                    color: files.textPrimary
                    font.family: files.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: win.dragCopyMode
                    Layout.preferredWidth: copyBadgeTxt.implicitWidth + 8
                    Layout.preferredHeight: 16
                    radius: 3
                    color: files.dropTargetBg
                    border.width: 1
                    border.color: files.sageAccent

                    Text {
                        id: copyBadgeTxt
                        anchors.centerIn: parent
                        text: "+ " + files.tr("copy_badge", files.langKey)
                        color: files.sageAccent
                        font.family: files.uiFont
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
}
