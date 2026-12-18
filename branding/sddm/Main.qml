import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: root.bgStart

    readonly property bool isLight: String(config.Mode || "dark").toLowerCase() === "light"
    readonly property color bgStart: config.BgStart || (isLight ? "#FAFAFC" : "#08080A")
    readonly property color bgMid: config.BgMid || (isLight ? "#EFEFF4" : "#121217")
    readonly property color bgEnd: config.BgEnd || (isLight ? "#E2E2EA" : "#1C1C23")
    readonly property color surface0: config.Surface0 || (isLight ? "#FFFFFF" : "#0B0B0F")
    readonly property color surface1: config.Surface1 || (isLight ? "#F6F6FA" : "#121217")
    readonly property color goldPrimary: config.GoldPrimary || (isLight ? "#B38B1D" : "#D4AF37")
    readonly property color goldHigh: config.GoldHigh || (isLight ? "#D4AF37" : "#F1D882")
    readonly property color textPrimary: config.TextPrimary || (isLight ? "#121216" : "#F2F2F4")
    readonly property color textMuted: config.TextMuted || (isLight ? "#626270" : "#8E8E9C")
    readonly property int radiusLg: Number(config.RadiusLg) || 12
    readonly property string fontFamily: config.FontFamily || "Inter"
    readonly property string bgSource: config.Background || "assets/wallpaper-obsidian-gold.jpg"
    readonly property string logoSource: isLight
        ? (config.LogoLight || "assets/nuka-logo-3d-light.png")
        : (config.LogoDark || "assets/nuka-logo-3d-dark.png")
    readonly property string flatLogoSource: isLight
        ? (config.FlatLogoLight || "assets/nuka-logo-flat-light.svg")
        : (config.FlatLogoDark || "assets/nuka-logo-flat-dark.svg")

    property int userIndex: (typeof userModel !== "undefined" && userModel && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int sessionIndex: (typeof sessionModel !== "undefined" && sessionModel && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property string errorText: ""
    property bool loggingIn: false
    property string previewTime: config.PreviewTime || ""
    property string previewDate: config.PreviewDate || ""
    property string previewPassword: config.PreviewPassword || ""

    function currentUserName() {
        if (typeof userModel === "undefined" || !userModel) return "uka"
        if (typeof userModel.userNameAt === "function") return userModel.userNameAt(root.userIndex)
        if (userHelper.currentText && userHelper.currentText.length > 0) return userHelper.currentText
        return "uka"
    }

    function currentSessionName() {
        if (typeof sessionModel === "undefined" || !sessionModel) return "Hyprland"
        if (typeof sessionModel.sessionNameAt === "function") return sessionModel.sessionNameAt(root.sessionIndex)
        if (sessionHelper.currentText && sessionHelper.currentText.length > 0) return sessionHelper.currentText
        return "Hyprland"
    }

    function currentKeyboardLayout() {
        if (typeof keyboard !== "undefined" && keyboard && keyboard.layouts && keyboard.layouts.length > 0) {
            var idx = keyboard.currentLayout >= 0 ? keyboard.currentLayout : 0
            var layout = keyboard.layouts[idx]
            if (layout && layout.shortName) return String(layout.shortName).toUpperCase()
        }
        return "US"
    }

    function submitLogin() {
        if (root.loggingIn) return
        root.errorText = ""
        root.loggingIn = true
        if (typeof sddm !== "undefined" && sddm) {
            sddm.login(root.currentUserName(), passwordField.text, root.sessionIndex)
        }
    }

    Component.onCompleted: {
        if (root.previewPassword.length > 0) {
            passwordField.text = root.previewPassword
        }
        passwordField.forceActiveFocus()
    }

    // Hidden model helpers for native SDDM QAbstractListModel bindings
    ComboBox {
        id: userHelper
        visible: false
        model: typeof userModel !== "undefined" ? userModel : null
        textRole: "name"
        currentIndex: root.userIndex
    }
    ComboBox {
        id: sessionHelper
        visible: false
        model: typeof sessionModel !== "undefined" ? sessionModel : null
        textRole: "name"
        currentIndex: root.sessionIndex
    }

    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        function onLoginFailed() {
            root.loggingIn = false
            root.errorText = "Incorrect password"
            passwordField.text = ""
            passwordField.forceActiveFocus()
        }
        function onLoginSucceeded() {
            root.loggingIn = false
            root.errorText = ""
        }
    }

    // ==================== LAYER 0: OBSIDIAN-GOLD WALLPAPER ====================
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: root.bgStart }
            GradientStop { position: 0.58; color: root.bgMid }
            GradientStop { position: 1.0; color: root.bgEnd }
        }

        Image {
            anchors.fill: parent
            source: root.bgSource
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
            visible: !root.isLight
        }

        Rectangle {
            anchors.fill: parent
            color: root.isLight ? Qt.rgba(0.98, 0.98, 0.99, 0.08) : Qt.rgba(0.03, 0.03, 0.04, 0.24)
        }
    }

    // ==================== TOP-LEFT SUBTLE 3D LOGO + NUKAOS ====================
    RowLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 14
        anchors.leftMargin: 18
        spacing: 7

        Image {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            sourceSize: Qt.size(32, 32)
            source: root.flatLogoSource
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Text {
            text: "NukaOS"
            color: root.isLight ? "#24242C" : "#D4D4DE"
            font.family: root.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    // ==================== TOP-RIGHT MINIMAL UTILITY BAR ====================
    RowLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.rightMargin: 18
        spacing: 8

        // Keyboard Layout
        Rectangle {
            implicitWidth: kbTxt.implicitWidth + 12
            implicitHeight: 24
            radius: 6
            color: kbArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

            Text {
                id: kbTxt
                anchors.centerIn: parent
                text: root.currentKeyboardLayout()
                color: root.isLight ? "#32323D" : "#D4D4DE"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
            }

            MouseArea {
                id: kbArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (typeof keyboard !== "undefined" && keyboard && keyboard.layouts && keyboard.layouts.length > 1) {
                        keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                    }
                }
            }
        }

        // Sleep / Suspend
        Rectangle {
            width: 24
            height: 24
            radius: 6
            color: sleepArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent"

            Image {
                anchors.centerIn: parent
                width: 15
                height: 15
                sourceSize: Qt.size(30, 30)
                source: "icons/sleep.svg"
                opacity: 0.84
            }

            MouseArea {
                id: sleepArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof sddm !== "undefined" && sddm && sddm.canSuspend) sddm.suspend()
            }
        }

        // Reboot
        Rectangle {
            width: 24
            height: 24
            radius: 6
            color: rebootArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent"

            Image {
                anchors.centerIn: parent
                width: 15
                height: 15
                sourceSize: Qt.size(30, 30)
                source: "icons/reboot.svg"
                opacity: 0.84
            }

            MouseArea {
                id: rebootArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof sddm !== "undefined" && sddm && sddm.canReboot) sddm.reboot()
            }
        }

        // Power Off
        Rectangle {
            width: 24
            height: 24
            radius: 6
            color: powerArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent"

            Image {
                anchors.centerIn: parent
                width: 15
                height: 15
                sourceSize: Qt.size(30, 30)
                source: "icons/power.svg"
                opacity: 0.84
            }

            MouseArea {
                id: powerArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof sddm !== "undefined" && sddm && sddm.canPowerOff) sddm.powerOff()
            }
        }
    }

    // ==================== UPPER-CENTER MINIMAL CLOCK ====================
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(parent.height * 0.13)
        spacing: 4

        Text {
            id: clockText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textPrimary
            font.family: root.fontFamily
            font.pixelSize: 54
            font.weight: Font.Light
            text: root.previewTime.length > 0 ? root.previewTime : Qt.formatTime(new Date(), "HH:mm")
        }

        Text {
            id: dateText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textMuted
            font.family: root.fontFamily
            font.pixelSize: 13
            font.weight: Font.Normal
            text: root.previewDate.length > 0 ? root.previewDate : Qt.formatDate(new Date(), "dddd, MMMM d")
        }

        Timer {
            interval: 1000
            running: root.previewTime.length === 0
            repeat: true
            onTriggered: {
                var now = new Date()
                clockText.text = Qt.formatTime(now, "HH:mm")
                dateText.text = Qt.formatDate(now, "dddd, MMMM d")
            }
        }
    }

    // ==================== SEAMLESS MATTE-OBSIDIAN LOGIN PANEL (NO FROSTED GLASS, ZERO GRAY HINTS) ====================
    Item {
        id: cardContainer
        width: 266
        height: root.errorText.length > 0 ? 270 : 250
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 22

        // Soft ambient shadow
        Rectangle {
            anchors.fill: parent
            anchors.margins: -10
            anchors.topMargin: -4
            anchors.bottomMargin: -16
            radius: root.radiusLg + 10
            color: Qt.rgba(0, 0, 0, 0.24)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            anchors.bottomMargin: -8
            radius: root.radiusLg + 4
            color: Qt.rgba(0, 0, 0, 0.32)
        }

        Rectangle {
            id: loginCard
            anchors.fill: parent
            radius: root.radiusLg
            color: root.isLight ? Qt.rgba(0.97, 0.97, 0.98, 0.96) : Qt.rgba(0.071, 0.071, 0.090, 0.95)
            border.width: 1
            border.color: root.isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.09)

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                anchors.topMargin: 26
                anchors.bottomMargin: 24
                spacing: 0

                // Circular 3D Nuka Avatar Medallion with 1.5px Brushed Gold Ring
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 82
                    height: 82
                    radius: 41
                    color: root.isLight ? "#FFFFFF" : "#0A0A0D"
                    border.width: 1.5
                    border.color: root.goldPrimary

                    Image {
                        anchors.centerIn: parent
                        width: 54
                        height: 54
                        sourceSize: Qt.size(160, 160)
                        source: root.logoSource
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                }

                Item { Layout.preferredHeight: 16 }

                // Clean Username (click cycles accounts when multiple exist; ZERO subtitle text below)
                Text {
                    id: userLabel
                    Layout.alignment: Qt.AlignHCenter
                    text: root.currentUserName()
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Medium

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: userHelper.count > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (userHelper.count > 1) {
                                root.userIndex = (root.userIndex + 1) % userHelper.count
                            }
                        }
                    }
                }

                Item { Layout.preferredHeight: 18 }

                // Gold-bordered Password Field with Integrated Circular Gold Arrow Submit Button
                Rectangle {
                    id: pwdBox
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 9
                    color: root.surface0
                    border.width: 1
                    border.color: passwordField.activeFocus || root.previewPassword.length > 0
                        ? Qt.rgba(root.goldPrimary.r, root.goldPrimary.g, root.goldPrimary.b, 0.72)
                        : Qt.rgba(1, 1, 1, 0.14)

                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 6
                        spacing: 6

                        TextInput {
                            id: passwordField
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "\u2022"
                            color: root.textPrimary
                            selectionColor: root.goldPrimary
                            font.family: root.fontFamily
                            font.pixelSize: 14
                            font.letterSpacing: 1.2
                            clip: true
                            focus: true
                            Keys.onReturnPressed: root.submitLogin()
                            Keys.onEnterPressed: root.submitLogin()
                        }

                        // Integrated Circular Champagne-Gold Submit Button
                        Rectangle {
                            id: submitBtn
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 12
                            color: submitMouse.pressed ? "#B58E22" : (submitMouse.containsMouse ? root.goldHigh : root.goldPrimary)

                            Image {
                                anchors.centerIn: parent
                                width: 13
                                height: 13
                                sourceSize: Qt.size(26, 26)
                                source: "icons/arrow-right.svg"
                            }

                            MouseArea {
                                id: submitMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submitLogin()
                            }
                        }
                    }
                }

                // Error line — hidden unless authentication actually fails
                Text {
                    visible: root.errorText.length > 0
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 10
                    text: root.errorText
                    color: "#E07272"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }

                Item { Layout.fillHeight: true }
            }
        }
    }

    // ==================== BOTTOM-LEFT QUIET SESSION PILL ====================
    Rectangle {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.bottomMargin: 16
        height: 26
        width: sessTxt.implicitWidth + 20
        radius: 7
        color: sessMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.071, 0.071, 0.090, 0.72)
        border.width: 1
        border.color: root.isLight ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.12)

        Text {
            id: sessTxt
            anchors.centerIn: parent
            text: root.currentSessionName()
            color: root.isLight ? "#24242C" : "#B8B8C4"
            font.family: root.fontFamily
            font.pixelSize: 11
            font.weight: Font.Normal
        }

        MouseArea {
            id: sessMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (sessionHelper.count > 1) {
                    root.sessionIndex = (root.sessionIndex + 1) % sessionHelper.count
                }
            }
        }
    }
}
