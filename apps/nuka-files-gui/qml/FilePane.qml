import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: paneRoot
    color: files.bgList

    property int paneIndex: 0
    property bool isActive: true
    property bool showPaneHeader: false
    property string panePathLabel: ""
    property string paneCwd: ""
    property bool isArchiveView: false
    property string archivePath: ""
    property string archiveName: ""
    property int archiveTotalCount: 0
    property var rowsModel: []
    property string selectedPath: ""
    property string sortKey: "name"
    property bool sortAsc: true
    property int itemCount: 0
    property bool searchActive: false
    property string searchQuery: ""
    property string searchEngine: "nuka-indexd"
    property string activeDragPath: ""
    property string hoveredDropFolder: ""

    signal dragStarted(int paneIndex, var rowData, real sceneX, real sceneY, bool copyMode)
    signal dragMoved(real sceneX, real sceneY, bool copyMode)
    signal dragFinished()

    readonly property bool showModifiedCol: width >= 460
    readonly property int colKindWidth: 84
    readonly property int colSizeWidth: 68
    readonly property int colModWidth: 118

    function selectAdjacent(delta) {
        if (!rowsModel || rowsModel.length === 0)
            return
        var idx = -1
        for (var i = 0; i < rowsModel.length; i++) {
            if (rowsModel[i].path === selectedPath) {
                idx = i
                break
            }
        }
        var nextIdx = idx < 0 ? 0 : Math.max(0, Math.min(rowsModel.length - 1, idx + delta))
        files.selectRow(paneIndex, rowsModel[nextIdx].path)
        fileList.positionViewAtIndex(nextIdx, ListView.Contain)
    }

    function openContextMenu(rowData, localX, localY) {
        if (!rowData || Boolean(rowData.is_virtual))
            return
        rowContextMenu.targetRow = rowData
        var clampedX = Math.max(6, Math.min(localX, paneRoot.width - rowContextMenu.implicitWidth - 10))
        var clampedY = Math.max(6, Math.min(localY, paneRoot.height - rowContextMenu.implicitHeight - 10))
        rowContextMenu.x = clampedX
        rowContextMenu.y = clampedY
        rowContextMenu.open()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Dual-pane compact header strip
        Rectangle {
            visible: paneRoot.showPaneHeader
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: paneRoot.isActive ? files.bgToolbar : files.inactivePaneHeader

            Item {
                anchors.fill: parent

                MouseArea {
                    anchors.fill: parent
                    onClicked: files.setActivePane(paneRoot.paneIndex)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: paneRoot.isActive ? files.gold : files.borderHover
                    }

                    Text {
                        Layout.fillWidth: true
                        text: paneRoot.panePathLabel
                        color: paneRoot.isActive ? files.textPrimary : files.textSecondary
                        font.family: files.uiFont
                        font.pixelSize: 12
                        font.weight: paneRoot.isActive ? Font.Medium : Font.Normal
                        elide: Text.ElideMiddle
                    }

                    Text {
                        text: files.isZh
                              ? (paneRoot.itemCount + " " + files.tr("items", files.langKey))
                              : (paneRoot.itemCount + " " + files.tr(paneRoot.itemCount === 1 ? "item" : "items", files.langKey))
                        color: files.textMuted
                        font.family: files.uiFont
                        font.pixelSize: 11
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: paneRoot.isActive ? files.activePaneBorder : files.subDivider
            }
        }

        // Virtual Read-Only Archive Banner (Extract Here / Extract to Folder / Exit)
        Rectangle {
            visible: paneRoot.isArchiveView
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: files.searchBannerBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                Image {
                    Layout.preferredWidth: 13
                    Layout.preferredHeight: 13
                    sourceSize.width: 13
                    sourceSize.height: 13
                    source: files.iconUrl("file-archive", files.themeKey)
                }

                Text {
                    Layout.fillWidth: true
                    text: files.tr("archive_readonly", files.langKey)
                          + "  ·  " + paneRoot.archiveName
                          + " (" + paneRoot.archiveTotalCount + " " + files.tr("archive_entries", files.langKey) + ")"
                    color: files.goldText
                    font.family: files.uiFont
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                // Extract Here button
                Item {
                    Layout.preferredWidth: Math.max(66, extractHereTxt.implicitWidth + 16)
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: extractHereMa.containsMouse ? files.goldTintHover : files.goldTintBg
                        border.width: 1
                        border.color: files.goldTintBorder

                        Text {
                            id: extractHereTxt
                            anchors.centerIn: parent
                            text: files.tr("extract_here", files.langKey)
                            color: files.goldText
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: extractHereMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.extractArchive(paneRoot.archivePath, false)
                    }
                }

                // Extract to Folder button
                Item {
                    Layout.preferredWidth: Math.max(82, extractDirTxt.implicitWidth + 16)
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: extractDirMa.containsMouse ? files.bgSurfaceHover : files.bgSurface
                        border.width: 1
                        border.color: extractDirMa.containsMouse ? files.borderHover : files.border

                        Text {
                            id: extractDirTxt
                            anchors.centerIn: parent
                            text: files.tr("extract_to_folder", files.langKey)
                            color: files.textBody
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: extractDirMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.extractArchive(paneRoot.archivePath, true)
                    }
                }

                // Exit archive view button
                Item {
                    Layout.preferredWidth: Math.max(38, exitArchTxt.implicitWidth + 14)
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: exitArchMa.containsMouse ? files.bgSurfaceHover : "transparent"
                        border.width: 1
                        border.color: exitArchMa.containsMouse ? files.borderHover : files.border

                        Text {
                            id: exitArchTxt
                            anchors.centerIn: parent
                            text: files.tr("close_archive", files.langKey)
                            color: files.textSecondary
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: exitArchMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.exitArchive(paneRoot.paneIndex)
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: files.searchBannerBorder
            }
        }

        // Active search filter banner
        Rectangle {
            visible: paneRoot.searchActive && paneRoot.isActive && !paneRoot.isArchiveView
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: files.searchBannerBg

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: files.tr("filtered", files.langKey) + " \"" + paneRoot.searchQuery + "\"  ·  " + paneRoot.itemCount + " " + files.tr("matches", files.langKey) + " (" + paneRoot.searchEngine + ")"
                    color: files.goldText
                    font.family: files.uiFont
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Item {
                    Layout.preferredWidth: Math.max(48, clearBannerTxt.implicitWidth + 16)
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: clearBannerMa.containsMouse ? files.goldTintHover : files.goldTintBg
                        border.width: 1
                        border.color: files.goldTintBorder

                        Text {
                            id: clearBannerTxt
                            anchors.centerIn: parent
                            text: files.tr("clear", files.langKey)
                            color: files.goldText
                            font.family: files.uiFont
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: clearBannerMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.clearSearch()
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: files.searchBannerBorder
            }
        }

        // Table column headers
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            color: files.bgList

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 18
                spacing: 12

                // Name header (aligned with filename text after 18px icon/thumb slot + 8px spacing)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 26
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: files.tr("col_name", files.langKey)
                            color: paneRoot.sortKey === "name" ? files.textBody : files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        Image {
                            visible: paneRoot.sortKey === "name"
                            width: 11
                            height: 11
                            sourceSize.width: 11
                            sourceSize.height: 11
                            anchors.verticalCenter: parent.verticalCenter
                            source: files.iconUrl(paneRoot.sortAsc ? "chevron-up" : "chevron-down", files.themeKey)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            files.setActivePane(paneRoot.paneIndex)
                            files.toggleSort(paneRoot.paneIndex, "name")
                        }
                    }
                }

                // Kind header
                Item {
                    Layout.preferredWidth: paneRoot.colKindWidth
                    Layout.fillHeight: true

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: files.tr("col_kind", files.langKey)
                            color: paneRoot.sortKey === "kind" ? files.textBody : files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        Image {
                            visible: paneRoot.sortKey === "kind"
                            width: 11
                            height: 11
                            sourceSize.width: 11
                            sourceSize.height: 11
                            anchors.verticalCenter: parent.verticalCenter
                            source: files.iconUrl(paneRoot.sortAsc ? "chevron-up" : "chevron-down", files.themeKey)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            files.setActivePane(paneRoot.paneIndex)
                            files.toggleSort(paneRoot.paneIndex, "kind")
                        }
                    }
                }

                // Size header
                Item {
                    Layout.preferredWidth: paneRoot.colSizeWidth
                    Layout.fillHeight: true

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Image {
                            visible: paneRoot.sortKey === "size"
                            width: 11
                            height: 11
                            sourceSize.width: 11
                            sourceSize.height: 11
                            anchors.verticalCenter: parent.verticalCenter
                            source: files.iconUrl(paneRoot.sortAsc ? "chevron-up" : "chevron-down", files.themeKey)
                        }

                        Text {
                            text: files.tr("col_size", files.langKey)
                            color: paneRoot.sortKey === "size" ? files.textBody : files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            files.setActivePane(paneRoot.paneIndex)
                            files.toggleSort(paneRoot.paneIndex, "size")
                        }
                    }
                }

                // Modified header
                Item {
                    visible: paneRoot.showModifiedCol
                    Layout.preferredWidth: paneRoot.colModWidth
                    Layout.fillHeight: true

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Image {
                            visible: paneRoot.sortKey === "modified"
                            width: 11
                            height: 11
                            sourceSize.width: 11
                            sourceSize.height: 11
                            anchors.verticalCenter: parent.verticalCenter
                            source: files.iconUrl(paneRoot.sortAsc ? "chevron-up" : "chevron-down", files.themeKey)
                        }

                        Text {
                            text: files.tr("col_modified", files.langKey)
                            color: paneRoot.sortKey === "modified" ? files.textBody : files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            files.setActivePane(paneRoot.paneIndex)
                            files.toggleSort(paneRoot.paneIndex, "modified")
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: files.subDivider
            }
        }

        // Scrollable file table rows + pane-level DropArea (for opposite split pane & external drops)
        Item {
            id: listContainer
            Layout.fillWidth: true
            Layout.fillHeight: true

            DropArea {
                id: paneDropArea
                anchors.fill: parent
                enabled: !paneRoot.isArchiveView

                onEntered: function(drag) {
                    if (paneRoot.isArchiveView) {
                        drag.accepted = false
                        return
                    }
                    if (drag.hasUrls && drag.urls.length > 0) {
                        drag.accepted = true
                        return
                    }
                    var src = drag.source ? (drag.source.sourcePath || "") : ""
                    var srcPane = drag.source ? drag.source.sourcePane : -1
                    var cp = drag.source ? Boolean(drag.source.copyMode) : false
                    if (src && srcPane !== paneRoot.paneIndex && files.canDrop(src, paneRoot.paneCwd, cp)) {
                        drag.accepted = true
                    } else {
                        drag.accepted = false
                    }
                }

                onDropped: function(drop) {
                    if (paneRoot.isArchiveView)
                        return
                    if (drop.hasUrls && drop.urls.length > 0) {
                        drop.accept()
                        files.handleExternalDrop(drop.urls, paneRoot.paneCwd, false)
                        return
                    }
                    var src = drop.source ? (drop.source.sourcePath || "") : ""
                    var srcPane = drop.source ? drop.source.sourcePane : -1
                    var cp = drop.source ? Boolean(drop.source.copyMode) : false
                    if (src && srcPane !== paneRoot.paneIndex && files.canDrop(src, paneRoot.paneCwd, cp)) {
                        drop.accept()
                        files.handleDrop(src, paneRoot.paneCwd, cp)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onPressed: function(mouse) {
                    files.setActivePane(paneRoot.paneIndex)
                    mouse.accepted = false
                }
            }

            ListView {
                id: fileList
                anchors.fill: parent
                anchors.topMargin: 8
                anchors.bottomMargin: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: paneRoot.rowsModel

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 5
                    anchors.rightMargin: 2
                    contentItem: Rectangle {
                        radius: 2
                        color: files.scrollbarThumb
                    }
                    background: Item {}
                }

                delegate: Item {
                    id: rowItem
                    width: fileList.width
                    height: 30
                    opacity: paneRoot.activeDragPath === modelData.path ? 0.45 : 1.0

                    required property var modelData
                    readonly property bool isSelected: modelData.path === paneRoot.selectedPath
                    readonly property string gitBadge: modelData.gitStatus || ""
                    readonly property string thumbSrc: Boolean(modelData.is_thumb_image)
                                                       ? files.thumbnailUrl(modelData.path, files.thumbVersion)
                                                       : ""
                    readonly property bool isFolderDropHover: folderDropArea.containsDrag

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 10
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: 6
                        color: {
                            if (rowItem.isFolderDropHover)
                                return files.dropTargetBg
                            if (rowItem.isSelected && paneRoot.isActive)
                                return files.bgSelected
                            if (rowItem.isSelected)
                                return files.bgSelectedInactive
                            if (rowMa.containsMouse)
                                return files.bgSurfaceHover
                            return "transparent"
                        }
                        border.width: rowItem.isFolderDropHover ? 1 : 0
                        border.color: files.sageAccent
                    }

                    // Restrained 2px champagne gold left accent bar on selected row
                    Rectangle {
                        visible: rowItem.isSelected && paneRoot.isActive && !rowItem.isFolderDropHover
                        x: 6
                        width: 2
                        height: 16
                        radius: 1
                        anchors.verticalCenter: parent.verticalCenter
                        color: files.gold
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 18
                        spacing: 12

                        // Icon/Thumbnail + Name + Minimalist 6px Git status dot (+ relative path hint)
                        Item {
                            id: nameColHost
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            RowLayout {
                                anchors.fill: parent
                                spacing: 8

                                // 18x18 slot: crisp async thumbnail for images, Lucide SVG icon otherwise
                                Item {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    Layout.alignment: Qt.AlignVCenter

                                    Rectangle {
                                        visible: rowItem.thumbSrc !== ""
                                        anchors.fill: parent
                                        radius: 3
                                        color: files.bgSurface
                                        border.width: 1
                                        border.color: files.border
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 1
                                            source: rowItem.thumbSrc
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: true
                                            smooth: true
                                            sourceSize.width: 36
                                            sourceSize.height: 36
                                        }
                                    }

                                    Image {
                                        visible: rowItem.thumbSrc === ""
                                        anchors.centerIn: parent
                                        width: 15
                                        height: 15
                                        sourceSize.width: 15
                                        sourceSize.height: 15
                                        source: files.iconUrl(modelData.icon_name, files.themeKey)
                                    }
                                }

                                Text {
                                    Layout.fillWidth: false
                                    Layout.maximumWidth: Math.max(
                                        40,
                                        nameColHost.width
                                        - 26
                                        - (rowItem.gitBadge !== "" ? 14 : 0)
                                        - (modelData.rel_hint !== "" ? 92 : 0)
                                    )
                                    text: modelData.name
                                    color: rowItem.isSelected && paneRoot.isActive
                                           ? files.textPrimary
                                           : (modelData.is_dir ? files.textPrimary : files.textBody)
                                    font.family: files.uiFont
                                    font.pixelSize: 12
                                    font.weight: rowItem.isSelected && paneRoot.isActive ? Font.Medium : Font.Normal
                                    elide: Text.ElideRight
                                }

                                // Minimalist 6px Git status dot right beside filename
                                Rectangle {
                                    visible: rowItem.gitBadge !== ""
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 3
                                    color: {
                                        if (rowItem.gitBadge === "M")
                                            return files.gitModified
                                        if (rowItem.gitBadge === "A" || rowItem.gitBadge === "?")
                                            return files.gitAdded
                                        if (rowItem.gitBadge === "D")
                                            return files.statusDanger
                                        return "transparent"
                                    }
                                }

                                Text {
                                    visible: modelData.rel_hint !== ""
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 36
                                    text: modelData.rel_hint
                                    color: files.textMuted
                                    font.family: files.monoFont
                                    font.pixelSize: 10
                                    elide: Text.ElideMiddle
                                }

                                Item {
                                    visible: modelData.rel_hint === ""
                                    Layout.fillWidth: true
                                }
                            }
                        }

                        // Kind column
                        Text {
                            Layout.preferredWidth: paneRoot.colKindWidth
                            text: modelData.kind
                            color: rowItem.isSelected && paneRoot.isActive ? files.textSelectedMeta : files.textSecondary
                            font.family: files.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }

                        // Size column
                        Text {
                            Layout.preferredWidth: paneRoot.colSizeWidth
                            text: modelData.size_display
                            color: rowItem.isSelected && paneRoot.isActive ? files.textSelectedMeta : files.textSecondary
                            font.family: files.monoFont
                            font.pixelSize: 11
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }

                        // Modified column
                        Text {
                            visible: paneRoot.showModifiedCol
                            Layout.preferredWidth: paneRoot.colModWidth
                            text: modelData.mtime_display
                            color: rowItem.isSelected && paneRoot.isActive ? files.textSelectedMeta : files.textMuted
                            font.family: files.uiFont
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }

                    // Folder row DropArea (takes priority over pane-level DropArea)
                    DropArea {
                        id: folderDropArea
                        anchors.fill: parent
                        enabled: Boolean(modelData.is_dir) && !Boolean(modelData.is_virtual)

                        onEntered: function(drag) {
                            if (drag.hasUrls && drag.urls.length > 0) {
                                drag.accepted = true
                                paneRoot.hoveredDropFolder = modelData.path
                                return
                            }
                            var src = drag.source ? (drag.source.sourcePath || "") : ""
                            var cp = drag.source ? Boolean(drag.source.copyMode) : false
                            if (src && files.canDrop(src, modelData.path, cp)) {
                                drag.accepted = true
                                paneRoot.hoveredDropFolder = modelData.path
                            } else {
                                drag.accepted = false
                            }
                        }

                        onExited: {
                            if (paneRoot.hoveredDropFolder === modelData.path)
                                paneRoot.hoveredDropFolder = ""
                        }

                        onDropped: function(drop) {
                            if (paneRoot.hoveredDropFolder === modelData.path)
                                paneRoot.hoveredDropFolder = ""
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
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        preventStealing: dragging
                        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                        property real pressX: 0
                        property real pressY: 0
                        property bool leftDown: false
                        property bool dragging: false

                        onPressed: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                files.selectRow(paneRoot.paneIndex, modelData.path)
                                var ptMenu = rowMa.mapToItem(paneRoot, mouse.x, mouse.y)
                                paneRoot.openContextMenu(modelData, ptMenu.x, ptMenu.y)
                                return
                            }
                            if (mouse.button === Qt.LeftButton) {
                                pressX = mouse.x
                                pressY = mouse.y
                                leftDown = true
                                dragging = false
                            }
                        }

                        onPositionChanged: function(mouse) {
                            if (!leftDown || Boolean(modelData.is_virtual))
                                return
                            var copyMode = (mouse.modifiers & Qt.ControlModifier) !== 0
                            if (!dragging) {
                                var dx = mouse.x - pressX
                                var dy = mouse.y - pressY
                                if ((dx * dx + dy * dy) >= 36) {
                                    dragging = true
                                    files.selectRow(paneRoot.paneIndex, modelData.path)
                                    var pt = rowMa.mapToItem(null, mouse.x, mouse.y)
                                    paneRoot.dragStarted(paneRoot.paneIndex, modelData, pt.x, pt.y, copyMode)
                                }
                            } else {
                                var pt2 = rowMa.mapToItem(null, mouse.x, mouse.y)
                                paneRoot.dragMoved(pt2.x, pt2.y, copyMode)
                            }
                        }

                        onReleased: function(mouse) {
                            if (dragging) {
                                dragging = false
                                leftDown = false
                                paneRoot.dragFinished()
                                return
                            }
                            leftDown = false
                        }

                        onCanceled: {
                            if (dragging) {
                                dragging = false
                                paneRoot.dragFinished()
                            }
                            leftDown = false
                        }

                        onClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                files.selectRow(paneRoot.paneIndex, modelData.path)
                            }
                        }

                        onDoubleClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                files.activateRow(paneRoot.paneIndex, modelData.path)
                            }
                        }
                    }
                }
            }

            // Subtle sage drop-target border overlay when dragging onto opposite split pane
            Rectangle {
                visible: paneDropArea.containsDrag && paneRoot.hoveredDropFolder === ""
                anchors.fill: parent
                anchors.margins: 4
                radius: 6
                color: "transparent"
                border.width: 1
                border.color: files.sageAccent
                z: 20
            }

            // Empty directory / archive / zero search matches state
            Column {
                visible: !paneRoot.rowsModel || paneRoot.rowsModel.length === 0
                anchors.centerIn: parent
                spacing: 8

                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 24
                    height: 24
                    sourceSize.width: 24
                    sourceSize.height: 24
                    opacity: 0.45
                    source: files.iconUrl(
                        paneRoot.isArchiveView ? "file-archive" : (paneRoot.searchActive ? "search" : "folder"),
                        files.themeKey
                    )
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: files.tr(
                        paneRoot.isArchiveView ? "empty_archive" : (paneRoot.searchActive ? "no_matches" : "empty_folder"),
                        files.langKey
                    )
                    color: files.textMuted
                    font.family: files.uiFont
                    font.pixelSize: 12
                }
            }
        }
    }

    // Minimalist Arke-styled Right-Click Context Menu
    Popup {
        id: rowContextMenu
        parent: paneRoot
        padding: 5
        width: 196
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        property var targetRow: null
        readonly property bool isDir: targetRow ? Boolean(targetRow.is_dir) : false
        readonly property bool isArchive: targetRow ? Boolean(targetRow.is_archive) : false
        readonly property string targetPath: targetRow ? (targetRow.path || "") : ""

        background: Rectangle {
            radius: 8
            color: files.bgSurface
            border.width: 1
            border.color: files.borderHover
        }

        contentItem: Column {
            spacing: 2

            // Open / Browse Archive
            Item {
                width: rowContextMenu.availableWidth
                height: 26

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxOpenMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr(rowContextMenu.isArchive ? "browse_archive" : "open_item", files.langKey)
                    color: files.textPrimary
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxOpenMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.activateRow(paneRoot.paneIndex, p)
                    }
                }
            }

            // Open in New Tab (folders)
            Item {
                visible: rowContextMenu.isDir
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxTabMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("open_new_tab", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxTabMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.addTab(p)
                    }
                }
            }

            // Pin / Unpin Favorite (folders)
            Item {
                visible: rowContextMenu.isDir
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0
                readonly property bool isFav: rowContextMenu.isDir && files.favoriteFolders.length >= 0 && files.isFavorite(rowContextMenu.targetPath)

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxFavMa.containsMouse ? files.goldTintBg : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr(parent.isFav ? "favorite_remove" : "favorite_add", files.langKey)
                    color: parent.isFav ? files.goldText : files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxFavMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.toggleFavorite(p)
                    }
                }
            }

            // Quick Look (non-dir)
            Item {
                visible: !rowContextMenu.isDir
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxQlMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10

                    Text {
                        Layout.fillWidth: true
                        text: files.tr("quick_look", files.langKey)
                        color: files.textBody
                        font.family: files.uiFont
                        font.pixelSize: 12
                    }

                    Text {
                        text: "Space"
                        color: files.textMuted
                        font.family: files.monoFont
                        font.pixelSize: 10
                    }
                }

                MouseArea {
                    id: ctxQlMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        rowContextMenu.close()
                        files.openQuickLook()
                    }
                }
            }

            // Archive Extract Actions
            Rectangle {
                visible: rowContextMenu.isArchive
                width: rowContextMenu.availableWidth
                height: visible ? 1 : 0
                color: files.subDivider
            }

            Item {
                visible: rowContextMenu.isArchive
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxExtHereMa.containsMouse ? files.goldTintBg : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("extract_here", files.langKey)
                    color: files.goldText
                    font.family: files.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: ctxExtHereMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.extractArchive(p, false)
                    }
                }
            }

            Item {
                visible: rowContextMenu.isArchive
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxExtDirMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("extract_to_folder", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxExtDirMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.extractArchive(p, true)
                    }
                }
            }

            // Divider before Compress / Copy
            Rectangle {
                width: rowContextMenu.availableWidth
                height: 1
                color: files.subDivider
            }

            // Reflink Copy (files)
            Item {
                visible: !rowContextMenu.isDir
                width: rowContextMenu.availableWidth
                height: visible ? 26 : 0

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxReflinkMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("reflink_copy", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxReflinkMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        rowContextMenu.close()
                        files.smartCopySelected()
                    }
                }
            }

            // Compress to .zip
            Item {
                width: rowContextMenu.availableWidth
                height: 26

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxZipMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("compress_zip", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxZipMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.compressPath(p, "zip")
                    }
                }
            }

            // Compress to .tar.zst
            Item {
                width: rowContextMenu.availableWidth
                height: 26

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxZstMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("compress_tar_zst", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxZstMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.compressPath(p, "tar.zst")
                    }
                }
            }

            // Copy Path
            Item {
                width: rowContextMenu.availableWidth
                height: 26

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxPathMa.containsMouse ? files.bgSurfaceHover : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("copy_path", files.langKey)
                    color: files.textBody
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxPathMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        rowContextMenu.close()
                        files.copySelectedPath()
                    }
                }
            }

            // Divider before Trash
            Rectangle {
                width: rowContextMenu.availableWidth
                height: 1
                color: files.subDivider
            }

            // Move to Trash
            Item {
                width: rowContextMenu.availableWidth
                height: 26

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: ctxTrashMa.containsMouse ? files.statusDangerBg : "transparent"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: files.tr("move_to_trash", files.langKey)
                    color: files.statusDanger
                    font.family: files.uiFont
                    font.pixelSize: 12
                }

                MouseArea {
                    id: ctxTrashMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = rowContextMenu.targetPath
                        rowContextMenu.close()
                        files.moveToTrash(p)
                    }
                }
            }
        }
    }
}
