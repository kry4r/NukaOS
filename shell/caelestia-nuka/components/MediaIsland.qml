import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 Dynamic Media Island (MPRIS2 Music & Video Control Center)
// - Drops seamlessly from the center Top Bar with smooth concave outer corner fillets
// - Strict AGENTS.md aesthetics: solid etched matte frost, high-contrast ivory/ink controls,
//   restrained champagne-gold accent, zero redundant gray subtitles, 2560x1440 compact density.
Item {
    id: root

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textSecondary: isDark ? "#C2C2CE" : "#3E3E4A"
    property color textMuted: isDark ? "#868694" : "#626270"

    // Multi-player MPRIS2 model from `nuka-media watch`
    property string activeId: ""
    property var players: []

    readonly property var activePlayer: {
        if (!players || players.length === 0) return null
        for (var i = 0; i < players.length; i++) {
            if (players[i].id === activeId) return players[i]
        }
        return players[0]
    }

    readonly property real shoulder: 14
    readonly property real bodyWidth: 364

    signal playPauseClicked(string playerId)
    signal nextClicked(string playerId)
    signal previousClicked(string playerId)
    signal shuffleClicked(string playerId)
    signal seekRequested(string playerId, real seconds)
    signal sourceSelected(string playerId)

    width: bodyWidth + shoulder * 2
    implicitWidth: width
    implicitHeight: contentCol.implicitHeight + 24

    function formatTime(sec) {
        var s = Math.max(0, Math.floor(Number(sec || 0)))
        var m = Math.floor(s / 60)
        var r = s % 60
        return m + ":" + (r < 10 ? "0" + r : "" + r)
    }

    // Seamless concave-fillet notch silhouette bridging cleanly from the Top Bar
    Canvas {
        id: notchBg
        anchors.fill: parent
        smooth: true

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: root
            function onIsDarkChanged() { notchBg.requestPaint() }
        }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)

            var s = root.shoulder
            var r = 14
            var w = width
            var h = height

            ctx.beginPath()
            // Top edge with concave shoulders flaring outward into the top bar
            ctx.moveTo(0, 0)
            ctx.lineTo(w, 0)
            ctx.quadraticCurveTo(w - s, 0, w - s, s)
            ctx.lineTo(w - s, h - r)
            ctx.quadraticCurveTo(w - s, h, w - s - r, h)
            ctx.lineTo(s + r, h)
            ctx.quadraticCurveTo(s, h, s, h - r)
            ctx.lineTo(s, s)
            ctx.quadraticCurveTo(s, 0, 0, 0)
            ctx.closePath()

            ctx.fillStyle = root.isDark ? "rgba(16, 16, 22, 0.90)" : "rgba(248, 247, 244, 0.93)"
            ctx.fill()

            // Crisp 1px architectural rim along sides & bottom (open at top to fuse with bar)
            ctx.beginPath()
            ctx.moveTo(0, 0.5)
            ctx.quadraticCurveTo(s, 0.5, s, s)
            ctx.lineTo(s, h - r)
            ctx.quadraticCurveTo(s, h - 0.5, s + r, h - 0.5)
            ctx.lineTo(w - s - r, h - 0.5)
            ctx.quadraticCurveTo(w - s, h - 0.5, w - s, h - r)
            ctx.lineTo(w - s, s)
            ctx.quadraticCurveTo(w - s, 0.5, w, 0.5)
            ctx.strokeStyle = root.isDark ? "rgba(255, 255, 255, 0.11)" : "rgba(18, 18, 26, 0.11)"
            ctx.lineWidth = 1
            ctx.stroke()
        }

        Component.onCompleted: requestPaint()
    }

    ColumnLayout {
        id: contentCol
        x: root.shoulder + 12
        y: 10
        width: root.bodyWidth - 24
        spacing: 10

        // ==================== HERO NOW-PLAYING CARD ====================
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroCol.implicitHeight + 20
            radius: 10
            color: root.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.04)
            border.width: 1
            border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)

            ColumnLayout {
                id: heroCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Album Art / Video Thumbnail
                    Rectangle {
                        Layout.preferredWidth: 68
                        Layout.preferredHeight: 68
                        radius: 8
                        clip: true
                        color: root.isDark ? "#1C1C26" : "#E5E4DE"
                        border.width: 1
                        border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)

                        Image {
                            id: coverImg
                            anchors.fill: parent
                            source: root.activePlayer ? String(root.activePlayer.art_url || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            sourceSize: Qt.size(48, 48)
                            source: root.isDark ? "../icons/music.svg" : "../icons/music-dark.svg"
                            opacity: 0.72
                            visible: !coverImg.visible
                        }
                    }

                    // Track / Video Metadata
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: root.activePlayer ? String(root.activePlayer.app_name || "Media") : (root.lang === "zh" ? "无媒体" : "No Media")
                                color: root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }

                            Rectangle {
                                visible: root.activePlayer && root.activePlayer.media_kind === "video"
                                radius: 4
                                implicitWidth: vidLbl.implicitWidth + 8
                                implicitHeight: 14
                                color: root.isDark ? Qt.rgba(0.357, 0.553, 0.937, 0.18) : Qt.rgba(0.231, 0.420, 0.769, 0.12)
                                Text {
                                    id: vidLbl
                                    anchors.centerIn: parent
                                    text: "VIDEO"
                                    color: root.isDark ? "#8BB2F8" : "#3B6BC4"
                                    font.family: root.monoFont
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.activePlayer ? String(root.activePlayer.title || "") : (root.lang === "zh" ? "当前无播放内容" : "Nothing Playing")
                            color: root.textPrimary
                            font.family: root.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: root.activePlayer ? String(root.activePlayer.artist || "") : ""
                            color: root.textSecondary
                            font.family: root.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: root.activePlayer ? String(root.activePlayer.album || "") : ""
                            color: root.textMuted
                            font.family: root.fontFamily
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }

                // Crisp Interactive Playback Seek Track
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.activePlayer && Number(root.activePlayer.duration_secs || 0) > 0

                    Item {
                        Layout.fillWidth: true
                        height: 10

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 3
                            radius: 1.5
                            color: root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.08, 0.08, 0.12, 0.12)

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                radius: 1.5
                                width: {
                                    var dur = root.activePlayer ? Number(root.activePlayer.duration_secs || 0) : 0
                                    var pos = root.activePlayer ? Number(root.activePlayer.position_secs || 0) : 0
                                    return dur > 0 ? Math.max(0, Math.min(parent.width, parent.width * (pos / dur))) : 0
                                }
                                color: root.isDark ? "#EAEAF0" : "#18181F"
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                if (!root.activePlayer) return
                                var dur = Number(root.activePlayer.duration_secs || 0)
                                if (dur > 0 && width > 0) {
                                    var ratio = Math.max(0, Math.min(1, mouse.x / width))
                                    root.seekRequested(String(root.activePlayer.id || ""), ratio * dur)
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: root.activePlayer ? root.formatTime(root.activePlayer.position_secs) : "0:00"
                            color: root.textMuted
                            font.family: root.monoFont
                            font.pixelSize: 10
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.activePlayer ? root.formatTime(root.activePlayer.duration_secs) : "0:00"
                            color: root.textMuted
                            font.family: root.monoFont
                            font.pixelSize: 10
                        }
                    }
                }

                // Centered Transport Controls: Shuffle | Prev | High-Contrast Pill Play/Pause | Next
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10

                    // Shuffle
                    Rectangle {
                        width: 28; height: 28; radius: 14
                        color: shufMa.containsMouse
                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.08, 0.08, 0.12, 0.05))
                        border.width: (root.activePlayer && root.activePlayer.shuffle) ? 1 : 0
                        border.color: root.goldPrimary
                        Image {
                            anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                            source: root.isDark ? "../icons/shuffle.svg" : "../icons/shuffle-dark.svg"
                            opacity: (root.activePlayer && root.activePlayer.shuffle) ? 1.0 : 0.72
                        }
                        MouseArea {
                            id: shufMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.shuffleClicked(String(root.activePlayer.id || ""))
                        }
                    }

                    // Previous
                    Rectangle {
                        width: 28; height: 28; radius: 14
                        color: prevMa.containsMouse
                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.08, 0.08, 0.12, 0.05))
                        Image {
                            anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                            source: root.isDark ? "../icons/prev.svg" : "../icons/prev-dark.svg"
                            opacity: 0.90
                        }
                        MouseArea {
                            id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.previousClicked(String(root.activePlayer.id || ""))
                        }
                    }

                    // Primary Play/Pause Pill (High-contrast neutral ivory on dark / ink on light)
                    Rectangle {
                        width: 44; height: 28; radius: 14
                        color: root.isDark
                            ? (playMa.containsMouse ? "#FFFFFF" : "#ECECF2")
                            : (playMa.containsMouse ? "#282834" : "#18181F")
                        Image {
                            anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                            readonly property bool playing: root.activePlayer && root.activePlayer.status === "playing"
                            source: root.isDark
                                ? (playing ? "../icons/pause-dark.svg" : "../icons/play-dark.svg")
                                : (playing ? "../icons/pause.svg" : "../icons/play.svg")
                        }
                        MouseArea {
                            id: playMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.playPauseClicked(String(root.activePlayer.id || ""))
                        }
                    }

                    // Next
                    Rectangle {
                        width: 28; height: 28; radius: 14
                        color: nextMa.containsMouse
                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.08, 0.08, 0.12, 0.05))
                        Image {
                            anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                            source: root.isDark ? "../icons/next.svg" : "../icons/next-dark.svg"
                            opacity: 0.90
                        }
                        MouseArea {
                            id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer) root.nextClicked(String(root.activePlayer.id || ""))
                        }
                    }
                }
            }
        }

        // ==================== MULTI-SOURCE LIST (MUSIC + VIDEO) ====================
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: root.players && root.players.length > 0

            Text {
                text: root.lang === "zh" ? "播放源" : "SOURCES"
                color: root.textMuted
                font.family: root.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 0.9
            }

            Repeater {
                model: root.players
                delegate: Rectangle {
                    id: srcRow
                    required property var modelData
                    readonly property bool isSelected: root.activePlayer && root.activePlayer.id === modelData.id
                    readonly property bool isPlaying: modelData.status === "playing"

                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: isSelected
                        ? (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
                        : (srcMa.containsMouse
                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0.08, 0.08, 0.12, 0.025)))
                    border.width: 1
                    border.color: isSelected
                        ? root.goldPrimary
                        : (root.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.08, 0.08, 0.12, 0.06))

                    MouseArea {
                        id: srcMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sourceSelected(String(srcRow.modelData.id || ""))
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: String(srcRow.modelData.app_name || "Media")
                                color: root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: String(srcRow.modelData.title || "")
                                color: root.textPrimary
                                font.family: root.fontFamily
                                font.pixelSize: 12
                                font.weight: srcRow.isSelected ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }
                        }

                        // Compact per-source Play/Pause circle button
                        Rectangle {
                            width: 24; height: 24; radius: 12
                            color: srcBtnMa.containsMouse
                                ? (root.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0.08, 0.08, 0.12, 0.14))
                                : (root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                            Image {
                                anchors.centerIn: parent; width: 10; height: 10; sourceSize: Qt.size(20, 20)
                                source: root.isDark
                                    ? (srcRow.isPlaying ? "../icons/pause.svg" : "../icons/play.svg")
                                    : (srcRow.isPlaying ? "../icons/pause-dark.svg" : "../icons/play-dark.svg")
                            }
                            MouseArea {
                                id: srcBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.playPauseClicked(String(srcRow.modelData.id || ""))
                            }
                        }
                    }
                }
            }
        }
    }
}
