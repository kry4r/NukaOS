import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 ServerStatus-Inspired Remote Probe Telemetry Panel
// - Displays region badge, IPv4/v6 reachability, RTT, uptime, live RX/TX + cumulative traffic,
//   CPU/RAM/Disk bars, multi-target TCP ping latency/loss strip, and rolling CPU sparkline
// - Built-in "+ Add" drawer supporting HTTPS Cloudflare Tunnel endpoints + 1-click CF Tunnel deploy command copy
// - Follows AGENTS.md: 2560x1440 compact density, zero redundant gray subtitles.
Item {
    id: root

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#5E5E6C"
    property color statusOk: isDark ? "#46AE6B" : "#2E8550"
    property color statusWarn: isDark ? "#D98245" : "#B86327"
    property color statusDanger: isDark ? "#D95B5B" : "#B54545"
    property color slateBlue: isDark ? "#5B8DEF" : "#3B6BC4"

    property int onlineCount: 0
    property int totalCount: 0
    property var servers: []
    property bool addFormOpen: false

    signal addServerRequested(string name, string endpoint, string token, string region)
    signal copyCfDeployRequested(string name, string region, string token)
    signal refreshRequested()

    width: 416
    implicitWidth: 416
    implicitHeight: panelCol.implicitHeight + 24
    height: implicitHeight

    function fmtRate(kib) {
        var v = Number(kib || 0)
        if (v >= 1024) return (v / 1024).toFixed(1) + "M"
        return Math.round(v) + "K"
    }

    function fmtTraffic(rxGib, txGib) {
        var tot = Number(rxGib || 0) + Number(txGib || 0)
        if (tot >= 1024) return (tot / 1024).toFixed(1) + "T"
        return Math.round(tot) + "G"
    }

    function fmtUptime(secs) {
        var s = Math.max(0, Number(secs || 0))
        if (s >= 86400) return Math.floor(s / 86400) + "d"
        if (s >= 3600) return Math.floor(s / 3600) + "h"
        return Math.max(1, Math.floor(s / 60)) + "m"
    }

    NukaGlassSurface {
        anchors.fill: parent
        isDark: root.isDark
        radius: 12
        veilColor: root.isDark ? "#0F0F15" : "#F8F7F4"
        veilOpacity: root.isDark ? 0.90 : 0.93
        borderColor: root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.78)
    }

    ColumnLayout {
        id: panelCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 8

        // ==================== HEADER ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.lang === "zh" ? "服务器探针" : "Server Probes"
                color: root.textPrimary
                font.family: root.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            // Sage Online Status Pill
            Rectangle {
                height: 20; radius: 6
                width: onlineRow.implicitWidth + 12
                color: root.isDark ? Qt.rgba(0.275, 0.682, 0.420, 0.15) : Qt.rgba(0.180, 0.522, 0.314, 0.11)
                Row {
                    id: onlineRow; anchors.centerIn: parent; spacing: 5
                    Rectangle {
                        width: 5; height: 5; radius: 2.5; anchors.verticalCenter: parent.verticalCenter
                        color: root.onlineCount > 0 ? root.statusOk : root.textMuted
                    }
                    Text {
                        text: root.onlineCount + "/" + root.totalCount + (root.lang === "zh" ? " 在线" : " Online")
                        color: root.statusOk
                        font.family: root.monoFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }
            }

            // 1-Click CF Tunnel Repo Deploy Command Copy
            Rectangle {
                height: 20; radius: 6
                width: cfLbl.implicitWidth + 12
                color: cfMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09)
                Text {
                    id: cfLbl; anchors.centerIn: parent
                    text: root.lang === "zh" ? "CF 一键部署" : "CF Deploy"
                    color: root.slateBlue
                    font.family: root.monoFont
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: cfMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyCfDeployRequested(nameIn.text.trim() || "hk-prod-01", regIn.text.trim() || "HK", tokIn.text.trim())
                }
            }

            // + Add Button
            Rectangle {
                height: 20; radius: 6
                width: addLbl.implicitWidth + 12
                color: addMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.addFormOpen ? root.goldPrimary : (root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09))
                Text {
                    id: addLbl; anchors.centerIn: parent
                    text: root.addFormOpen ? "×" : (root.lang === "zh" ? "+ 添加" : "+ Add")
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.addFormOpen = !root.addFormOpen
                }
            }
        }

        // ==================== INLINE COMPACT ADD-SERVER FORM ====================
        Rectangle {
            visible: root.addFormOpen
            Layout.fillWidth: true
            implicitHeight: formCol.implicitHeight + 16
            radius: 8
            color: root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.035)
            border.width: 1
            border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.09)

            ColumnLayout {
                id: formCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Rectangle {
                        Layout.preferredWidth: 102; height: 24; radius: 5
                        color: root.isDark ? Qt.rgba(0, 0, 0, 0.25) : "#FFFFFF"
                        border.width: 1; border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
                        TextInput {
                            id: nameIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                            color: root.textPrimary; font.family: root.monoFont; font.pixelSize: 10; clip: true
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: nameIn.text.length === 0; text: "hk-prod-01"; color: root.textMuted; font.family: root.monoFont; font.pixelSize: 10 }
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 46; height: 24; radius: 5
                        color: root.isDark ? Qt.rgba(0, 0, 0, 0.25) : "#FFFFFF"
                        border.width: 1; border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
                        TextInput {
                            id: regIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                            color: root.textPrimary; font.family: root.monoFont; font.pixelSize: 10; clip: true
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: regIn.text.length === 0; text: "HK"; color: root.textMuted; font.family: root.monoFont; font.pixelSize: 10 }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; height: 24; radius: 5
                        color: root.isDark ? Qt.rgba(0, 0, 0, 0.25) : "#FFFFFF"
                        border.width: 1; border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
                        TextInput {
                            id: epIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                            color: root.textPrimary; font.family: root.monoFont; font.pixelSize: 10; clip: true
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: epIn.text.length === 0; text: "https://xxx.trycloudflare.com/metrics"; color: root.textMuted; font.family: root.monoFont; font.pixelSize: 10 }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Rectangle {
                        Layout.fillWidth: true; height: 24; radius: 5
                        color: root.isDark ? Qt.rgba(0, 0, 0, 0.25) : "#FFFFFF"
                        border.width: 1; border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
                        TextInput {
                            id: tokIn; anchors.fill: parent; anchors.margins: 5; verticalAlignment: Text.AlignVCenter
                            color: root.textPrimary; font.family: root.monoFont; font.pixelSize: 10; clip: true
                            Text { anchors.verticalCenter: parent.verticalCenter; visible: tokIn.text.length === 0; text: "Bearer token"; color: root.textMuted; font.family: root.monoFont; font.pixelSize: 10 }
                        }
                    }
                    Rectangle {
                        height: 24; radius: 5; width: copyCmdLbl.implicitWidth + 12
                        color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                        Text { id: copyCmdLbl; anchors.centerIn: parent; text: root.lang === "zh" ? "复制 CF 命令" : "Copy CF Cmd"; color: root.textPrimary; font.family: root.fontFamily; font.pixelSize: 10 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copyCfDeployRequested(nameIn.text.trim() || "node-01", regIn.text.trim() || "HK", tokIn.text.trim()) }
                    }
                    Rectangle {
                        height: 24; radius: 5; width: saveLbl.implicitWidth + 14
                        color: root.isDark ? "#EAEAF0" : "#18181F"
                        Text { id: saveLbl; anchors.centerIn: parent; text: root.lang === "zh" ? "保存" : "Save"; color: root.isDark ? "#121218" : "#FFFFFF"; font.family: root.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (nameIn.text.trim().length > 0 && epIn.text.trim().length > 0) {
                                    root.addServerRequested(nameIn.text.trim(), epIn.text.trim(), tokIn.text.trim(), regIn.text.trim())
                                    nameIn.text = ""; regIn.text = ""; epIn.text = ""; tokIn.text = ""; root.addFormOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== SERVERSTATUS-GRADE SERVER CARDS ====================
        Repeater {
            model: root.servers
            delegate: Rectangle {
                id: srvCard
                required property var modelData
                readonly property string st: String(modelData.status || "offline")
                readonly property var m: modelData.metrics || null
                readonly property string regCode: String(modelData.region || (m && m.region) || "")
                readonly property color dotColor: st === "online" ? root.statusOk : (st === "degraded" ? root.statusWarn : root.statusDanger)

                Layout.fillWidth: true
                implicitHeight: 74
                radius: 8
                color: root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.76)
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 7
                    anchors.bottomMargin: 7
                    spacing: 9

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        // Row 1: status dot + region badge + name + v4/v6 + RTT + live RX/TX
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            Rectangle { width: 6; height: 6; radius: 3; color: srvCard.dotColor }

                            Rectangle {
                                visible: srvCard.regCode.length > 0
                                height: 15; radius: 4
                                width: regBadgeLbl.implicitWidth + 8
                                color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.07)
                                Text {
                                    id: regBadgeLbl; anchors.centerIn: parent
                                    text: srvCard.regCode
                                    color: root.textPrimary
                                    font.family: root.monoFont
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                            }

                            Text {
                                text: String(srvCard.modelData.name || "server")
                                color: root.textPrimary
                                font.family: root.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            // IPv4 / IPv6 status micro-tags
                            Text {
                                visible: srvCard.m !== null
                                text: (srvCard.m && srvCard.m.online4 ? "v4" : "")
                                    + (srvCard.m && srvCard.m.online4 && srvCard.m.online6 ? "/" : "")
                                    + (srvCard.m && srvCard.m.online6 ? "v6" : "")
                                color: root.statusOk
                                font.family: root.monoFont
                                font.pixelSize: 9
                            }

                            Text {
                                text: srvCard.st === "offline" ? "offline" : (Number(srvCard.modelData.latency_ms || 0) + "ms")
                                color: srvCard.dotColor
                                font.family: root.monoFont
                                font.pixelSize: 10
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: srvCard.m !== null
                                text: srvCard.m ? ("↓" + root.fmtRate(srvCard.m.net_rx_kib_s) + " ↑" + root.fmtRate(srvCard.m.net_tx_kib_s)) : ""
                                color: root.textMuted
                                font.family: root.monoFont
                                font.pixelSize: 9
                            }
                        }

                        // Row 2: crisp inline CPU / RAM / Disk micro meters
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 9

                            Repeater {
                                model: [
                                    { lbl: "CPU", pct: srvCard.m ? Number(srvCard.m.cpu_percent || 0) : 0,  accent: root.goldPrimary },
                                    { lbl: "MEM", pct: srvCard.m ? Number(srvCard.m.mem_percent || 0) : 0,  accent: root.isDark ? "#C8C8D4" : "#383846" },
                                    { lbl: "DSK", pct: srvCard.m ? Number(srvCard.m.disk_percent || 0) : 0, accent: root.slateBlue }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    spacing: 4
                                    Text {
                                        text: modelData.lbl
                                        color: root.textMuted
                                        font.family: root.monoFont
                                        font.pixelSize: 9
                                    }
                                    Rectangle {
                                        width: 34; height: 4; radius: 2
                                        color: root.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
                                        Rectangle {
                                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                            radius: 2
                                            width: parent.width * Math.max(0, Math.min(1, Number(modelData.pct) / 100.0))
                                            color: Number(modelData.pct) >= 85 ? root.statusWarn : modelData.accent
                                        }
                                    }
                                    Text {
                                        text: Math.round(Number(modelData.pct)) + "%"
                                        color: root.textPrimary
                                        font.family: root.monoFont
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }

                        // Row 3: ServerStatus signature telemetry strip (multi-target pings | cumulative traffic | uptime)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: srvCard.m !== null

                            Row {
                                spacing: 7
                                Repeater {
                                    model: (srvCard.m && srvCard.m.pings) ? srvCard.m.pings.slice(0, 3) : []
                                    delegate: Text {
                                        required property var modelData
                                        readonly property real loss: Number(modelData.loss_percent || 0)
                                        text: String(modelData.name || "") + " " + Math.round(Number(modelData.latency_ms || 0)) + "ms"
                                            + (loss >= 1 ? ("(" + Math.round(loss) + "%)") : "")
                                        color: loss >= 5 ? root.statusDanger : (loss >= 1 ? root.statusWarn : root.textMuted)
                                        font.family: root.monoFont
                                        font.pixelSize: 9
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: srvCard.m
                                    ? ("Σ " + root.fmtTraffic(srvCard.m.net_total_rx_gib, srvCard.m.net_total_tx_gib)
                                        + " · " + root.fmtUptime(srvCard.m.uptime_secs))
                                    : ""
                                color: root.textMuted
                                font.family: root.monoFont
                                font.pixelSize: 9
                            }
                        }
                    }

                    // Crisp Right-Side Mini CPU Sparkline
                    Canvas {
                        id: srvSpark
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 36
                        property var hist: srvCard.modelData.cpu_history || []
                        onHistChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.clearRect(0, 0, width, height)
                            var pts = hist
                            if (!pts || pts.length < 2) return
                            ctx.beginPath()
                            for (var i = 0; i < pts.length; i++) {
                                var x = (i / (pts.length - 1)) * width
                                var y = height - 2 - (Math.max(0, Math.min(100, Number(pts[i]))) / 100.0) * (height - 4)
                                if (i === 0) ctx.moveTo(x, y)
                                else ctx.lineTo(x, y)
                            }
                            ctx.strokeStyle = srvCard.st === "degraded" ? "#D98245" : (root.isDark ? "#D4AF37" : "#9C7614")
                            ctx.lineWidth = 1.5
                            ctx.stroke()
                        }
                        Component.onCompleted: requestPaint()
                    }
                }
            }
        }
    }
}
