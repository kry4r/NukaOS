import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 720
    height: 570
    minimumWidth: 680
    minimumHeight: 540
    title: "Welcome to NukaOS"
    color: "#09090D"

    // Enabled only by render_preview.py to compose the 1280x720 desktop preview shot
    property bool previewBackdrop: false

    // ==================== OPTIONAL OFFSCREEN DESKTOP BACKDROP ====================
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: "#08080C"
        }

        Image {
            anchors.fill: parent
            source: oobeBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
            opacity: 0.90
        }

        Rectangle {
            anchors.fill: parent
            color: "#2205050A"
        }

        // Slim 28px Top Bar (preview frame matching desktop bar)
        Rectangle {
            id: previewBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 28
            color: "#EE0D0D13"

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: "#20202B"
            }

            // Left: Flat Nuka Logo + Workspace pills 1..5
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    sourceSize: Qt.size(48, 48)
                    source: oobeBridge.logoUrl
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    Repeater {
                        model: 5
                        delegate: Rectangle {
                            required property int index
                            readonly property bool active: index === 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: active ? 24 : 20
                            height: 18
                            radius: 9
                            color: active ? "#D4AF37" : "#1B1B24"
                            border.width: active ? 0 : 1
                            border.color: "#262633"

                            Text {
                                anchors.centerIn: parent
                                text: String(index + 1)
                                color: active ? "#111116" : "#868696"
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 11
                                font.weight: active ? Font.DemiBold : Font.Medium
                            }
                        }
                    }
                }
            }

            // Center: Crisp Clock
            Text {
                anchors.centerIn: parent
                text: "Fri Dec 18 · 15:00"
                color: "#E8E8F0"
                font.family: oobeBridge.uiFont
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            // Right: Minimal System Tray Icons
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    sourceSize: Qt.size(26, 26)
                    source: oobeBridge.iconUrl("wifi")
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    sourceSize: Qt.size(26, 26)
                    source: oobeBridge.iconUrl("volume")
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: 15
                    sourceSize: Qt.size(30, 30)
                    source: oobeBridge.iconUrl("battery")
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    sourceSize: Qt.size(24, 24)
                    source: oobeBridge.iconUrl("power")
                    opacity: 0.88
                    smooth: true
                }
            }
        }

        // Software-safe soft layered drop shadow behind centered wizard frame
        Rectangle {
            x: wizardFrame.x - 10
            y: wizardFrame.y - 6
            width: wizardFrame.width + 20
            height: wizardFrame.height + 22
            radius: 20
            color: "#38000000"
        }

        Rectangle {
            x: wizardFrame.x - 4
            y: wizardFrame.y - 2
            width: wizardFrame.width + 8
            height: wizardFrame.height + 10
            radius: 15
            color: "#4C000000"
        }
    }

    // ==================== MAIN MATTE OBSIDIAN WIZARD FRAME ====================
    Rectangle {
        id: wizardFrame
        x: win.previewBackdrop ? Math.round((win.width - width) / 2) : 0
        y: win.previewBackdrop ? 28 + Math.round((win.height - 28 - height) / 2) : 0
        width: win.previewBackdrop ? 720 : win.width
        height: win.previewBackdrop ? 570 : win.height
        radius: win.previewBackdrop ? 12 : 0
        color: "#13131A"
        border.width: win.previewBackdrop ? 1 : 0
        border.color: "#282834"

        // -------------------- Top Header Strip (64px) --------------------
        Item {
            id: headerStrip
            x: win.previewBackdrop ? 1 : 0
            y: win.previewBackdrop ? 1 : 0
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: 64

            // Flat Nuka Logo (top-left)
            Image {
                anchors.left: parent.left
                anchors.leftMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                sourceSize: Qt.size(64, 64)
                source: oobeBridge.logoUrl
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            // Centered 3-Step Pill Bar
            Row {
                anchors.centerIn: parent
                spacing: 10

                Repeater {
                    model: [
                        { step: 1, label: "1 · Theme" },
                        { step: 2, label: "2 · AI & Proxy" },
                        { step: 3, label: "3 · Ready" }
                    ]
                    delegate: Item {
                        required property var modelData
                        readonly property bool active: oobeBridge.currentStep === modelData.step
                        readonly property bool completed: oobeBridge.currentStep > modelData.step
                        width: pillLabel.implicitWidth + 28
                        height: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 15
                            color: active
                                   ? "#D4AF37"
                                   : (pillMouse.containsMouse ? "#232330" : "#1B1B25")
                            border.width: active ? 0 : 1
                            border.color: completed ? "#3B3420" : "#2A2A37"
                        }

                        Text {
                            id: pillLabel
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? "#111116" : (completed ? "#C6C6D4" : "#8E8E9E")
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: active ? Font.DemiBold : Font.Medium
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: oobeBridge.setCurrentStep(modelData.step)
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: "#242430"
            }
        }

        // -------------------- Center Step Content Stage --------------------
        Item {
            id: contentStage
            x: win.previewBackdrop ? 1 : 0
            y: headerStrip.y + headerStrip.height
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: parent.height - headerStrip.height - footerStrip.height - (win.previewBackdrop ? 2 : 0)

            StepTheme {
                anchors.fill: parent
                visible: oobeBridge.currentStep === 1
            }

            StepAiProxy {
                anchors.fill: parent
                visible: oobeBridge.currentStep === 2
            }

            StepReady {
                anchors.fill: parent
                visible: oobeBridge.currentStep === 3
            }

            // Subtle feedback toast banner
            Rectangle {
                visible: oobeBridge.toastMessage !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: toastText.implicitWidth + 24
                height: 28
                radius: 7
                color: "#1B1B26"
                border.width: 1
                border.color: oobeBridge.toastKind === "error"
                              ? "#7A343B"
                              : (oobeBridge.toastKind === "ok" ? "#4E411E" : "#303042")

                Text {
                    id: toastText
                    anchors.centerIn: parent
                    text: oobeBridge.toastMessage
                    color: "#EAEAF0"
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }
        }

        // -------------------- Bottom Footer Strip (62px) --------------------
        Item {
            id: footerStrip
            x: win.previewBackdrop ? 1 : 0
            anchors.bottom: parent.bottom
            anchors.bottomMargin: win.previewBackdrop ? 1 : 0
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: 62

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: "#242430"
            }

            // Left: Skip (Step 1) or Back (Step 2 & 3)
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Item {
                    width: leftBtnText.implicitWidth + 32
                    height: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: 7
                        color: leftBtnMouse.pressed ? "#232332" : (leftBtnMouse.containsMouse ? "#1E1E2B" : "#181822")
                        border.width: 1
                        border.color: leftBtnMouse.containsMouse ? "#424256" : "#2D2D3B"
                    }

                    Text {
                        id: leftBtnText
                        anchors.centerIn: parent
                        text: oobeBridge.currentStep === 1 ? "Skip" : "Back"
                        color: "#CACAD6"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: leftBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (oobeBridge.currentStep === 1) {
                                oobeBridge.skip()
                            } else {
                                oobeBridge.prevStep()
                            }
                        }
                    }
                }
            }

            // Right: Gold Primary CTA (Continue / Start Using NukaOS)
            Item {
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                width: primaryBtnText.implicitWidth + 36
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: primaryBtnMouse.pressed
                           ? "#C29D2B"
                           : (primaryBtnMouse.containsMouse ? "#E0BD49" : "#D4AF37")
                }

                Text {
                    id: primaryBtnText
                    anchors.centerIn: parent
                    text: oobeBridge.currentStep === 3 ? "Start Using NukaOS" : "Continue"
                    color: "#111116"
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: primaryBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oobeBridge.nextStep()
                }
            }
        }
    }
}
