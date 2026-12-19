import QtQuick
import QtQuick.Layouts

// NukaOS SDDM Login Theme — Architectural Etched Matte Glass (Obsidian Dark & Alabaster Light)
// Uses 4x/8x/16x Multi-Scale Gaussian Pyramid + Bottom-Up Progressive Blur (0 per-frame shader cost)
Item {
    id: root
    width: 1280
    height: 720

    // Mode & Palette resolved reactively from SDDM `theme.conf` + `theme.conf.user`
    readonly property bool isDark: String(config.Mode || "dark").toLowerCase() !== "light"
    readonly property string uiFont: config.FontFamily || "Inter"

    readonly property color colBgFallback: isDark ? "#09090D" : "#F4F3EF"
    readonly property color colTextPrimary: config.TextPrimary || (isDark ? "#F4F4F8" : "#16161C")
    readonly property color colTextSecondary: isDark ? "#B8B9C6" : "#525260"
    readonly property color colTextMuted: config.TextMuted || (isDark ? "#8E90A0" : "#6C6C7A")
    readonly property color colGold: config.GoldPrimary || (isDark ? "#D4AF37" : "#9E7818")
    readonly property color colGoldSoft: isDark ? "#DEC377" : "#B38B1D"

    // Architectural etched matte glass tokens (flat, restrained, crisp 1px edges)
    readonly property color colCardVeil: isDark ? "#0D0D13" : "#F7F6F2"
    readonly property color colCardBorder: isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0.08, 0.08, 0.12, 0.12)
    readonly property color colCardTopLine: isDark ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.72)

    readonly property color colInputBg: isDark ? Qt.rgba(0.04, 0.04, 0.06, 0.56) : Qt.rgba(0.08, 0.08, 0.12, 0.06)
    readonly property color colInputBorder: isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0.08, 0.08, 0.12, 0.13)
    readonly property color colInputBorderFocus: isDark ? Qt.rgba(0.84, 0.71, 0.36, 0.70) : Qt.rgba(0.12, 0.12, 0.17, 0.36)

    readonly property color colPillVeil: isDark ? "#0F0F15" : "#F8F7F4"
    readonly property color colPillHover: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.06)
    readonly property color colPillBorder: isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.11)

    readonly property color colSubmitBg: isDark ? "#DFC481" : "#181920"
    readonly property color colSubmitHover: isDark ? "#EED79C" : "#2A2B35"
    readonly property color colSubmitFg: isDark ? "#121218" : "#FFFFFF"

    readonly property string glassVariant: isDark ? "obsidian" : "alabaster"
    readonly property string progressiveBgSource: config.ProgressiveBackground
        ? String(config.ProgressiveBackground)
        : ("assets/glass/" + glassVariant + "/progressive-bottom.jpg")
    readonly property string wallpaperSource: config.Background
        ? String(config.Background)
        : (isDark ? "assets/nuka-obsidian.jpg" : "assets/nuka-alabaster.jpg")
    readonly property string mip4Source: config.GlassMip4
        ? String(config.GlassMip4)
        : ("assets/glass/" + glassVariant + "/mip4.jpg")
    readonly property string mip8Source: config.GlassMip8
        ? String(config.GlassMip8)
        : ("assets/glass/" + glassVariant + "/mip8.jpg")
    readonly property string mip16Source: config.GlassMip16
        ? String(config.GlassMip16)
        : ("assets/glass/" + glassVariant + "/mip16.jpg")
    readonly property string gaussianSource: config.GlassGaussian
        ? String(config.GlassGaussian)
        : ("assets/glass/" + glassVariant + "/gaussian.jpg")
    readonly property string emblemSource: isDark
        ? (config.FlatLogoDark ? String(config.FlatLogoDark) : "assets/nuka-logo-flat-dark.svg")
        : (config.FlatLogoLight ? String(config.FlatLogoLight) : "assets/nuka-logo-flat-light.svg")

    property int selectedUserIndex: (typeof userModel !== "undefined" && userModel && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int selectedSessionIndex: (typeof sessionModel !== "undefined" && sessionModel && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property string errorMessage: ""
    property bool submitting: false
    property string currentTimeText: config.PreviewTime || Qt.formatDateTime(new Date(), "HH:mm")
    property string currentDateText: config.PreviewDate || Qt.formatDateTime(new Date(), "dddd, MMMM d")

    function activeUserName() {
        if (typeof userModel !== "undefined" && userModel) {
            if (typeof userModel.userNameAt === "function") {
                return userModel.userNameAt(selectedUserIndex)
            }
            if (userModel.lastUser) {
                return String(userModel.lastUser)
            }
        }
        return "uka"
    }

    function activeSessionName() {
        if (typeof sessionModel !== "undefined" && sessionModel) {
            if (typeof sessionModel.sessionNameAt === "function") {
                return sessionModel.sessionNameAt(selectedSessionIndex)
            }
        }
        return "Hyprland"
    }

    function cycleSession() {
        if (typeof sessionModel !== "undefined" && sessionModel && sessionModel.rowCount) {
            var total = typeof sessionModel.rowCount === "function" ? sessionModel.rowCount() : Number(sessionModel.rowCount || 1)
            if (total > 1) {
                selectedSessionIndex = (selectedSessionIndex + 1) % total
            }
        }
    }

    function triggerLogin() {
        if (submitting) return
        if (passwordField.text.length === 0) {
            errorMessage = "Enter your password"
            shakeAnim.restart()
            return
        }
        errorMessage = ""
        submitting = true
        if (typeof sddm !== "undefined" && sddm && typeof sddm.login === "function") {
            sddm.login(activeUserName(), passwordField.text, selectedSessionIndex)
        }
    }

    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        function onLoginFailed() {
            root.submitting = false
            root.errorMessage = "Incorrect password"
            passwordField.text = ""
            passwordField.forceActiveFocus()
            shakeAnim.restart()
        }
        function onLoginSucceeded() {
            root.submitting = false
            root.errorMessage = ""
        }
    }

    Timer {
        interval: 1000
        running: !config.PreviewTime
        repeat: true
        onTriggered: {
            var now = new Date()
            root.currentTimeText = Qt.formatDateTime(now, "HH:mm")
            root.currentDateText = Qt.formatDateTime(now, "dddd, MMMM d")
        }
    }

    // ==================== FULL-BLEED PROGRESSIVE-BLUR ARCHITECTURAL WALLPAPER ====================
    Rectangle {
        anchors.fill: parent
        color: root.colBgFallback
    }

    // Fallback sharp wallpaper (shown if pre-baked progressive-bottom.jpg is absent)
    Image {
        id: bgFallbackImage
        anchors.fill: parent
        source: root.wallpaperSource
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: false
    }

    // Bottom-up progressive blur (1x sharp top -> 4x -> 8x -> 16x velvety bottom horizon)
    Image {
        id: bgProgressiveImage
        anchors.fill: parent
        source: root.progressiveBgSource
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: false
        visible: status === Image.Ready
    }

    // Shared 4x / 8x / 16x Gaussian pyramid sources (total ~18 KiB on disk)
    Image { id: gaussImg; source: root.gaussianSource; visible: false; asynchronous: false; smooth: true; onStatusChanged: if (status === Image.Ready) root.repaintGlassSurfaces() }
    Image { id: mip16Img; source: root.mip16Source; visible: false; asynchronous: false; smooth: true; onStatusChanged: if (status === Image.Ready) root.repaintGlassSurfaces() }
    Image { id: mip8Img;  source: root.mip8Source;  visible: false; asynchronous: false; smooth: true; onStatusChanged: if (status === Image.Ready) root.repaintGlassSurfaces() }
    Image { id: mip4Img;  source: root.mip4Source;  visible: false; asynchronous: false; smooth: true; onStatusChanged: if (status === Image.Ready) root.repaintGlassSurfaces() }

    function repaintGlassSurfaces() {
        if (typeof cardGlassCanvas !== "undefined") cardGlassCanvas.requestPaint()
        if (typeof sessGlassCanvas !== "undefined") sessGlassCanvas.requestPaint()
    }

    onWidthChanged: repaintGlassSurfaces()
    onHeightChanged: repaintGlassSurfaces()

    // Subtle atmospheric calm keeping top clock crisp & lower dock poised
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.isDark ? Qt.rgba(0.02, 0.02, 0.04, 0.24) : Qt.rgba(1, 1, 1, 0.08) }
            GradientStop { position: 0.52; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0; color: root.isDark ? Qt.rgba(0.02, 0.02, 0.04, 0.36) : Qt.rgba(0.88, 0.87, 0.84, 0.18) }
        }
    }

    // ==================== CENTERED AIRY CLOCK + ARCHITECTURAL ETCHED GLASS CARD ====================
    ColumnLayout {
        id: centerColumn
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -14
        spacing: 26

        // 1. Minimal High-Craft Clock & Date Header
        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 4

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.currentTimeText
                color: root.colTextPrimary
                font.family: root.uiFont
                font.pixelSize: 68
                font.weight: Font.Light
                font.letterSpacing: 1.5
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.currentDateText
                color: root.colTextSecondary
                font.family: root.uiFont
                font.pixelSize: 15
                font.weight: Font.Normal
                font.letterSpacing: 0.3
            }
        }

        // 2. Architectural Etched Matte Glass Auth Card (324x270, crisp 16px radius, 4x/8x/16x pyramid)
        Item {
            id: cardHost
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 324
            Layout.preferredHeight: 270

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: authCard; property: "x"; to: -8; duration: 48 }
                NumberAnimation { target: authCard; property: "x"; to: 8; duration: 48 }
                NumberAnimation { target: authCard; property: "x"; to: -5; duration: 44 }
                NumberAnimation { target: authCard; property: "x"; to: 5; duration: 44 }
                NumberAnimation { target: authCard; property: "x"; to: 0; duration: 40 }
            }

            // Analytical Rounded-Box SDF Shadow (0 blur passes, 0 interior overdraw behind frosted glass)
            NukaSdfShadow {
                id: cardSdfShadow
                x: authCard.x - spread
                y: authCard.y - spread + shadowOffsetY
                targetWidth: authCard.width
                targetHeight: authCard.height
                radius: 16
                spread: 24
                shadowOffsetY: 8
                shadowColor: root.isDark ? "#040408" : "#12121A"
                shadowOpacity: root.isDark ? 0.42 : 0.14
            }

            // Etched Matte Glass Card Body
            Item {
                id: authCard
                x: 0
                y: 0
                width: parent.width
                height: parent.height

                // Pixel-aligned 4x/8x/16x Gaussian Multi-Scale Pyramid + Matte Veil + Crisp 1px Etched Border
                Canvas {
                    id: cardGlassCanvas
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    function drawAlignedMip(ctx, img, alpha, ox, oy) {
                        if (!img || img.status !== Image.Ready || alpha <= 0.001) return
                        var sw = Math.max(1, root.width)
                        var sh = Math.max(1, root.height)
                        var iw = img.implicitWidth > 0 ? img.implicitWidth : 16
                        var ih = img.implicitHeight > 0 ? img.implicitHeight : 9
                        var sc = Math.max(sw / iw, sh / ih)
                        var dw = iw * sc
                        var dh = ih * sc
                        var dx = (sw - dw) * 0.5 - ox
                        var dy = (sh - dh) * 0.5 - oy
                        ctx.globalAlpha = alpha
                        ctx.drawImage(img, dx, dy, dw, dh)
                    }

                    onPaint: {
                        var w = width, h = height
                        if (w <= 0 || h <= 0) return
                        var ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, w, h)
                        if (ctx.imageSmoothingEnabled !== undefined) ctx.imageSmoothingEnabled = true

                        var r = 16
                        var pt = authCard.mapToItem(root, 0, 0)
                        var ox = pt.x, oy = pt.y

                        ctx.save()
                        ctx.beginPath()
                        ctx.roundedRect(0, 0, w, h, r, r)
                        ctx.clip()

                        // Pure Solid-Tone Frosted Matte Card + Subtle Ceramic Micro-Grain (zero background wallpaper artifacts)
                        ctx.globalAlpha = 1.0
                        var veil = ctx.createLinearGradient(0, 0, 0, h)
                        if (root.isDark) {
                            veil.addColorStop(0.0, "rgba(16,16,22,0.78)")
                            veil.addColorStop(1.0, "rgba(12,12,17,0.84)")
                        } else {
                            veil.addColorStop(0.0, "rgba(249,248,245,0.84)")
                            veil.addColorStop(1.0, "rgba(244,243,239,0.88)")
                        }
                        ctx.fillStyle = veil
                        ctx.fillRect(0, 0, w, h)

                        // Delicate deterministic micro-frost ceramic stipple
                        var step = 6, seed = 1337
                        ctx.fillStyle = root.isDark ? "rgba(255,255,255,0.022)" : "rgba(20,20,28,0.018)"
                        for (var gy = 1; gy < h; gy += step) {
                            for (var gx = 1; gx < w; gx += step) {
                                seed = (seed * 1664525 + 1013904223) & 0x7fffffff
                                if ((seed & 15) < 5) ctx.fillRect(gx + (seed & 3), gy + ((seed >> 2) & 3), 1, 1)
                            }
                        }

                        // Delicate flat 1px architectural top edge hairline
                        ctx.fillStyle = root.isDark ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.72)"
                        ctx.fillRect(14, 1, w - 28, 1)

                        ctx.restore()

                        // Crisp 1px etched outer frame
                        ctx.save()
                        ctx.beginPath()
                        ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r - 0.5, r - 0.5)
                        ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.13)" : "rgba(20,20,28,0.12)"
                        ctx.lineWidth = 1
                        ctx.stroke()
                        ctx.restore()
                    }
                    Component.onCompleted: requestPaint()
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 28
                    anchors.rightMargin: 28
                    anchors.topMargin: 28
                    anchors.bottomMargin: 22
                    spacing: 14

                    // Sculpted Double-Ring Circular Avatar Badge
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 88

                        // Outer delicate halo ring
                        Rectangle {
                            anchors.fill: parent
                            radius: 44
                            color: "transparent"
                            border.width: 1
                            border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.10, 0.10, 0.14, 0.11)
                        }

                        // Inner medallion circle
                        Rectangle {
                            anchors.centerIn: parent
                            width: 76
                            height: 76
                            radius: 38
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: root.isDark ? "#232530" : "#FFFFFF" }
                                GradientStop { position: 1.0; color: root.isDark ? "#111218" : "#ECEAE4" }
                            }
                            border.width: 1
                            border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.10, 0.10, 0.14, 0.14)

                            Image {
                                anchors.centerIn: parent
                                width: 38
                                height: 38
                                sourceSize.width: 76
                                sourceSize.height: 76
                                smooth: true
                                mipmap: true
                                source: root.emblemSource
                            }
                        }
                    }

                    // Username
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.activeUserName()
                        color: root.colTextPrimary
                        font.family: root.uiFont
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.2
                    }

                    // Flat Precision Password Field + Integrated Submit Button
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 10
                        color: root.colInputBg
                        border.width: 1
                        border.color: passwordField.activeFocus ? root.colInputBorderFocus : root.colInputBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 5
                            spacing: 8

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: passwordField.text.length === 0
                                    text: "Password"
                                    color: root.colTextMuted
                                    font.family: root.uiFont
                                    font.pixelSize: 13
                                }

                                TextInput {
                                    id: passwordField
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    text: config.PreviewPassword || ""
                                    color: root.colTextPrimary
                                    font.family: root.uiFont
                                    font.pixelSize: 14
                                    focus: true
                                    clip: true
                                    onAccepted: root.triggerLogin()
                                }
                            }

                            // Crisp Flat Architectural Submit Button
                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 7
                                color: submitMa.containsMouse ? root.colSubmitHover : root.colSubmitBg

                                Canvas {
                                    id: arrowCanvas
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = root.colSubmitFg
                                        ctx.lineWidth = 1.8
                                        ctx.lineCap = "round"
                                        ctx.lineJoin = "round"
                                        ctx.beginPath()
                                        ctx.moveTo(2.5, 7)
                                        ctx.lineTo(11.5, 7)
                                        ctx.moveTo(7.8, 3.2)
                                        ctx.lineTo(11.5, 7)
                                        ctx.lineTo(7.8, 10.8)
                                        ctx.stroke()
                                    }
                                }

                                MouseArea {
                                    id: submitMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.triggerLogin()
                                }
                            }
                        }
                    }

                    // Inline Error Notice (keeps card height stable)
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 14
                        text: root.errorMessage
                        color: root.isDark ? "#F08484" : "#B83232"
                        font.family: root.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }

    // ==================== MINIMAL ARCHITECTURAL ETCHED GLASS BOTTOM BAR ====================
    // Bottom-Left: Flat Etched Glass Session Control (`Hyprland ⌄`)
    Item {
        id: sessPill
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 24
        anchors.bottomMargin: 22
        width: sessRow.implicitWidth + 24
        height: 32

        Canvas {
            id: sessGlassCanvas
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var w = width, h = height
                if (w <= 0 || h <= 0) return
                var ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, w, h)
                var r = 8
                var pt = sessPill.mapToItem(root, 0, 0)
                ctx.save()
                ctx.beginPath()
                ctx.roundedRect(0, 0, w, h, r, r)
                ctx.clip()
                var srcImg = gaussImg.status === Image.Ready ? gaussImg : mip16Img
                if (srcImg.status === Image.Ready) {
                    if (ctx.imageSmoothingEnabled !== undefined) ctx.imageSmoothingEnabled = true
                    var sw = Math.max(1, root.width), sh = Math.max(1, root.height)
                    var sc = Math.max(sw / Math.max(1, srcImg.implicitWidth), sh / Math.max(1, srcImg.implicitHeight))
                    var dw = srcImg.implicitWidth * sc, dh = srcImg.implicitHeight * sc
                    ctx.globalAlpha = 1.0
                    ctx.drawImage(srcImg, (sw - dw) * 0.5 - pt.x, (sh - dh) * 0.5 - pt.y, dw, dh)
                }
                ctx.globalAlpha = 1.0
                ctx.fillStyle = root.isDark ? "rgba(15,15,21,0.64)" : "rgba(248,247,244,0.72)"
                ctx.fillRect(0, 0, w, h)
                ctx.restore()
                ctx.save()
                ctx.beginPath()
                ctx.roundedRect(0.5, 0.5, w - 1, h - 1, r - 0.5, r - 0.5)
                ctx.strokeStyle = root.isDark ? "rgba(255,255,255,0.12)" : "rgba(18,18,24,0.11)"
                ctx.lineWidth = 1
                ctx.stroke()
                ctx.restore()
            }
            Component.onCompleted: requestPaint()
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: sessMa.containsMouse ? root.colPillHover : "transparent"
        }

        RowLayout {
            id: sessRow
            anchors.centerIn: parent
            spacing: 7

            // Minimal display monitor glyph
            Canvas {
                width: 14
                height: 12
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = root.colTextSecondary
                    ctx.lineWidth = 1.25
                    ctx.strokeRect(1.5, 1.5, 11, 7.5)
                    ctx.beginPath()
                    ctx.moveTo(5, 11)
                    ctx.lineTo(9, 11)
                    ctx.moveTo(7, 9)
                    ctx.lineTo(7, 11)
                    ctx.stroke()
                }
            }

            Text {
                text: root.activeSessionName()
                color: root.colTextPrimary
                font.family: root.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            Canvas {
                width: 9
                height: 6
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = root.colTextMuted
                    ctx.lineWidth = 1.3
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    ctx.moveTo(1.5, 1.5)
                    ctx.lineTo(4.5, 4.5)
                    ctx.lineTo(7.5, 1.5)
                    ctx.stroke()
                }
            }
        }

        MouseArea {
            id: sessMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.cycleSession()
        }
    }

    // Bottom-Right: 3 Crisp Architectural Etched Glass Power Buttons (Sleep / Reboot / Power)
    RowLayout {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: 22
        spacing: 8

        Repeater {
            model: [
                { id: "sleep",  enabled: (typeof sddm === "undefined" || !sddm || sddm.canSuspend !== false) },
                { id: "reboot", enabled: (typeof sddm === "undefined" || !sddm || sddm.canReboot !== false) },
                { id: "power",  enabled: (typeof sddm === "undefined" || !sddm || sddm.canPowerOff !== false) }
            ]
            delegate: Rectangle {
                id: pwrBtn
                required property var modelData
                visible: modelData.enabled
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 8
                color: pwrMa.containsMouse
                    ? (root.isDark ? Qt.rgba(0.18, 0.18, 0.24, 0.80) : Qt.rgba(1, 1, 1, 0.90))
                    : (root.isDark ? Qt.rgba(0.08, 0.08, 0.12, 0.64) : Qt.rgba(0.97, 0.965, 0.955, 0.74))
                border.width: 1
                border.color: pwrMa.containsMouse ? root.colInputBorderFocus : root.colPillBorder

                Canvas {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.strokeStyle = root.colTextPrimary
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

    Component.onCompleted: passwordField.forceActiveFocus()
}
