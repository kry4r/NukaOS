import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 760
    height: 580
    minimumWidth: 720
    minimumHeight: 550
    title: oobeBridge.tr("app_title", oobeBridge.langKey)
    color: oobeBridge.bgWindow

    // Enabled only by render_preview.py to compose the 1280x720 desktop preview shot
    property bool previewBackdrop: false

    // ==================== OPTIONAL OFFSCREEN DESKTOP BACKDROP ====================
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: oobeBridge.bgBackdrop
        }

        Image {
            anchors.fill: parent
            source: oobeBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
            opacity: oobeBridge.isDark ? 0.90 : 0.96
        }

        Rectangle {
            anchors.fill: parent
            color: oobeBridge.bgBackdropTint
        }

        // Slim 28px Top Bar (preview frame matching desktop bar)
        Rectangle {
            id: previewBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 28
            color: oobeBridge.bgTopBar

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: oobeBridge.borderTopBar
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
                            color: active ? oobeBridge.gold : oobeBridge.bgPill
                            border.width: active ? 0 : 1
                            border.color: oobeBridge.border

                            Text {
                                anchors.centerIn: parent
                                text: String(index + 1)
                                color: active ? oobeBridge.goldFg : oobeBridge.textMuted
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
                color: oobeBridge.textPrimary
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
                    source: oobeBridge.iconUrl("wifi", oobeBridge.themeKey)
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    sourceSize: Qt.size(26, 26)
                    source: oobeBridge.iconUrl("volume", oobeBridge.themeKey)
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: 15
                    sourceSize: Qt.size(30, 30)
                    source: oobeBridge.iconUrl("battery", oobeBridge.themeKey)
                    opacity: 0.88
                    smooth: true
                }

                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    sourceSize: Qt.size(24, 24)
                    source: oobeBridge.iconUrl("power", oobeBridge.themeKey)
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
            color: oobeBridge.shadowOuter
        }

        Rectangle {
            x: wizardFrame.x - 4
            y: wizardFrame.y - 2
            width: wizardFrame.width + 8
            height: wizardFrame.height + 10
            radius: 15
            color: oobeBridge.shadowInner
        }
    }

    // ==================== MAIN REACTIVE WIZARD FRAME ====================
    Rectangle {
        id: wizardFrame
        x: win.previewBackdrop ? Math.round((win.width - width) / 2) : 0
        y: win.previewBackdrop ? 28 + Math.round((win.height - 28 - height) / 2) : 0
        width: win.previewBackdrop ? 760 : win.width
        height: win.previewBackdrop ? 580 : win.height
        radius: win.previewBackdrop ? 12 : 0
        color: oobeBridge.bgWizard
        border.width: win.previewBackdrop ? 1 : 0
        border.color: oobeBridge.border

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
                        { step: 1, key: "step_theme" },
                        { step: 2, key: "step_proxy" },
                        { step: 3, key: "step_ready" }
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
                                   ? oobeBridge.gold
                                   : (pillMouse.containsMouse ? oobeBridge.bgPillHover : oobeBridge.bgPill)
                            border.width: active ? 0 : 1
                            border.color: completed ? oobeBridge.borderCompleted : oobeBridge.border
                        }

                        Text {
                            id: pillLabel
                            anchors.centerIn: parent
                            text: oobeBridge.tr(modelData.key, oobeBridge.langKey)
                            color: active ? oobeBridge.goldFg : (completed ? oobeBridge.textBody : oobeBridge.textSecondary)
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
                color: oobeBridge.divider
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

            StepProxy {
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
                anchors.bottomMargin: 8
                width: toastText.implicitWidth + 24
                height: 28
                radius: 7
                color: oobeBridge.bgToast
                border.width: 1
                border.color: oobeBridge.toastKind === "error"
                              ? oobeBridge.statusDangerBorder
                              : (oobeBridge.toastKind === "ok" ? oobeBridge.goldTintBorder : oobeBridge.border)

                Text {
                    id: toastText
                    anchors.centerIn: parent
                    text: oobeBridge.toastMessage
                    color: oobeBridge.textBody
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
                color: oobeBridge.divider
            }

            // Left: Skip (Step 1) or Back (Steps 2 & 3)
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Item {
                    width: leftBtnText.implicitWidth + 32
                    height: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: 7
                        color: leftBtnMouse.pressed
                               ? oobeBridge.bgSurfacePressed
                               : (leftBtnMouse.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgSurface)
                        border.width: 1
                        border.color: leftBtnMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border
                    }

                    Text {
                        id: leftBtnText
                        anchors.centerIn: parent
                        text: oobeBridge.tr(oobeBridge.currentStep === 1 ? "skip" : "back", oobeBridge.langKey)
                        color: oobeBridge.textBody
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
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                width: primaryBtnText.implicitWidth + 36
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: primaryBtnMouse.pressed
                           ? oobeBridge.goldPressed
                           : (primaryBtnMouse.containsMouse ? oobeBridge.goldHover : oobeBridge.gold)
                }

                Text {
                    id: primaryBtnText
                    anchors.centerIn: parent
                    text: oobeBridge.tr(oobeBridge.currentStep === 3 ? "start_nukaos" : "continue", oobeBridge.langKey)
                    color: oobeBridge.goldFg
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
