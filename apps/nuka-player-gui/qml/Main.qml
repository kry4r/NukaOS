import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: root
    width: 1280
    height: 720
    minimumWidth: 880
    minimumHeight: 540
    visible: true
    title: player.title + " — Player"
    color: player.palette.bgWindow

    readonly property var pal: player.palette
    readonly property bool zh: player.isZh
    property bool isFullscreen: visibility === Window.FullScreen

    function tr(en, zhText) {
        return zh ? zhText : en
    }

    function toggleFullscreen() {
        if (root.visibility === Window.FullScreen) {
            root.showNormal()
        } else {
            root.showFullScreen()
        }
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

    // Global keyboard shortcuts
    Shortcut { sequence: "Space"; onActivated: player.togglePlayPause() }
    Shortcut { sequence: "Left"; onActivated: player.seekRelative(-10) }
    Shortcut { sequence: "Right"; onActivated: player.seekRelative(10) }
    Shortcut { sequence: "Shift+Left"; onActivated: player.seekRelative(-30) }
    Shortcut { sequence: "Shift+Right"; onActivated: player.seekRelative(30) }
    Shortcut { sequence: "Up"; onActivated: player.setVolume(player.volume + 5) }
    Shortcut { sequence: "Down"; onActivated: player.setVolume(player.volume - 5) }
    Shortcut { sequence: "M"; onActivated: player.toggleMute() }
    Shortcut { sequence: "F"; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "F11"; onActivated: root.toggleFullscreen() }
    Shortcut { sequence: "["; onActivated: player.setSpeed(player.speed - 0.25) }
    Shortcut { sequence: "]"; onActivated: player.setSpeed(player.speed + 0.25) }
    Shortcut { sequence: "V"; onActivated: player.cycleSubtitleTrack() }
    Shortcut { sequence: "A"; onActivated: player.cycleAudioTrack() }
    Shortcut { sequence: "L"; onActivated: player.toggleAbLoop() }
    Shortcut { sequence: "S"; onActivated: player.takeScreenshot() }
    Shortcut { sequence: "Ctrl+O"; onActivated: player.setOpenModalVisible(true) }
    Shortcut { sequence: "Ctrl+U"; onActivated: player.setOpenModalVisible(true) }
    Shortcut { sequence: "Ctrl+W"; onActivated: root.close() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: root.close() }
    Shortcut { sequence: "Escape"; onActivated: {
        if (player.openModalVisible) {
            player.setOpenModalVisible(false)
        } else if (root.visibility === Window.FullScreen) {
            root.showNormal()
        }
    }}

    // Helper vector icon painter (crisp 1.5px stroke monochrome icons — zero emoji)
    component FlatIcon: Canvas {
        property string kind: "play"
        property color tint: root.pal.textPrimary
        property real strokeW: 1.7
        width: 18
        height: 18
        onKindChanged: requestPaint()
        onTintChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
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
                ctx.moveTo(w * 0.34, h * 0.22)
                ctx.lineTo(w * 0.78, h * 0.50)
                ctx.lineTo(w * 0.34, h * 0.78)
                ctx.closePath()
                ctx.fill()
            } else if (kind === "pause") {
                ctx.fillRect(w * 0.28, h * 0.24, w * 0.16, h * 0.52)
                ctx.fillRect(w * 0.56, h * 0.24, w * 0.16, h * 0.52)
            } else if (kind === "prev") {
                ctx.fillRect(w * 0.22, h * 0.26, w * 0.10, h * 0.48)
                ctx.beginPath()
                ctx.moveTo(w * 0.76, h * 0.26)
                ctx.lineTo(w * 0.38, h * 0.50)
                ctx.lineTo(w * 0.76, h * 0.74)
                ctx.closePath()
                ctx.fill()
            } else if (kind === "next") {
                ctx.fillRect(w * 0.68, h * 0.26, w * 0.10, h * 0.48)
                ctx.beginPath()
                ctx.moveTo(w * 0.24, h * 0.26)
                ctx.lineTo(w * 0.62, h * 0.50)
                ctx.lineTo(w * 0.24, h * 0.74)
                ctx.closePath()
                ctx.fill()
            } else if (kind === "back10") {
                ctx.beginPath()
                ctx.arc(w * 0.50, h * 0.54, w * 0.34, -Math.PI * 0.68, Math.PI * 1.15, false)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.26, h * 0.24)
                ctx.lineTo(w * 0.43, h * 0.17)
                ctx.lineTo(w * 0.40, h * 0.35)
                ctx.stroke()
            } else if (kind === "fwd10") {
                ctx.beginPath()
                ctx.arc(w * 0.50, h * 0.54, w * 0.34, -Math.PI * 0.15, Math.PI * 1.68, false)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(w * 0.74, h * 0.24)
                ctx.lineTo(w * 0.57, h * 0.17)
                ctx.lineTo(w * 0.60, h * 0.35)
                ctx.stroke()
            } else if (kind === "volume") {
                ctx.beginPath()
                ctx.moveTo(w * 0.16, h * 0.39)
                ctx.lineTo(w * 0.34, h * 0.39)
                ctx.lineTo(w * 0.54, h * 0.22)
                ctx.lineTo(w * 0.54, h * 0.78)
                ctx.lineTo(w * 0.34, h * 0.61)
                ctx.lineTo(w * 0.16, h * 0.61)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.arc(w * 0.58, h * 0.50, w * 0.17, -0.75, 0.75, false)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(w * 0.58, h * 0.50, w * 0.29, -0.82, 0.82, false)
                ctx.stroke()
            } else if (kind === "mute") {
                ctx.beginPath()
                ctx.moveTo(w * 0.16, h * 0.39)
                ctx.lineTo(w * 0.34, h * 0.39)
                ctx.lineTo(w * 0.54, h * 0.22)
                ctx.lineTo(w * 0.54, h * 0.78)
                ctx.lineTo(w * 0.34, h * 0.61)
                ctx.lineTo(w * 0.16, h * 0.61)
                ctx.closePath()
                ctx.fill()
                ctx.beginPath()
                ctx.moveTo(w * 0.66, h * 0.36)
                ctx.lineTo(w * 0.86, h * 0.64)
                ctx.moveTo(w * 0.86, h * 0.36)
                ctx.lineTo(w * 0.66, h * 0.64)
                ctx.stroke()
            } else if (kind === "fullscreen") {
                var p = 0.20
                var len = 0.24
                ctx.beginPath()
                ctx.moveTo(w * p, h * (p + len)); ctx.lineTo(w * p, h * p); ctx.lineTo(w * (p + len), h * p)
                ctx.moveTo(w * (1 - p - len), h * p); ctx.lineTo(w * (1 - p), h * p); ctx.lineTo(w * (1 - p), h * (p + len))
                ctx.moveTo(w * p, h * (1 - p - len)); ctx.lineTo(w * p, h * (1 - p)); ctx.lineTo(w * (p + len), h * (1 - p))
                ctx.moveTo(w * (1 - p - len), h * (1 - p)); ctx.lineTo(w * (1 - p), h * (1 - p)); ctx.lineTo(w * (1 - p), h * (1 - p - len))
                ctx.stroke()
            } else if (kind === "close") {
                ctx.beginPath()
                ctx.moveTo(w * 0.26, h * 0.26)
                ctx.lineTo(w * 0.74, h * 0.74)
                ctx.moveTo(w * 0.74, h * 0.26)
                ctx.lineTo(w * 0.26, h * 0.74)
                ctx.stroke()
            } else if (kind === "audioDisc") {
                ctx.beginPath()
                ctx.arc(w * 0.50, h * 0.50, w * 0.38, 0, Math.PI * 2)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(w * 0.50, h * 0.50, w * 0.12, 0, Math.PI * 2)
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ============================================================
        // 1. TOP TOOLBAR (44px, pure frosted matte, logo-free)
        // ============================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            NukaGlassSurface {
                anchors.fill: parent
                isDark: player.isDark
                radius: 0
                veilOpacity: player.isDark ? 0.94 : 0.96
                grainOpacity: 0.018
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

                // Open button (logo-free clean top-left)
                Rectangle {
                    id: openBtn
                    Layout.preferredHeight: 28
                    implicitWidth: openRow.implicitWidth + 22
                    radius: 6
                    color: openMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgSurface
                    border.width: 1
                    border.color: openMa.containsMouse ? root.pal.borderStrong : root.pal.border

                    RowLayout {
                        id: openRow
                        anchors.centerIn: parent
                        spacing: 6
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

                // Subtle vertical hairline
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: root.pal.borderStrong
                }

                // Filename / Media title
                Text {
                    text: player.title
                    font.family: player.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: root.pal.textPrimary
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 460
                }

                // Compact technical codec badge
                Rectangle {
                    visible: player.codecBadge.length > 0
                    Layout.preferredHeight: 22
                    implicitWidth: badgeTxt.implicitWidth + 16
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

                Item { Layout.fillWidth: true }

                // Right segmented pill: Queue | Info (toggles side rail)
                Rectangle {
                    Layout.preferredHeight: 28
                    implicitWidth: railSegRow.implicitWidth + 6
                    radius: 7
                    color: root.pal.bgPill
                    border.width: 1
                    border.color: root.pal.border

                    RowLayout {
                        id: railSegRow
                        anchors.centerIn: parent
                        spacing: 2

                        Rectangle {
                            Layout.preferredHeight: 22
                            implicitWidth: qLbl.implicitWidth + 18
                            radius: 5
                            color: (player.railVisible && player.railTab === "queue")
                                ? root.pal.bgSurface : "transparent"
                            border.width: (player.railVisible && player.railTab === "queue") ? 1 : 0
                            border.color: root.pal.borderStrong

                            Text {
                                id: qLbl
                                anchors.centerIn: parent
                                text: root.tr("Queue", "队列")
                                font.family: player.uiFont
                                font.pixelSize: 12
                                font.weight: (player.railVisible && player.railTab === "queue")
                                    ? Font.DemiBold : Font.Medium
                                color: (player.railVisible && player.railTab === "queue")
                                    ? root.pal.textPrimary : root.pal.textSecondary
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (player.railVisible && player.railTab === "queue") {
                                        player.setRailVisible(false)
                                    } else {
                                        player.setRailTab("queue")
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 22
                            implicitWidth: iLbl.implicitWidth + 18
                            radius: 5
                            color: (player.railVisible && player.railTab === "chapters")
                                ? root.pal.bgSurface : "transparent"
                            border.width: (player.railVisible && player.railTab === "chapters") ? 1 : 0
                            border.color: root.pal.borderStrong

                            Text {
                                id: iLbl
                                anchors.centerIn: parent
                                text: root.tr("Info", "详情")
                                font.family: player.uiFont
                                font.pixelSize: 12
                                font.weight: (player.railVisible && player.railTab === "chapters")
                                    ? Font.DemiBold : Font.Medium
                                color: (player.railVisible && player.railTab === "chapters")
                                    ? root.pal.textPrimary : root.pal.textSecondary
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (player.railVisible && player.railTab === "chapters") {
                                        player.setRailVisible(false)
                                    } else {
                                        player.setRailTab("chapters")
                                    }
                                }
                            }
                        }
                    }
                }

                // Close window button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 6
                    color: closeMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"

                    FlatIcon {
                        anchors.centerIn: parent
                        kind: "close"
                        width: 14
                        height: 14
                        strokeW: 1.6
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
        // 2. MAIN WORKSPACE: VIEWPORT + RIGHT QUEUE/CHAPTERS/INFO RAIL
        // ============================================================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ---- Cinema / Audio Viewport ----
            Rectangle {
                id: viewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: player.mediaKind === "audio" ? root.pal.bgWindow : root.pal.bgViewport
                clip: true

                // Real embedded QtMultimedia surface (dynamically loaded when QtMultimedia is enabled)
                Loader {
                    id: embeddedLoader
                    anchors.fill: parent
                    active: player.useEmbeddedEngine
                    source: active ? "EmbeddedMediaSurface.qml" : ""
                    onLoaded: {
                        if (item) item.controller = player
                    }
                }

                // Preview frame / poster surface (used by offscreen verification or external mpv backdrop)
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
                    spacing: 10
                    visible: player.engineMode === "mpv" && player.mediaKind !== "audio" && player.previewFrameUrl.length === 0 && player.target.length > 0

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 54
                        height: 54
                        radius: 27
                        color: "#181820"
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
                            ? root.tr("Hardware mpv Cinema Engine Active", "mpv 硬件解码窗口运行中")
                            : root.tr("Ready to Launch mpv Cinema Engine", "准备启动 mpv 硬件解码引擎")
                        font.family: player.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: "#F2F2F5"
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: player.codecBadge + "  ·  JSON-RPC IPC"
                        font.family: player.monoFont
                        font.pixelSize: 11
                        color: "#9A9AAA"
                    }
                }

                // Pure Audio Stage (architectural matte vinyl / waveform studio view)
                Item {
                    anchors.fill: parent
                    visible: player.mediaKind === "audio"

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 18
                        width: Math.min(parent.width - 80, 440)

                        // Minimalist matte audio emblem plate
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 176
                            height: 176
                            radius: 14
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
                                    // Crisp equalizer architectural bars (center bar champagne-gold)
                                    var bars = [0.34, 0.56, 0.74, 0.92, 0.64, 0.80, 0.48, 0.62, 0.38]
                                    var barW = 6
                                    var gap = 8
                                    var totalW = bars.length * barW + (bars.length - 1) * gap
                                    var startX = (width - totalW) / 2
                                    var maxH = 84
                                    var cy = height / 2
                                    for (var i = 0; i < bars.length; i++) {
                                        var bh = bars[i] * maxH
                                        ctx.fillStyle = (i === 3 || i === 5)
                                            ? root.pal.gold
                                            : (root.pal.textSecondary)
                                        var x = startX + i * (barW + gap)
                                        var y = cy - bh / 2
                                        ctx.beginPath()
                                        ctx.roundedRect(x, y, barW, bh, 3, 3)
                                        ctx.fill()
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

                        // Subtle acoustic spectrum ribbon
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

                // Idle empty state (clean drop target + recent quick-resume)
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 14
                    visible: player.mediaKind === "idle"

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 60
                        height: 60
                        radius: 14
                        color: "#15151D"
                        border.width: 1
                        border.color: "#2B2B38"

                        FlatIcon {
                            anchors.centerIn: parent
                            kind: "play"
                            width: 24
                            height: 24
                            tint: root.pal.gold
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.tr("Drop a video, audio file, or playlist here", "拖入视频、音频或播放列表文件")
                        font.family: player.uiFont
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: "#E8E8EE"
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.tr("Supports MKV, MP4, WebM, FLAC, Opus, HLS & hardware mpv IPC", "支持 MKV / MP4 / WebM / FLAC / Opus / HLS 与 mpv 硬件解码")
                        font.family: player.uiFont
                        font.pixelSize: 12
                        color: "#868696"
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        height: 32
                        width: idleOpenTxt.implicitWidth + 28
                        radius: 7
                        color: root.pal.gold

                        Text {
                            id: idleOpenTxt
                            anchors.centerIn: parent
                            text: root.tr("Open File or Stream URL", "打开本地文件或流地址")
                            font.family: player.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: "#0E0E13"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: player.setOpenModalVisible(true)
                        }
                    }
                }

                // Subtitle overlay (clean cinema typography with subtle contrast backing)
                Item {
                    visible: player.subtitleText.length > 0 && player.mediaKind !== "audio" && player.currentSubtitleLabel !== "Off"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 28
                    width: Math.min(parent.width - 64, subText.implicitWidth + 28)
                    height: subText.implicitHeight + 12

                    Rectangle {
                        anchors.fill: parent
                        radius: 5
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

                // Subtle click-to-toggle / double-click fullscreen on video viewport
                MouseArea {
                    anchors.fill: parent
                    visible: player.mediaKind !== "idle"
                    z: -1
                    onClicked: player.togglePlayPause()
                    onDoubleClicked: root.toggleFullscreen()
                }

                // Subtle inline toast pill
                Rectangle {
                    visible: player.toastText.length > 0
                    anchors.top: parent.top
                    anchors.topMargin: 14
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 30
                    width: toastLbl.implicitWidth + 24
                    radius: 7
                    color: player.isDark ? "#E616161F" : "#F0FFFFFF"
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

            // ---- Right Rail: Queue / Chapters + Media Info ----
            Item {
                visible: player.railVisible
                Layout.preferredWidth: 268
                Layout.fillHeight: true

                NukaGlassSurface {
                    anchors.fill: parent
                    isDark: player.isDark
                    radius: 0
                    veilOpacity: player.isDark ? 0.94 : 0.96
                    grainOpacity: 0.016
                    showBorder: false
                    showTopHairline: false
                }

                // Left hairline divider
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

                    // Top segmented switcher: Queue | Chapters
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 24
                            height: 30
                            radius: 7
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
                                    radius: 5
                                    color: player.railTab === "queue" ? root.pal.bgSurface : "transparent"
                                    border.width: player.railTab === "queue" ? 1 : 0
                                    border.color: root.pal.borderStrong

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.tr("Queue", "队列")
                                        font.family: player.uiFont
                                        font.pixelSize: 12
                                        font.weight: player.railTab === "queue" ? Font.DemiBold : Font.Medium
                                        color: player.railTab === "queue" ? root.pal.textPrimary : root.pal.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: player.setRailTab("queue")
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 5
                                    color: player.railTab === "chapters" ? root.pal.bgSurface : "transparent"
                                    border.width: player.railTab === "chapters" ? 1 : 0
                                    border.color: root.pal.borderStrong

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.tr("Chapters", "章节")
                                        font.family: player.uiFont
                                        font.pixelSize: 12
                                        font.weight: player.railTab === "chapters" ? Font.DemiBold : Font.Medium
                                        color: player.railTab === "chapters" ? root.pal.textPrimary : root.pal.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: player.setRailTab("chapters")
                                    }
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: root.pal.border
                        }
                    }

                    // Chapters ListView
                    ListView {
                        visible: player.railTab === "chapters"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        topMargin: 10
                        bottomMargin: 10
                        leftMargin: 10
                        rightMargin: 10
                        spacing: 3
                        clip: true
                        model: player.chapters

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isActive: index === player.activeChapterIndex
                            width: ListView.view.width - 20
                            height: 36
                            radius: 6
                            color: isActive ? root.pal.bgActiveRow : (chMa.containsMouse ? root.pal.bgSurfaceHover : "transparent")

                            // 3px champagne-gold active left precision bar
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
                            text: root.tr("No embedded chapters", "此媒体无内置章节")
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
                        topMargin: 10
                        bottomMargin: 10
                        leftMargin: 10
                        rightMargin: 10
                        spacing: 3
                        clip: true
                        model: player.queue

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isActive: index === player.queueIndex
                            width: ListView.view.width - 20
                            height: 38
                            radius: 6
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

                    // Bottom Media Info readout (Codec / Audio / Subtitles / Engine)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: root.pal.border
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.margins: 14
                        spacing: 9

                        Repeater {
                            model: [
                                { k: root.tr("Codec", "编码"), v: player.codecInfo },
                                { k: root.tr("Audio", "音频"), v: player.audioInfo },
                                { k: root.tr("Subtitles", "字幕"), v: player.subtitleInfo },
                                { k: root.tr("Engine", "引擎"), v: player.engineLabel }
                            ]
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Text {
                                    text: modelData.k
                                    font.family: player.uiFont
                                    font.pixelSize: 12
                                    color: root.pal.textMuted
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.v
                                    font.family: player.monoFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: root.pal.textPrimary
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 162
                                }
                            }
                        }
                    }
                }
            }
        }

        // ============================================================
        // 3. BOTTOM TRANSPORT CONTROL DECK (64px, pure frosted matte)
        // ============================================================
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 68

            NukaGlassSurface {
                anchors.fill: parent
                isDark: player.isDark
                radius: 0
                veilOpacity: player.isDark ? 0.95 : 0.97
                grainOpacity: 0.018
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
                spacing: 6

                // Full-width precision timeline rail with chapter ticks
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

                        // Progress fill
                        Rectangle {
                            width: Math.max(0, Math.min(parent.width, parent.width * player.progressRatio))
                            height: parent.height
                            radius: parent.radius
                            color: root.pal.gold
                        }

                        // Chapter tick markers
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
                        width: scrubMa.containsMouse ? 12 : 10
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

                // Controls row: Timestamps | Transport Center | Volume & Pills Right
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Left: Monospace timestamp
                    Row {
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

                    // Center: Flat monochrome transport cluster
                    Row {
                        anchors.centerIn: parent
                        spacing: 14

                        // Previous track
                        Rectangle {
                            width: 28; height: 28; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: prevMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "prev"
                                width: 16; height: 16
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

                        // Seek -10s
                        Rectangle {
                            width: 28; height: 28; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: b10Ma.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "back10"
                                width: 17; height: 17
                                tint: root.pal.textSecondary
                            }
                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: 1
                                text: "10"
                                font.family: player.monoFont
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                color: root.pal.textSecondary
                            }
                            MouseArea {
                                id: b10Ma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.seekRelative(-10)
                            }
                        }

                        // Primary Play/Pause Circle
                        Rectangle {
                            width: 34; height: 34; radius: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: playMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgSurface
                            border.width: 1.4
                            border.color: root.pal.textPrimary

                            FlatIcon {
                                anchors.centerIn: parent
                                kind: player.playing ? "pause" : "play"
                                width: 16; height: 16
                                tint: root.pal.textPrimary
                            }
                            MouseArea {
                                id: playMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.togglePlayPause()
                            }
                        }

                        // Seek +10s
                        Rectangle {
                            width: 28; height: 28; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: f10Ma.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "fwd10"
                                width: 17; height: 17
                                tint: root.pal.textSecondary
                            }
                            Text {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: 1
                                text: "10"
                                font.family: player.monoFont
                                font.pixelSize: 8
                                font.weight: Font.Bold
                                color: root.pal.textSecondary
                            }
                            MouseArea {
                                id: f10Ma
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.seekRelative(10)
                            }
                        }

                        // Next track
                        Rectangle {
                            width: 28; height: 28; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: nextMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "next"
                                width: 16; height: 16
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

                    // Right: Volume + compact technical pills + Fullscreen
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // Mute icon
                        Rectangle {
                            width: 26; height: 26; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: muteMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: (player.muted || player.volume <= 0.1) ? "mute" : "volume"
                                width: 16; height: 16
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

                        // Compact volume track
                        Item {
                            width: 68
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 3
                                radius: 1.5
                                color: root.pal.goldTrack

                                Rectangle {
                                    width: parent.width * Math.min(1.0, (player.muted ? 0 : player.volume) / 100.0)
                                    height: parent.height
                                    radius: 1.5
                                    color: root.pal.textSecondary
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: function(mouse) {
                                    player.setVolume((mouse.x / Math.max(1, width)) * 100.0)
                                }
                                onPositionChanged: function(mouse) {
                                    if (pressed) player.setVolume((mouse.x / Math.max(1, width)) * 100.0)
                                }
                            }
                        }

                        // Speed pill
                        Rectangle {
                            height: 24
                            width: spdTxt.implicitWidth + 14
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: spdMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                            border.width: 1
                            border.color: player.speed !== 1.0 ? root.pal.gold : root.pal.border

                            Text {
                                id: spdTxt
                                anchors.centerIn: parent
                                text: player.speedLabel
                                font.family: player.monoFont
                                font.pixelSize: 11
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

                        // Audio track pill
                        Rectangle {
                            height: 24
                            width: Math.min(92, audTxt.implicitWidth + 14)
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: audMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                            border.width: 1
                            border.color: root.pal.border

                            Text {
                                id: audTxt
                                anchors.centerIn: parent
                                text: player.currentAudioLabel
                                font.family: player.monoFont
                                font.pixelSize: 11
                                color: root.pal.textSecondary
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, 78)
                            }
                            MouseArea {
                                id: audMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.cycleAudioTrack()
                            }
                        }

                        // Subtitle track pill
                        Rectangle {
                            height: 24
                            width: Math.min(96, subPillTxt.implicitWidth + 14)
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: subMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                            border.width: 1
                            border.color: player.currentSubtitleLabel !== "Off" ? root.pal.borderStrong : root.pal.border

                            Text {
                                id: subPillTxt
                                anchors.centerIn: parent
                                text: player.currentSubtitleLabel
                                font.family: player.uiFont
                                font.pixelSize: 11
                                color: root.pal.textSecondary
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, 82)
                            }
                            MouseArea {
                                id: subMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: player.cycleSubtitleTrack()
                            }
                        }

                        // Engine badge / mpv toggle pill
                        Rectangle {
                            height: 24
                            width: engTxt.implicitWidth + 14
                            radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: engMa.containsMouse ? root.pal.bgSurfaceHover : root.pal.bgPill
                            border.width: 1
                            border.color: player.engineMode === "mpv" ? root.pal.gold : root.pal.border

                            Text {
                                id: engTxt
                                anchors.centerIn: parent
                                text: player.engineMode === "mpv" ? "mpv" : "Qt"
                                font.family: player.monoFont
                                font.pixelSize: 11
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

                        // Fullscreen button
                        Rectangle {
                            width: 26; height: 26; radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: fsMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "fullscreen"
                                width: 15; height: 15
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
            width: 520
            height: modalCol.implicitHeight + 40
            anchors.centerIn: parent

            NukaSdfShadow {
                x: modalCard.x - spread
                y: modalCard.y - spread + shadowOffsetY
                targetWidth: modalCard.width
                targetHeight: modalCard.height
                radius: 12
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
                    radius: 12
                    veilOpacity: player.isDark ? 0.96 : 0.98
                    grainOpacity: 0.02
                }

                MouseArea {
                    anchors.fill: parent
                    // absorb clicks inside modal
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
                            width: 26; height: 26; radius: 6
                            color: mCloseMa.containsMouse ? root.pal.bgSurfaceHover : "transparent"
                            FlatIcon {
                                anchors.centerIn: parent
                                kind: "close"
                                width: 13; height: 13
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
                            radius: 7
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
                            radius: 7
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
                            implicitWidth: goTxt.implicitWidth + 24
                            radius: 7
                            color: root.pal.gold

                            Text {
                                id: goTxt
                                anchors.centerIn: parent
                                text: root.tr("Play", "播放")
                                font.family: player.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: "#0E0E13"
                            }
                            MouseArea {
                                anchors.fill: parent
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
