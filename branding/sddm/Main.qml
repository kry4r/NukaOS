import QtQuick
import QtQml.Models

Item {
    id: root
    width: 1280
    height: 720

    readonly property bool dark: String(config.Mode || "dark").toLowerCase() !== "light"
    readonly property string uiFont: config.FontFamily || "Inter"
    readonly property color ink: config.TextPrimary || (dark ? "#F2F2F4" : "#121216")
    readonly property color muted: config.TextMuted || (dark ? "#AFB1BC" : "#575763")
    readonly property color edge: dark ? "#42FFFFFF" : "#260F1018"
    readonly property color pill: dark ? "#C814151C" : "#DBFAFAFC"
    readonly property color hover: dark ? "#E431343C" : "#F0FFFFFF"
    readonly property bool compact: height < 580
    readonly property string emblem: dark ? (config.FlatLogoDark || "assets/nuka-logo-flat-dark.svg")
                                          : (config.FlatLogoLight || "assets/nuka-logo-flat-light.svg")

    // SDDM exposes QAbstractListModel roles. Never guess an account on first boot.
    Instantiator {
        id: users
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
            required property string icon
        }
    }
    Instantiator {
        id: sessions
        model: sessionModel
        delegate: QtObject { required property string name }
    }
    property int userIndex: Math.max(0, userModel.lastIndex)
    property int sessionIndex: Math.max(0, sessionModel.lastIndex)
    readonly property var account: users.count ? users.objectAt(Math.min(userIndex, users.count - 1)) : null
    readonly property var session: sessions.count ? sessions.objectAt(Math.min(sessionIndex, sessions.count - 1)) : null
    readonly property string username: account ? account.name : manualUser.text.trim()
    readonly property string picture: {
        if (!account || !account.icon) return ""
        // SDDM's generic faces/.face.icon must not replace the flat brand fallback.
        if (account.icon.endsWith("/faces/.face.icon")) return ""
        return account.icon
    }
    property string errorMessage: ""
    property bool submitting: false
    property date now: new Date()
    Timer {
        // Align to the minute, including the first partial minute.
        interval: Math.max(1, 60000 - (root.now.getTime() % 60000))
        running: !config.PreviewTime
        repeat: true
        onTriggered: root.now = new Date()
    }

    function selectNextUser() {
        if (submitting || users.count < 2) return
        password.clear()
        errorMessage = ""
        userIndex = (userIndex + 1) % users.count
        password.forceActiveFocus()
    }
    function login() {
        if (submitting) return
        if (!username || !session || !password.text) {
            errorMessage = !username ? qsTr("Enter your username") :
                           !session ? qsTr("No session available") : qsTr("Enter your password")
            return
        }
        submitting = true
        errorMessage = ""
        sddm.login(username, password.text, Math.min(sessionIndex, sessions.count - 1))
    }
    Connections {
        target: sddm
        function onLoginFailed() {
            root.submitting = false
            password.clear()
            root.errorMessage = qsTr("Incorrect username or password")
            password.forceActiveFocus()
        }
        function onLoginSucceeded() { password.clear() }
    }

    Rectangle {
        anchors.fill: parent
        color: root.dark ? "#090A0D" : "#F4F4F6"
        Image {
            anchors.fill: parent
            source: config.PreviewBackground || config.Background || (root.dark ? "assets/obsidian-glass.jpg" : "assets/nuka-alabaster.jpg")
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1600
        }
    }

    Item {
        width: Math.min(352, root.width - 36)
        height: root.compact ? 336 : 414
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.compact ? -21 : -13
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: config.PreviewTime || Qt.formatDateTime(root.now, "HH:mm")
            color: root.ink
            font.family: root.uiFont
            font.pixelSize: root.compact ? 44 : 76
            font.weight: Font.Light
        }
        Text {
            visible: !root.compact
            anchors.horizontalCenter: parent.horizontalCenter
            y: 95
            text: config.PreviewDate || Qt.formatDateTime(root.now, "dddd, MMMM d")
            color: root.dark ? "#CED0D6" : "#42424A"
            font.family: root.uiFont
            font.pixelSize: 16
        }
        NukaSdfShadow {
            anchors.centerIn: card
            anchors.verticalCenterOffset: 8
            targetWidth: card.width
            targetHeight: card.height
            radius: card.radius
            spread: 28
            shadowOpacity: root.dark ? 0.45 : 0.16
        }
        Rectangle {
            id: card
            width: parent.width
            height: 270
            anchors.bottom: parent.bottom
            radius: 24
            color: root.pill
            // Sample the small, pre-blurred desktop image once, without a live blur shader.
            Canvas {
                anchors.fill: parent
                property url texture: config.GlassGaussian || ("assets/glass/" + (root.dark ? "obsidian" : "alabaster") + "/gaussian.jpg")
                Component.onCompleted: loadImage(texture)
                onImageLoaded: requestPaint()
                property size screenSize: Qt.size(root.width, root.height)
                onScreenSizeChanged: requestPaint()
                onPaint: {
                    if (!isImageLoaded(texture)) return
                    var ctx = getContext("2d")
                    ctx.reset()
                    var pos = card.mapToItem(root, 0, 0)
                    var w = Math.max(root.width, root.height * 16/9), h = w * 9/16
                    ctx.beginPath()
                    ctx.roundedRect(0, 0, width, height, card.radius, card.radius)
                    ctx.clip()
                    ctx.drawImage(texture, (root.width - w)/2 - pos.x, (root.height - h)/2 - pos.y, w, h)
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                gradient: Gradient {
                    GradientStop { position: 0; color: root.dark ? "#A01E2027" : "#CCFCFCFE" }
                    GradientStop { position: 1; color: root.dark ? "#BF0D0F15" : "#DBEAE9E7" }
                }
                border.color: root.edge
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 29
                width: 84
                height: 84
                radius: 42
                color: root.dark ? "#282B33" : "#FAFAFC"
                border.color: root.edge
                Image {
                    anchors.centerIn: parent
                    width: 46
                    height: 46
                    sourceSize.width: 92
                    source: root.emblem
                    visible: !crop.ready
                }
                Image {
                    id: original
                    visible: false
                    source: root.picture
                    asynchronous: true
                    onStatusChanged: if (status === Image.Ready) crop.requestPaint()
                }
                Canvas {
                    id: crop
                    anchors.fill: parent
                    anchors.margins: 1
                    property url photo: root.picture
                    property url loadedPhoto
                    property bool ready: false
                    onPhotoChanged: {
                        ready = false
                        if (loadedPhoto.toString()) unloadImage(loadedPhoto)
                        loadedPhoto = photo
                        requestPaint()
                        if (photo.toString()) loadImage(photo)
                    }
                    onImageLoaded: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)
                        if (!photo.toString() || !isImageLoaded(photo)) return
                        if (original.status !== Image.Ready) return
                        var side = Math.min(original.implicitWidth, original.implicitHeight)
                        if (side <= 0) return
                        ctx.beginPath()
                        ctx.arc(width/2, height/2, width/2, 0, 2*Math.PI)
                        ctx.clip()
                        ctx.drawImage(photo, (original.implicitWidth-side)/2, (original.implicitHeight-side)/2, side, side, 0, 0, width, height)
                        ready = true
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: users.count > 1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectNextUser()
                }
            }
            Text {
                visible: !!root.account
                y: 125
                width: parent.width - 44
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.account ? (root.account.realName || root.username) + (users.count > 1 ? "  ›" : "") : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font.family: root.uiFont
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: root.ink
                MouseArea {
                    anchors.fill: parent
                    enabled: users.count > 1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectNextUser()
                }
            }
            TextInput {
                id: manualUser
                visible: !root.account
                enabled: !root.submitting
                anchors.horizontalCenter: parent.horizontalCenter
                y: 126
                width: parent.width - 64
                clip: true
                horizontalAlignment: Text.AlignHCenter
                font.family: root.uiFont
                font.pixelSize: 18
                color: root.ink
                onAccepted: password.forceActiveFocus()
                Text {
                    anchors.centerIn: parent
                    visible: !manualUser.text
                    text: qsTr("Username")
                    font: manualUser.font
                    color: root.muted
                }
            }
            Rectangle {
                id: field
                x: 29
                y: 177
                width: parent.width - 58
                height: 48
                radius: 15
                color: root.dark ? "#AD090A0E" : "#D9FFFFFF"
                border.color: password.activeFocus ? root.muted : root.edge
                TextInput {
                    id: password
                    objectName: "password"
                    anchors.fill: parent
                    anchors.leftMargin: 17
                    anchors.rightMargin: 52
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: root.uiFont
                    font.pixelSize: 15
                    color: root.ink
                    echoMode: TextInput.Password
                    readOnly: root.submitting
                    clip: true
                    onAccepted: root.login()
                    Keys.onEscapePressed: { clear(); root.errorMessage = "" }
                    Keys.onUpPressed: root.selectNextUser()
                    Keys.onDownPressed: root.selectNextUser()
                    Text {
                        visible: password.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Password")
                        font: password.font
                        color: root.muted
                    }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 34
                    radius: 17
                    color: root.dark ? "#ECEEF3" : "#FFFFFF"
                    opacity: root.submitting ? 0.5 : 1
                    Image { anchors.centerIn: parent; width: 18; height: 18; source: "icons/arrow-right.svg" }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.login()
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 234
                text: root.errorMessage
                font.family: root.uiFont
                font.pixelSize: 12
                color: root.dark ? "#FF9797" : "#A12332"
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: root.compact ? 12 : 24
        height: 38
        width: Math.min(root.width - 212, label.implicitWidth + 38)
        radius: 14
        border.color: root.edge
        color: sessionMouse.containsMouse ? root.hover : root.pill
        Text {
            id: label
            anchors.centerIn: parent
            width: parent.width - 24
            horizontalAlignment: Text.AlignHCenter
            text: root.session ? root.session.name + (sessions.count > 1 ? "    ›" : "") : qsTr("No session")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.ink
            font.family: root.uiFont
            font.pixelSize: 14
        }
        MouseArea {
            id: sessionMouse
            anchors.fill: parent
            enabled: sessions.count > 1 && !root.submitting
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.sessionIndex = (root.sessionIndex + 1) % sessions.count
        }
    }
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.compact ? 12 : 24
        spacing: 10
        Repeater {
            model: [
                { id: "sleep",  enabled: (sddm.canSuspend !== false) },
                { id: "reboot", enabled: (sddm.canReboot !== false) },
                { id: "power",  enabled: (sddm.canPowerOff !== false) }
            ]
            delegate: Rectangle {
                id: pwrBtn
                required property var modelData
                visible: modelData.enabled
                width: 38
                height: 38
                radius: 14
                color: pwrMa.containsMouse ? root.hover : root.pill
                border.color: root.edge

                Canvas {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.ink
                        ctx.lineWidth = 1.45
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        if (pwrBtn.modelData.id === "sleep") {
                            // Crisp crescent moon
                            ctx.beginPath()
                            ctx.arc(8.4, 8, 5.2, 0.35 * Math.PI, 1.65 * Math.PI, false)
                            ctx.arc(10.6, 6.4, 4.2, 1.48 * Math.PI, 0.48 * Math.PI, true)
                            ctx.closePath()
                            ctx.stroke()
                        } else if (pwrBtn.modelData.id === "reboot") {
                            // Crisp circular refresh arrow
                            ctx.beginPath()
                            ctx.arc(8, 8, 5.2, 0.25 * Math.PI, 1.82 * Math.PI, false)
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.moveTo(10.8, 2.5)
                            ctx.lineTo(13.0, 5.2)
                            ctx.lineTo(9.8, 5.5)
                            ctx.stroke()
                        } else {
                            // Crisp IEC power symbol
                            ctx.beginPath()
                            ctx.arc(8, 8.6, 5.1, -0.32 * Math.PI, 1.32 * Math.PI, false)
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.moveTo(8, 2.4)
                            ctx.lineTo(8, 7.6)
                            ctx.stroke()
                        }
                    }
                }

                MouseArea {
                    id: pwrMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (typeof sddm === "undefined" || !sddm) return
                        if (pwrBtn.modelData.id === "sleep" && typeof sddm.suspend === "function") sddm.suspend()
                        else if (pwrBtn.modelData.id === "reboot" && typeof sddm.reboot === "function") sddm.reboot()
                        else if (pwrBtn.modelData.id === "power" && typeof sddm.powerOff === "function") sddm.powerOff()
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (account) password.forceActiveFocus()
        else manualUser.forceActiveFocus()
    }
}
