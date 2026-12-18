import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: root.bgStart

    readonly property bool isLight: String(config.Mode || "dark").toLowerCase() === "light"
    readonly property color bgStart: config.BgStart || (isLight ? "#F6F5F1" : "#09090D")
    readonly property color bgMid: config.BgMid || (isLight ? "#EFECE6" : "#111117")
    readonly property color bgEnd: config.BgEnd || (isLight ? "#E6E2D9" : "#191922")
    readonly property color textPrimary: config.TextPrimary || (isLight ? "#18181E" : "#F2F2F6")
    readonly property color textMuted: config.TextMuted || (isLight ? "#6B6A76" : "#9697A6")
    readonly property color ctaBg: isLight ? "#18181F" : "#F2F2F7"
    readonly property color ctaFg: isLight ? "#FFFFFF" : "#111117"
    readonly property int radiusLg: Number(config.RadiusLg) || 20
    readonly property string fontFamily: config.FontFamily || "Inter"
    readonly property string bgSource: config.Background || (isLight ? "assets/nuka-alabaster.jpg" : "assets/nuka-obsidian.jpg")
    readonly property string avatarSource: isLight
        ? (config.LogoLight || "assets/nuka-avatar-light.png")
        : (config.LogoDark || "assets/nuka-avatar-dark.png")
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

    // ==================== LAYER 0: ADAPTIVE OBSIDIAN / ALABASTER WALLPAPER ====================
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
        }

        // Subtle atmospheric veil matching Hyprlock brightness balance
        Rectangle {
            anchors.fill: parent
            color: root.isLight ? Qt.rgba(0.985, 0.980, 0.968, 0.22) : Qt.rgba(0.035, 0.035, 0.052, 0.28)
        }
    }

    // ==================== TOP-LEFT SUBTLE FLAT LOGO + NUKAOS ====================
    RowLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 16
        anchors.leftMargin: 20
        spacing: 8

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
            color: root.isLight ? "#2A2A34" : "#D4D4DE"
            font.family: root.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }

    // ==================== TOP-RIGHT MINIMAL UTILITY BAR ====================
    RowLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.rightMargin: 20
        spacing: 8

        // Keyboard Layout
        Rectangle {
            implicitWidth: kbTxt.implicitWidth + 14
            implicitHeight: 26
            radius: 7
            color: kbArea.containsMouse
                ? (root.isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.09))
                : "transparent"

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

        // Sleep (vector moon)
        Rectangle {
            width: 26
            height: 26
            radius: 7
            color: sleepArea.containsMouse
                ? (root.isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.09))
                : "transparent"

            Canvas {
                anchors.centerIn: parent
                width: 14
                height: 14
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = root.isLight ? "#383844" : "#D4D4DE"
                    ctx.lineWidth = 1.4
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.arc(7.6, 7.2, 4.8, 0.55 * Math.PI, 1.85 * Math.PI, false)
                    ctx.quadraticCurveTo(6.0, 5.2, 9.2, 11.2)
                    ctx.stroke()
                }
            }

            MouseArea {
                id: sleepArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof sddm !== "undefined" && sddm && sddm.canSuspend) sddm.suspend()
            }
        }

        // Reboot (vector circular arrow)
        Rectangle {
            width: 26
            height: 26
            radius: 7
            color: rebootArea.containsMouse
                ? (root.isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.09))
                : "transparent"

            Canvas {
                anchors.centerIn: parent
                width: 14
                height: 14
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = root.isLight ? "#383844" : "#D4D4DE"
                    ctx.lineWidth = 1.4
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.arc(7, 7, 4.4, -0.35 * Math.PI, 1.35 * Math.PI, false)
                    ctx.stroke()
                    ctx.beginPath()
                    ctx.moveTo(9.0, 2.0)
                    ctx.lineTo(10.8, 4.0)
                    ctx.lineTo(8.3, 4.6)
                    ctx.stroke()
                }
            }

            MouseArea {
                id: rebootArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (typeof sddm !== "undefined" && sddm && sddm.canReboot) sddm.reboot()
            }
        }

        // Power Off (vector power glyph)
        Rectangle {
            width: 26
            height: 26
            radius: 7
            color: powerArea.containsMouse
                ? (root.isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.09))
                : "transparent"

            Canvas {
                anchors.centerIn: parent
                width: 14
                height: 14
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = root.isLight ? "#383844" : "#D4D4DE"
                    ctx.lineWidth = 1.4
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(7, 2.2)
                    ctx.lineTo(7, 6.4)
                    ctx.stroke()
                    ctx.beginPath()
                    ctx.arc(7, 7.6, 4.3, -0.26 * Math.PI, 1.26 * Math.PI, false)
                    ctx.stroke()
                }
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
        anchors.topMargin: Math.round(parent.height * 0.14)
        spacing: 4

        Text {
            id: clockText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textPrimary
            font.family: root.fontFamily
            font.pixelSize: 64
            font.weight: Font.Light
            text: root.previewTime.length > 0 ? root.previewTime : Qt.formatTime(new Date(), "HH:mm")
        }

        Text {
            id: dateText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textMuted
            font.family: root.fontFamily
            font.pixelSize: 14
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

    // ==================== TRANSLUCENT LIQUID-GLASS AUTH CARD ====================
    Item {
        id: cardContainer
        width: 310
        height: root.errorText.length > 0 ? 290 : 268
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 36

        // Soft multi-layer ambient shadow
        Rectangle {
            anchors.fill: parent
            anchors.margins: -18
            anchors.topMargin: -4
            anchors.bottomMargin: -24
            radius: root.radiusLg + 18
            color: root.isLight ? Qt.rgba(0.12, 0.11, 0.09, 0.022) : Qt.rgba(0, 0, 0, 0.16)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -11
            anchors.topMargin: -2
            anchors.bottomMargin: -15
            radius: root.radiusLg + 11
            color: root.isLight ? Qt.rgba(0.12, 0.11, 0.09, 0.028) : Qt.rgba(0, 0, 0, 0.20)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -5
            anchors.topMargin: -1
            anchors.bottomMargin: -8
            radius: root.radiusLg + 5
            color: root.isLight ? Qt.rgba(0.12, 0.11, 0.09, 0.032) : Qt.rgba(0, 0, 0, 0.24)
        }

        Rectangle {
            id: loginCard
            anchors.fill: parent
            radius: root.radiusLg
            color: root.isLight ? Qt.rgba(0.980, 0.976, 0.965, 0.84) : Qt.rgba(0.078, 0.078, 0.110, 0.78)
            border.width: 1
            border.color: root.isLight ? Qt.rgba(0.09, 0.09, 0.12, 0.09) : Qt.rgba(1, 1, 1, 0.13)

            // Whisper-thin top specular highlight
            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.left: parent.left
                anchors.leftMargin: 22
                anchors.right: parent.right
                anchors.rightMargin: 22
                height: 1
                color: root.isLight ? Qt.rgba(1, 1, 1, 0.80) : Qt.rgba(1, 1, 1, 0.14)
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 30
                anchors.rightMargin: 30
                anchors.topMargin: 30
                anchors.bottomMargin: 26
                spacing: 0

                // Crisp Retina Circular Adaptive Nuka Avatar Medallion
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    width: 86
                    height: 86

                    Rectangle {
                        anchors.fill: parent
                        radius: 43
                        clip: true
                        color: root.isLight ? "#EFECE6" : "#191A24"

                        Image {
                            anchors.fill: parent
                            sourceSize: Qt.size(256, 256)
                            source: root.avatarSource
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            mipmap: true
                        }
                    }

                    // Crisp hairline ring over avatar edge
                    Rectangle {
                        anchors.fill: parent
                        radius: 43
                        color: "transparent"
                        border.width: 1
                        border.color: root.isLight ? Qt.rgba(0.09, 0.09, 0.12, 0.11) : Qt.rgba(1, 1, 1, 0.14)
                    }
                }

                Item { Layout.preferredHeight: 16 }

                // Clean Username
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

                Item { Layout.preferredHeight: 20 }

                // Full-Pill Frosted Password Field + Monochrome Circular Arrow Submit Button
                Rectangle {
                    id: pwdBox
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 20
                    color: root.isLight ? Qt.rgba(1, 1, 1, 0.84) : Qt.rgba(0.063, 0.063, 0.086, 0.66)
                    border.width: 1
                    border.color: passwordField.activeFocus
                        ? (root.isLight ? Qt.rgba(0.09, 0.09, 0.12, 0.24) : Qt.rgba(1, 1, 1, 0.28))
                        : (root.isLight ? Qt.rgba(0.09, 0.09, 0.12, 0.12) : Qt.rgba(1, 1, 1, 0.14))

                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 6
                        spacing: 8

                        TextInput {
                            id: passwordField
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "\u2022"
                            color: root.textPrimary
                            selectionColor: root.isLight ? "#D8D6CE" : "#3A3C4C"
                            font.family: root.fontFamily
                            font.pixelSize: 13
                            font.letterSpacing: 1.0
                            clip: true
                            focus: true
                            Keys.onReturnPressed: root.submitLogin()
                            Keys.onEnterPressed: root.submitLogin()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: passwordField.text.length === 0
                                text: "Enter password"
                                color: root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 13
                                font.letterSpacing: 0
                            }
                        }

                        // Crisp Monochrome Circular Submit Arrow Button
                        Rectangle {
                            id: submitBtn
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 14
                            color: root.ctaBg
                            opacity: submitMouse.pressed ? 0.82 : (submitMouse.containsMouse ? 0.94 : 1.0)

                            Canvas {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = root.ctaFg
                                    ctx.lineWidth = 1.7
                                    ctx.lineCap = "round"
                                    ctx.lineJoin = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(2.4, 6)
                                    ctx.lineTo(9.6, 6)
                                    ctx.moveTo(6.4, 2.8)
                                    ctx.lineTo(9.6, 6)
                                    ctx.lineTo(6.4, 9.2)
                                    ctx.stroke()
                                }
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
                    color: root.isLight ? "#C63F3F" : "#E07272"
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
        anchors.leftMargin: 20
        anchors.bottomMargin: 18
        height: 28
        width: sessTxt.implicitWidth + 22
        radius: 14
        color: sessMouse.containsMouse
            ? (root.isLight ? Qt.rgba(0.98, 0.976, 0.965, 0.92) : Qt.rgba(0.11, 0.11, 0.15, 0.85))
            : (root.isLight ? Qt.rgba(0.98, 0.976, 0.965, 0.74) : Qt.rgba(0.08, 0.08, 0.11, 0.72))
        border.width: 1
        border.color: root.isLight ? Qt.rgba(0, 0, 0, 0.09) : Qt.rgba(1, 1, 1, 0.12)

        Text {
            id: sessTxt
            anchors.centerIn: parent
            text: root.currentSessionName()
            color: root.isLight ? "#2A2A34" : "#C4C4D0"
            font.family: root.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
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
