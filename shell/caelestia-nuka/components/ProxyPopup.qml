import QtQuick
import QtQuick.Layouts

Rectangle {
    id: popup

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: "#D4AF37"
    property color textPrimary: "#F2F2F4"
    property color textMuted: "#8A8A98"
    property color statusOk: "#46AE6B"
    property color statusWarn: "#D8AE48"
    property color statusDanger: "#D96B6B"

    property bool connected: false
    property string currentMode: "Rule"
    property string activeGroup: ""
    property int rulesCount: 0
    // Dynamic map of YAML proxy group -> active selected outbound node
    property var groupSelections: ({})
    // Dynamic ordered list of YAML proxy group names
    property var groupOrder: []
    property var nodes: []

    // Multi-scale 4x/8x/16x frosted glass pyramid props
    property string glassMip4Url: ""
    property string glassMip8Url: ""
    property string glassMip16Url: ""
    property real glassStageWidth: 1280
    property real glassStageHeight: 720
    property real glassOffsetX: 910
    property real glassOffsetY: 44
    property real glassPyramidOpacity: 1.0

    readonly property var resolvedGroupTabs: {
        var order = (groupOrder && groupOrder.length > 0)
            ? groupOrder
            : Object.keys(groupSelections || {})
        var out = []
        for (var i = 0; i < order.length && out.length < 5; i++) {
            var g = String(order[i])
            out.push({ label: g, group: g })
        }
        return out
    }

    readonly property string effectiveGroup: {
        if (activeGroup && activeGroup.length > 0) return activeGroup
        if (resolvedGroupTabs.length > 0) return resolvedGroupTabs[0].group
        return "PROXY"
    }

    signal modeSelected(string mode)
    signal groupSelected(string groupName)
    signal groupNodeSelected(string groupName, string nodeName)
    signal startCoreRequested()
    signal openRulesRequested()

    function selectedNodeForActiveGroup() {
        var grp = effectiveGroup
        if (groupSelections && groupSelections[grp]) {
            return String(groupSelections[grp])
        }
        return ""
    }

    width: 326
    implicitHeight: popCol.implicitHeight + 24
    radius: 10
    color: "transparent"
    border.width: 0

    // Architectural Etched Matte Glass shell (4x/8x/16x Gaussian pyramid + bottom-up progressive grounding)
    NukaGlassSurface {
        anchors.fill: parent
        isDark: popup.isDark
        mip4Url: popup.glassMip4Url
        mip8Url: popup.glassMip8Url
        mip16Url: popup.glassMip16Url
        stageWidth: popup.glassStageWidth
        stageHeight: popup.glassStageHeight
        offsetX: popup.glassOffsetX
        offsetY: popup.glassOffsetY
        radius: popup.radius
        weight4: 0.14
        weight8: 0.34
        pyramidOpacity: popup.glassPyramidOpacity
        veilColor: popup.isDark ? "#0D0D13" : "#F7F6F3"
        veilOpacity: popup.isDark ? 0.74 : 0.76
        borderColor: popup.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: popup.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
        progressiveBottom: true
        progressiveHeightRatio: 0.34
        progressiveStrength: 0.18
    }

    ColumnLayout {
        id: popCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        // ==================== ROW 1: STATUS + RULE/GLOBAL/DIRECT ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                radius: 3.5
                color: popup.connected ? popup.statusOk : popup.statusDanger
            }

            Text {
                text: popup.connected
                    ? (popup.lang === "zh" ? "Mihomo 内核运行中" : "Mihomo Core")
                    : (popup.lang === "zh" ? "Mihomo 未运行" : "Mihomo Offline")
                color: popup.textPrimary
                font.family: popup.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitHeight: 24
                implicitWidth: modeRow.implicitWidth + 4
                radius: 12
                color: popup.isDark ? "#0A0A0E" : "#ECECF1"
                border.width: 1
                border.color: popup.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)

                RowLayout {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: ["Rule", "Global", "Direct"]
                        delegate: Rectangle {
                            required property string modelData
                            readonly property bool active: popup.currentMode.toLowerCase() === modelData.toLowerCase()
                            implicitHeight: 20
                            implicitWidth: mTxt.implicitWidth + 14
                            radius: 10
                            color: active ? popup.goldPrimary : "transparent"

                            Text {
                                id: mTxt
                                anchors.centerIn: parent
                                text: modelData
                                color: active ? (popup.isDark ? "#0B0B0E" : "#FFFFFF") : popup.textMuted
                                font.family: popup.fontFamily
                                font.pixelSize: 10
                                font.weight: active ? Font.DemiBold : Font.Medium
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: popup.modeSelected(modelData)
                            }
                        }
                    }
                }
            }
        }

        // Hairline divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: popup.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07)
        }

        // ==================== ROW 2: DYNAMIC YAML PROXY GROUP PILLS ====================
        RowLayout {
            visible: popup.resolvedGroupTabs.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: popup.resolvedGroupTabs
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: popup.effectiveGroup === modelData.group
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: 12
                    color: active
                        ? (popup.isDark ? "#231E12" : "#EFE9D6")
                        : (gArea.containsMouse ? (popup.isDark ? "#1B1B23" : "#ECECF2") : (popup.isDark ? "#15151C" : "#F0F0F5"))
                    border.width: 1
                    border.color: active
                        ? popup.goldPrimary
                        : (popup.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.09))

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: modelData.label
                        color: active ? (popup.isDark ? "#F1D882" : "#8A6810") : popup.textMuted
                        font.family: popup.fontFamily
                        font.pixelSize: 11
                        font.weight: active ? Font.DemiBold : Font.Medium
                    }

                    MouseArea {
                        id: gArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            popup.activeGroup = modelData.group
                            popup.groupSelected(modelData.group)
                        }
                    }
                }
            }
        }

        // ==================== ROW 3: 2-COLUMN COMPACT NODE GRID ====================
        GridLayout {
            visible: popup.nodes && popup.nodes.length > 0
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: popup.nodes ? popup.nodes.slice(0, 8) : []
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: popup.selectedNodeForActiveGroup().toLowerCase() === String(modelData.name || "").toLowerCase()
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 46
                    radius: 8
                    color: selected
                        ? (popup.isDark ? "#231E13" : "#F3EDD9")
                        : (nArea.containsMouse ? (popup.isDark ? "#1C1C24" : "#ECECF2") : (popup.isDark ? "#15151C" : "#F2F2F6"))
                    border.width: 1
                    border.color: selected
                        ? popup.goldPrimary
                        : (popup.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08))

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 7
                        anchors.bottomMargin: 7
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: String(modelData.name || "")
                            color: selected ? popup.textPrimary : (popup.isDark ? "#DCDCE4" : "#22222A")
                            font.family: popup.fontFamily
                            font.pixelSize: 11
                            font.weight: selected ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            readonly property int delayVal: Number(modelData.delay || 0)
                            text: modelData.tag && modelData.tag.length > 0
                                ? modelData.tag
                                : (delayVal > 0 ? (delayVal + "ms") : (modelData.proxy_type ? String(modelData.proxy_type) : "—"))
                            color: modelData.tag && modelData.tag.length > 0
                                ? popup.textMuted
                                : (delayVal > 0 && delayVal < 90
                                    ? popup.statusOk
                                    : (delayVal >= 90 ? popup.statusWarn : popup.textMuted))
                            font.family: popup.monoFont
                            font.pixelSize: 10
                        }
                    }

                    MouseArea {
                        id: nArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // Emit signal without overwriting parent binding on `groupSelections`
                            popup.groupNodeSelected(popup.effectiveGroup, String(modelData.name || ""))
                        }
                    }
                }
            }
        }

        // Empty state when Mihomo is offline or no Clash YAML profile is imported yet
        Rectangle {
            visible: !popup.nodes || popup.nodes.length === 0
            Layout.fillWidth: true
            Layout.preferredHeight: popup.connected ? 54 : 74
            radius: 8
            color: popup.isDark ? "#15151C" : "#F2F2F6"
            border.width: 1
            border.color: popup.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07)

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: popup.connected
                        ? (popup.lang === "zh" ? "请在设置中导入 Clash YAML 订阅或配置" : "Import a Clash YAML profile in Settings")
                        : (popup.lang === "zh" ? "Mihomo 代理内核尚未启动" : "Mihomo proxy core is not running")
                    color: popup.textMuted
                    font.family: popup.fontFamily
                    font.pixelSize: 11
                }

                Rectangle {
                    visible: !popup.connected
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: startCoreTxt.implicitWidth + 20
                    implicitHeight: 24
                    radius: 6
                    color: startCoreMa.containsMouse ? popup.goldPrimary : (popup.isDark ? "#231E12" : "#EFE9D6")
                    border.width: 1
                    border.color: popup.goldPrimary

                    Text {
                        id: startCoreTxt
                        anchors.centerIn: parent
                        text: popup.lang === "zh" ? "启动 Mihomo 内核" : "Start Mihomo Core"
                        color: startCoreMa.containsMouse
                            ? (popup.isDark ? "#0B0B0E" : "#FFFFFF")
                            : (popup.isDark ? "#F1D882" : "#8A6810")
                        font.family: popup.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: startCoreMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popup.startCoreRequested()
                    }
                }
            }
        }

        // ==================== ROW 4: CLEAN UTILITY FOOTER ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2

            Text {
                text: popup.connected
                    ? ("nuka-tun0 · " + (popup.resolvedGroupTabs.length > 0 ? (popup.resolvedGroupTabs.length + " groups") : "ready"))
                    : "nuka-tun0 · offline"
                color: popup.textMuted
                font.family: popup.monoFont
                font.pixelSize: 10
            }

            Item { Layout.fillWidth: true }

            Item {
                implicitWidth: rulesBtnTxt.implicitWidth + 6
                implicitHeight: 18

                Text {
                    id: rulesBtnTxt
                    anchors.centerIn: parent
                    text: popup.lang === "zh" ? "代理设置  >" : "Proxy Settings  >"
                    color: rulesBtnArea.containsMouse ? popup.goldPrimary : popup.textMuted
                    font.family: popup.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: rulesBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.openRulesRequested()
                }
            }
        }
    }
}
