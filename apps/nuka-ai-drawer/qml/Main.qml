import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: previewBackdrop ? 740 : 560
    height: previewBackdrop ? 510 : 416
    title: "nuka-ai-drawer"
    color: previewBackdrop ? (aiBridge.isDark ? "#08080C" : "#F5F4F0") : "transparent"
    flags: previewBackdrop ? Qt.Window : (Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint)

    property bool previewBackdrop: false

    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (backendPopup.visible) {
                backendPopup.close()
            } else if (aiBridge.viewMode !== "chat") {
                aiBridge.setViewMode("chat")
            } else {
                Qt.quit()
            }
        }
    }

    // Offscreen verification backdrop
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Image {
            anchors.fill: parent
            source: aiBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
        }

        Rectangle {
            anchors.fill: parent
            color: aiBridge.isDark ? "#4406060A" : "#18F5F4F0"
        }
    }

    // Analytical Rounded-Box SDF Window Shadow (0 blur passes, 0 interior overdraw)
    NukaSdfShadow {
        visible: win.previewBackdrop
        x: panel.x - spread
        y: panel.y - spread + 7
        targetWidth: panel.width
        targetHeight: panel.height
        radius: 12
        spread: 24
        shadowColor: aiBridge.isDark ? "#040408" : "#12121A"
        shadowOpacity: aiBridge.isDark ? 0.44 : 0.14
    }

    // Main Architectural Etched Matte Glass Quick Chat Window (4x/8x/16x pyramid + bottom-up progressive blur)
    Item {
        id: panel
        anchors.centerIn: parent
        width: 560
        height: 416

        NukaGlassSurface {
            anchors.fill: parent
            isDark: aiBridge.isDark
            mip4Url: aiBridge.glassMip4Url
            mip8Url: aiBridge.glassMip8Url
            mip16Url: aiBridge.glassMip16Url
            gaussianUrl: aiBridge.glassGaussianUrl
            stageWidth: win.previewBackdrop ? win.width : 1920
            stageHeight: win.previewBackdrop ? win.height : 1080
            offsetX: win.previewBackdrop ? (win.width - width) * 0.5 : (1920 - width) * 0.5
            offsetY: win.previewBackdrop ? (win.height - height) * 0.5 : (1080 - height) * 0.5
            radius: 12
            weight4: 0.14
            weight8: 0.34
            veilColor: aiBridge.isDark ? "#0D0D13" : "#F7F6F3"
            veilOpacity: aiBridge.isDark ? 0.72 : 0.76
            borderColor: aiBridge.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.12)
            topHairlineColor: aiBridge.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.70)
            progressiveBottom: true
            progressiveHeightRatio: 0.36
            progressiveStrength: 0.22
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ── 1. ULTRA-CLEAN GHOST HEADER (Zero clunky pill border stacks!) ──
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 8

                    // Real Dropdown Switcher: ● <Bot / Agent>  <Tag> ⌄
                    Rectangle {
                        id: backendBtn
                        implicitWidth: backRow.implicitWidth + 14
                        implicitHeight: 28
                        radius: 8
                        color: (backMa.containsMouse || backendPopup.visible) ? aiBridge.bgSurface : "transparent"

                        RowLayout {
                            id: backRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                width: 7
                                height: 7
                                radius: 4
                                color: aiBridge.activeBackendReady ? aiBridge.sageAccent : aiBridge.textMuted
                            }

                            Text {
                                text: aiBridge.activeBackendName
                                color: aiBridge.textPrimary
                                font.family: aiBridge.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }

                            Text {
                                text: aiBridge.activeBackendTag
                                color: aiBridge.textMuted
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Normal
                            }

                            Canvas {
                                id: chevCanvas
                                width: 9
                                height: 6
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = aiBridge.textMuted
                                    ctx.lineWidth = 1.3
                                    ctx.lineCap = "round"
                                    ctx.lineJoin = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(1.5, 1.5)
                                    ctx.lineTo(4.5, 4.5)
                                    ctx.lineTo(7.5, 1.5)
                                    ctx.stroke()
                                }
                                Connections {
                                    target: aiBridge
                                    function onThemeChanged() { chevCanvas.requestPaint() }
                                }
                            }
                        }

                        MouseArea {
                            id: backMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (backendPopup.visible) {
                                    backendPopup.close()
                                } else {
                                    backendPopup.open()
                                }
                            }
                        }

                        Popup {
                            id: backendPopup
                            x: 0
                            y: backendBtn.height + 6
                            width: 288
                            padding: 6
                            modal: false
                            focus: true
                            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                            background: Rectangle {
                                radius: 11
                                color: aiBridge.isDark ? "#181922" : "#FFFFFF"
                                border.width: 1
                                border.color: aiBridge.borderFocus
                            }

                            contentItem: ColumnLayout {
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 8
                                    Layout.topMargin: 2
                                    Layout.bottomMargin: 2
                                    text: aiBridge.isZh ? "Orca Bots 与已配置 Agent" : "Orca Bots & Configured Agents"
                                    color: aiBridge.textMuted
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    visible: aiBridge.backends.length === 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 8
                                    Layout.rightMargin: 8
                                    Layout.topMargin: 4
                                    Layout.bottomMargin: 6
                                    wrapMode: Text.WordWrap
                                    text: !aiBridge.orcaAvailable
                                        ? (aiBridge.isZh ? "尚未安装 Orca，请先安装或配对远端 Orca。" : "Orca is not installed yet.")
                                        : (!aiBridge.orcaRunning
                                            ? (aiBridge.isZh ? "Orca 运行时未启动，启动后将自动列出 Bots。" : "Orca runtime is offline. Start Orca to list Bots.")
                                            : (aiBridge.isZh ? "暂无 Orca Bot，点击下方新建一个。" : "No Orca Bots yet. Create one below."))
                                    color: aiBridge.textMuted
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 11
                                }

                                Repeater {
                                    model: aiBridge.backends
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isSelected: modelData.id === aiBridge.activeBackend
                                        Layout.fillWidth: true
                                        implicitHeight: (modelData.description && modelData.description.length > 0) ? 44 : 34
                                        radius: 8
                                        color: isSelected
                                            ? (aiBridge.isDark ? "#232534" : "#EFECE4")
                                            : (optMa.containsMouse ? aiBridge.bgSurface : "transparent")

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 9
                                            anchors.rightMargin: 9
                                            spacing: 8

                                            Rectangle {
                                                width: 7
                                                height: 7
                                                radius: 3.5
                                                color: (modelData.installed && aiBridge.orcaRunning) ? aiBridge.sageAccent : aiBridge.textMuted
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Text {
                                                        text: String(modelData.name || "")
                                                        color: aiBridge.textPrimary
                                                        font.family: aiBridge.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: isSelected ? Font.DemiBold : Font.Medium
                                                        elide: Text.ElideRight
                                                    }

                                                    Rectangle {
                                                        implicitWidth: tagTxt.implicitWidth + 10
                                                        implicitHeight: 16
                                                        radius: 4
                                                        color: aiBridge.isDark ? "#252736" : "#EAE8E1"

                                                        Text {
                                                            id: tagTxt
                                                            anchors.centerIn: parent
                                                            text: String(modelData.tag || "")
                                                            color: aiBridge.textSecondary
                                                            font.family: aiBridge.monoFont
                                                            font.pixelSize: 9
                                                        }
                                                    }
                                                }

                                                Text {
                                                    visible: Boolean(modelData.description)
                                                    Layout.fillWidth: true
                                                    text: String(modelData.description || "")
                                                    color: aiBridge.textMuted
                                                    font.family: aiBridge.uiFont
                                                    font.pixelSize: 10
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Text {
                                                visible: isSelected
                                                text: "✓"
                                                color: aiBridge.sageAccent
                                                font.family: aiBridge.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                            }
                                        }

                                        MouseArea {
                                            id: optMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                aiBridge.selectBackend(String(modelData.id || ""))
                                                backendPopup.close()
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    Layout.topMargin: 3
                                    Layout.bottomMargin: 2
                                    color: aiBridge.borderSubtle
                                }

                                // Dropdown action: Create / Manage Orca Bots
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 30
                                    radius: 7
                                    color: popBotMa.containsMouse ? aiBridge.bgSurface : "transparent"

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 9
                                        text: aiBridge.isZh ? "+ 新建 / 管理 Orca Bot" : "+ Create / Manage Orca Bots"
                                        color: aiBridge.goldAccent
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: popBotMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            aiBridge.setViewMode("bots")
                                            backendPopup.close()
                                        }
                                    }
                                }

                                // Dropdown action: Pair Remote / LAN Orca
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 30
                                    radius: 7
                                    color: popPairMa.containsMouse ? aiBridge.bgSurface : "transparent"

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 9
                                        text: aiBridge.isZh ? "配对远端 / 局域网 Orca…" : "Pair Remote / LAN Orca…"
                                        color: aiBridge.textSecondary
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 12
                                    }

                                    MouseArea {
                                        id: popPairMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            aiBridge.setViewMode("pair")
                                            backendPopup.close()
                                        }
                                    }
                                }

                                // Dropdown action: Refresh Orca status & bots
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    radius: 7
                                    color: popRefMa.containsMouse ? aiBridge.bgSurface : "transparent"

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 9
                                        text: aiBridge.isZh ? "刷新 Orca 状态" : "Refresh Orca Status"
                                        color: aiBridge.textMuted
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 11
                                    }

                                    MouseArea {
                                        id: popRefMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            aiBridge.refreshBackends()
                                            backendPopup.close()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Manage Bots quick toggle
                    Rectangle {
                        implicitWidth: botMgrTxt.implicitWidth + 14
                        implicitHeight: 26
                        radius: 7
                        color: aiBridge.viewMode === "bots"
                            ? aiBridge.bgSurface
                            : (botMgrMa.containsMouse ? aiBridge.bgSurface : "transparent")
                        border.width: aiBridge.viewMode === "bots" ? 1 : 0
                        border.color: aiBridge.borderFocus

                        Text {
                            id: botMgrTxt
                            anchors.centerIn: parent
                            text: aiBridge.viewMode === "chat"
                                ? (aiBridge.isZh ? "管理 Bot" : "Bots")
                                : (aiBridge.isZh ? "返回对话" : "Chat")
                            color: aiBridge.viewMode !== "chat" ? aiBridge.textPrimary : aiBridge.textSecondary
                            font.family: aiBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: botMgrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: aiBridge.setViewMode(aiBridge.viewMode === "chat" ? "bots" : "chat")
                        }
                    }

                    // Subtle Ghost "Open in Orca ↗" link (hidden cleanly if Orca is not installed)
                    Rectangle {
                        visible: aiBridge.orcaAvailable
                        implicitWidth: orcaRow.implicitWidth + 14
                        implicitHeight: 28
                        radius: 8
                        color: orcaMa.containsMouse ? aiBridge.bgSurface : "transparent"

                        RowLayout {
                            id: orcaRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: aiBridge.isZh ? "在 Orca 打开" : "Open in Orca"
                                color: orcaMa.containsMouse ? aiBridge.textPrimary : aiBridge.textSecondary
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Canvas {
                                id: extArrowCanvas
                                width: 10
                                height: 10
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = aiBridge.textSecondary
                                    ctx.lineWidth = 1.3
                                    ctx.lineCap = "round"
                                    ctx.lineJoin = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(2.5, 7.5)
                                    ctx.lineTo(7.8, 2.2)
                                    ctx.moveTo(3.5, 2.2)
                                    ctx.lineTo(7.8, 2.2)
                                    ctx.lineTo(7.8, 6.5)
                                    ctx.stroke()
                                }
                                Connections {
                                    target: aiBridge
                                    function onThemeChanged() { extArrowCanvas.requestPaint() }
                                }
                            }
                        }

                        MouseArea {
                            id: orcaMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: aiBridge.openInOrca(promptInput.text)
                        }
                    }

                    // Minimal Close ×
                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 8
                        color: closeMa.containsMouse ? aiBridge.bgSurface : "transparent"

                        Canvas {
                            id: closeCanvas
                            anchors.centerIn: parent
                            width: 10
                            height: 10
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = aiBridge.textMuted
                                ctx.lineWidth = 1.4
                                ctx.lineCap = "round"
                                ctx.beginPath()
                                ctx.moveTo(2, 2)
                                ctx.lineTo(8, 8)
                                ctx.moveTo(8, 2)
                                ctx.lineTo(2, 8)
                                ctx.stroke()
                            }
                            Connections {
                                target: aiBridge
                                function onThemeChanged() { closeCanvas.requestPaint() }
                            }
                        }

                        MouseArea {
                            id: closeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.quit()
                        }
                    }
                }
            }

            // Hairline Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: aiBridge.borderSubtle
                opacity: 0.72
            }

            // Inline status notice banner (Bot created / nuka-mcp attached / pairing feedback)
            Rectangle {
                visible: aiBridge.noticeText.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 8
                implicitHeight: noticeLbl.implicitHeight + 12
                radius: 8
                color: aiBridge.noticeIsError
                    ? (aiBridge.isDark ? "#2C181A" : "#FCECED")
                    : aiBridge.sagePillBg
                border.width: 1
                border.color: aiBridge.noticeIsError
                    ? (aiBridge.isDark ? "#5C2A2E" : "#E8B7BC")
                    : aiBridge.sagePillBorder

                Text {
                    id: noticeLbl
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.WordWrap
                    text: aiBridge.noticeText
                    color: aiBridge.noticeIsError ? (aiBridge.isDark ? "#F0A0A8" : "#A83B3B") : aiBridge.sageAccent
                    font.family: aiBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            // ── 2A. IN-DRAWER ORCA BOT MANAGER & CREATOR (`viewMode === "bots"`) ──
            Flickable {
                visible: aiBridge.viewMode === "bots"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 12
                Layout.bottomMargin: 12
                contentWidth: width
                contentHeight: botMgrCol.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: botMgrCol
                    width: parent.width
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: aiBridge.isZh ? "已配置的 Orca Bots" : "Configured Orca Bots"
                            color: aiBridge.textPrimary
                            font.family: aiBridge.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: aiBridge.isZh ? "配对远端 Orca >" : "Pair Remote >"
                            color: pairLinkMa.containsMouse ? aiBridge.goldAccent : aiBridge.textMuted
                            font.family: aiBridge.uiFont
                            font.pixelSize: 11
                            MouseArea {
                                id: pairLinkMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.setViewMode("pair")
                            }
                        }
                    }

                    Text {
                        visible: aiBridge.orcaBots.length === 0
                        text: aiBridge.isZh
                            ? "还没有 Orca Bot，在下方快速创建一个 NukaOS 专属 Bot。"
                            : "No Orca Bots found yet. Create a NukaOS Bot below."
                        color: aiBridge.textMuted
                        font.family: aiBridge.uiFont
                        font.pixelSize: 11
                    }

                    Repeater {
                        model: aiBridge.orcaBots
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 46
                            radius: 9
                            color: aiBridge.bgToolCard
                            border.width: 1
                            border.color: aiBridge.borderSubtle

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        text: String(modelData.name || "")
                                        color: aiBridge.textPrimary
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(modelData.description || "~/.orca/bots/" + modelData.name + "/SOUL.md")
                                        color: aiBridge.textMuted
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    implicitWidth: mcpBtnTxt.implicitWidth + 12
                                    implicitHeight: 24
                                    radius: 6
                                    color: mcpBtnMa.containsMouse ? aiBridge.bgSurface : "transparent"
                                    border.width: 1
                                    border.color: aiBridge.borderSubtle
                                    Text {
                                        id: mcpBtnTxt
                                        anchors.centerIn: parent
                                        text: "+ nuka-mcp"
                                        color: aiBridge.textSecondary
                                        font.family: aiBridge.monoFont
                                        font.pixelSize: 10
                                    }
                                    MouseArea {
                                        id: mcpBtnMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: aiBridge.attachNukaMcpToBot(String(modelData.bot_name || modelData.name || ""))
                                    }
                                }

                                Rectangle {
                                    implicitWidth: useBtnTxt.implicitWidth + 14
                                    implicitHeight: 24
                                    radius: 6
                                    color: aiBridge.ctaBg
                                    Text {
                                        id: useBtnTxt
                                        anchors.centerIn: parent
                                        text: aiBridge.isZh ? "对话" : "Chat"
                                        color: aiBridge.ctaFg
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: aiBridge.selectBackend(String(modelData.id || ""))
                                    }
                                }
                            }
                        }
                    }

                    // Create new Orca Bot card
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: createBotCol.implicitHeight + 24
                        radius: 10
                        color: aiBridge.bgToolCard
                        border.width: 1
                        border.color: aiBridge.borderSubtle

                        ColumnLayout {
                            id: createBotCol
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: aiBridge.isZh ? "新建 Orca Bot（写入 ~/.orca/bots/）" : "Create Orca Bot (~/.orca/bots/)"
                                    color: aiBridge.textPrimary
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                                Item { Layout.fillWidth: true }
                                Repeater {
                                    model: [
                                        { label: aiBridge.isZh ? "系统运维" : "SysOps", name: "nuka-ops", soul: aiBridge.isZh ? "NukaOS 系统运维与代理诊断助手，通过 nuka-mcp 检查主题、Hyprland、Mihomo 分流与 Snapper 快照。" : "NukaOS workstation ops & proxy diagnostics bot using nuka-mcp." },
                                        { label: aiBridge.isZh ? "日常助理" : "Daily", name: "daily-bot", soul: aiBridge.isZh ? "个人桌面效率助手，协助整理文件、日程、邮件草稿与信息检索。" : "Personal desktop productivity assistant for files, mail drafts, and research." }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        implicitWidth: preTxt.implicitWidth + 12
                                        implicitHeight: 20
                                        radius: 10
                                        color: preMa.containsMouse ? aiBridge.bgSurface : "transparent"
                                        border.width: 1
                                        border.color: aiBridge.borderSubtle
                                        Text {
                                            id: preTxt
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: aiBridge.textSecondary
                                            font.family: aiBridge.uiFont
                                            font.pixelSize: 10
                                        }
                                        MouseArea {
                                            id: preMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                botNameField.text = modelData.name
                                                botSoulField.text = modelData.soul
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                radius: 7
                                color: aiBridge.bgInput
                                border.width: 1
                                border.color: botNameField.activeFocus ? aiBridge.borderFocus : aiBridge.borderSubtle
                                TextInput {
                                    id: botNameField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: aiBridge.textPrimary
                                    font.family: aiBridge.monoFont
                                    font.pixelSize: 12
                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        visible: !botNameField.text
                                        text: aiBridge.isZh ? "Bot 名称（如 nuka-ops）" : "Bot name (e.g. nuka-ops)"
                                        color: aiBridge.textMuted
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 12
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 46
                                radius: 7
                                color: aiBridge.bgInput
                                border.width: 1
                                border.color: botSoulField.activeFocus ? aiBridge.borderFocus : aiBridge.borderSubtle
                                TextEdit {
                                    id: botSoulField
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    wrapMode: TextEdit.Wrap
                                    color: aiBridge.textPrimary
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 11
                                    Text {
                                        anchors.fill: parent
                                        visible: !botSoulField.text
                                        text: aiBridge.isZh ? "SOUL.md 角色定位与职责描述…" : "SOUL.md persona & purpose…"
                                        color: aiBridge.textMuted
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                property bool attachMcp: true

                                Rectangle {
                                    width: 15
                                    height: 15
                                    radius: 4
                                    color: parent.attachMcp ? aiBridge.sageAccent : "transparent"
                                    border.width: 1
                                    border.color: parent.attachMcp ? aiBridge.sageAccent : aiBridge.borderFocus
                                    Text {
                                        anchors.centerIn: parent
                                        visible: parent.parent.attachMcp
                                        text: "✓"
                                        color: "#FFFFFF"
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: parent.parent.attachMcp = !parent.parent.attachMcp
                                    }
                                }

                                Text {
                                    text: aiBridge.isZh ? "自动挂载 nuka-mcp 系统工具" : "Auto-attach nuka-mcp tools"
                                    color: aiBridge.textSecondary
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 11
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: createBtnTxt.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 7
                                    color: aiBridge.ctaBg
                                    Text {
                                        id: createBtnTxt
                                        anchors.centerIn: parent
                                        text: aiBridge.isZh ? "创建 Orca Bot" : "Create Bot"
                                        color: aiBridge.ctaFg
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: aiBridge.createOrcaBot(botNameField.text, botSoulField.text, parent.parent.attachMcp)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── 2B. REMOTE / LAN ORCA PAIRING VIEW (`viewMode === "pair"`) ──
            ColumnLayout {
                visible: aiBridge.viewMode === "pair"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 12
                spacing: 10

                Text {
                    text: aiBridge.isZh ? "配对远端 / 局域网 Orca 服务器" : "Pair Remote / LAN Orca Runtime"
                    color: aiBridge.textPrimary
                    font.family: aiBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: aiBridge.isZh
                        ? "输入宿主机或另一台电脑上 Orca 生成的配对码（orca://pair?code=...），即可在 NukaOS 抽屉中直接调用其上的 Orca Bots。"
                        : "Enter a pairing code from another Orca machine (orca://pair?code=...) to reach its Bots directly from NukaOS."
                    color: aiBridge.textMuted
                    font.family: aiBridge.uiFont
                    font.pixelSize: 11
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 7
                    color: aiBridge.bgInput
                    border.width: 1
                    border.color: pairNameField.activeFocus ? aiBridge.borderFocus : aiBridge.borderSubtle
                    TextInput {
                        id: pairNameField
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        color: aiBridge.textPrimary
                        font.family: aiBridge.monoFont
                        font.pixelSize: 12
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: !pairNameField.text
                            text: aiBridge.isZh ? "环境名称（如 main-pc）" : "Environment name (e.g. main-pc)"
                            color: aiBridge.textMuted
                            font.family: aiBridge.uiFont
                            font.pixelSize: 12
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 7
                    color: aiBridge.bgInput
                    border.width: 1
                    border.color: pairCodeField.activeFocus ? aiBridge.borderFocus : aiBridge.borderSubtle
                    TextInput {
                        id: pairCodeField
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        color: aiBridge.textPrimary
                        font.family: aiBridge.monoFont
                        font.pixelSize: 11
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: !pairCodeField.text
                            text: "orca://pair?code=..."
                            color: aiBridge.textMuted
                            font.family: aiBridge.monoFont
                            font.pixelSize: 11
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: savePairTxt.implicitWidth + 22
                        implicitHeight: 28
                        radius: 7
                        color: aiBridge.ctaBg
                        Text {
                            id: savePairTxt
                            anchors.centerIn: parent
                            text: aiBridge.isZh ? "保存并配对" : "Save & Pair"
                            color: aiBridge.ctaFg
                            font.family: aiBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: aiBridge.pairRemoteOrca(pairNameField.text, pairCodeField.text)
                        }
                    }
                }

                Repeater {
                    model: aiBridge.orcaEnvironments
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 8
                        color: aiBridge.bgToolCard
                        border.width: 1
                        border.color: aiBridge.borderSubtle
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            Text {
                                Layout.fillWidth: true
                                text: String(modelData.name || "") + " · " + String(modelData.status || "")
                                color: aiBridge.textPrimary
                                font.family: aiBridge.monoFont
                                font.pixelSize: 11
                            }
                            Text {
                                text: aiBridge.isZh ? "移除" : "Remove"
                                color: aiBridge.textMuted
                                font.family: aiBridge.uiFont
                                font.pixelSize: 11
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: aiBridge.removeRemoteOrca(String(modelData.name || ""))
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // ── 2. REFINED CONVERSATION THREAD (or Pure Orca Onboarding / Quick Prompts) ──
            Item {
                visible: aiBridge.viewMode === "chat"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 10

                // Case A: Orca is not installed -> Clean Install / Download Orca onboarding card
                ColumnLayout {
                    visible: aiBridge.messages.length === 0 && !aiBridge.orcaAvailable
                    anchors.centerIn: parent
                    width: parent.width - 36
                    spacing: 10

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: aiBridge.isZh ? "安装 Orca 以启用 AI 助手与 Bots" : "Install Orca to Enable AI & Bots"
                        color: aiBridge.textPrimary
                        font.family: aiBridge.uiFont
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: aiBridge.isZh
                            ? "NukaOS AI 抽屉直接驱动本机或局域网 Orca Bots，自动挂载 nuka-mcp 系统工具，不再显示未配置的假列表。"
                            : "NukaOS AI Drawer connects directly to local or paired Orca Bots with nuka-mcp tools."
                        color: aiBridge.textMuted
                        font.family: aiBridge.uiFont
                        font.pixelSize: 12
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        spacing: 10

                        Rectangle {
                            implicitWidth: instTxt.implicitWidth + 24
                            implicitHeight: 32
                            radius: 8
                            color: aiBridge.ctaBg
                            opacity: aiBridge.installingOrca ? 0.6 : 1.0
                            Text {
                                id: instTxt
                                anchors.centerIn: parent
                                text: aiBridge.installingOrca
                                    ? (aiBridge.isZh ? "正在安装 Orca…" : "Installing Orca…")
                                    : (aiBridge.isZh ? "安装 Orca (orca-bin)" : "Install Orca (orca-bin)")
                                color: aiBridge.ctaFg
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: !aiBridge.installingOrca
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.BusyCursor
                                onClicked: aiBridge.installOrca()
                            }
                        }

                        Rectangle {
                            implicitWidth: dlTxt.implicitWidth + 20
                            implicitHeight: 32
                            radius: 8
                            color: dlMa.containsMouse ? aiBridge.bgToolCard : aiBridge.bgSurface
                            border.width: 1
                            border.color: aiBridge.borderSubtle
                            Text {
                                id: dlTxt
                                anchors.centerIn: parent
                                text: aiBridge.isZh ? "GitHub Releases" : "GitHub Releases"
                                color: aiBridge.textSecondary
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: dlMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.openOrcaDownloadPage()
                            }
                        }
                    }
                }

                // Case B: Orca installed, runtime offline & no bots yet -> Launch or Pair
                ColumnLayout {
                    visible: aiBridge.messages.length === 0 && aiBridge.orcaAvailable && !aiBridge.orcaRunning && aiBridge.backends.length === 0
                    anchors.centerIn: parent
                    width: parent.width - 36
                    spacing: 10

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: aiBridge.isZh ? "Orca 已安装，运行时未启动" : "Orca Installed · Runtime Offline"
                        color: aiBridge.textPrimary
                        font.family: aiBridge.uiFont
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10

                        Rectangle {
                            implicitWidth: startOrcaTxt.implicitWidth + 24
                            implicitHeight: 32
                            radius: 8
                            color: aiBridge.ctaBg
                            Text {
                                id: startOrcaTxt
                                anchors.centerIn: parent
                                text: aiBridge.isZh ? "启动 Orca" : "Launch Orca"
                                color: aiBridge.ctaFg
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.startOrcaRuntime()
                            }
                        }

                        Rectangle {
                            implicitWidth: pairOrcaTxt.implicitWidth + 20
                            implicitHeight: 32
                            radius: 8
                            color: aiBridge.bgSurface
                            border.width: 1
                            border.color: aiBridge.borderSubtle
                            Text {
                                id: pairOrcaTxt
                                anchors.centerIn: parent
                                text: aiBridge.isZh ? "配对远端 Orca" : "Pair Remote Orca"
                                color: aiBridge.textSecondary
                                font.family: aiBridge.uiFont
                                font.pixelSize: 12
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.setViewMode("pair")
                            }
                        }
                    }
                }

                // Case C: Orca ready (or has Bots) -> Clean starter prompts + Create Bot shortcut
                ColumnLayout {
                    visible: aiBridge.messages.length === 0 && aiBridge.orcaAvailable && (aiBridge.orcaRunning || aiBridge.backends.length > 0)
                    anchors.centerIn: parent
                    width: parent.width - 24
                    spacing: 12

                    Canvas {
                        id: emptySparkle
                        Layout.alignment: Qt.AlignHCenter
                        width: 24
                        height: 24
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            ctx.fillStyle = aiBridge.textSecondary
                            ctx.beginPath()
                            ctx.moveTo(11, 2)
                            ctx.quadraticCurveTo(11.6, 10.4, 20, 11)
                            ctx.quadraticCurveTo(11.6, 11.6, 11, 20)
                            ctx.quadraticCurveTo(10.4, 11.6, 2, 11)
                            ctx.quadraticCurveTo(10.4, 10.4, 11, 2)
                            ctx.closePath()
                            ctx.fill()
                            ctx.beginPath()
                            ctx.moveTo(19.5, 2.5)
                            ctx.quadraticCurveTo(19.8, 5.2, 22.5, 5.5)
                            ctx.quadraticCurveTo(19.8, 5.8, 19.5, 8.5)
                            ctx.quadraticCurveTo(19.2, 5.8, 16.5, 5.5)
                            ctx.quadraticCurveTo(19.2, 5.2, 19.5, 2.5)
                            ctx.closePath()
                            ctx.fill()
                        }
                        Connections {
                            target: aiBridge
                            function onThemeChanged() { emptySparkle.requestPaint() }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: aiBridge.isZh ? "需要协助处理什么？" : "What can I help with?"
                        color: aiBridge.textPrimary
                        font.family: aiBridge.uiFont
                        font.pixelSize: 15
                        font.weight: Font.Medium
                    }

                    Flow {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: parent.width
                        spacing: 8

                        Repeater {
                            model: aiBridge.isZh
                                ? ["解释当前窗口内容", "诊断最近系统报错", "检查代理分流状态"]
                                : ["Explain active window", "Diagnose system errors", "Check proxy routing"]
                            delegate: Rectangle {
                                required property string modelData
                                implicitWidth: chipTxt.implicitWidth + 20
                                implicitHeight: 28
                                radius: 14
                                color: chipMa.containsMouse ? aiBridge.bgToolCard : aiBridge.bgSurface
                                border.width: 1
                                border.color: chipMa.containsMouse ? aiBridge.borderFocus : aiBridge.borderSubtle

                                Text {
                                    id: chipTxt
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: aiBridge.textSecondary
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    id: chipMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: aiBridge.sendPrompt(modelData)
                                }
                            }
                        }
                    }
                }

                Flickable {
                    id: msgFlick
                    visible: aiBridge.messages.length > 0
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: msgCol.implicitHeight + 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: msgCol
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: aiBridge.messages
                        delegate: Item {
                            required property var modelData
                            readonly property bool isUser: modelData.role === "user"
                            Layout.fillWidth: true
                            implicitHeight: isUser ? userBubble.implicitHeight : assistantRoot.implicitHeight

                            // ── User Turn: Soft Titanium-Slate Bubble + Stacked Attachment Chip ──
                            Rectangle {
                                id: userBubble
                                visible: isUser
                                anchors.right: parent.right
                                width: Math.min(parent.width * 0.76, Math.max(userCol.implicitWidth + 28, 190))
                                implicitHeight: userCol.implicitHeight + 22
                                radius: 13
                                color: aiBridge.bgUserBubble
                                border.width: 1
                                border.color: aiBridge.borderUserBubble

                                ColumnLayout {
                                    id: userCol
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    anchors.topMargin: 11
                                    anchors.bottomMargin: 11
                                    spacing: 10

                                    // Compact rounded attachment pill above text
                                    Rectangle {
                                        visible: Boolean(modelData.image)
                                        Layout.preferredWidth: attachRow.implicitWidth + 16
                                        Layout.preferredHeight: 36
                                        radius: 8
                                        color: aiBridge.bgAttachChip
                                        border.width: 1
                                        border.color: aiBridge.borderSubtle

                                        RowLayout {
                                            id: attachRow
                                            anchors.centerIn: parent
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: 38
                                                Layout.preferredHeight: 24
                                                radius: 4
                                                clip: true
                                                color: aiBridge.bgInput

                                                Image {
                                                    anchors.fill: parent
                                                    source: modelData.image || ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    smooth: true
                                                }
                                            }

                                            Text {
                                                text: modelData.imageName || "capture.png"
                                                color: aiBridge.textSecondary
                                                font.family: aiBridge.monoFont
                                                font.pixelSize: 11
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.text || ""
                                        color: aiBridge.textPrimary
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 13
                                        lineHeight: 1.35
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            // ── Assistant Turn: Sparkle Emblem + Editorial Prose + Tool Card + Guard Strip ──
                            ColumnLayout {
                                id: assistantRoot
                                visible: !isUser
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 9

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    // Crisp 4-point Sparkle Emblem
                                    Canvas {
                                        id: sparkleCanvas
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 2
                                        onPaint: {
                                            var ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            ctx.fillStyle = aiBridge.textPrimary
                                            ctx.beginPath()
                                            ctx.moveTo(7, 1)
                                            ctx.quadraticCurveTo(7.4, 6.6, 13, 7)
                                            ctx.quadraticCurveTo(7.4, 7.4, 7, 13)
                                            ctx.quadraticCurveTo(6.6, 7.4, 1, 7)
                                            ctx.quadraticCurveTo(6.6, 6.6, 7, 1)
                                            ctx.closePath()
                                            ctx.fill()
                                            ctx.beginPath()
                                            ctx.moveTo(13, 1.5)
                                            ctx.quadraticCurveTo(13.2, 3.3, 15, 3.5)
                                            ctx.quadraticCurveTo(13.2, 3.7, 13, 5.5)
                                            ctx.quadraticCurveTo(12.8, 3.7, 11, 3.5)
                                            ctx.quadraticCurveTo(12.8, 3.3, 13, 1.5)
                                            ctx.closePath()
                                            ctx.fill()
                                        }
                                        Connections {
                                            target: aiBridge
                                            function onThemeChanged() { sparkleCanvas.requestPaint() }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.richText || modelData.text || (aiBridge.busy ? "..." : "")
                                        textFormat: modelData.richText ? Text.RichText : Text.PlainText
                                        color: aiBridge.textPrimary
                                        font.family: aiBridge.uiFont
                                        font.pixelSize: 13
                                        lineHeight: 1.45
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                // Tool Execution Card (aligned under assistant prose)
                                Rectangle {
                                    visible: Boolean(modelData.code)
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 26
                                    Layout.preferredHeight: 38
                                    radius: 10
                                    color: aiBridge.bgToolCard
                                    border.width: 1
                                    border.color: aiBridge.borderSubtle

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            text: ">_"
                                            color: aiBridge.textMuted
                                            font.family: aiBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.code || ""
                                            color: aiBridge.textSecondary
                                            font.family: aiBridge.monoFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }

                                        // Sage-Emerald Ran Badge
                                        Rectangle {
                                            visible: Boolean(modelData.codeStatus)
                                            implicitWidth: ranRow.implicitWidth + 12
                                            implicitHeight: 22
                                            radius: 6
                                            color: aiBridge.sagePillBg
                                            border.width: 1
                                            border.color: aiBridge.sagePillBorder

                                            RowLayout {
                                                id: ranRow
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Canvas {
                                                    id: checkCanvas
                                                    width: 10
                                                    height: 10
                                                    onPaint: {
                                                        var ctx = getContext("2d")
                                                        ctx.clearRect(0, 0, width, height)
                                                        ctx.fillStyle = aiBridge.sageAccent
                                                        ctx.beginPath()
                                                        ctx.arc(5, 5, 4.5, 0, Math.PI * 2)
                                                        ctx.fill()
                                                        ctx.strokeStyle = aiBridge.isDark ? "#0D1A14" : "#FFFFFF"
                                                        ctx.lineWidth = 1.4
                                                        ctx.lineCap = "round"
                                                        ctx.lineJoin = "round"
                                                        ctx.beginPath()
                                                        ctx.moveTo(3, 5.1)
                                                        ctx.lineTo(4.5, 6.6)
                                                        ctx.lineTo(7.2, 3.6)
                                                        ctx.stroke()
                                                    }
                                                    Connections {
                                                        target: aiBridge
                                                        function onThemeChanged() { checkCanvas.requestPaint() }
                                                    }
                                                }

                                                Text {
                                                    text: modelData.codeStatus || ""
                                                    color: aiBridge.sageAccent
                                                    font.family: aiBridge.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }

                                        // Copy Code Icon Button
                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: copyMa.containsMouse ? aiBridge.bgSurface : "transparent"

                                            Canvas {
                                                id: copyCanvas
                                                anchors.centerIn: parent
                                                width: 13
                                                height: 13
                                                readonly property bool isCopied: aiBridge.copiedCode === (modelData.code || "")
                                                onPaint: {
                                                    var ctx = getContext("2d")
                                                    ctx.clearRect(0, 0, width, height)
                                                    if (isCopied) {
                                                        ctx.strokeStyle = aiBridge.sageAccent
                                                        ctx.lineWidth = 1.6
                                                        ctx.lineCap = "round"
                                                        ctx.lineJoin = "round"
                                                        ctx.beginPath()
                                                        ctx.moveTo(2.5, 6.8)
                                                        ctx.lineTo(5.3, 9.6)
                                                        ctx.lineTo(10.5, 3.6)
                                                        ctx.stroke()
                                                    } else {
                                                        ctx.strokeStyle = aiBridge.textMuted
                                                        ctx.lineWidth = 1.2
                                                        ctx.strokeRect(4.5, 4.5, 6.5, 6.5)
                                                        ctx.beginPath()
                                                        ctx.moveTo(3, 8.5)
                                                        ctx.lineTo(2, 8.5)
                                                        ctx.lineTo(2, 2)
                                                        ctx.lineTo(8.5, 2)
                                                        ctx.lineTo(8.5, 3)
                                                        ctx.stroke()
                                                    }
                                                }
                                                Connections {
                                                    target: aiBridge
                                                    function onThemeChanged() { copyCanvas.requestPaint() }
                                                    function onCopiedChanged() { copyCanvas.requestPaint() }
                                                }
                                            }

                                            MouseArea {
                                                id: copyMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: aiBridge.copyCode(modelData.code || "")
                                            }
                                        }
                                    }
                                }

                                // Guard Action Strip (when a guarded system patch is staged)
                                Rectangle {
                                    visible: Boolean(modelData.guardFile)
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 26
                                    Layout.preferredHeight: 38
                                    radius: 10
                                    color: aiBridge.bgToolCard
                                    border.width: 1
                                    border.color: aiBridge.borderSubtle

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Canvas {
                                            id: shieldCanvas
                                            Layout.preferredWidth: 13
                                            Layout.preferredHeight: 14
                                            onPaint: {
                                                var ctx = getContext("2d")
                                                ctx.clearRect(0, 0, width, height)
                                                ctx.strokeStyle = aiBridge.textSecondary
                                                ctx.lineWidth = 1.3
                                                ctx.lineJoin = "round"
                                                ctx.beginPath()
                                                ctx.moveTo(6.5, 1.2)
                                                ctx.lineTo(11.6, 3.2)
                                                ctx.lineTo(11.6, 7.2)
                                                ctx.quadraticCurveTo(11.6, 11.2, 6.5, 13.0)
                                                ctx.quadraticCurveTo(1.4, 11.2, 1.4, 7.2)
                                                ctx.lineTo(1.4, 3.2)
                                                ctx.closePath()
                                                ctx.stroke()
                                            }
                                            Connections {
                                                target: aiBridge
                                                function onThemeChanged() { shieldCanvas.requestPaint() }
                                            }
                                        }

                                        Text {
                                            text: modelData.guardFile || ""
                                            color: aiBridge.textPrimary
                                            font.family: aiBridge.monoFont
                                            font.pixelSize: 12
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.guardPatch || ""
                                            color: aiBridge.sageAccent
                                            font.family: aiBridge.monoFont
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            visible: Boolean(modelData.guardStatus)
                                            implicitWidth: guardStTxt.implicitWidth + 14
                                            implicitHeight: 22
                                            radius: 6
                                            color: aiBridge.bgSurface
                                            border.width: 1
                                            border.color: aiBridge.borderSubtle

                                            Text {
                                                id: guardStTxt
                                                anchors.centerIn: parent
                                                text: modelData.guardStatus || ""
                                                color: aiBridge.textSecondary
                                                font.family: aiBridge.uiFont
                                                font.pixelSize: 11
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

            // ── 3. UNIFIED RAYCAST / CURSOR COMPOSER DOCK ────────────────────
            Rectangle {
                visible: aiBridge.viewMode === "chat" && aiBridge.orcaAvailable
                Layout.fillWidth: true
                Layout.preferredHeight: 82
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 16
                radius: 13
                color: aiBridge.bgComposer
                border.width: 1
                border.color: promptInput.activeFocus ? aiBridge.borderFocus : aiBridge.borderSubtle

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 13
                    anchors.rightMargin: 10
                    anchors.topMargin: 11
                    anchors.bottomMargin: 9
                    spacing: 6

                    // Prompt text input row
                    TextInput {
                        id: promptInput
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        verticalAlignment: TextInput.AlignVCenter
                        color: aiBridge.textPrimary
                        font.family: aiBridge.uiFont
                        font.pixelSize: 13
                        onAccepted: {
                            if (aiBridge.sendPrompt(text)) {
                                text = ""
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: promptInput.text.length === 0
                            text: aiBridge.isZh ? "询问屏幕内容、系统日志或文件..." : "Ask about screen, logs, or files..."
                            color: aiBridge.textMuted
                            font.family: aiBridge.uiFont
                            font.pixelSize: 13
                        }
                    }

                    // Integrated Bottom Utility Row: Context Chip + Attach | Shortcut Hint + Send ↑
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        // Dismissible Context Chip (◎ Active Window ×)
                        Rectangle {
                            visible: aiBridge.contextActive
                            implicitWidth: ctxChipRow.implicitWidth + 14
                            implicitHeight: 24
                            radius: 6
                            color: aiBridge.bgSurface
                            border.width: 1
                            border.color: aiBridge.borderSubtle

                            RowLayout {
                                id: ctxChipRow
                                anchors.centerIn: parent
                                spacing: 5

                                Canvas {
                                    id: targetCanvas
                                    width: 11
                                    height: 11
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = aiBridge.textMuted
                                        ctx.lineWidth = 1.2
                                        ctx.beginPath()
                                        ctx.arc(5.5, 5.5, 4.3, 0, Math.PI * 2)
                                        ctx.stroke()
                                        ctx.fillStyle = aiBridge.textSecondary
                                        ctx.beginPath()
                                        ctx.arc(5.5, 5.5, 1.8, 0, Math.PI * 2)
                                        ctx.fill()
                                    }
                                    Connections {
                                        target: aiBridge
                                        function onThemeChanged() { targetCanvas.requestPaint() }
                                    }
                                }

                                Text {
                                    text: aiBridge.contextLabel
                                    color: aiBridge.textSecondary
                                    font.family: aiBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }

                                Text {
                                    text: "×"
                                    color: aiBridge.textMuted
                                    font.pixelSize: 12
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.toggleContext()
                            }
                        }

                        // Subtle + Attach / Refresh Context Button
                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 6
                            color: addCtxMa.containsMouse ? aiBridge.bgSurface : "transparent"
                            border.width: 1
                            border.color: aiBridge.borderSubtle

                            Text {
                                anchors.centerIn: parent
                                text: "+"
                                color: aiBridge.textMuted
                                font.family: aiBridge.uiFont
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: addCtxMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiBridge.refreshContext()
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Subtle Shortcut Hint
                        Text {
                            text: "↵"
                            color: aiBridge.textMuted
                            font.family: aiBridge.uiFont
                            font.pixelSize: 12
                            Layout.rightMargin: 4
                        }

                        // Crisp Monochrome Circular Up-Arrow Send Button
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 14
                            color: aiBridge.ctaBg
                            opacity: sendMa.pressed ? 0.82 : 1.0

                            Canvas {
                                id: upArrowCanvas
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = aiBridge.ctaFg
                                    ctx.lineWidth = 1.8
                                    ctx.lineCap = "round"
                                    ctx.lineJoin = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(6, 10)
                                    ctx.lineTo(6, 2.2)
                                    ctx.moveTo(2.6, 5.4)
                                    ctx.lineTo(6, 2.2)
                                    ctx.lineTo(9.4, 5.4)
                                    ctx.stroke()
                                }
                                Connections {
                                    target: aiBridge
                                    function onThemeChanged() { upArrowCanvas.requestPaint() }
                                }
                            }

                            MouseArea {
                                id: sendMa
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (aiBridge.sendPrompt(promptInput.text)) {
                                        promptInput.text = ""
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
