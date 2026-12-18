import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    width: 1920
    height: 1080

    readonly property color bgStart: config.BgStart || "#08080A"
    readonly property color bgMid: config.BgMid || "#18181D"
    readonly property color bgEnd: config.BgEnd || "#2E2E36"
    readonly property color surface0: config.Surface0 || "#0D0D10"
    readonly property color surface1: config.Surface1 || "#1F1F26"
    readonly property color goldPrimary: config.GoldPrimary || "#D4AF37"
    readonly property color goldHigh: config.GoldHigh || "#F7E5A8"
    readonly property color textPrimary: config.TextPrimary || "#F2F2F4"
    readonly property color textMuted: config.TextMuted || "#9A9AA6"
    readonly property int radiusLg: Number(config.RadiusLg) || 14

    property string errorText: ""

    gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: root.bgStart }
        GradientStop { position: 0.58; color: root.bgMid }
        GradientStop { position: 1.0; color: root.bgEnd }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.errorText = "Authentication failed — check password"
            passwordField.text = ""
            passwordField.forceActiveFocus()
        }
    }

    // Minimal clock in upper center
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.12
        spacing: 6

        Text {
            id: clockText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.textPrimary
            font.pixelSize: 56
            font.weight: Font.Light
            text: Qt.formatTime(new Date(), "HH:mm")
        }

        Text {
            id: dateText
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.goldPrimary
            font.pixelSize: 15
            font.letterSpacing: 2.0
            text: Qt.formatDate(new Date(), "dddd · MMMM dd").toUpperCase()
        }

        Timer {
            interval: 1000
            running: true
            repeat: true
            onTriggered: {
                var now = new Date()
                clockText.text = Qt.formatTime(now, "HH:mm")
                dateText.text = Qt.formatDate(now, "dddd · MMMM dd").toUpperCase()
            }
        }
    }

    // Monochrome gradient frosted card with gold focus border
    Rectangle {
        id: loginCard
        width: 390
        height: 360
        radius: root.radiusLg
        anchors.centerIn: parent
        color: Qt.rgba(root.surface1.r, root.surface1.g, root.surface1.b, 0.88)
        border.width: 1
        border.color: passwordField.activeFocus ? root.goldPrimary : Qt.rgba(0.93, 0.93, 0.94, 0.16)

        Behavior on border.color {
            ColorAnimation { duration: 180 }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 16

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 72
                Layout.preferredHeight: 72
                source: "/usr/share/pixmaps/nukaos.svg"
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "NUKAOS"
                color: root.textPrimary
                font.pixelSize: 18
                font.letterSpacing: 5.0
                font.weight: Font.Medium
            }

            ComboBox {
                id: userSelector
                Layout.fillWidth: true
                model: userModel
                textRole: "name"
                currentIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
            }

            TextField {
                id: passwordField
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: "Password"
                color: root.textPrimary
                focus: true
                background: Rectangle {
                    radius: 8
                    color: root.surface0
                    border.width: 1
                    border.color: passwordField.activeFocus ? root.goldPrimary : Qt.rgba(1, 1, 1, 0.14)
                }
                Keys.onReturnPressed: sddm.login(userSelector.currentText, passwordField.text, sessionSelector.currentIndex)
                Keys.onEnterPressed: sddm.login(userSelector.currentText, passwordField.text, sessionSelector.currentIndex)
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                visible: root.errorText.length > 0
                text: root.errorText
                color: "#D96B6B"
                font.pixelSize: 12
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ComboBox {
                    id: sessionSelector
                    Layout.fillWidth: true
                    model: sessionModel
                    textRole: "name"
                    currentIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
                }

                Button {
                    text: "Sign In"
                    onClicked: sddm.login(userSelector.currentText, passwordField.text, sessionSelector.currentIndex)
                }
            }
        }
    }

    // Bottom subtle power actions
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        spacing: 24

        Button {
            text: "Reboot"
            flat: true
            onClicked: sddm.reboot()
        }
        Button {
            text: "Power Off"
            flat: true
            onClicked: sddm.powerOff()
        }
    }
}
