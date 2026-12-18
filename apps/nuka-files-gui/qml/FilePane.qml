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
    property var rowsModel: []
    property string selectedPath: ""
    property string sortKey: "name"
    property bool sortAsc: true
    property int itemCount: 0
    property bool searchActive: false
    property string searchQuery: ""
    property string searchEngine: "nuka-indexd"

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

        // Active search filter banner
        Rectangle {
            visible: paneRoot.searchActive && paneRoot.isActive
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

                // Name header (aligned with filename text after icon)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 24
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

        // Scrollable file table rows
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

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

                    required property var modelData
                    readonly property bool isSelected: modelData.path === paneRoot.selectedPath

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 10
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: 6
                        color: {
                            if (rowItem.isSelected && paneRoot.isActive)
                                return files.bgSelected
                            if (rowItem.isSelected)
                                return files.bgSelectedInactive
                            if (rowMa.containsMouse)
                                return files.bgSurfaceHover
                            return "transparent"
                        }
                    }

                    // Restrained 2px champagne gold left accent bar on selected row
                    Rectangle {
                        visible: rowItem.isSelected && paneRoot.isActive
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

                        // Icon + Name (+ relative path hint during search)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 9

                            Image {
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                sourceSize.width: 15
                                sourceSize.height: 15
                                source: files.iconUrl(modelData.icon_name, files.themeKey)
                            }

                            Text {
                                Layout.fillWidth: modelData.rel_hint === ""
                                text: modelData.name
                                color: rowItem.isSelected && paneRoot.isActive
                                       ? files.textPrimary
                                       : (modelData.is_dir ? files.textPrimary : files.textBody)
                                font.family: files.uiFont
                                font.pixelSize: 12
                                font.weight: rowItem.isSelected && paneRoot.isActive ? Font.Medium : Font.Normal
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: modelData.rel_hint !== ""
                                Layout.fillWidth: true
                                text: modelData.rel_hint
                                color: files.textMuted
                                font.family: files.monoFont
                                font.pixelSize: 10
                                elide: Text.ElideMiddle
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

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: files.selectRow(paneRoot.paneIndex, modelData.path)
                        onDoubleClicked: files.activateRow(paneRoot.paneIndex, modelData.path)
                    }
                }
            }

            // Empty directory / zero search matches state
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
                    source: files.iconUrl(paneRoot.searchActive ? "search" : "folder", files.themeKey)
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: files.tr(paneRoot.searchActive ? "no_matches" : "empty_folder", files.langKey)
                    color: files.textMuted
                    font.family: files.uiFont
                    font.pixelSize: 12
                }
            }
        }
    }
}
