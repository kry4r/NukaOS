import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Column {
        width: 620
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        // Header Row
        Item {
            width: parent.width
            height: 34

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: oobeBridge.tr("display_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
                font.family: oobeBridge.uiFont
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: resTxt.implicitWidth + 18
                height: 24
                radius: 12
                color: oobeBridge.bgPill
                border.width: 1
                border.color: oobeBridge.border

                Text {
                    id: resTxt
                    anchors.centerIn: parent
                    text: oobeBridge.displayResolutionBadge
                    color: oobeBridge.textSecondary
                    font.family: oobeBridge.monoFont
                    font.pixelSize: 11
                }
            }
        }

        // 4 Visual Canvas Scale Preview Cards (same architectural caliber as StepTheme)
        RowLayout {
            width: parent.width
            spacing: 12

            Repeater {
                model: [
                    { val: "1.0", label: "100%", ratio: 0.56 },
                    { val: "1.25", label: "125%", ratio: 0.68 },
                    { val: "1.5", label: "150%", ratio: 0.80 },
                    { val: "2.0", label: "200%", ratio: 0.92 }
                ]
                delegate: Item {
                    id: scaleCard
                    required property var modelData
                    readonly property bool selected: oobeBridge.displayScale === modelData.val
                    Layout.fillWidth: true
                    height: 146

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: scaleCard.selected ? (oobeBridge.isDark ? oobeBridge.bgSurface : oobeBridge.bgSelected) : oobeBridge.bgSurface
                        border.width: scaleCard.selected ? 1.5 : 1
                        border.color: scaleCard.selected ? oobeBridge.gold : (scMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border)
                    }

                    // Miniature workstation scale density preview
                    Canvas {
                        id: scaleCanvas
                        x: 12; y: 12
                        width: parent.width - 24
                        height: 92
                        antialiasing: true
                        property bool darkFlag: oobeBridge.isDark
                        onDarkFlagChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d")
                            var w = width
                            var h = height
                            var k = scaleCard.modelData.ratio
                            ctx.clearRect(0, 0, w, h)

                            ctx.fillStyle = oobeBridge.isDark ? "#0D0D13" : "#ECEBE6"
                            ctx.fillRect(0, 0, w, h)
                            ctx.strokeStyle = oobeBridge.isDark ? "rgba(255,255,255,0.08)" : "rgba(0,0,0,0.08)"
                            ctx.lineWidth = 1
                            ctx.strokeRect(0.5, 0.5, w - 1, h - 1)

                            // Mini top bar scaled by k
                            var barH = Math.round(7 + k * 5)
                            ctx.fillStyle = oobeBridge.isDark ? "#181822" : "#FFFFFF"
                            ctx.fillRect(1, 1, w - 2, barH)

                            // Mini workstation window scaled by k
                            var ww = Math.round(w * (0.48 + k * 0.34))
                            var wh = Math.round((h - barH - 12) * (0.58 + k * 0.32))
                            var wx = Math.round((w - ww) * 0.5)
                            var wy = barH + Math.round((h - barH - wh) * 0.5)

                            ctx.fillStyle = oobeBridge.isDark ? "#1A1A25" : "#FFFFFF"
                            ctx.fillRect(wx, wy, ww, wh)
                            ctx.strokeStyle = scaleCard.selected ? "#D4AF37" : (oobeBridge.isDark ? "#2F2F3E" : "#D4D2CA")
                            ctx.strokeRect(wx + 0.5, wy + 0.5, ww - 1, wh - 1)

                            // Proportional content bars inside window
                            var lineH = Math.max(2, Math.round(2 + k * 3.2))
                            ctx.fillStyle = oobeBridge.isDark ? "#EAEAF0" : "#18181F"
                            ctx.fillRect(wx + 7, wy + 7, Math.round(ww * 0.52), lineH)
                            ctx.fillStyle = oobeBridge.isDark ? "#4C4C60" : "#B8B6AE"
                            ctx.fillRect(wx + 7, wy + 12 + lineH, Math.round(ww * 0.72), Math.max(2, lineH - 1))
                            ctx.fillRect(wx + 7, wy + 16 + lineH * 2, Math.round(ww * 0.44), Math.max(2, lineH - 1))
                        }
                    }

                    Text {
                        y: 114
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.label
                        color: scaleCard.selected ? oobeBridge.textPrimary : oobeBridge.textSecondary
                        font.family: oobeBridge.monoFont
                        font.pixelSize: 13
                        font.weight: scaleCard.selected ? Font.DemiBold : Font.Medium
                    }

                    MouseArea {
                        id: scMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: oobeBridge.setDisplayScale(modelData.val)
                    }
                }
            }
        }

        // Clean 2-Row Boxed Toggle Card (ZERO gray descriptions)
        Rectangle {
            width: parent.width
            height: 91
            radius: 10
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            Item {
                x: 0; y: 0
                width: parent.width
                height: 45

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: oobeBridge.isZh ? "护眼夜览" : "Night Light"
                        color: oobeBridge.textBody
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 13
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        visible: oobeBridge.nightLightEnabled
                        text: "4200K"
                        color: oobeBridge.textSecondary
                        font.family: oobeBridge.monoFont
                        font.pixelSize: 11
                    }

                    NukaSwitch {
                        checked: oobeBridge.nightLightEnabled
                        onToggled: oobeBridge.setNightLightEnabled(checked)
                    }
                }
            }

            Rectangle {
                x: 16; y: 45
                width: parent.width - 32
                height: 1
                color: oobeBridge.divider
            }

            Item {
                x: 0; y: 46
                width: parent.width
                height: 45

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: oobeBridge.isZh ? "高对比度" : "High Contrast"
                        color: oobeBridge.textBody
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 13
                    }

                    Item { Layout.fillWidth: true }

                    NukaSwitch {
                        checked: oobeBridge.highContrastEnabled
                        onToggled: oobeBridge.setHighContrastEnabled(checked)
                    }
                }
            }
        }
    }
}
