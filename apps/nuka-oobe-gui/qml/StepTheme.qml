import QtQuick

Item {
    id: root

    Column {
        id: col
        width: 536
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -2
        spacing: 0

        // ==================== CENTERED TITLE ====================
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: oobeBridge.tr("welcome_title", oobeBridge.langKey)
            color: oobeBridge.textPrimary
            font.family: oobeBridge.uiFont
            font.pixelSize: 26
            font.weight: Font.Bold
        }

        Item { width: 1; height: 24 }

        // ==================== 2-COLUMN THEME CARDS ====================
        Row {
            width: parent.width
            height: 204
            spacing: 18

            // -------- Card 1: Obsidian Dark --------
            Item {
                id: darkCard
                width: 259
                height: 204
                readonly property bool selected: oobeBridge.themeMode === "dark"

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: darkCard.selected ? (oobeBridge.isDark ? oobeBridge.bgSurface : oobeBridge.bgSelected) : oobeBridge.bgSurface
                    border.width: darkCard.selected ? 1.5 : 1
                    border.color: darkCard.selected ? oobeBridge.gold : (darkMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border)
                }

                // Miniature Obsidian Dark Desktop Vector Preview
                Canvas {
                    id: darkPreview
                    x: 16
                    y: 16
                    width: parent.width - 32
                    height: 136
                    antialiasing: true
                    onPaint: {
                        var ctx = getContext("2d")
                        var w = width
                        var h = height
                        ctx.clearRect(0, 0, w, h)

                        function roundRectPath(rx, ry, rw, rh, rad) {
                            ctx.beginPath()
                            ctx.moveTo(rx + rad, ry)
                            ctx.lineTo(rx + rw - rad, ry)
                            ctx.quadraticCurveTo(rx + rw, ry, rx + rw, ry + rad)
                            ctx.lineTo(rx + rw, ry + rh - rad)
                            ctx.quadraticCurveTo(rx + rw, ry + rh, rx + rw - rad, ry + rh)
                            ctx.lineTo(rx + rad, ry + rh)
                            ctx.quadraticCurveTo(rx, ry + rh, rx, ry + rh - rad)
                            ctx.lineTo(rx, ry + rad)
                            ctx.quadraticCurveTo(rx, ry, rx + rad, ry)
                            ctx.closePath()
                        }

                        // Rounded screen clip (software-rasterizer safe)
                        ctx.save()
                        roundRectPath(0, 0, w, h, 7)
                        ctx.clip()

                        // Base obsidian gradient
                        var bg = ctx.createLinearGradient(0, 0, w, h)
                        bg.addColorStop(0, "#0E0E14")
                        bg.addColorStop(0.55, "#15151E")
                        bg.addColorStop(1, "#09090D")
                        ctx.fillStyle = bg
                        ctx.fillRect(0, 0, w, h)

                        // Sculptural silk wave 1 (lower left)
                        ctx.beginPath()
                        ctx.moveTo(-10, h * 0.60)
                        ctx.bezierCurveTo(w * 0.28, h * 0.88, w * 0.62, h * 0.42, w + 10, h * 0.72)
                        ctx.lineTo(w + 10, h + 10)
                        ctx.lineTo(-10, h + 10)
                        ctx.closePath()
                        var w1 = ctx.createLinearGradient(0, h * 0.45, w, h)
                        w1.addColorStop(0, "#20202C")
                        w1.addColorStop(1, "#0D0D13")
                        ctx.fillStyle = w1
                        ctx.fill()

                        // Sculptural silk wave 2 (upper right sheen)
                        ctx.beginPath()
                        ctx.moveTo(w * 0.45, -6)
                        ctx.bezierCurveTo(w * 0.62, h * 0.34, w * 0.80, h * 0.46, w + 10, h * 0.36)
                        ctx.lineTo(w + 10, -6)
                        ctx.closePath()
                        var w2 = ctx.createLinearGradient(w * 0.45, 0, w, h * 0.45)
                        w2.addColorStop(0, "#1E1E29")
                        w2.addColorStop(1, "#111118")
                        ctx.fillStyle = w2
                        ctx.fill()

                        // Subtle champagne gold highlight rim along silk waves
                        ctx.beginPath()
                        ctx.moveTo(-8, h * 0.64)
                        ctx.bezierCurveTo(w * 0.30, h * 0.90, w * 0.64, h * 0.45, w + 8, h * 0.56)
                        ctx.strokeStyle = "rgba(212, 175, 55, 0.38)"
                        ctx.lineWidth = 1.1
                        ctx.stroke()

                        // Miniature top bar (11px)
                        ctx.fillStyle = "rgba(14, 14, 20, 0.92)"
                        ctx.fillRect(0, 0, w, 12)
                        ctx.fillStyle = "rgba(255, 255, 255, 0.06)"
                        ctx.fillRect(0, 11.5, w, 0.7)

                        // Mini bar left logo dot + active gold workspace pill + inactive dots
                        ctx.fillStyle = "#D4AF37"
                        roundRectPath(6, 3.5, 5, 5, 1.2)
                        ctx.fill()
                        roundRectPath(15, 3.5, 10, 5, 2.5)
                        ctx.fill()
                        ctx.fillStyle = "#3A3A4A"
                        for (var d = 0; d < 3; d++) {
                            ctx.beginPath()
                            ctx.arc(31 + d * 7, 6, 2.1, 0, Math.PI * 2)
                            ctx.fill()
                        }
                        // Mini bar right tray indicators (inset clear of top-right selection badge)
                        ctx.fillStyle = "#6E6E80"
                        roundRectPath(w - 42, 4.5, 8, 3, 1.2)
                        ctx.fill()
                        roundRectPath(w - 31, 4.5, 5, 3, 1)
                        ctx.fill()
                        roundRectPath(w - 24, 4.5, 5, 3, 1)
                        ctx.fill()

                        // Back floating workstation window
                        var bx = 38, by = 28, bw = 122, bh = 78
                        ctx.fillStyle = "rgba(0, 0, 0, 0.45)"
                        roundRectPath(bx + 2, by + 3, bw, bh, 5)
                        ctx.fill()

                        ctx.fillStyle = "#181822"
                        roundRectPath(bx, by, bw, bh, 5)
                        ctx.fill()
                        ctx.strokeStyle = "#2E2E3C"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        // Back window top strip + sidebar
                        ctx.fillStyle = "#1F1F2B"
                        roundRectPath(bx + 1, by + 1, 34, bh - 2, 4)
                        ctx.fill()
                        ctx.fillStyle = "#292937"
                        ctx.fillRect(bx + 35, by + 1, 1, bh - 2)
                        ctx.fillRect(bx + 1, by + 13, bw - 2, 0.8)

                        // Window control dots
                        var dotColors = ["#C85A5A", "#D4AF37", "#4CA66B"]
                        for (var c = 0; c < 3; c++) {
                            ctx.fillStyle = dotColors[c]
                            ctx.beginPath()
                            ctx.arc(bx + 7 + c * 6, by + 7, 1.8, 0, Math.PI * 2)
                            ctx.fill()
                        }

                        // Mini sidebar lines (first one gold-accented)
                        ctx.fillStyle = "#D4AF37"
                        roundRectPath(bx + 6, by + 20, 4, 4, 1)
                        ctx.fill()
                        ctx.fillStyle = "#48485A"
                        roundRectPath(bx + 13, by + 21, 16, 2.5, 1)
                        ctx.fill()
                        for (var s = 1; s < 4; s++) {
                            ctx.fillStyle = "#323242"
                            roundRectPath(bx + 6, by + 20 + s * 10, 4, 4, 1)
                            ctx.fill()
                            roundRectPath(bx + 13, by + 21 + s * 10, 14, 2.5, 1)
                            ctx.fill()
                        }

                        // Front overlapping floating window
                        var fx = 100, fy = 56, fw = 84, fh = 60
                        ctx.fillStyle = "rgba(0, 0, 0, 0.55)"
                        roundRectPath(fx + 2, fy + 3, fw, fh, 5)
                        ctx.fill()

                        ctx.fillStyle = "#13131B"
                        roundRectPath(fx, fy, fw, fh, 5)
                        ctx.fill()
                        ctx.strokeStyle = "#323242"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        ctx.fillStyle = "#252532"
                        ctx.fillRect(fx + 1, fy + 12, fw - 2, 0.8)
                        for (var c2 = 0; c2 < 3; c2++) {
                            ctx.fillStyle = dotColors[c2]
                            ctx.beginPath()
                            ctx.arc(fx + 7 + c2 * 6, fy + 6.5, 1.7, 0, Math.PI * 2)
                            ctx.fill()
                        }

                        // Outer subtle screen edge hairline
                        roundRectPath(0.5, 0.5, w - 1, h - 1, 6.5)
                        ctx.strokeStyle = "rgba(255, 255, 255, 0.08)"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        ctx.restore()
                    }
                }

                // Gold active checkmark badge at top-right of mini preview
                Rectangle {
                    visible: darkCard.selected
                    x: darkPreview.x + darkPreview.width - 15
                    y: darkPreview.y - 6
                    width: 22
                    height: 22
                    radius: 11
                    color: oobeBridge.gold

                    Image {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        sourceSize: Qt.size(24, 24)
                        source: oobeBridge.iconUrl("check-dark", oobeBridge.themeKey)
                        smooth: true
                    }
                }

                Text {
                    y: 166
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: oobeBridge.tr("obsidian_dark", oobeBridge.langKey)
                    color: darkCard.selected ? oobeBridge.textPrimary : oobeBridge.textSecondary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: darkCard.selected ? Font.DemiBold : Font.Medium
                }

                MouseArea {
                    id: darkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oobeBridge.setThemeMode("dark")
                }
            }

            // -------- Card 2: Alabaster Light --------
            Item {
                id: lightCard
                width: 259
                height: 204
                readonly property bool selected: oobeBridge.themeMode === "light"

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: lightCard.selected ? (oobeBridge.isDark ? oobeBridge.bgSurface : oobeBridge.bgSelected) : oobeBridge.bgSurface
                    border.width: lightCard.selected ? 1.5 : 1
                    border.color: lightCard.selected ? oobeBridge.gold : (lightMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border)
                }

                // Miniature Alabaster Light Desktop Vector Preview
                Canvas {
                    id: lightPreview
                    x: 16
                    y: 16
                    width: parent.width - 32
                    height: 136
                    antialiasing: true
                    onPaint: {
                        var ctx = getContext("2d")
                        var w = width
                        var h = height
                        ctx.clearRect(0, 0, w, h)

                        function roundRectPath(rx, ry, rw, rh, rad) {
                            ctx.beginPath()
                            ctx.moveTo(rx + rad, ry)
                            ctx.lineTo(rx + rw - rad, ry)
                            ctx.quadraticCurveTo(rx + rw, ry, rx + rw, ry + rad)
                            ctx.lineTo(rx + rw, ry + rh - rad)
                            ctx.quadraticCurveTo(rx + rw, ry + rh, rx + rw - rad, ry + rh)
                            ctx.lineTo(rx + rad, ry + rh)
                            ctx.quadraticCurveTo(rx, ry + rh, rx, ry + rh - rad)
                            ctx.lineTo(rx, ry + rad)
                            ctx.quadraticCurveTo(rx, ry, rx + rad, ry)
                            ctx.closePath()
                        }

                        ctx.save()
                        roundRectPath(0, 0, w, h, 7)
                        ctx.clip()

                        // Base alabaster gradient
                        var bg = ctx.createLinearGradient(0, 0, w, h)
                        bg.addColorStop(0, "#F3F3F7")
                        bg.addColorStop(0.55, "#E4E4EC")
                        bg.addColorStop(1, "#D5D5DF")
                        ctx.fillStyle = bg
                        ctx.fillRect(0, 0, w, h)

                        // Sculptural alabaster wave 1
                        ctx.beginPath()
                        ctx.moveTo(-10, h * 0.62)
                        ctx.bezierCurveTo(w * 0.30, h * 0.88, w * 0.64, h * 0.42, w + 10, h * 0.72)
                        ctx.lineTo(w + 10, h + 10)
                        ctx.lineTo(-10, h + 10)
                        ctx.closePath()
                        var w1 = ctx.createLinearGradient(0, h * 0.45, w, h)
                        w1.addColorStop(0, "#FFFFFF")
                        w1.addColorStop(1, "#DCDCE5")
                        ctx.fillStyle = w1
                        ctx.fill()

                        // Subtle champagne gold highlight rim along alabaster silk
                        ctx.beginPath()
                        ctx.moveTo(-8, h * 0.66)
                        ctx.bezierCurveTo(w * 0.30, h * 0.90, w * 0.64, h * 0.46, w + 8, h * 0.56)
                        ctx.strokeStyle = "rgba(179, 139, 29, 0.45)"
                        ctx.lineWidth = 1.1
                        ctx.stroke()

                        // Miniature light top bar (11px)
                        ctx.fillStyle = "rgba(250, 250, 253, 0.95)"
                        ctx.fillRect(0, 0, w, 12)
                        ctx.fillStyle = "rgba(0, 0, 0, 0.08)"
                        ctx.fillRect(0, 11.5, w, 0.7)

                        // Mini bar left logo dot + active gold workspace pill + inactive dots
                        ctx.fillStyle = "#B38B1D"
                        roundRectPath(6, 3.5, 5, 5, 1.2)
                        ctx.fill()
                        roundRectPath(15, 3.5, 10, 5, 2.5)
                        ctx.fill()
                        ctx.fillStyle = "#C0C0CC"
                        for (var d = 0; d < 3; d++) {
                            ctx.beginPath()
                            ctx.arc(31 + d * 7, 6, 2.1, 0, Math.PI * 2)
                            ctx.fill()
                        }
                        // Mini bar right tray indicators (inset clear of top-right selection badge)
                        ctx.fillStyle = "#888898"
                        roundRectPath(w - 42, 4.5, 8, 3, 1.2)
                        ctx.fill()
                        roundRectPath(w - 31, 4.5, 5, 3, 1)
                        ctx.fill()
                        roundRectPath(w - 24, 4.5, 5, 3, 1)
                        ctx.fill()

                        // Back floating light window
                        var bx = 38, by = 28, bw = 122, bh = 78
                        ctx.fillStyle = "rgba(30, 30, 45, 0.10)"
                        roundRectPath(bx + 2, by + 3, bw, bh, 5)
                        ctx.fill()

                        ctx.fillStyle = "#FFFFFF"
                        roundRectPath(bx, by, bw, bh, 5)
                        ctx.fill()
                        ctx.strokeStyle = "#D4D4E0"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        ctx.fillStyle = "#F3F3F7"
                        roundRectPath(bx + 1, by + 1, 34, bh - 2, 4)
                        ctx.fill()
                        ctx.fillStyle = "#E4E4EE"
                        ctx.fillRect(bx + 35, by + 1, 1, bh - 2)
                        ctx.fillRect(bx + 1, by + 13, bw - 2, 0.8)

                        var dotColors = ["#E06868", "#D4AF37", "#52B574"]
                        for (var c = 0; c < 3; c++) {
                            ctx.fillStyle = dotColors[c]
                            ctx.beginPath()
                            ctx.arc(bx + 7 + c * 6, by + 7, 1.8, 0, Math.PI * 2)
                            ctx.fill()
                        }

                        ctx.fillStyle = "#B38B1D"
                        roundRectPath(bx + 6, by + 20, 4, 4, 1)
                        ctx.fill()
                        ctx.fillStyle = "#B8B8C6"
                        roundRectPath(bx + 13, by + 21, 16, 2.5, 1)
                        ctx.fill()
                        for (var s = 1; s < 4; s++) {
                            ctx.fillStyle = "#D2D2DE"
                            roundRectPath(bx + 6, by + 20 + s * 10, 4, 4, 1)
                            ctx.fill()
                            roundRectPath(bx + 13, by + 21 + s * 10, 14, 2.5, 1)
                            ctx.fill()
                        }

                        // Front overlapping light window
                        var fx = 100, fy = 56, fw = 84, fh = 60
                        ctx.fillStyle = "rgba(30, 30, 45, 0.14)"
                        roundRectPath(fx + 2, fy + 3, fw, fh, 5)
                        ctx.fill()

                        ctx.fillStyle = "#FFFFFF"
                        roundRectPath(fx, fy, fw, fh, 5)
                        ctx.fill()
                        ctx.strokeStyle = "#CFCFDA"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        ctx.fillStyle = "#E8E8F0"
                        ctx.fillRect(fx + 1, fy + 12, fw - 2, 0.8)
                        for (var c2 = 0; c2 < 3; c2++) {
                            ctx.fillStyle = dotColors[c2]
                            ctx.beginPath()
                            ctx.arc(fx + 7 + c2 * 6, fy + 6.5, 1.7, 0, Math.PI * 2)
                            ctx.fill()
                        }

                        roundRectPath(0.5, 0.5, w - 1, h - 1, 6.5)
                        ctx.strokeStyle = "rgba(0, 0, 0, 0.08)"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        ctx.restore()
                    }
                }

                // Gold active checkmark badge at top-right of mini preview
                Rectangle {
                    visible: lightCard.selected
                    x: lightPreview.x + lightPreview.width - 15
                    y: lightPreview.y - 6
                    width: 22
                    height: 22
                    radius: 11
                    color: oobeBridge.gold

                    Image {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        sourceSize: Qt.size(24, 24)
                        source: oobeBridge.iconUrl("check-dark", oobeBridge.themeKey)
                        smooth: true
                    }
                }

                Text {
                    y: 166
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: oobeBridge.tr("alabaster_light", oobeBridge.langKey)
                    color: lightCard.selected ? oobeBridge.textPrimary : oobeBridge.textSecondary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: lightCard.selected ? Font.DemiBold : Font.Medium
                }

                MouseArea {
                    id: lightMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oobeBridge.setThemeMode("light")
                }
            }
        }

        Item { width: 1; height: 22 }

        // ==================== 3-ROW BOXED TOGGLE CARD ====================
        Rectangle {
            width: parent.width
            height: 136
            radius: 9
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            // Row 1: 28px Top Bar Proxy Capsule
            Item {
                x: 0
                y: 0
                width: parent.width
                height: 45

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: oobeBridge.tr("toggle_proxy_capsule", oobeBridge.langKey)
                    color: oobeBridge.textBody
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.Normal
                }

                NukaSwitch {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    checked: oobeBridge.proxyCapsuleEnabled
                    onToggled: oobeBridge.setProxyCapsuleEnabled(checked)
                }
            }

            Rectangle {
                x: 16
                y: 45
                width: parent.width - 32
                height: 1
                color: oobeBridge.divider
            }

            // Row 2: Show Battery Percentage in Top Bar
            Item {
                x: 0
                y: 46
                width: parent.width
                height: 45

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: oobeBridge.tr("toggle_battery_pct", oobeBridge.langKey)
                    color: oobeBridge.textBody
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.Normal
                }

                NukaSwitch {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    checked: oobeBridge.batteryPercentEnabled
                    onToggled: oobeBridge.setBatteryPercentEnabled(checked)
                }
            }

            Rectangle {
                x: 16
                y: 90
                width: parent.width - 32
                height: 1
                color: oobeBridge.divider
            }

            // Row 3: Reduce Motion (Accessibility — Issue #16)
            Item {
                x: 0
                y: 91
                width: parent.width
                height: 45

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: oobeBridge.isZh ? "减弱动态效果" : "Reduce Motion"
                    color: oobeBridge.textBody
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.Normal
                }

                NukaSwitch {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    checked: oobeBridge.reduceMotionEnabled
                    onToggled: oobeBridge.setReduceMotionEnabled(checked)
                }
            }
        }
    }
}
