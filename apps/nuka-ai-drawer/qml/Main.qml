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
        onActivated: Qt.quit()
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

    // Soft multi-layer ambient elevation shadow (visible on preview backdrop)
    Rectangle {
        visible: win.previewBackdrop
        anchors.centerIn: panel
        anchors.verticalCenterOffset: 10
        width: panel.width + 18
        height: panel.height + 18
        radius: 22
        color: aiBridge.isDark ? "#28000000" : "#0A000000"
    }
    Rectangle {
        visible: win.previewBackdrop
        anchors.centerIn: panel
        anchors.verticalCenterOffset: 5
        width: panel.width + 8
        height: panel.height + 8
        radius: 19
        color: aiBridge.isDark ? "#34000000" : "#0E000000"
    }

    // Main Liquid-Glass Quick Chat Window (Raycast AI / Linear / Claude Desktop aesthetic)
    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: 560
        height: 416
        radius: 16
        color: aiBridge.bgCard
        border.width: 1
        border.color: aiBridge.borderSubtle

        // Top 1px glass specular highlight
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: 1
            color: aiBridge.innerGlint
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

                    // Ghost Backend Switcher: ● OpenCode  ACP ⌄
                    Rectangle {
                        implicitWidth: backRow.implicitWidth + 14
                        implicitHeight: 28
                        radius: 8
                        color: backMa.containsMouse ? aiBridge.bgSurface : "transparent"

                        RowLayout {
                            id: backRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                width: 7
                                height: 7
                                radius: 4
                                color: aiBridge.sageAccent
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
                            onClicked: aiBridge.cycleBackend()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Subtle Ghost "Open in Orca ↗" link
                    Rectangle {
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
                            onClicked: aiBridge.openInOrca()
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

            // ── 2. REFINED CONVERSATION THREAD (or Raycast-style Empty Quick Prompts) ──
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 10

                // Sleek centered Empty-State starter view when no messages yet
                ColumnLayout {
                    visible: aiBridge.messages.length === 0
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
                            aiBridge.sendPrompt(text)
                            text = ""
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
                                    aiBridge.sendPrompt(promptInput.text)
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
