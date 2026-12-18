import QtQuick
import QtQuick.Layouts

Rectangle {
    id: popup

    property bool isDark: true
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: "#D4AF37"
    property color textPrimary: "#F2F2F4"
    property color textMuted: "#8A8A98"
    property color statusOk: "#46AE6B"
    property color statusWarn: "#D8AE48"
    property color statusDanger: "#D96B6B"

    property bool connected: true
    property string currentMode: "Rule"
    property string activeGroup: "AI-Claude"
    property int rulesCount: 18
    property var groupSelections: ({
        "PROXY": "Tokyo · 01",
        "AI-Claude": "US-Clean · 01",
        "AI-Codex": "Tokyo · 01",
        "AI-Gemini": "US-Clean · 01",
        "AI-CN-Direct": "Direct"
    })
    property var groupTabs: [
        { label: "Proxy", group: "PROXY" },
        { label: "Claude", group: "AI-Claude" },
        { label: "Codex", group: "AI-Codex" },
        { label: "Gemini", group: "AI-Gemini" },
        { label: "CN", group: "AI-CN-Direct" }
    ]
    property var nodes: [
        { name: "US-Clean · 01", delay: 112, tag: "" },
        { name: "Tokyo · 01", delay: 38, tag: "" },
        { name: "Hong Kong · 02", delay: 26, tag: "" },
        { name: "Singapore · 01", delay: 54, tag: "" },
        { name: "Auto", delay: 26, tag: "" },
        { name: "Direct", delay: 0, tag: "Local" }
    ]

    signal modeSelected(string mode)
    signal groupNodeSelected(string groupName, string nodeName)
    signal openRulesRequested()

    function selectedNodeForActiveGroup() {
        if (groupSelections && groupSelections[activeGroup]) {
            return groupSelections[activeGroup]
        }
        return "Auto"
    }

    width: 318
    implicitHeight: popCol.implicitHeight + 24
    radius: 12
    color: isDark ? "#111116" : "#F8F8FA"
    border.width: 1
    border.color: isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.12)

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
                text: "Mihomo TUN"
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

        // ==================== ROW 2: AI HARNESS & PROXY GROUP PILLS ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: popup.groupTabs
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: popup.activeGroup === modelData.group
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
                        anchors.centerIn: parent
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
                        onClicked: popup.activeGroup = modelData.group
                    }
                }
            }
        }

        // ==================== ROW 3: 2-COLUMN COMPACT NODE GRID ====================
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: popup.nodes
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: popup.selectedNodeForActiveGroup().toLowerCase() === modelData.name.toLowerCase()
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
                            text: modelData.name
                            color: selected ? popup.textPrimary : (popup.isDark ? "#DCDCE4" : "#22222A")
                            font.family: popup.fontFamily
                            font.pixelSize: 11
                            font.weight: selected ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            text: modelData.tag && modelData.tag.length > 0
                                ? modelData.tag
                                : (modelData.delay > 0 ? (modelData.delay + "ms") : "—")
                            color: modelData.tag && modelData.tag.length > 0
                                ? popup.textMuted
                                : (modelData.delay > 0 && modelData.delay < 90
                                    ? popup.statusOk
                                    : (modelData.delay >= 90 ? popup.statusWarn : popup.textMuted))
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
                            var next = Object.assign({}, popup.groupSelections)
                            next[popup.activeGroup] = modelData.name
                            popup.groupSelections = next
                            popup.groupNodeSelected(popup.activeGroup, modelData.name)
                        }
                    }
                }
            }
        }

        // ==================== ROW 4: CLEAN UTILITY FOOTER ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2

            Text {
                text: "nuka-tun0 · " + popup.rulesCount + " rules"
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
                    text: "Rules & AI  >"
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
