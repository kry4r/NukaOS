import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: card
    width: 780
    height: 520
    radius: 16
    color: ql.pal.glassBg
    border.width: 1
    border.color: ql.pal.specularBorder
    clip: true

    signal dragRequested()

    // Subtle top specular inner edge highlight
    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.right: parent.right
        anchors.rightMargin: 18
        height: 1
        color: ql.pal.innerGlint
        z: 10
    }

    // ── Main Content Layout (inset 1px inside specular border) ───────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 1
        spacing: 0

        // ── Slim 44px Header (rounded top corners matching 16px frame) ────────
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 44

            // Top-rounded subtle frosted header background
            Rectangle {
                anchors.fill: parent
                radius: 15
                color: ql.pal.headerBg

                // Square off bottom half so header joins body cleanly at divider
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 16
                    color: ql.pal.headerBg
                }
            }

            // Drag handle behind header buttons
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                onPressed: card.dragRequested()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 9

                // Clean file type badge
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 7
                    color: ql.pal.chipBg
                    border.width: 1
                    border.color: ql.pal.chipBorder

                    Image {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        sourceSize.width: 15
                        sourceSize.height: 15
                        source: ql.iconUrl(ql.fileIcon, ql.themeKey)
                    }
                }

                // Bold filename
                Text {
                    Layout.maximumWidth: 260
                    text: ql.fileName
                    color: ql.pal.textPrimary
                    font.family: ql.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                }

                // Compact metadata chip
                Rectangle {
                    visible: ql.metaChip !== ""
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: Math.min(180, metaChipText.implicitWidth + 14)
                    radius: 6
                    color: ql.pal.chipBg
                    border.width: 1
                    border.color: ql.pal.chipBorder

                    Text {
                        id: metaChipText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 10)
                        text: ql.metaChip
                        color: ql.pal.textSecondary
                        font.family: ql.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Open button
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: openLabel.implicitWidth + 20
                    radius: 7
                    color: openMa.containsMouse ? ql.pal.surfaceHover : ql.pal.surface
                    border.width: 1
                    border.color: ql.pal.surfaceBorder

                    Text {
                        id: openLabel
                        anchors.centerIn: parent
                        text: ql.tr("open", ql.langKey)
                        color: ql.pal.textPrimary
                        font.family: ql.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: openMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ql.openExternal()
                    }
                }

                // Copy Path button (with brief Copied feedback)
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: copyRow.implicitWidth + 18
                    radius: 7
                    color: ql.pathCopied
                           ? ql.pal.statusOkBg
                           : (copyMa.containsMouse ? ql.pal.surfaceHover : ql.pal.surface)
                    border.width: 1
                    border.color: ql.pathCopied ? ql.pal.statusOkBorder : ql.pal.surfaceBorder

                    Row {
                        id: copyRow
                        anchors.centerIn: parent
                        spacing: 5

                        Image {
                            visible: ql.pathCopied
                            width: 12
                            height: 12
                            sourceSize.width: 12
                            sourceSize.height: 12
                            anchors.verticalCenter: parent.verticalCenter
                            source: ql.iconUrl("check", ql.themeKey)
                        }

                        Text {
                            text: ql.pathCopied
                                  ? ql.tr("copied", ql.langKey)
                                  : ql.tr("copy_path", ql.langKey)
                            color: ql.pathCopied ? ql.pal.statusOk : ql.pal.textPrimary
                            font.family: ql.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: copyMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ql.copyPath()
                    }
                }

                // Champagne-gold Ask AI button
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: aiRow.implicitWidth + 20
                    radius: 7
                    border.width: 1
                    border.color: ql.pal.goldBtnBorder

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: aiMa.containsMouse ? ql.pal.goldBtnHoverStart : ql.pal.goldBtnStart
                        }
                        GradientStop {
                            position: 1.0
                            color: aiMa.containsMouse ? ql.pal.goldBtnHoverEnd : ql.pal.goldBtnEnd
                        }
                    }

                    Row {
                        id: aiRow
                        anchors.centerIn: parent
                        spacing: 5

                        Image {
                            width: 13
                            height: 13
                            sourceSize.width: 13
                            sourceSize.height: 13
                            anchors.verticalCenter: parent.verticalCenter
                            source: ql.iconUrl("sparkle", ql.themeKey)
                        }

                        Text {
                            text: ql.tr("ask_ai", ql.langKey)
                            color: ql.pal.goldBtnFg
                            font.family: ql.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: aiMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ql.askAi()
                    }
                }

                // Close button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: closeMa.containsMouse ? ql.pal.surfaceHover : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        sourceSize.width: 13
                        sourceSize.height: 13
                        opacity: closeMa.containsMouse ? 1.0 : 0.78
                        source: ql.iconUrl("close", ql.themeKey)
                    }

                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ql.closeWindow()
                    }
                }
            }

            // Crisp 1px header divider
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: ql.pal.divider
            }
        }

        // ── Main Preview Body ─────────────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // 1. MARKDOWN PREVIEW ENGINE
            Flickable {
                id: mdFlick
                visible: ql.previewMode === "markdown"
                anchors.fill: parent
                anchors.bottomMargin: 12
                clip: true
                contentWidth: width
                contentHeight: mdColumn.implicitHeight + 44
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 10
                    rightPadding: 4
                    topPadding: 8
                    bottomPadding: 8
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: ql.pal.scrollbarThumb
                    }
                    background: Item {}
                }

                Column {
                    id: mdColumn
                    x: 28
                    y: 22
                    width: Math.max(100, mdFlick.width - 56)
                    spacing: 12

                    Repeater {
                        model: ql.markdownBlocks

                        Item {
                            id: blockHolder
                            required property var modelData
                            width: mdColumn.width
                            implicitHeight: blockLoader.item ? blockLoader.item.implicitHeight : 0
                            height: implicitHeight

                            Loader {
                                id: blockLoader
                                width: blockHolder.width
                                property var blockData: blockHolder.modelData
                                sourceComponent: {
                                    var t = blockHolder.modelData.type || ""
                                    if (t === "heading")
                                        return mdHeadingComp
                                    if (t === "callout")
                                        return mdCalloutComp
                                    if (t === "code")
                                        return mdCodeComp
                                    if (t === "list")
                                        return mdListComp
                                    if (t === "table")
                                        return mdTableComp
                                    if (t === "hr")
                                        return mdHrComp
                                    return mdParaComp
                                }
                            }
                        }
                    }
                }
            }

            // 2. CODE / CONFIG / TEXT PREVIEW ENGINE
            Rectangle {
                visible: ql.previewMode === "code"
                anchors.fill: parent
                anchors.margins: 14
                radius: 10
                color: ql.pal.codeBg
                border.width: 1
                border.color: ql.pal.codeBorder
                clip: true

                ListView {
                    id: codeView
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: ql.codeLines

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 6
                        contentItem: Rectangle {
                            radius: 3
                            color: ql.pal.scrollbarThumb
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        required property var modelData
                        width: codeView.width
                        height: 18
                        clip: true

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 14

                            Text {
                                width: 34
                                text: modelData.num
                                color: ql.pal.textMuted
                                opacity: 0.72
                                font.family: ql.monoFont
                                font.pixelSize: 12
                                horizontalAlignment: Text.AlignRight
                            }

                            Text {
                                text: modelData.html
                                textFormat: Text.RichText
                                color: ql.pal.textBody
                                font.family: ql.monoFont
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            // 3. IMAGE PREVIEW ENGINE
            Item {
                visible: ql.previewMode === "image"
                anchors.fill: parent

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 14
                    radius: 10
                    color: ql.pal.codeBg
                    border.width: 1
                    border.color: ql.pal.codeBorder
                    clip: true

                    Flickable {
                        id: imgFlick
                        anchors.fill: parent
                        anchors.margins: 8
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: ql.zoomActual && ql.imageWidth > 0
                                      ? Math.max(width, ql.imageWidth)
                                      : width
                        contentHeight: ql.zoomActual && ql.imageHeight > 0
                                       ? Math.max(height, ql.imageHeight)
                                       : height

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: 6
                            contentItem: Rectangle {
                                radius: 3
                                color: ql.pal.scrollbarThumb
                            }
                            background: Item {}
                        }
                        ScrollBar.horizontal: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            height: 6
                            contentItem: Rectangle {
                                radius: 3
                                color: ql.pal.scrollbarThumb
                            }
                            background: Item {}
                        }

                        Image {
                            anchors.centerIn: ql.zoomActual ? undefined : parent
                            x: ql.zoomActual ? Math.max(0, (imgFlick.contentWidth - width) / 2) : 0
                            y: ql.zoomActual ? Math.max(0, (imgFlick.contentHeight - height) / 2) : 0
                            width: ql.zoomActual && ql.imageWidth > 0 ? ql.imageWidth : imgFlick.width
                            height: ql.zoomActual && ql.imageHeight > 0 ? ql.imageHeight : imgFlick.height
                            source: ql.imageUrl
                            fillMode: ql.zoomActual ? Image.Pad : Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }
                    }

                    // Bottom-right floating dimensions + Fit/100% toggle pill
                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 12
                        height: 30
                        width: imgPillRow.implicitWidth + 18
                        radius: 8
                        color: ql.pal.floatingPillBg
                        border.width: 1
                        border.color: ql.pal.specularBorder

                        Row {
                            id: imgPillRow
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                visible: ql.imageWidth > 0 && ql.imageHeight > 0
                                text: ql.imageWidth + " × " + ql.imageHeight
                                color: ql.pal.textSecondary
                                font.family: ql.monoFont
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Rectangle {
                                visible: ql.imageWidth > 0 && ql.imageHeight > 0
                                width: 1
                                height: 14
                                color: ql.pal.divider
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Item {
                                width: zoomRow.implicitWidth + 8
                                height: 22
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: zoomMa.containsMouse ? ql.pal.surfaceHover : "transparent"
                                }

                                Row {
                                    id: zoomRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Image {
                                        width: 12
                                        height: 12
                                        sourceSize.width: 12
                                        sourceSize.height: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: ql.iconUrl("zoom", ql.themeKey)
                                    }

                                    Text {
                                        text: ql.zoomActual
                                              ? ql.tr("fit", ql.langKey)
                                              : ql.tr("actual_size", ql.langKey)
                                        color: ql.pal.textPrimary
                                        font.family: ql.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: zoomMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ql.toggleZoom()
                                }
                            }
                        }
                    }
                }
            }

            // 4. PDF PREVIEW ENGINE
            Item {
                visible: ql.previewMode === "pdf"
                anchors.fill: parent

                // Rendered PDF Page
                Rectangle {
                    visible: ql.pdfAvailable
                    anchors.fill: parent
                    anchors.margins: 14
                    radius: 10
                    color: ql.pal.codeBg
                    border.width: 1
                    border.color: ql.pal.codeBorder
                    clip: true

                    Image {
                        anchors.fill: parent
                        anchors.margins: 12
                        anchors.bottomMargin: 46
                        source: ql.pdfPageUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }

                    // Bottom-center pagination pill
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        height: 30
                        width: pdfNavRow.implicitWidth + 14
                        radius: 8
                        color: ql.pal.floatingPillBg
                        border.width: 1
                        border.color: ql.pal.specularBorder

                        Row {
                            id: pdfNavRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                width: 22
                                height: 22
                                radius: 5
                                color: prevPdfMa.containsMouse && ql.pdfPage > 1 ? ql.pal.surfaceHover : "transparent"

                                Image {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    sourceSize.width: 12
                                    sourceSize.height: 12
                                    opacity: ql.pdfPage > 1 ? 0.95 : 0.3
                                    source: ql.iconUrl("chevron-left", ql.themeKey)
                                }

                                MouseArea {
                                    id: prevPdfMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: ql.pdfPage > 1
                                    cursorShape: ql.pdfPage > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: ql.pdfPrevPage()
                                }
                            }

                            Text {
                                text: ql.isZh
                                      ? (ql.tr("page", ql.langKey) + " " + ql.pdfPage + " / " + ql.pdfPageCount + " " + ql.tr("pages", ql.langKey))
                                      : (ql.tr("page", ql.langKey) + " " + ql.pdfPage + " / " + ql.pdfPageCount)
                                color: ql.pal.textPrimary
                                font.family: ql.monoFont
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Rectangle {
                                width: 22
                                height: 22
                                radius: 5
                                color: nextPdfMa.containsMouse && ql.pdfPage < ql.pdfPageCount ? ql.pal.surfaceHover : "transparent"

                                Image {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    sourceSize.width: 12
                                    sourceSize.height: 12
                                    opacity: ql.pdfPage < ql.pdfPageCount ? 0.95 : 0.3
                                    source: ql.iconUrl("chevron-right", ql.themeKey)
                                }

                                MouseArea {
                                    id: nextPdfMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: ql.pdfPage < ql.pdfPageCount
                                    cursorShape: ql.pdfPage < ql.pdfPageCount ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: ql.pdfNextPage()
                                }
                            }
                        }
                    }
                }

                // Fallback PDF info card when pdftoppm is absent
                Rectangle {
                    visible: !ql.pdfAvailable
                    anchors.centerIn: parent
                    width: 420
                    height: pdfFallbackCol.implicitHeight + 40
                    radius: 14
                    color: ql.pal.codeBg
                    border.width: 1
                    border.color: ql.pal.codeBorder

                    ColumnLayout {
                        id: pdfFallbackCol
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 44
                                Layout.preferredHeight: 44
                                radius: 10
                                color: ql.pal.goldTintBg
                                border.width: 1
                                border.color: ql.pal.goldTintBorder

                                Image {
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    sourceSize.width: 22
                                    sourceSize.height: 22
                                    source: ql.iconUrl("file-pdf", ql.themeKey)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: ql.fileName
                                color: ql.pal.textPrimary
                                font.family: ql.uiFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: ql.pal.divider
                        }

                        Repeater {
                            model: ql.infoRows

                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true

                                Text {
                                    text: modelData.label
                                    color: ql.pal.textSecondary
                                    font.family: ql.uiFont
                                    font.pixelSize: 12
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: modelData.value
                                    color: ql.pal.textPrimary
                                    font.family: ql.monoFont
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }
                }
            }

            // 5. AUDIO / VIDEO MEDIA PREVIEW CARD
            Item {
                visible: ql.previewMode === "media"
                anchors.fill: parent

                Rectangle {
                    anchors.centerIn: parent
                    width: 440
                    height: mediaCol.implicitHeight + 44
                    radius: 14
                    color: ql.pal.codeBg
                    border.width: 1
                    border.color: ql.pal.codeBorder

                    ColumnLayout {
                        id: mediaCol
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            Rectangle {
                                Layout.preferredWidth: 48
                                Layout.preferredHeight: 48
                                radius: 12
                                color: ql.pal.goldTintBg
                                border.width: 1
                                border.color: ql.pal.goldTintBorder

                                Image {
                                    anchors.centerIn: parent
                                    width: 24
                                    height: 24
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    source: ql.iconUrl(ql.fileIcon, ql.themeKey)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: ql.fileName
                                    color: ql.pal.textPrimary
                                    font.family: ql.uiFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideMiddle
                                }

                                Text {
                                    text: ql.metaChip
                                    color: ql.pal.goldText
                                    font.family: ql.monoFont
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: ql.pal.divider
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: ql.mediaRows

                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true

                                    Text {
                                        text: modelData.label
                                        color: ql.pal.textSecondary
                                        font.family: ql.uiFont
                                        font.pixelSize: 12
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: modelData.value
                                        color: ql.pal.textPrimary
                                        font.family: ql.monoFont
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            Layout.topMargin: 4
                            radius: 8
                            border.width: 1
                            border.color: ql.pal.goldBtnBorder

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0.0
                                    color: playMa.containsMouse ? ql.pal.goldBtnHoverStart : ql.pal.goldBtnStart
                                }
                                GradientStop {
                                    position: 1.0
                                    color: playMa.containsMouse ? ql.pal.goldBtnHoverEnd : ql.pal.goldBtnEnd
                                }
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 7

                                Image {
                                    width: 13
                                    height: 13
                                    sourceSize.width: 13
                                    sourceSize.height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: ql.iconUrl("play", ql.themeKey)
                                }

                                Text {
                                    text: ql.tr("play_default", ql.langKey)
                                    color: ql.pal.goldBtnFg
                                    font.family: ql.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: playMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ql.openExternal()
                            }
                        }
                    }
                }
            }

            // 6. FOLDER PREVIEW
            Rectangle {
                visible: ql.previewMode === "folder"
                anchors.fill: parent
                anchors.margins: 14
                radius: 10
                color: ql.pal.codeBg
                border.width: 1
                border.color: ql.pal.codeBorder
                clip: true

                ListView {
                    id: folderView
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: ql.folderRows

                    delegate: Rectangle {
                        required property var modelData
                        width: folderView.width
                        height: 30
                        radius: 6
                        color: "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10

                            Image {
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                sourceSize.width: 15
                                sourceSize.height: 15
                                source: ql.iconUrl(modelData.isDir ? "folder" : "file", ql.themeKey)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: ql.pal.textPrimary
                                font.family: ql.uiFont
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            Text {
                                text: modelData.size
                                color: ql.pal.textMuted
                                font.family: ql.monoFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            // 7. GENERIC FILE / BINARY INFO CARD
            Item {
                visible: ql.previewMode === "info"
                anchors.fill: parent

                Rectangle {
                    anchors.centerIn: parent
                    width: 420
                    height: infoCol.implicitHeight + 40
                    radius: 14
                    color: ql.pal.codeBg
                    border.width: 1
                    border.color: ql.pal.codeBorder

                    ColumnLayout {
                        id: infoCol
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 42
                                Layout.preferredHeight: 42
                                radius: 10
                                color: ql.pal.chipBg
                                border.width: 1
                                border.color: ql.pal.chipBorder

                                Image {
                                    anchors.centerIn: parent
                                    width: 20
                                    height: 20
                                    sourceSize.width: 20
                                    sourceSize.height: 20
                                    source: ql.iconUrl(ql.fileIcon, ql.themeKey)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: ql.fileName
                                color: ql.pal.textPrimary
                                font.family: ql.uiFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: ql.pal.divider
                        }

                        Repeater {
                            model: ql.infoRows

                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 12

                                Text {
                                    text: modelData.label
                                    color: ql.pal.textSecondary
                                    font.family: ql.uiFont
                                    font.pixelSize: 12
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.value
                                    color: ql.pal.textPrimary
                                    font.family: ql.monoFont
                                    font.pixelSize: 12
                                    horizontalAlignment: Text.AlignRight
                                    elide: Text.ElideMiddle
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Markdown Block Components ─────────────────────────────────────────────

    Component {
        id: mdHeadingComp

        Column {
            property var b: parent ? parent.blockData : ({})
            property int lvl: b.level || 1
            spacing: lvl === 2 ? 7 : 0
            topPadding: lvl === 1 ? 0 : (lvl === 2 ? 8 : 4)

            Text {
                width: parent.width
                text: parent.b.html || ""
                textFormat: Text.RichText
                wrapMode: Text.Wrap
                color: parent.lvl === 4 ? ql.pal.goldText : ql.pal.textPrimary
                font.family: ql.uiFont
                font.pixelSize: parent.lvl === 1 ? 20 : (parent.lvl === 2 ? 15 : (parent.lvl === 3 ? 14 : 13))
                font.weight: parent.lvl === 1 ? Font.Bold : Font.DemiBold
                lineHeight: 1.32
            }

            Rectangle {
                visible: parent.lvl === 2
                width: parent.width
                height: 1
                color: ql.pal.divider
            }
        }
    }

    Component {
        id: mdParaComp

        Text {
            property var b: parent ? parent.blockData : ({})
            text: b.html || ""
            textFormat: Text.RichText
            wrapMode: Text.Wrap
            color: ql.pal.textBody
            font.family: ql.uiFont
            font.pixelSize: 13
            lineHeight: 1.55
        }
    }

    Component {
        id: mdCalloutComp

        Rectangle {
            property var b: parent ? parent.blockData : ({})
            implicitHeight: calloutCol.implicitHeight + 20
            radius: 8
            color: ql.pal.calloutBg

            // Crisp 3px champagne-gold left bar
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: 6
                anchors.bottomMargin: 6
                anchors.leftMargin: 2
                width: 3
                radius: 1.5
                color: ql.pal.gold
            }

            Column {
                id: calloutCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                anchors.topMargin: 10
                spacing: 5

                Repeater {
                    model: parent.parent.b.lines || []

                    Text {
                        required property var modelData
                        width: calloutCol.width
                        text: modelData
                        textFormat: Text.RichText
                        wrapMode: Text.Wrap
                        color: ql.pal.textBody
                        font.family: ql.uiFont
                        font.pixelSize: 13
                        lineHeight: 1.48
                    }
                }
            }
        }
    }

    Component {
        id: mdCodeComp

        Rectangle {
            property var b: parent ? parent.blockData : ({})
            implicitHeight: codeCardCol.implicitHeight
            radius: 10
            color: ql.pal.codeBg
            border.width: 1
            border.color: ql.pal.codeBorder
            clip: true

            Column {
                id: codeCardCol
                width: parent.width
                spacing: 0

                // Subtle header strip showing language label
                Rectangle {
                    width: parent.width
                    height: 30
                    color: ql.pal.codeHeaderBg

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        text: codeCardCol.parent.b.lang || "Code"
                        color: ql.pal.textSecondary
                        font.family: ql.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: ql.pal.codeBorder
                    }
                }

                // Code lines
                Column {
                    width: parent.width
                    padding: 12
                    spacing: 2

                    Repeater {
                        model: codeCardCol.parent.b.lines || []

                        Text {
                            required property var modelData
                            width: Math.max(80, codeCardCol.width - 24)
                            text: modelData.html || ""
                            textFormat: Text.RichText
                            wrapMode: Text.WrapAnywhere
                            color: ql.pal.textBody
                            font.family: ql.monoFont
                            font.pixelSize: 12
                            lineHeight: 1.45
                        }
                    }
                }
            }
        }
    }

    Component {
        id: mdListComp

        Column {
            property var b: parent ? parent.blockData : ({})
            spacing: 6

            Repeater {
                model: parent.b.items || []

                Row {
                    id: liRow
                    required property var modelData
                    width: parent.width
                    leftPadding: (modelData.indent || 0) * 18
                    spacing: 8

                    Text {
                        width: 18
                        text: liRow.modelData.marker || "•"
                        color: ql.pal.goldText
                        font.family: ql.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignRight
                    }

                    Text {
                        width: Math.max(80, liRow.width - liRow.leftPadding - 26)
                        text: liRow.modelData.html || ""
                        textFormat: Text.RichText
                        wrapMode: Text.Wrap
                        color: ql.pal.textBody
                        font.family: ql.uiFont
                        font.pixelSize: 13
                        lineHeight: 1.5
                    }
                }
            }
        }
    }

    Component {
        id: mdTableComp

        Rectangle {
            property var b: parent ? parent.blockData : ({})
            implicitHeight: tblCol.implicitHeight
            radius: 9
            color: ql.pal.codeBg
            border.width: 1
            border.color: ql.pal.codeBorder
            clip: true

            Column {
                id: tblCol
                width: parent.width
                spacing: 0

                // Header row
                Rectangle {
                    width: parent.width
                    height: hdrRow.implicitHeight + 14
                    color: ql.pal.tableHeaderBg

                    Row {
                        id: hdrRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Repeater {
                            model: tblCol.parent.b.headers || []

                            Text {
                                required property var modelData
                                property int colCount: Math.max(1, (tblCol.parent.b.headers || []).length)
                                width: Math.max(40, (hdrRow.width - (colCount - 1) * 10) / colCount)
                                text: modelData
                                textFormat: Text.RichText
                                wrapMode: Text.Wrap
                                color: ql.pal.textPrimary
                                font.family: ql.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: ql.pal.codeBorder
                    }
                }

                // Data rows
                Repeater {
                    model: tblCol.parent.b.rows || []

                    Rectangle {
                        id: dataRowRect
                        required property var modelData
                        required property int index
                        width: tblCol.width
                        height: dataRow.implicitHeight + 12
                        color: (index % 2 === 1) ? ql.pal.tableRowAltBg : "transparent"

                        Row {
                            id: dataRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Repeater {
                                model: dataRowRect.modelData

                                Text {
                                    required property var modelData
                                    property int colCount: Math.max(1, dataRowRect.modelData.length)
                                    width: Math.max(40, (dataRow.width - (colCount - 1) * 10) / colCount)
                                    text: modelData
                                    textFormat: Text.RichText
                                    wrapMode: Text.Wrap
                                    color: ql.pal.textBody
                                    font.family: ql.uiFont
                                    font.pixelSize: 12
                                    lineHeight: 1.38
                                }
                            }
                        }

                        Rectangle {
                            visible: dataRowRect.index > 0
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: ql.pal.divider
                            opacity: 0.6
                        }
                    }
                }
            }
        }
    }

    Component {
        id: mdHrComp

        Item {
            implicitHeight: 8

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: ql.pal.divider
            }
        }
    }
}
