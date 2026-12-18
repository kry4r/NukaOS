import QtQuick
import QtQuick.Layouts

Item {
    id: root

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol
            x: 24
            y: 16
            width: Math.max(400, flick.width - 48)
            spacing: 18

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Appearance & Bar"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GoldButton {
                    text: "Apply Theme"
                    onClicked: settingsBridge.syncSystemTheme()
                }
            }

            // -------------------- THEME POLARITY --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: "THEME POLARITY"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    // Obsidian Dark Theme Card
                    Item {
                        id: darkCard
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 178
                        readonly property bool isDarkSelected: settingsBridge.themePolarity === "dark"

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 10
                                color: "#0D0D12"
                                border.width: darkCard.isDarkSelected ? 1.5 : 1
                                border.color: darkCard.isDarkSelected ? "#D4AF37" : (darkCardMouse.containsMouse ? "#383848" : "#262630")

                                Canvas {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        var w = width
                                        var h = height
                                        ctx.clearRect(0, 0, w, h)

                                        // Rounded clip path inside canvas (software-rasterizer safe)
                                        var r = 8
                                        ctx.beginPath()
                                        ctx.moveTo(r, 0)
                                        ctx.lineTo(w - r, 0)
                                        ctx.quadraticCurveTo(w, 0, w, r)
                                        ctx.lineTo(w, h - r)
                                        ctx.quadraticCurveTo(w, h, w - r, h)
                                        ctx.lineTo(r, h)
                                        ctx.quadraticCurveTo(0, h, 0, h - r)
                                        ctx.lineTo(0, r)
                                        ctx.quadraticCurveTo(0, 0, r, 0)
                                        ctx.closePath()
                                        ctx.save()
                                        ctx.clip()

                                        var bg = ctx.createLinearGradient(0, 0, w, h)
                                        bg.addColorStop(0, "#101016")
                                        bg.addColorStop(0.5, "#191922")
                                        bg.addColorStop(1, "#0B0B10")
                                        ctx.fillStyle = bg
                                        ctx.fillRect(0, 0, w, h)

                                        // Sculptural obsidian ribbon wave
                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.72)
                                        ctx.bezierCurveTo(w * 0.28, h * 0.32, w * 0.65, h * 0.85, w + 20, h * 0.25)
                                        ctx.lineTo(w + 20, h + 20)
                                        ctx.lineTo(-20, h + 20)
                                        ctx.closePath()
                                        var wave = ctx.createLinearGradient(0, h * 0.25, w, h)
                                        wave.addColorStop(0, "#23232F")
                                        wave.addColorStop(1, "#0E0E14")
                                        ctx.fillStyle = wave
                                        ctx.fill()

                                        // Subtle champagne gold highlight rim along wave
                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.72)
                                        ctx.bezierCurveTo(w * 0.28, h * 0.32, w * 0.65, h * 0.85, w + 20, h * 0.25)
                                        ctx.strokeStyle = "rgba(212, 175, 55, 0.32)"
                                        ctx.lineWidth = 1.25
                                        ctx.stroke()

                                        ctx.restore()
                                    }
                                }

                                // Mini desktop top bar
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 10
                                    height: 10
                                    radius: 4
                                    color: "#14141B"
                                    border.width: 1
                                    border.color: "#242430"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10
                                        height: 4
                                        radius: 2
                                        color: "#D4AF37"
                                    }
                                }

                                // Mini floating window
                                Rectangle {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: parent.width * 0.56
                                    height: parent.height * 0.62
                                    radius: 6
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: "#2B2B38"

                                    Rectangle {
                                        x: 8
                                        y: 12
                                        width: parent.width * 0.24
                                        height: parent.height - 22
                                        radius: 3
                                        color: "#1C1C26"
                                    }

                                    Rectangle {
                                        x: parent.width * 0.24 + 16
                                        y: 12
                                        width: parent.width * 0.62
                                        height: 10
                                        radius: 3
                                        color: "#23232F"
                                    }
                                }

                                // Centered gold active checkmark badge
                                Rectangle {
                                    visible: darkCard.isDarkSelected
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: "#D4AF37"

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "check-dark"
                                        size: 15
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Obsidian Dark"
                                color: darkCard.isDarkSelected ? "#F2F2F4" : "#9A9AA8"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: darkCard.isDarkSelected ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: darkCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.setThemePolarity("dark")
                        }
                    }

                    // Alabaster Light Theme Card
                    Item {
                        id: lightCard
                        Layout.fillWidth: true
                        Layout.preferredWidth: 100
                        implicitHeight: 178
                        readonly property bool isLightSelected: settingsBridge.themePolarity === "light"

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 10
                                color: "#ECECF0"
                                border.width: lightCard.isLightSelected ? 1.5 : 1
                                border.color: lightCard.isLightSelected ? "#D4AF37" : (lightCardMouse.containsMouse ? "#464658" : "#2D2D3A")

                                Canvas {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        var w = width
                                        var h = height
                                        ctx.clearRect(0, 0, w, h)

                                        var r = 8
                                        ctx.beginPath()
                                        ctx.moveTo(r, 0)
                                        ctx.lineTo(w - r, 0)
                                        ctx.quadraticCurveTo(w, 0, w, r)
                                        ctx.lineTo(w, h - r)
                                        ctx.quadraticCurveTo(w, h, w - r, h)
                                        ctx.lineTo(r, h)
                                        ctx.quadraticCurveTo(0, h, 0, h - r)
                                        ctx.lineTo(0, r)
                                        ctx.quadraticCurveTo(0, 0, r, 0)
                                        ctx.closePath()
                                        ctx.save()
                                        ctx.clip()

                                        var bg = ctx.createLinearGradient(0, 0, w, h)
                                        bg.addColorStop(0, "#F6F5F8")
                                        bg.addColorStop(0.55, "#E2E1E8")
                                        bg.addColorStop(1, "#D2D1DA")
                                        ctx.fillStyle = bg
                                        ctx.fillRect(0, 0, w, h)

                                        // Soft alabaster sculptural wave
                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.74)
                                        ctx.bezierCurveTo(w * 0.30, h * 0.34, w * 0.64, h * 0.86, w + 20, h * 0.24)
                                        ctx.lineTo(w + 20, h + 20)
                                        ctx.lineTo(-20, h + 20)
                                        ctx.closePath()
                                        var wave = ctx.createLinearGradient(0, h * 0.25, w, h)
                                        wave.addColorStop(0, "#FFFFFF")
                                        wave.addColorStop(1, "#D8D7E0")
                                        ctx.fillStyle = wave
                                        ctx.fill()

                                        ctx.beginPath()
                                        ctx.moveTo(-20, h * 0.74)
                                        ctx.bezierCurveTo(w * 0.30, h * 0.34, w * 0.64, h * 0.86, w + 20, h * 0.24)
                                        ctx.strokeStyle = "rgba(179, 139, 29, 0.48)"
                                        ctx.lineWidth = 1.4
                                        ctx.stroke()

                                        ctx.restore()
                                    }
                                }

                                // Mini light top bar
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 10
                                    height: 10
                                    radius: 4
                                    color: "#FFFFFF"
                                    border.width: 1
                                    border.color: "#D8D8E2"

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10
                                        height: 4
                                        radius: 2
                                        color: "#B38B1D"
                                    }
                                }

                                // Mini floating light window
                                Rectangle {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: parent.width * 0.56
                                    height: parent.height * 0.62
                                    radius: 6
                                    color: "#FFFFFF"
                                    border.width: 1
                                    border.color: "#D5D5DF"

                                    Rectangle {
                                        x: 8
                                        y: 12
                                        width: parent.width * 0.24
                                        height: parent.height - 22
                                        radius: 3
                                        color: "#F0F0F5"
                                    }

                                    Rectangle {
                                        x: parent.width * 0.24 + 16
                                        y: 12
                                        width: parent.width * 0.62
                                        height: 10
                                        radius: 3
                                        color: "#E8E8F0"
                                    }
                                }

                                Rectangle {
                                    visible: lightCard.isLightSelected
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 6
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: "#D4AF37"

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "check-dark"
                                        size: 15
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Alabaster Light"
                                color: lightCard.isLightSelected ? "#F2F2F4" : "#9A9AA8"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: lightCard.isLightSelected ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: lightCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsBridge.setThemePolarity("light")
                        }
                    }
                }
            }

            // -------------------- SURFACE & ACCENT --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "SURFACE & ACCENT"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: surfaceCol.implicitHeight

                    ColumnLayout {
                        id: surfaceCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Accent Gold
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Accent Gold"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitWidth: accentRow.implicitWidth + 16
                                    implicitHeight: 26
                                    radius: 6
                                    color: "#1B1B24"
                                    border.width: 1
                                    border.color: "#2C2C3A"

                                    RowLayout {
                                        id: accentRow
                                        anchors.centerIn: parent
                                        spacing: 7

                                        Rectangle {
                                            width: 13
                                            height: 13
                                            radius: 3
                                            color: settingsBridge.accentGold
                                            border.width: 1
                                            border.color: "#E8CC70"
                                        }

                                        Text {
                                            text: settingsBridge.accentGold
                                            color: "#E0E0EA"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // Window Opacity
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Text {
                                    text: "Window Opacity"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSlider {
                                    Layout.preferredWidth: 186
                                    from: 70
                                    to: 100
                                    stepSize: 1
                                    value: settingsBridge.windowOpacity
                                    onMoved: settingsBridge.setWindowOpacity(Math.round(value))
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: settingsBridge.windowOpacity + "%"
                                    color: "#D2D2DE"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 11
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        // Corner Radius
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Corner Radius"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSegmented {
                                    options: [
                                        { label: "8px", value: "8" },
                                        { label: "12px", value: "12" },
                                        { label: "16px", value: "16" }
                                    ]
                                    currentValue: String(settingsBridge.cornerRadius)
                                    itemPaddingH: 12
                                    onSelected: function(val) { settingsBridge.setCornerRadius(parseInt(val, 10)) }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- TOP BAR & SYSTEM --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "TOP BAR & SYSTEM"
                    color: "#8A8A9A"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: barCol.implicitHeight

                    ColumnLayout {
                        id: barCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Proxy Status Capsule"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                NukaSwitch {
                                    checked: settingsBridge.proxyCapsuleEnabled
                                    onToggled: settingsBridge.setProxyCapsuleEnabled(checked)
                                }
                            }
                        }

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 14
                        }

                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 46

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16

                                Text {
                                    text: "Sync SDDM & Limine Theme"
                                    color: "#E8E8F0"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                GhostButton {
                                    text: "Sync System"
                                    compact: true
                                    implicitHeight: 28
                                    onClicked: settingsBridge.syncSystemTheme()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
