import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: root
    width: 1280
    height: 720
    minimumWidth: 480
    minimumHeight: 300
    visible: true
    title: player.title + " — Player"
    color: player.palette.bgWindow

    readonly property var pal: player.palette
    readonly property bool zh: player.isZh
    readonly property bool isIdle: player.mediaKind === "idle"
    readonly property bool isFullscreen: visibility === Window.FullScreen
    property bool compactMode: false
    property bool restoreMaximized: false
    property bool controlsAwake: true
    property bool overlayRail: false
    readonly property bool overlayMode: isFullscreen || compactMode
    readonly property bool floatingRail: overlayMode || width < 780
    readonly property bool showRail: floatingRail ? overlayRail : player.railVisible
    readonly property bool canPlayKeys: !player.openModalVisible && !mediaFileDialog.visible && !videoMenu.visible
    readonly property bool controlsVisible: !overlayMode || controlsAwake || showRail
                                           || !canPlayKeys || toolbarHover.hovered || deckHover.hovered
                                           || scrubMa.pressed || volumeMa.pressed

    function revealControls() {
        controlsAwake = true
        if (overlayMode) hideTimer.restart()
    }

    function toggleRail() {
        if (floatingRail) {
            overlayRail = !overlayRail
        } else {
            player.toggleRail()
        }
    }

    function toggleRailTab(tab) {
        if (floatingRail) {
            overlayRail = !overlayRail || player.railTab !== tab
            if (overlayRail) player.selectRailTab(tab)
        } else if (root.showRail && player.railTab === tab) {
            player.setRailVisible(false)
        } else {
            player.setRailTab(tab)
        }
    }

    onOverlayModeChanged: {
        overlayRail = false
        revealControls()
    }
    onIsFullscreenChanged: revealControls()
    Timer {
        id: hideTimer
        interval: 2100
        onTriggered: root.controlsAwake = false
    }
    HoverHandler {
        enabled: root.overlayMode
        property point previous: Qt.point(-1, -1)
        onPointChanged: {
            // Qt sends synthetic hover updates on scene changes, including every video frame.
            if (previous.x !== point.position.x || previous.y !== point.position.y) {
                previous = point.position
                root.revealControls()
            }
        }
    }

    function tr(en, zhText) {
        return zh ? zhText : en
    }

    function toggleFullscreen() {
        if (isFullscreen) {
            if (restoreMaximized) root.showMaximized()
            else root.showNormal()
        } else if (!player.toggleExternalFullscreen()) {
            restoreMaximized = root.visibility === Window.Maximized
            root.showFullScreen()
        }
    }

    Menu {
        id: videoMenu
        width: 224
        background: Rectangle { radius: 9; color: root.pal.bgPanel; border.color: root.pal.borderStrong }
        component PlayerAction: MenuItem {
            id: actionItem
            implicitHeight: 34
            contentItem: Text {
                text: actionItem.text
                color: root.pal.textPrimary
                font.family: player.uiFont
                font.pixelSize: 13
                verticalAlignment: Text.AlignVCenter
                leftPadding: 8
            }
            background: Rectangle { radius: 6; color: actionItem.highlighted ? root.pal.bgSurfaceHover : "transparent" }
        }
        PlayerAction { text: root.tr("Open…    Ctrl+O", "打开…    Ctrl+O"); onTriggered: player.setOpenModalVisible(true) }
        PlayerAction { text: root.tr("Play / Pause    Space", "播放 / 暂停    空格"); onTriggered: player.togglePlayPause() }
        PlayerAction { text: root.tr("Fullscreen    Enter", "全屏    回车"); onTriggered: root.toggleFullscreen() }
        PlayerAction {
            text: root.tr("Auto-hide bars    H", "自动隐藏工具栏    H") + (root.compactMode ? "   ✓" : "")
            onTriggered: root.compactMode = !root.compactMode
        }
        PlayerAction { text: root.tr("Playlist    F6", "播放队列    F6"); onTriggered: root.toggleRail() }
    }

    FileDialog {
        id: mediaFileDialog
        title: root.tr("Open Media File", "打开媒体文件")
        nameFilters: [
            "Media files (*.mp4 *.mkv *.webm *.mov *.avi *.m4v *.ts *.mp3 *.flac *.wav *.ogg *.opus *.m4a *.m3u *.m3u8 *.pls)",
            "Video files (*.mp4 *.mkv *.webm *.mov *.avi *.m4v *.ts *.flv)",
            "Audio files (*.mp3 *.flac *.wav *.ogg *.opus *.aac *.m4a)",
            "Subtitles (*.srt *.ass *.ssa *.vtt)",
            "All files (*)"
        ]
        onAccepted: {
            player.openMedia(selectedFile.toString())
        }
    }

    component PlaybackKey: Shortcut { enabled: root.canPlayKeys }
    PlaybackKey { sequence: "Space"; onActivated: player.togglePlayPause() }
    PlaybackKey { sequence: "Left"; onActivated: player.seekRelative(-10) }
    PlaybackKey { sequence: "Right"; onActivated: player.seekRelative(10) }
    PlaybackKey { sequence: "Shift+Left"; onActivated: player.seekRelative(-30) }
    PlaybackKey { sequence: "Shift+Right"; onActivated: player.seekRelative(30) }
    PlaybackKey { sequence: "Up"; onActivated: player.setVolume(player.volume + 5) }
    PlaybackKey { sequence: "Down"; onActivated: player.setVolume(player.volume - 5) }
    PlaybackKey { sequence: "M"; onActivated: player.toggleMute() }
    PlaybackKey { sequence: "F"; onActivated: root.toggleFullscreen() }
    PlaybackKey { sequence: "F11"; onActivated: root.toggleFullscreen() }
    PlaybackKey { sequence: "["; onActivated: player.setSpeed(player.speed - 0.25) }
    PlaybackKey { sequence: "]"; onActivated: player.setSpeed(player.speed + 0.25) }
    PlaybackKey { sequence: "V"; onActivated: player.cycleSubtitleTrack() }
    PlaybackKey { sequence: "A"; onActivated: player.cycleAudioTrack() }
    PlaybackKey { sequence: "L"; onActivated: player.toggleAbLoop() }
    PlaybackKey { sequence: "S"; onActivated: player.takeScreenshot() }
    PlaybackKey { sequence: "Ctrl+O"; onActivated: player.setOpenModalVisible(true) }
    PlaybackKey { sequence: "Ctrl+U"; onActivated: player.setOpenModalVisible(true) }
    PlaybackKey { sequence: "Ctrl+W"; onActivated: root.close() }
    PlaybackKey { sequence: "Ctrl+Q"; onActivated: root.close() }
    PlaybackKey { sequence: "Return"; onActivated: root.toggleFullscreen() }
    PlaybackKey { sequence: "Enter"; onActivated: root.toggleFullscreen() }
    PlaybackKey { sequence: "H"; onActivated: root.compactMode = !root.compactMode }
    PlaybackKey { sequence: "F6"; onActivated: root.toggleRail() }
    Shortcut {
        sequence: "Escape"
        enabled: !videoMenu.visible && !mediaFileDialog.visible
        onActivated: {
            if (player.openModalVisible) player.setOpenModalVisible(false)
            else if (root.overlayRail) root.overlayRail = false
            else if (root.isFullscreen) root.toggleFullscreen()
            else root.compactMode = false
        }
    }

    // Crisp vector icon painter (zero emoji, razor-sharp 1.5px monochrome geometry)
    component FlatIcon: Canvas {
        property string kind: "play"
        property color tint: root.pal.textPrimary
        property real strokeW: 1.55
        width: 18
        height: 18
        onKindChanged: requestPaint()
        onTintChanged: requestPaint()
        onStrokeWChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = tint
            ctx.fillStyle = tint
            ctx.lineWidth = strokeW
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            var w = width
            var h = height

            if (kind === "play") {
                ctx.beginPath()
                ctx.moveTo(w * 0.35, h * 0.22)
                ctx.lineTo(w * 0.78, h * 0.50)
                ctx.lineTo(w * 0.35, h * 0.78)
                ctx.closePath()
                ctx.fill()
            } else if (kind === "playOutline") {
                ctx.beginPath()
                ctx.moveTo(w * 0.35, h * 0.21)
                ctx.lineTo(w * 0.78, h * 0.50)
                ctx.lineTo(w * 0.35, h * 0.79)
                ctx.closePath()
                ctx.stroke()
            } else if (kind === "pause") {
                ctx.beginPath()
                ctx.roundedRect(w * 0.27, h * 0.24, w * 0.16, h * 0.52, 1.5, 1.5)
                ctx.roundedRect(w * 0.57, h * 0.24, w * 0.16, h * 0.52, 1.5, 1.5)
                ctx.fill()
            } else if (kind === "prev") {
                ctx.beginPath()
                ctx.moveTo(w * 0.24, h * 0.25)
                ctx.lineTo(w * 0.24, h * 0.75)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.76, h * 0.26)
                ctx.lineTo(w * 0.38, h * 0.50)
                ctx.lineTo(w * 0.76, h * 0.74)
                ctx.closePath()
                ctx.stroke()
            } else if (kind === "next") {
                ctx.beginPath()
                ctx.moveTo(w * 0.76, h * 0.25)
                ctx.lineTo(w * 0.76, h * 0.75)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.24, h * 0.26)
                ctx.lineTo(w * 0.62, h * 0.50)
                ctx.lineTo(w * 0.24, h * 0.74)
                ctx.closePath()
                ctx.stroke()
            } else if (kind === "skipBack10" || kind === "skipFwd10") {
                var back = (kind === "skipBack10")
                var cx = w * 0.50
                var cy = h * 0.55
                var r = w * 0.36
                ctx.beginPath()
                if (back) {
                    // 290-degree arc clockwise from 12 o'clock around to 9:30; arrow at 12 o'clock pointing left
                    ctx.arc(cx, cy, r, -Math.PI * 0.50, Math.PI * 1.12, false)
                } else {
                    // Exact horizontal mirror: 290-degree arc counter-clockwise from 12 o'clock around to 2:30; arrow pointing right
                    ctx.arc(cx, cy, r, -Math.PI * 0.50, -Math.PI * 0.12, true)
                }
                ctx.stroke()
                // Crisp chevron arrowhead at top of circle (12 o'clock)
                var ax = cx
                var ay = cy - r
                var dir = back ? -1 : 1
                ctx.beginPath()
                ctx.moveTo(ax + dir * 2.8, ay - 2.4)
                ctx.lineTo(ax - dir * 0.4, ay)
                ctx.lineTo(ax + dir * 2.8, ay + 2.4)
                ctx.stroke()
                // Clean centered "10" with generous clearance inside the arc
                ctx.font = "600 " + Math.round(h * 0.30) + "px sans-serif"
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.fillText("10", cx, cy + 0.6)
            } else if (kind === "folder") {
                ctx.beginPath()
                ctx.moveTo(w * 0.14, h * 0.30)
                ctx.lineTo(w * 0.14, h * 0.76)
                ctx.lineTo(w * 0.86, h * 0.76)
                ctx.lineTo(w * 0.86, h * 0.36)
                ctx.lineTo(w * 0.50, h * 0.36)
                ctx.lineTo(w * 0.40, h * 0.24)
                ctx.lineTo(w * 0.18, h * 0.24)
                ctx.closePath()
                ctx.stroke()
            } else if (kind === "sidebar") {
                ctx.beginPath()
                ctx.roundedRect(w * 0.15, h * 0.20, w * 0.70, h * 0.60, 2.5, 2.5)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.60, h * 0.21)
                ctx.lineTo(w * 0.60, h * 0.79)
                ctx.stroke()
            } else if (kind === "volume") {
                ctx.beginPath()
                ctx.moveTo(w * 0.16, h * 0.39)
                ctx.lineTo(w * 0.33, h * 0.39)
                ctx.lineTo(w * 0.53, h * 0.22)
                ctx.lineTo(w * 0.53, h * 0.78)
                ctx.lineTo(w * 0.33, h * 0.61)
                ctx.lineTo(w * 0.16, h * 0.61)
                ctx.closePath()
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(w * 0.58, h * 0.50, w * 0.15, -0.72, 0.72, false)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(w * 0.58, h * 0.50, w * 0.27, -0.78, 0.78, false)
                ctx.stroke()
            } else if (kind === "mute") {
                ctx.beginPath()
                ctx.moveTo(w * 0.16, h * 0.39)
                ctx.lineTo(w * 0.33, h * 0.39)
                ctx.lineTo(w * 0.53, h * 0.22)
                ctx.lineTo(w * 0.53, h * 0.78)
                ctx.lineTo(w * 0.33, h * 0.61)
                ctx.lineTo(w * 0.16, h * 0.61)
                ctx.closePath()
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.68, h * 0.37)
                ctx.lineTo(w * 0.87, h * 0.63)
                ctx.moveTo(w * 0.87, h * 0.37)
                ctx.lineTo(w * 0.68, h * 0.63)
                ctx.stroke()
            } else if (kind === "audioWave") {
                var xs = [0.22, 0.36, 0.50, 0.64, 0.78]
                var hs = [0.26, 0.48, 0.68, 0.44, 0.24]
                for (var i = 0; i < xs.length; i++) {
                    ctx.beginPath()
                    ctx.moveTo(w * xs[i], h * (0.50 - hs[i] * 0.5))
                    ctx.lineTo(w * xs[i], h * (0.50 + hs[i] * 0.5))
                    ctx.stroke()
                }
            } else if (kind === "cc") {
                ctx.beginPath()
                ctx.roundedRect(w * 0.12, h * 0.23, w * 0.76, h * 0.54, 3, 3)
                ctx.stroke()
                ctx.font = "700 " + Math.round(h * 0.31) + "px sans-serif"
                ctx.textAlign = "center"
                ctx.textBaseline = "middle"
                ctx.fillText("CC", w * 0.50, h * 0.52)
            } else if (kind === "fullscreen") {
                ctx.beginPath()
                // Crisp diagonal expand arrows
                ctx.moveTo(w * 0.58, h * 0.20); ctx.lineTo(w * 0.80, h * 0.20); ctx.lineTo(w * 0.80, h * 0.42)
                ctx.moveTo(w * 0.80, h * 0.20); ctx.lineTo(w * 0.56, h * 0.44)
                ctx.moveTo(w * 0.42, h * 0.80); ctx.lineTo(w * 0.20, h * 0.80); ctx.lineTo(w * 0.20, h * 0.58)
                ctx.moveTo(w * 0.20, h * 0.80); ctx.lineTo(w * 0.44, h * 0.56)
                ctx.stroke()
            } else if (kind === "close") {
                ctx.beginPath()
                ctx.moveTo(w * 0.27, h * 0.27)
                ctx.lineTo(w * 0.73, h * 0.73)
                ctx.moveTo(w * 0.73, h * 0.27)
                ctx.lineTo(w * 0.27, h * 0.73)
                ctx.stroke()
            }
        }
    }

    // Drag & drop support for media, playlists, and external subtitle files
    DropArea {
        anchors.fill: parent
        z: 90
        onDropped: function(drop) {
            if (drop.hasUrls && drop.urls.length > 0) {
                player.openMedia(drop.urls[0].toString())
            }
        }
    }

    Item {
        anchors.fill: parent

        // ============================================================
        // 1. TOP TOOLBAR (46px, ultra-clean minimalist, ZERO duplicate tabs)
        // ============================================================
        Item {
            id: toolbar
            objectName: "toolbar"
            anchors.top: parent.top
            width: parent.width
            height: 46
            z: 4
            visible: root.controlsVisible
            HoverHandler { id: toolbarHover }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            NukaGlassSurface {
                anchors.fill: parent
                isDark: player.isDark
                radius: 0
                veilColor: root.pal.bgChrome
                veilOpacity: root.overlayMode ? (player.isDark ? 0.86 : 0.90) : (player.isDark ? 0.96 : 0.98)
                grainOpacity: 0.012
                showBorder: false
                showTopHairline: false
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: root.pal.border
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 12

                // Open ghost pill button with crisp folder icon
                Rectangle {
                    id: openBtn
                    Layout.preferredHeight: 28
                    implicitWidth: openRow.implicitWidth + 20
                    radius: 14
                    color: openMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                    border.width: 1
                    border.color: openMa.containsMouse ? root.pal.borderStrong : root.pal.border

                    RowLayout {
                        id: openRow
                        anchors.centerIn: parent
                        spacing: 6
                        FlatIcon {
                            kind: "folder"
                            width: 14
                            height: 14
                            strokeW: 1.45
                            tint: root.pal.textPrimary
                        }
                        Text {
                            text: root.tr("Open", "打开")
                            font.family: player.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: root.pal.textPrimary
                        }
                    }
                    MouseArea {
                        id: openMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: player.setOpenModalVisible(true)
                    }
                }

                // Media title (draggable window bar)
                Text {
                    text: player.title
                    Layout.maximumWidth: 460
                    font.family: player.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: root.pal.textPrimary
                    elide: Text.ElideMiddle
                    MouseArea {
                        anchors.fill: parent
                        onPressed: if (!root.isFullscreen) root.startSystemMove()
                    }
                }

                // Subtle monospace codec badge (only when media is loaded)
                Rectangle {
                    visible: !root.isIdle && root.width >= 820 && player.codecBadge.length > 0
                    Layout.preferredHeight: 22
                    implicitWidth: badgeTxt.implicitWidth + 14
                    radius: 5
                    color: root.pal.bgPill
                    border.width: 1
                    border.color: root.pal.border

                    Text {
                        id: badgeTxt
                        anchors.centerIn: parent
                        text: player.codecBadge
                        font.family: player.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: root.pal.textSecondary
                    }
                }

                // Draggable spacer
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    MouseArea {
                        anchors.fill: parent
                        onPressed: if (!root.isFullscreen) root.startSystemMove()
                    }
                }

                // Single clean collapsible sidebar icon button (no duplicated Queue/Chapters pill!)
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 28
                    radius: 7
                    color: root.showRail
                        ? (player.isDark ? Qt.rgba(0.831, 0.686, 0.216, 0.14) : root.pal.bgPill)
                        : (railBtnMa.containsMouse ? root.pal.bgSurfaceHover : "transparent")
                    border.width: root.showRail ? 1 : 0
                    border.color: root.showRail
                        ? (player.isDark ? Qt.rgba(0.831, 0.686, 0.216, 0.45) : root.pal.borderStrong)
                        : "transparent"

                    FlatIcon {
                        anchors.centerIn: parent
                        kind: "sidebar"
                        width: 16
                        height: 16
                        strokeW: 1.5
                        tint: root.showRail ? root.pal.gold : root.pal.textSecondary
                    }
                    MouseArea {
                        id: railBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleRail()
                    }
                }

                // Subtle circular close button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill

                    FlatIcon {
                        anchors.centerIn: parent
                        kind: "close"
                        width: 12
                        height: 12
                        strokeW: 1.65
                        tint: closeMa.containsMouse ? root.pal.textPrimary : root.pal.textSecondary
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }
        }

        // ============================================================
        // 2. MAIN WORKSPACE: STAGE VIEWPORT + COLLAPSIBLE SIDEBAR
        // ============================================================
        Item {
            anchors.fill: parent
            anchors.topMargin: root.overlayMode ? 0 : toolbar.height
            anchors.bottomMargin: root.overlayMode ? 0 : deck.height

            Rectangle {
                id: viewport
                objectName: "viewport"
                anchors.fill: parent
                anchors.rightMargin: rail.visible && !root.floatingRail ? rail.width : 0
                color: (player.mediaKind === "audio" || root.isIdle)
                       ? root.pal.bgWindow : root.pal.bgViewport
                clip: true

                // Real embedded QtMultimedia surface
                Loader {
                    id: embeddedLoader
                    anchors.fill: parent
                    active: player.embeddedActive
                    source: active ? "EmbeddedMediaSurface.qml" : ""
                    onLoaded: item.controller = player
                }

                // Preview frame / poster surface
                Image {
                    anchors.fill: parent
                    visible: player.previewFrameUrl.length > 0 && player.mediaKind !== "audio"
                    source: player.previewFrameUrl
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: false
                }

                // Hardware mpv external IPC status indicator (when switched to mpv engine)
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 12
                    visible: player.engineMode === "mpv" && player.mediaKind !== "audio" && player.previewFrameUrl.length === 0 && player.target.length > 0

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 58
                        height: 58
                        radius: 29
                        color: "#171720"
                        border.width: 1
                        border.color: root.pal.gold

                        FlatIcon {
                            anchors.centerIn: parent
                            kind: player.playing ? "pause" : "play"
                            width: 22
                            height: 22
                            tint: root.pal.gold
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: player.mpvConnected
                            ? root.tr("Hardware mpv Engine Active", "mpv 硬件解码运行中")
                            : root.tr("Launching mpv Engine", "正在启动 mpv 引擎")
                        font.family: player.uiFont
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: "#F2F2F5"
                    }
                }

                // Pure Audio Stage (refined architectural studio view)
                Item {
                    anchors.fill: parent
                    visible: player.mediaKind === "audio"

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 18
                        width: Math.min(parent.width - 80, 440)

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 176
                            height: 176

                            NukaSdfShadow {
                                x: -spread
                                y: -spread + shadowOffsetY
                                targetWidth: 176
                                targetHeight: 176
                                radius: 18
                                spread: 24
                                shadowOffsetY: 8
                                shadowColor: player.isDark ? "#000000" : "#181822"
                                shadowOpacity: player.isDark ? 0.45 : 0.10
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 18
                                color: root.pal.bgSurface
                                border.width: 1
                                border.color: root.pal.borderStrong

                                Canvas {
                                    anchors.fill: parent
                                    property bool darkFlag: player.isDark
                                    property real progressFlag: player.progressRatio
                                    onDarkFlagChanged: requestPaint()
                                    onProgressFlagChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        var bars = [0.32, 0.54, 0.74, 0.92, 0.64, 0.80, 0.48, 0.60, 0.36]
                                        var barW = 6
                                        var gap = 8
                                        var totalW = bars.length * barW + (bars.length - 1) * gap
                                        var startX = (width - totalW) / 2
                                        var maxH = 82
                                        var cy = height / 2
                                        for (var i = 0; i < bars.length; i++) {
                                            var bh = bars[i] * maxH
                                            ctx.fillStyle = (i === 3 || i === 5) ? root.pal.gold : root.pal.textSecondary
                                            ctx.beginPath()
                                            ctx.roundedRect(startX + i * (barW + gap), cy - bh / 2, barW, bh, 3, 3)
                                            ctx.fill()
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: player.title
                                font.family: player.uiFont
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                color: root.pal.textPrimary
                                elide: Text.ElideMiddle
                                Layout.maximumWidth: 420
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: player.codecInfo + "  ·  " + player.audioInfo
                                font.family: player.monoFont
                                font.pixelSize: 12
                                color: root.pal.textSecondary
                            }
                        }

                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 4
                            Repeater {
                                model: 28
                                Rectangle {
                                    required property int index
                                    width: 4
                                    height: 6 + ((index * 17 + 9) % 24)
                                    radius: 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: (index / 28.0) <= player.progressRatio
                                        ? root.pal.gold
                                        : root.pal.borderStrong
                                }
                            }
                        }
                    }
                }

                // Serene Minimalist Idle Stage (clean medallion + single prompt + obsidian pill CTA, ZERO gray subtitle)
                ColumnLayout {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -10
                    spacing: 20
                    visible: root.isIdle

                    // Elevated circular frosted medallion with crisp hollow champagne-gold play triangle
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        width: 76
                        height: 76

                        NukaSdfShadow {
                            x: -spread
                            y: -spread + shadowOffsetY
                            targetWidth: 76
                            targetHeight: 76
                            radius: 38
                            spread: 22
                            shadowOffsetY: 6
                            shadowColor: player.isDark ? "#000000" : "#1A1A26"
                            shadowOpacity: player.isDark ? 0.50 : 0.10
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 38
                            color: idleMedallionMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgSurface
                            border.width: 1
                            border.color: idleMedallionMa.containsMouse
                                ? root.pal.gold
                                : (player.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06))

                            FlatIcon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: 2
                                kind: "playOutline"
                                width: 28
                                height: 28
                                strokeW: 1.9
                                tint: root.pal.gold
                            }

                            MouseArea {
                                id: idleMedallionMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.setOpenModalVisible(true)
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.tr("Drop a video, audio file, or playlist", "拖入视频、音频或播放列表")
                        font.family: player.uiFont
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        color: root.pal.textPrimary
                    }

                    // Sleek obsidian pill CTA with subtle champagne-gold border
                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 2
                        Layout.preferredWidth: idleOpenTxt.implicitWidth + 44
                        Layout.preferredHeight: 36

                        NukaSdfShadow {
                            x: -spread
                            y: -spread + shadowOffsetY
                            targetWidth: parent.width
                            targetHeight: parent.height
                            radius: 18
                            spread: 16
                            shadowOffsetY: 5
                            shadowColor: player.isDark ? "#000000" : "#181822"
                            shadowOpacity: player.isDark ? 0.42 : 0.14
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            color: idleOpenMa.containsMouse ? root.pal.ctaBgHover : root.pal.ctaBg
                            border.width: 1
                            border.color: player.isDark
                                ? Qt.rgba(0.831, 0.686, 0.216, 0.58)
                                : Qt.rgba(0.702, 0.545, 0.114, 0.52)

                            Text {
                                id: idleOpenTxt
                                anchors.centerIn: parent
                                text: root.tr("Open File or Stream", "打开文件或流地址")
                                font.family: player.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: root.pal.ctaFg
                            }
                            MouseArea {
                                id: idleOpenMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.setOpenModalVisible(true)
                            }
                        }
                    }
                }

                // Cinema subtitle overlay
                Item {
                    visible: player.subtitleText.length > 0 && player.mediaKind !== "audio" && player.currentSubtitleLabel !== "Off"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 28 + (root.overlayMode && deck.visible ? deck.height : 0)
                    width: Math.min(parent.width - 64, subText.implicitWidth + 28)
                    height: subText.implicitHeight + 12

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: "#7A08080C"
                    }
                    Text {
                        id: subText
                        anchors.centerIn: parent
                        text: player.subtitleText
                        font.family: player.uiFont
                        font.pixelSize: 19
                        font.weight: Font.Medium
                        color: "#F8F8FA"
                        style: Text.Outline
                        styleColor: "#D0000000"
                    }
                }

                // Single-click play/pause, double-click fullscreen, wheel volume
                Timer {
                    id: clickDelay
                    interval: Qt.styleHints.mouseDoubleClickInterval
                    onTriggered: player.togglePlayPause()
                }
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    enabled: !root.isIdle
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: root.controlsVisible ? Qt.ArrowCursor : Qt.BlankCursor
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) videoMenu.popup()
                        else if (!root.isIdle) clickDelay.restart()
                    }
                    onDoubleClicked: function(mouse) {
                        clickDelay.stop()
                        if (mouse.button === Qt.LeftButton) root.toggleFullscreen()
                    }
                    onWheel: function(wheel) {
                        if (wheel.angleDelta.y) player.setVolume(player.volume + (wheel.angleDelta.y > 0 ? 5 : -5))
                        root.revealControls()
                    }
                }

                // Subtle inline toast pill
                Rectangle {
                    visible: player.toastText.length > 0
                    anchors.top: parent.top
                    anchors.topMargin: 14
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 30
                    width: toastLbl.implicitWidth + 24
                    radius: 15
                    color: player.isDark ? "#E616161F" : "#F5FFFFFF"
                    border.width: 1
                    border.color: root.pal.borderStrong

                    Text {
                        id: toastLbl
                        anchors.centerIn: parent
                        text: player.toastText
                        font.family: player.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.pal.textPrimary
                    }
                }
            }

            // Collapsible Queue / Chapters Sidebar (hidden on idle; single segmented tab)
            Item {
                id: rail
                objectName: "rail"
                visible: root.showRail
                width: 264
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: root.overlayMode ? toolbar.height : 0
                anchors.bottomMargin: root.overlayMode ? deck.height : 0
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                NukaGlassSurface {
                    anchors.fill: parent
                    isDark: player.isDark
                    radius: 0
                    veilColor: root.pal.bgPanel
                    veilOpacity: root.overlayMode ? (player.isDark ? 0.88 : 0.92) : (player.isDark ? 0.96 : 0.98)
                    grainOpacity: 0.012
                    showBorder: false
                    showTopHairline: false
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: root.pal.border
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 1
                    spacing: 0

                    // Single segmented switcher inside sidebar: Queue | Chapters
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 24
                            height: 32
                            radius: 8
                            color: root.pal.bgPill
                            border.width: 1
                            border.color: root.pal.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 3
                                spacing: 3

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 6
                                    color: player.railTab === "queue"
                                        ? (player.isDark ? root.pal.bgActiveRow : root.pal.bgSurface)
                                        : "transparent"
                                    border.width: player.railTab === "queue" ? 1 : 0
                                    border.color: player.isDark
                                        ? Qt.rgba(0.831, 0.686, 0.216, 0.35)
                                        : root.pal.borderStrong

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.tr("Queue", "队列")
                                        font.family: player.uiFont
                                        font.pixelSize: 12
                                        font.weight: player.railTab === "queue" ? Font.DemiBold : Font.Medium
                                        color: player.railTab === "queue"
                                            ? (player.isDark ? "#F3DC8B" : root.pal.textPrimary)
                                            : root.pal.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: player.selectRailTab("queue")
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 6
                                    color: player.railTab === "chapters"
                                        ? (player.isDark ? root.pal.bgActiveRow : root.pal.bgSurface)
                                        : "transparent"
                                    border.width: player.railTab === "chapters" ? 1 : 0
                                    border.color: player.isDark
                                        ? Qt.rgba(0.831, 0.686, 0.216, 0.35)
                                        : root.pal.borderStrong

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.tr("Chapters", "章节")
                                        font.family: player.uiFont
                                        font.pixelSize: 12
                                        font.weight: player.railTab === "chapters" ? Font.DemiBold : Font.Medium
                                        color: player.railTab === "chapters"
                                            ? (player.isDark ? "#F3DC8B" : root.pal.textPrimary)
                                            : root.pal.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: player.selectRailTab("chapters")
                                    }
                                }
                            }
                        }
                    }

                    // Chapters ListView
                    ListView {
                        visible: player.railTab === "chapters"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        topMargin: 4
                        bottomMargin: 12
                        leftMargin: 10
                        rightMargin: 10
                        spacing: 4
                        clip: true
                        model: player.chapters

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isActive: index === player.activeChapterIndex
                            width: ListView.view.width - 20
                            height: 38
                            radius: 7
                            color: isActive ? root.pal.bgActiveRow : (chMa.containsMouse ? root.pal.bgSurfaceHover : "transparent")

                            Rectangle {
                                visible: isActive
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.topMargin: 6
                                anchors.bottomMargin: 6
                                width: 3
                                radius: 1.5
                                color: root.pal.gold
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: modelData.num
                                    font.family: player.monoFont
                                    font.pixelSize: 11
                                    color: isActive ? root.pal.gold : root.pal.textMuted
                                }
                                Text {
                                    text: modelData.title
                                    font.family: player.uiFont
                                    font.pixelSize: 12
                                    font.weight: isActive ? Font.DemiBold : Font.Normal
                                    color: isActive ? root.pal.textPrimary : root.pal.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.timeLabel
                                    font.family: player.monoFont
                                    font.pixelSize: 11
                                    color: isActive ? root.pal.textPrimary : root.pal.textMuted
                                }
                            }

                            MouseArea {
                                id: chMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.jumpToChapter(index)
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: player.chapters.length === 0
                            text: root.tr("No chapters", "暂无章节")
                            font.family: player.uiFont
                            font.pixelSize: 12
                            color: root.pal.textMuted
                        }
                    }

                    // Queue ListView
                    ListView {
                        visible: player.railTab === "queue"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        topMargin: 4
                        bottomMargin: 12
                        leftMargin: 10
                        rightMargin: 10
                        spacing: 4
                        clip: true
                        model: player.queue

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isActive: index === player.queueIndex
                            width: ListView.view.width - 20
                            height: 38
                            radius: 7
                            color: isActive ? root.pal.bgActiveRow : (qMa.containsMouse ? root.pal.bgSurfaceHover : "transparent")

                            Rectangle {
                                visible: isActive
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.topMargin: 6
                                anchors.bottomMargin: 6
                                width: 3
                                radius: 1.5
                                color: root.pal.gold
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: modelData.num
                                    font.family: player.monoFont
                                    font.pixelSize: 11
                                    color: isActive ? root.pal.gold : root.pal.textMuted
                                }
                                Text {
                                    text: modelData.title
                                    font.family: player.uiFont
                                    font.pixelSize: 12
                                    font.weight: isActive ? Font.DemiBold : Font.Normal
                                    color: isActive ? root.pal.textPrimary : root.pal.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    visible: (modelData.durationLabel || "").length > 0
                                    text: modelData.durationLabel || ""
                                    font.family: player.monoFont
                                    font.pixelSize: 11
                                    color: isActive ? root.pal.textPrimary : root.pal.textMuted
                                }
                            }

                            MouseArea {
                                id: qMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.playQueueIndex(index)
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: player.queue.length === 0
                            text: root.tr("Queue is empty", "播放队列为空")
                            font.family: player.uiFont
                            font.pixelSize: 12
                            color: root.pal.textMuted
                        }
                    }
                }
            }
        }

        // ============================================================
        // 3. BOTTOM TRANSPORT DECK (70px, airy, icon-driven, zero visual noise)
        // ============================================================
        Item {
            id: deck
            objectName: "deck"
            anchors.bottom: parent.bottom
            width: parent.width
            height: 70
            z: 4
            visible: root.controlsVisible
            HoverHandler { id: deckHover }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            NukaGlassSurface {
                anchors.fill: parent
                isDark: player.isDark
                radius: 0
                veilColor: root.pal.bgChrome
                veilOpacity: root.overlayMode ? (player.isDark ? 0.88 : 0.92) : (player.isDark ? 0.96 : 0.98)
                grainOpacity: 0.012
                showBorder: false
                showTopHairline: false
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: root.pal.border
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 4

                // Full-width precision timeline rail with chapter notches
                Item {
                    id: scrubBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14

                    Rectangle {
                        id: railBg
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: scrubMa.containsMouse ? 4 : 3
                        radius: 2
                        color: root.pal.goldTrack

                        Rectangle {
                            width: Math.max(0, Math.min(parent.width, parent.width * player.progressRatio))
                            height: parent.height
                            radius: parent.radius
                            color: root.pal.gold
                        }

                        Repeater {
                            model: player.chapters
                            Rectangle {
                                required property var modelData
                                visible: player.durationSecs > 1 && modelData.startSecs > 1
                                x: Math.max(0, Math.min(railBg.width - 2, (modelData.startSecs / Math.max(1, player.durationSecs)) * railBg.width))
                                anchors.verticalCenter: parent.verticalCenter
                                width: 1.5
                                height: 7
                                color: root.pal.bgChrome
                            }
                        }
                    }

                    // Gold precision thumb
                    Rectangle {
                        width: scrubMa.containsMouse ? 13 : 11
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * player.progressRatio - width / 2))
                        color: root.pal.gold
                        border.width: 1.5
                        border.color: root.pal.bgChrome
                    }

                    MouseArea {
                        id: scrubMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) {
                            player.seekRatio(mouse.x / Math.max(1, width))
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed) player.seekRatio(mouse.x / Math.max(1, width))
                        }
                    }
                }

                // Controls row: Monospace Timestamp | Tactile Transport Center | Clean Icon Utilities Right
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Left: Monospace timestamp
                    Row {
                        visible: root.width >= 560
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Text {
                            text: player.positionLabel
                            font.family: player.monoFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: root.pal.textPrimary
                        }
                        Text {
                            text: "/"
                            font.family: player.monoFont
                            font.pixelSize: 12
                            color: root.pal.textMuted
                        }
                        Text {
                            text: player.durationLabel
                            font.family: player.monoFont
                            font.pixelSize: 12
                            color: root.pal.textSecondary
                        }
                    }

                    // Center: Balanced icon transport cluster with solid Play/Pause focal button
                    Row {
                        anchors.centerIn: parent
                        spacing: root.width < 690 ? 6 : 14

                        // Previous track
                        Rectangle {
                            width: 30; height: 30; radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: prevMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "prev"
                                width: 16; height: 16
                                strokeW: 1.6
                                tint: root.pal.textPrimary
                            }
                            MouseArea {
                                id: prevMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.prevTrack()
                            }
                        }

                        // Skip back 10s circular icon
                        Rectangle {
                            width: 32; height: 32; radius: 16
                            anchors.verticalCenter: parent.verticalCenter
                            color: back10Ma.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "skipBack10"
                                width: 24; height: 24
                                strokeW: 1.45
                                tint: root.pal.textPrimary
                            }
                            MouseArea {
                                id: back10Ma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.seekRelative(-10)
                            }
                        }

                        // Solid-fill primary Play/Pause focal circle
                        Rectangle {
                            width: 38; height: 38; radius: 19
                            anchors.verticalCenter: parent.verticalCenter
                            color: playMa.containsMouse ? root.pal.playBgHover : root.pal.playBg

                            FlatIcon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: player.playing ? 0 : 1
                                kind: player.playing ? "pause" : "play"
                                width: 16; height: 16
                                tint: root.pal.playFg
                            }
                            MouseArea {
                                id: playMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.togglePlayPause()
                            }
                        }

                        // Skip forward 10s circular icon
                        Rectangle {
                            width: 32; height: 32; radius: 16
                            anchors.verticalCenter: parent.verticalCenter
                            color: fwd10Ma.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "skipFwd10"
                                width: 24; height: 24
                                strokeW: 1.45
                                tint: root.pal.textPrimary
                            }
                            MouseArea {
                                id: fwd10Ma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.seekRelative(10)
                            }
                        }

                        // Next track
                        Rectangle {
                            width: 30; height: 30; radius: 15
                            anchors.verticalCenter: parent.verticalCenter
                            color: nextMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "next"
                                width: 16; height: 16
                                strokeW: 1.6
                                tint: root.pal.textPrimary
                            }
                            MouseArea {
                                id: nextMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.nextTrack()
                            }
                        }
                    }

                    // Right: Clean borderless volume + icon-driven utilities + Fullscreen
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        // Mute / Volume icon
                        Rectangle {
                            width: 28; height: 28; radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: muteMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: (player.muted || player.volume <= 0.1) ? "mute" : "volume"
                                width: 17; height: 17
                                strokeW: 1.5
                                tint: root.pal.textSecondary
                            }
                            MouseArea {
                                id: muteMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.toggleMute()
                            }
                        }

                        // Sleek thin volume slider with subtle thumb
                        Item {
                            width: 72
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            readonly property real volRatio: Math.max(0, Math.min(1.0, (player.muted ? 0 : player.volume) / 100.0))

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 3
                                radius: 1.5
                                color: root.pal.goldTrack

                                Rectangle {
                                    width: parent.width * parent.parent.volRatio
                                    height: parent.height
                                    radius: 1.5
                                    color: root.pal.textPrimary
                                }
                            }
                            Rectangle {
                                visible: !root.isIdle || volumeMa.containsMouse || volumeMa.pressed
                                width: 9
                                height: 9
                                radius: 4.5
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * parent.volRatio - width / 2))
                                color: root.pal.textPrimary
                            }
                            MouseArea {
                                id: volumeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: function(mouse) {
                                    player.setVolume((mouse.x / Math.max(1, width)) * 100.0)
                                }
                                onPositionChanged: function(mouse) {
                                    if (pressed) player.setVolume((mouse.x / Math.max(1, width)) * 100.0)
                                }
                            }
                        }

                        // Borderless speed trigger (turns gold when != 1x)
                        Rectangle {
                            visible: root.width >= 740
                            height: 26
                            width: spdTxt.implicitWidth + 12
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: spdMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                            Text {
                                id: spdTxt
                                anchors.centerIn: parent
                                text: player.speedLabel
                                font.family: player.monoFont
                                font.pixelSize: 12
                                font.weight: player.speed !== 1.0 ? Font.DemiBold : Font.Medium
                                color: player.speed !== 1.0 ? root.pal.gold : root.pal.textSecondary
                            }
                            MouseArea {
                                id: spdMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.cycleSpeed()
                            }
                        }

                        // Audio track waveform icon (only when media is loaded)
                        Rectangle {
                            visible: !root.isIdle && root.width >= 880
                            width: 28; height: 28; radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: audMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "audioWave"
                                width: 17; height: 17
                                strokeW: 1.5
                                tint: root.pal.textSecondary
                            }
                            MouseArea {
                                id: audMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.cycleAudioTrack()
                            }
                        }

                        // CC subtitle icon button (borderless, lights up gold when subtitle active)
                        Rectangle {
                            visible: root.width >= 820
                            width: 28; height: 28; radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: subMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "cc"
                                width: 18; height: 18
                                strokeW: 1.45
                                tint: (!root.isIdle && player.currentSubtitleLabel !== "Off")
                                    ? root.pal.gold : root.pal.textSecondary
                            }
                            MouseArea {
                                id: subMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.cycleSubtitleTrack()
                            }
                        }

                        // Clean borderless engine indicator (only shown when media is loaded)
                        Rectangle {
                            visible: !root.isIdle && root.width >= 960
                            height: 26
                            width: engTxt.implicitWidth + 10
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: engMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                            Text {
                                id: engTxt
                                anchors.centerIn: parent
                                text: player.engineMode === "mpv" ? "mpv" : "Qt"
                                font.family: player.monoFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: player.engineMode === "mpv" ? root.pal.gold : root.pal.textSecondary
                            }
                            MouseArea {
                                id: engMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.toggleEngineMode()
                            }
                        }

                        // Fullscreen expand icon
                        Rectangle {
                            width: 28; height: 28; radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            color: fsMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "fullscreen"
                                width: 16; height: 16
                                strokeW: 1.55
                                tint: root.pal.textSecondary
                            }
                            MouseArea {
                                id: fsMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleFullscreen()
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================
    // 4. OPEN FILE / STREAM URL MODAL (with Analytical SDF Shadow)
    // ============================================================
    Rectangle {
        visible: player.openModalVisible
        anchors.fill: parent
        z: 100
        color: player.isDark ? "#8806060A" : "#55121218"

        MouseArea {
            anchors.fill: parent
            onClicked: player.setOpenModalVisible(false)
        }

        Item {
            id: modalWrap
            width: Math.min(520, root.width - 32)
            height: modalCol.implicitHeight + 40
            anchors.centerIn: parent

            NukaSdfShadow {
                x: modalCard.x - spread
                y: modalCard.y - spread + shadowOffsetY
                targetWidth: modalCard.width
                targetHeight: modalCard.height
                radius: 14
                spread: 24
                shadowOffsetY: 8
                shadowColor: player.isDark ? "#040408" : "#12121A"
                shadowOpacity: player.isDark ? 0.50 : 0.18
            }

            Item {
                id: modalCard
                anchors.fill: parent

                NukaGlassSurface {
                    anchors.fill: parent
                    isDark: player.isDark
                    radius: 14
                    veilColor: root.pal.bgChrome
                    veilOpacity: player.isDark ? 0.97 : 0.99
                    grainOpacity: 0.015
                }

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: modalCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: root.tr("Open Media or Stream", "打开媒体文件或网络流")
                            font.family: player.uiFont
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: root.pal.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: mCloseMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "close"
                                width: 12; height: 12
                                tint: root.pal.textSecondary
                            }
                            MouseArea {
                                id: mCloseMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.setOpenModalVisible(false)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 8
                            color: root.pal.bgSurface
                            border.width: 1
                            border.color: urlInput.activeFocus ? root.pal.gold : root.pal.borderStrong

                            TextInput {
                                id: urlInput
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: player.monoFont
                                font.pixelSize: 12
                                color: root.pal.textPrimary
                                clip: true
                                onAccepted: {
                                    if (text.trim().length > 0) {
                                        player.openMedia(text.trim())
                                        text = ""
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: urlInput.text.length === 0
                                    text: root.tr("Paste file path or https:// / rtsp:// / .m3u8 URL...", "输入本地路径或 https:// / rtsp:// / .m3u8 地址...")
                                    font.family: player.uiFont
                                    font.pixelSize: 12
                                    color: root.pal.textMuted
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 36
                            implicitWidth: browseTxt.implicitWidth + 24
                            radius: 8
                            color: browseMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgSurface
                            border.width: 1
                            border.color: root.pal.borderStrong

                            Text {
                                id: browseTxt
                                anchors.centerIn: parent
                                text: root.tr("Browse...", "浏览...")
                                font.family: player.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: root.pal.textPrimary
                            }
                            MouseArea {
                                id: browseMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mediaFileDialog.open()
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 36
                            implicitWidth: goTxt.implicitWidth + 26
                            radius: 8
                            color: goMa.containsMouse ? root.pal.ctaBgHover : root.pal.ctaBg
                            border.width: 1
                            border.color: root.pal.gold

                            Text {
                                id: goTxt
                                anchors.centerIn: parent
                                text: root.tr("Play", "播放")
                                font.family: player.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.pal.ctaFg
                            }
                            MouseArea {
                                id: goMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (urlInput.text.trim().length > 0) {
                                        player.openMedia(urlInput.text.trim())
                                        urlInput.text = ""
                                    } else {
                                        mediaFileDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    // Recent resume history
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: player.recentItems.length > 0

                        Text {
                            text: root.tr("RECENTLY PLAYED", "最近播放")
                            font.family: player.uiFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: root.pal.textMuted
                        }

                        Repeater {
                            model: player.recentItems.slice(0, 5)
                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 6
                                color: recMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Text {
                                        text: modelData.title
                                        font.family: player.uiFont
                                        font.pixelSize: 12
                                        color: root.pal.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: modelData.positionLabel + " / " + modelData.durationLabel
                                        font.family: player.monoFont
                                        font.pixelSize: 11
                                        color: root.pal.textMuted
                                    }
                                }
                                MouseArea {
                                    id: recMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: player.openMedia(modelData.target)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
