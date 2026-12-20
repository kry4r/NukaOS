import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 Performance Monitor Frosted HUD Panel
// - Real-time 2x2 metric sparklines (CPU, RAM+ZRAM, GPU, NET) + Top Processes table
// - Strict AGENTS.md aesthetics: 2560x1440 compact density, restrained semantic palette,
//   zero redundant gray descriptions.
Item {
    id: root

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#5E5E6C"

    property real cpuPercent: 0
    property real cpuTempC: 0
    property real ramUsedGib: 0
    property real ramTotalGib: 32
    property real ramPercent: 0
    property real gpuPercent: 0
    property real gpuTempC: 0
    property real netRxMbs: 0
    property real netTxMbs: 0
    property string schedulerMode: "Auto · EEVDF"
    property var cpuHistory: []
    property var ramHistory: []
    property var gpuHistory: []
    property var netHistory: []
    property var topProcesses: []

    signal openBtopRequested()

    width: 368
    implicitWidth: 368
    implicitHeight: col.implicitHeight + 24
    height: implicitHeight

    NukaGlassSurface {
        anchors.fill: parent
        isDark: root.isDark
        radius: 12
        veilColor: root.isDark ? "#0F0F15" : "#F8F7F4"
        veilOpacity: root.isDark ? 0.89 : 0.92
        borderColor: root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.76)
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 9

        // ==================== HEADER ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.lang === "zh" ? "性能监控" : "Performance"
                color: root.textPrimary
                font.family: root.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                height: 20; radius: 6
                width: schedLbl.implicitWidth + 12
                color: root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.05)
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09)
                Text {
                    id: schedLbl; anchors.centerIn: parent
                    text: root.schedulerMode
                    color: root.textMuted
                    font.family: root.monoFont
                    font.pixelSize: 10
                }
            }

            Rectangle {
                height: 20; radius: 6
                width: btopLbl.implicitWidth + 12
                color: btopMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                Text {
                    id: btopLbl; anchors.centerIn: parent
                    text: "btop"
                    color: root.textPrimary
                    font.family: root.monoFont
                    font.pixelSize: 10
                }
                MouseArea {
                    id: btopMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.openBtopRequested()
                }
            }
        }

        // ==================== 2x2 SPARKLINE TELEMETRY CARDS ====================
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: [
                    {
                        label: "CPU",
                        value: Math.round(root.cpuPercent) + "%" + (root.cpuTempC > 0 ? (" · " + Math.round(root.cpuTempC) + "°C") : ""),
                        hist: root.cpuHistory,
                        maxVal: 100.0,
                        lineColor: root.isDark ? "#D4AF37" : "#9C7614"
                    },
                    {
                        label: "RAM",
                        value: root.ramUsedGib.toFixed(1) + " / " + root.ramTotalGib.toFixed(0) + " GB",
                        hist: root.ramHistory,
                        maxVal: 100.0,
                        lineColor: root.isDark ? "#C4C6D2" : "#3A3C48"
                    },
                    {
                        label: "GPU",
                        value: Math.round(root.gpuPercent) + "%" + (root.gpuTempC > 0 ? (" · " + Math.round(root.gpuTempC) + "°C") : ""),
                        hist: root.gpuHistory,
                        maxVal: 100.0,
                        lineColor: root.isDark ? "#5B8DEF" : "#3B6BC4"
                    },
                    {
                        label: "NET",
                        value: "↓" + root.netRxMbs.toFixed(1) + " ↑" + root.netTxMbs.toFixed(1) + " MB/s",
                        hist: root.netHistory,
                        maxVal: 20.0,
                        lineColor: root.isDark ? "#46AE6B" : "#2E8550"
                    }
                ]
                delegate: Rectangle {
                    id: mCard
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    implicitHeight: 74
                    radius: 8
                    color: root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.72)
                    border.width: 1
                    border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 3

                        Text {
                            text: mCard.modelData.label
                            color: root.textMuted
                            font.family: root.monoFont
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: mCard.modelData.value
                            color: root.textPrimary
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Canvas {
                            id: spark
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            property var pts: mCard.modelData.hist || []
                            property real maxScale: Number(mCard.modelData.maxVal || 100)
                            property color strokeCol: mCard.modelData.lineColor
                            onPtsChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.reset()
                                ctx.clearRect(0, 0, width, height)
                                if (!pts || pts.length < 2) return
                                var hi = 0.0
                                for (var k = 0; k < pts.length; k++) {
                                    var v = Number(pts[k])
                                    if (v > hi) hi = v
                                }
                                var ceilVal = Math.max(hi * 1.35, Math.min(maxScale * 0.45, 25.0), 1.0)
                                // Translucent area fill under waveform
                                ctx.beginPath()
                                ctx.moveTo(0, height)
                                for (var i = 0; i < pts.length; i++) {
                                    var x = (i / (pts.length - 1)) * width
                                    var y = height - 2 - (Math.max(0, Number(pts[i])) / ceilVal) * (height - 4)
                                    ctx.lineTo(x, y)
                                }
                                ctx.lineTo(width, height)
                                ctx.closePath()
                                var r = Math.round(strokeCol.r * 255)
                                var g = Math.round(strokeCol.g * 255)
                                var b = Math.round(strokeCol.b * 255)
                                var grad = ctx.createLinearGradient(0, 0, 0, height)
                                grad.addColorStop(0.0, "rgba(" + r + "," + g + "," + b + "," + (root.isDark ? "0.24" : "0.18") + ")")
                                grad.addColorStop(1.0, "rgba(" + r + "," + g + "," + b + ",0.0)")
                                ctx.fillStyle = grad
                                ctx.fill()

                                // Crisp top waveform stroke
                                ctx.beginPath()
                                for (var j = 0; j < pts.length; j++) {
                                    var x2 = (j / (pts.length - 1)) * width
                                    var y2 = height - 2 - (Math.max(0, Number(pts[j])) / ceilVal) * (height - 4)
                                    if (j === 0) ctx.moveTo(x2, y2)
                                    else ctx.lineTo(x2, y2)
                                }
                                ctx.strokeStyle = strokeCol
                                ctx.lineWidth = 1.6
                                ctx.stroke()
                            }
                            Component.onCompleted: requestPaint()
                        }
                    }
                }
            }
        }

        // ==================== TOP PROCESSES COMPACT TABLE ====================
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: root.topProcesses && root.topProcesses.length > 0

            Text {
                text: root.lang === "zh" ? "进程排行" : "Top Processes"
                color: root.textMuted
                font.family: root.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
            }

            Repeater {
                model: root.topProcesses
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: String(modelData.name || "")
                        color: root.textPrimary
                        font.family: root.monoFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.preferredWidth: 42
                        horizontalAlignment: Text.AlignRight
                        text: Number(modelData.cpu_percent || 0).toFixed(1) + "%"
                        color: root.textMuted
                        font.family: root.monoFont
                        font.pixelSize: 10
                    }

                    Text {
                        Layout.preferredWidth: 58
                        horizontalAlignment: Text.AlignRight
                        text: {
                            var mb = Number(modelData.rss_mib || 0)
                            return mb >= 1024 ? (mb / 1024).toFixed(1) + " GB" : Math.round(mb) + " MB"
                        }
                        color: root.textMuted
                        font.family: root.monoFont
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
