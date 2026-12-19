import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: previewBackdrop ? 960 : 386
    height: previewBackdrop ? 420 : Math.max(196, card.implicitHeight + 12)
    title: "nuka-approval-ui"
    color: previewBackdrop ? (approvalBridge.isDark ? "#08080C" : "#F5F5F7") : "transparent"
    flags: previewBackdrop ? Qt.Window : (Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint)

    property bool previewBackdrop: false

    Shortcut {
        sequence: "Escape"
        onActivated: approvalBridge.deny()
    }

    // Offscreen desktop preview backdrop with 28px top bar showing top-right notification placement
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Image {
            anchors.fill: parent
            source: approvalBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
        }

        Rectangle {
            anchors.fill: parent
            color: approvalBridge.isDark ? "#3306060A" : "#14F5F5F7"
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 8
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 28
            radius: 8
            color: approvalBridge.isDark ? "#E60C0C10" : "#ECF6F6FA"
            border.width: 1
            border.color: approvalBridge.borderSubtle

            Text {
                anchors.centerIn: parent
                text: "Fri Dec 18 · 18:55"
                color: approvalBridge.textPrimary
                font.family: approvalBridge.uiFont
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }
    }

    NukaSdfShadow {
        visible: win.previewBackdrop
        x: card.x - spread
        y: card.y - spread + 6
        targetWidth: card.width
        targetHeight: card.height
        radius: 10
        spread: 20
        shadowColor: approvalBridge.isDark ? "#040408" : "#12121A"
        shadowOpacity: approvalBridge.isDark ? 0.42 : 0.14
    }

    // Architectural Etched Matte Glass Top-Right Approval Card (4x/8x/16x pyramid + crisp 3px semantic bar)
    Item {
        id: card
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: win.previewBackdrop ? 46 : 6
        anchors.rightMargin: win.previewBackdrop ? 12 : 6
        width: 374
        implicitHeight: bodyCol.implicitHeight + 28

        NukaGlassSurface {
            anchors.fill: parent
            isDark: approvalBridge.isDark
            mip4Url: approvalBridge.glassMip4Url
            mip8Url: approvalBridge.glassMip8Url
            mip16Url: approvalBridge.glassMip16Url
            gaussianUrl: approvalBridge.glassGaussianUrl
            stageWidth: win.previewBackdrop ? win.width : 1920
            stageHeight: win.previewBackdrop ? win.height : 1080
            offsetX: win.previewBackdrop ? (win.width - 12 - width) : (1920 - 16 - width)
            offsetY: win.previewBackdrop ? 46 : 44
            radius: 10
            weight4: 0.14
            weight8: 0.34
            veilColor: approvalBridge.isDark ? "#0D0D13" : "#F8F7F4"
            veilOpacity: approvalBridge.isDark ? 0.76 : 0.79
            borderColor: approvalBridge.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.12)
            topHairlineColor: approvalBridge.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.70)
            progressiveBottom: true
            progressiveHeightRatio: 0.32
            progressiveStrength: 0.16
        }

        // Subtle 3px left semantic bar cleanly inset inside 14px rounded corners
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 1
            anchors.topMargin: 11
            anchors.bottomMargin: 11
            width: 3
            radius: 1.5
            color: approvalBridge.accentBar
        }

        ColumnLayout {
            id: bodyCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 16
            anchors.rightMargin: 14
            anchors.topMargin: 14
            spacing: 10

            // Row 1: Shield + Source Title + Fresh Sage Snapshot Guard Pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Canvas {
                    id: shieldCanvas
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = approvalBridge.accentBar
                        ctx.lineWidth = 1.7
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(8, 1.5)
                        ctx.lineTo(13.5, 4)
                        ctx.lineTo(13.5, 8.2)
                        ctx.quadraticCurveTo(13.5, 12.2, 8, 14.5)
                        ctx.quadraticCurveTo(2.5, 12.2, 2.5, 8.2)
                        ctx.lineTo(2.5, 4)
                        ctx.closePath()
                        ctx.stroke()
                    }
                    Connections {
                        target: approvalBridge
                        function onThemeChanged() { shieldCanvas.requestPaint() }
                    }
                }

                Text {
                    text: approvalBridge.sourceText
                    color: approvalBridge.textPrimary
                    font.family: approvalBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: guardTxt.implicitWidth + 14
                    implicitHeight: 21
                    radius: 10
                    color: approvalBridge.badgeBg

                    Text {
                        id: guardTxt
                        anchors.centerIn: parent
                        text: approvalBridge.guardText
                        color: approvalBridge.badgeFg
                        font.family: approvalBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }
            }

            // Row 2: Crisp single-line action summary pill (replaces awkward 3-row key-value table)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: 8
                color: approvalBridge.bgSurface

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: Text.AlignVCenter
                    text: approvalBridge.actionText
                    color: approvalBridge.textPrimary
                    font.family: approvalBridge.monoFont
                    font.pixelSize: 11
                    elide: Text.ElideMiddle
                }
            }

            // Row 3: Compact red/green Diff preview
            Rectangle {
                visible: approvalBridge.diffLines.length > 0
                Layout.fillWidth: true
                implicitHeight: diffCol.implicitHeight + 12
                radius: 8
                color: approvalBridge.bgInput
                border.width: 1
                border.color: approvalBridge.borderSubtle

                ColumnLayout {
                    id: diffCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    spacing: 3

                    Repeater {
                        model: approvalBridge.diffLines
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 22
                            radius: 5
                            color: modelData.kind === "add"
                                   ? approvalBridge.diffAddBg
                                   : (modelData.kind === "del" ? approvalBridge.diffDelBg : "transparent")

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.text
                                color: modelData.kind === "add"
                                       ? approvalBridge.diffAddFg
                                       : (modelData.kind === "del" ? approvalBridge.diffDelFg : approvalBridge.textSecondary)
                                font.family: approvalBridge.monoFont
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            Text {
                visible: approvalBridge.errorMsg.length > 0
                text: approvalBridge.errorMsg
                color: approvalBridge.diffDelFg
                font.family: approvalBridge.uiFont
                font.pixelSize: 11
            }

            // Row 4: Compact Parallel Password/Fingerprint + Deny + Crisp Monochrome Allow
            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                Rectangle {
                    visible: approvalBridge.requireAuth
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 7
                    color: approvalBridge.bgInput
                    border.width: 1
                    border.color: pwdField.activeFocus ? approvalBridge.borderGold : approvalBridge.borderSubtle

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        spacing: 6

                        Canvas {
                            id: fpCanvas
                            visible: approvalBridge.hasFingerprint
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                ctx.strokeStyle = approvalBridge.badgeFg
                                ctx.lineWidth = 1.4
                                ctx.lineCap = "round"
                                ctx.beginPath(); ctx.arc(7, 7.5, 5.0, Math.PI * 1.05, Math.PI * 1.95); ctx.stroke()
                                ctx.beginPath(); ctx.arc(7, 7.5, 3.0, Math.PI * 0.95, Math.PI * 2.05); ctx.stroke()
                                ctx.beginPath(); ctx.moveTo(7, 6.8); ctx.lineTo(7, 11.0); ctx.stroke()
                            }
                            Connections {
                                target: approvalBridge
                                function onThemeChanged() { fpCanvas.requestPaint() }
                            }
                        }

                        TextInput {
                            id: pwdField
                            Layout.fillWidth: true
                            echoMode: TextInput.Password
                            color: approvalBridge.textPrimary
                            selectionColor: approvalBridge.goldTint
                            font.family: approvalBridge.uiFont
                            font.pixelSize: 11
                            onTextChanged: approvalBridge.setPassword(text)
                            onAccepted: approvalBridge.approve()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: pwdField.text.length === 0
                                text: approvalBridge.hasFingerprint
                                      ? (approvalBridge.isZh ? "密码或指纹..." : "Password or touch...")
                                      : (approvalBridge.isZh ? "输入密码..." : "Password...")
                                color: approvalBridge.textMuted
                                font.family: approvalBridge.uiFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                Item {
                    visible: !approvalBridge.requireAuth
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: denyTxt.implicitWidth + 20
                    implicitHeight: 30
                    radius: 7
                    color: denyMa.containsMouse ? approvalBridge.bgSurface : "transparent"
                    border.width: 1
                    border.color: approvalBridge.borderSubtle

                    Text {
                        id: denyTxt
                        anchors.centerIn: parent
                        text: approvalBridge.isZh ? "拒绝" : "Deny"
                        color: approvalBridge.textPrimary
                        font.family: approvalBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: denyMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: approvalBridge.deny()
                    }
                }

                Rectangle {
                    implicitWidth: okTxt.implicitWidth + 22
                    implicitHeight: 30
                    radius: 7
                    color: approvalBridge.btnPrimaryBg
                    opacity: okMa.pressed ? 0.85 : (okMa.containsMouse ? 0.92 : 1.0)

                    Text {
                        id: okTxt
                        anchors.centerIn: parent
                        text: approvalBridge.isZh ? "允许" : "Allow"
                        color: approvalBridge.btnPrimaryFg
                        font.family: approvalBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: okMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: approvalBridge.approve()
                    }
                }
            }
        }
    }
}
