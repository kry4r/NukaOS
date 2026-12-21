import QtQuick
import QtQuick.Layouts

// NukaOS First-Boot Welcome Wizard — Step 7/7 ("Ready for Work" / "准备就绪")
// Faithfully implements docs/design/v3-evolution/06-oobe-ready-alabaster.jpg
// in 1:1 Alabaster Light <-> Obsidian Dark architectural symmetry.
Item {
    id: root

    Column {
        width: 632
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -4
        spacing: 24

        // ==================== CONCENTRIC CERAMIC MEDALLION HERO ====================
        Column {
            width: parent.width
            spacing: 14

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 88
                height: 88

                // Analytical soft ambient shadow beneath medallion
                NukaSdfShadow {
                    x: -spread
                    y: -spread + 4
                    targetWidth: 88
                    targetHeight: 88
                    radius: 44
                    spread: 14
                    shadowColor: oobeBridge.isDark ? "#000000" : "#222018"
                    shadowOpacity: oobeBridge.isDark ? 0.50 : 0.11
                }

                // Outer porcelain / obsidian ring
                Rectangle {
                    anchors.fill: parent
                    radius: 44
                    color: oobeBridge.isDark ? "#1C1C26" : "#FFFFFF"
                    border.width: 1
                    border.color: oobeBridge.isDark ? "#2C2C3A" : "#E6E4DC"
                }

                // Middle recessed stone / matte ring
                Rectangle {
                    anchors.centerIn: parent
                    width: 74
                    height: 74
                    radius: 37
                    color: oobeBridge.isDark ? "#14141C" : "#F3F2EC"
                }

                // Restrained Champagne-Gold hairline accent ring (<= 2% area)
                Rectangle {
                    anchors.centerIn: parent
                    width: 68
                    height: 68
                    radius: 34
                    color: "transparent"
                    border.width: 1
                    border.color: oobeBridge.isDark ? "#99D4AF37" : "#A8B59030"
                }

                // Inner elevated ceramic core disc
                Rectangle {
                    anchors.centerIn: parent
                    width: 56
                    height: 56
                    radius: 28
                    color: oobeBridge.isDark ? "#1A1A24" : "#FFFFFF"
                    border.width: 1
                    border.color: oobeBridge.isDark ? "#272736" : "#EAE8E1"

                    Image {
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        sourceSize: Qt.size(64, 64)
                        source: oobeBridge.logoUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: oobeBridge.tr("ready_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
                font.family: oobeBridge.uiFont
                font.pixelSize: 24
                font.weight: Font.Bold
            }
        }

        // ==================== ELEVATED 2x3 SHORTCUT CARDS WITH PBT KEYCAPS ====================
        Grid {
            width: parent.width
            columns: 2
            columnSpacing: 14
            rowSpacing: 11

            Repeater {
                model: oobeBridge.shortcuts
                delegate: Item {
                    required property var modelData
                    required property int index
                    readonly property bool done: Boolean(modelData.tried)
                    width: 309
                    height: 48

                    // Subtle analytical card elevation shadow
                    NukaSdfShadow {
                        x: -spread
                        y: -spread + 2
                        targetWidth: parent.width
                        targetHeight: parent.height
                        radius: 10
                        spread: 7
                        shadowColor: oobeBridge.isDark ? "#000000" : "#1A1812"
                        shadowOpacity: oobeBridge.isDark ? 0.34 : 0.06
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: done
                               ? oobeBridge.statusOkBg
                               : (scMouse.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgSurface)
                        border.width: 1
                        border.color: done
                                      ? oobeBridge.statusOkBorder
                                      : (scMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border)

                        // Left: 28x28 soft icon tile + crisp label
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28
                                height: 28
                                radius: 7
                                color: oobeBridge.isDark ? "#12121A" : "#F5F4F0"
                                border.width: 1
                                border.color: oobeBridge.isDark ? "#232330" : "#EAE8E1"

                                Image {
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    sourceSize: Qt.size(28, 28)
                                    source: oobeBridge.iconUrl(modelData.icon || "sliders", oobeBridge.themeKey)
                                    smooth: true
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.action
                                color: done ? oobeBridge.statusOk : oobeBridge.textPrimary
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }
                        }

                        // Right: Sculpted tactile PBT mechanical keycaps (with 2px lower bevel depth, zero `+` noise)
                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 11
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            // Modifier Keycap
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: modText.implicitWidth + 16
                                height: 26

                                // Keycap lower bevel rim
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: oobeBridge.isDark ? "#0A0A0F" : "#DCDBD4"
                                }

                                // Keycap top face
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    height: parent.height - 2
                                    radius: 5.5
                                    color: oobeBridge.isDark ? "#1D1D28" : "#FAF9F6"
                                    border.width: 1
                                    border.color: oobeBridge.isDark ? "#2E2E3E" : "#E0DED6"

                                    Text {
                                        id: modText
                                        anchors.centerIn: parent
                                        text: modelData.mod
                                        color: oobeBridge.textSecondary
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            // Primary Keycap
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(26, keyText.implicitWidth + 16)
                                height: 26

                                // Keycap lower bevel rim
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: oobeBridge.isDark ? "#0A0A0F" : "#DCDBD4"
                                }

                                // Keycap top face
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    height: parent.height - 2
                                    radius: 5.5
                                    color: oobeBridge.isDark ? "#1D1D28" : "#FAF9F6"
                                    border.width: 1
                                    border.color: oobeBridge.isDark ? "#2E2E3E" : "#E0DED6"

                                    Text {
                                        id: keyText
                                        anchors.centerIn: parent
                                        text: modelData.key
                                        color: oobeBridge.textPrimary
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: scMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: oobeBridge.markTourStepDone(index)
                        }
                    }
                }
            }
        }
    }
}
