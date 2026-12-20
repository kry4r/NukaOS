import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 System Kanban Board Frosted Overlay (Local + GitHub `gh` + GitLab `glab`)
// - Strictly distinguishes source badges: Local (champagne hairline), GitHub (slate/monochrome),
//   GitLab (warm copper-amber), plus Review Request pills.
// - Follows AGENTS.md: 2560x1440 compact density, zero redundant gray explanatory subtitles.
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

    property string sourceFilter: "all" // "all" | "local" | "github" | "gitlab"
    property bool githubConnected: false
    property bool gitlabConnected: false
    property var tasks: []

    signal addTaskRequested(string title)
    signal moveTaskRequested(string taskId, string targetColumn)
    signal openTaskRequested(string taskId)
    signal syncRequested()
    signal closeRequested()

    width: 616
    implicitWidth: 616
    implicitHeight: 420
    height: implicitHeight

    function filteredByColumn(colName) {
        var out = []
        var list = root.tasks || []
        for (var i = 0; i < list.length; i++) {
            var t = list[i]
            if (t.column !== colName) continue
            if (root.sourceFilter !== "all" && t.source !== root.sourceFilter) continue
            out.push(t)
        }
        return out
    }

    function nextColumn(colName) {
        if (colName === "todo") return "in_progress"
        if (colName === "in_progress") return "review"
        return "done"
    }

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
        anchors.fill: parent
        anchors.margins: 12
        spacing: 9

        // ==================== HEADER & SOURCE FILTERS ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.lang === "zh" ? "看板" : "Kanban"
                color: root.textPrimary
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            // Source Filter Pills (connection status dot integrated directly inside GitHub / GitLab pills)
            Row {
                spacing: 4
                Repeater {
                    model: [
                        { id: "all",    en: "All",    zh: "全部",   hasDot: false, dotOn: false, dotCol: "#46AE6B" },
                        { id: "local",  en: "Local",  zh: "本地",   hasDot: false, dotOn: false, dotCol: "#D4AF37" },
                        { id: "github", en: "GitHub", zh: "GitHub", hasDot: true,  dotOn: root.githubConnected, dotCol: root.statusOk },
                        { id: "gitlab", en: "GitLab", zh: "GitLab", hasDot: true,  dotOn: root.gitlabConnected, dotCol: "#D98245" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: root.sourceFilter === modelData.id
                        height: 22
                        width: fltRow.implicitWidth + 14
                        radius: 6
                        color: active
                            ? (root.isDark ? "#EAEAF0" : "#18181F")
                            : (fltMa.containsMouse
                                ? (root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
                                : (root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.04)))
                        Row {
                            id: fltRow
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle {
                                visible: modelData.hasDot
                                width: 5; height: 5; radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: modelData.dotOn
                                    ? modelData.dotCol
                                    : (active ? (root.isDark ? "#787886" : "#8A8A98") : root.textMuted)
                            }
                            Text {
                                text: root.lang === "zh" ? modelData.zh : modelData.en
                                color: active
                                    ? (root.isDark ? "#121218" : "#FFFFFF")
                                    : root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                font.weight: active ? Font.DemiBold : Font.Medium
                            }
                        }
                        MouseArea {
                            id: fltMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.sourceFilter = modelData.id
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
            }

            // Sync Trigger
            Rectangle {
                width: 24; height: 22; radius: 6
                color: syncMa.containsMouse
                    ? (root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                    : (root.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.045))
                border.width: 1
                border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                Image {
                    anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                    source: root.isDark ? "../icons/refresh.svg" : "../icons/refresh-dark.svg"
                    opacity: 0.88
                }
                MouseArea {
                    id: syncMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.syncRequested()
                }
            }
        }

        // ==================== COMPACT INLINE QUICK-ADD INPUT ====================
        Rectangle {
            Layout.fillWidth: true
            height: 30
            radius: 7
            color: root.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0.08, 0.08, 0.12, 0.04)
            border.width: 1
            border.color: quickInput.activeFocus
                ? root.goldPrimary
                : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 8
                spacing: 6

                Image {
                    Layout.preferredWidth: 12; Layout.preferredHeight: 12; sourceSize: Qt.size(24, 24)
                    source: root.isDark ? "../icons/plus.svg" : "../icons/plus-dark.svg"
                    opacity: 0.65
                }

                TextInput {
                    id: quickInput
                    Layout.fillWidth: true
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true
                    onAccepted: {
                        var t = text.trim()
                        if (t.length > 0) {
                            root.addTaskRequested(t)
                            text = ""
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: quickInput.text.length === 0
                        text: root.lang === "zh" ? "输入本地任务，回车加入 Todo..." : "Quick local task..."
                        color: root.textMuted
                        font.family: root.fontFamily
                        font.pixelSize: 11
                    }
                }
            }
        }

        // ==================== 3-COLUMN BOARD (TODO | IN PROGRESS | REVIEW) ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Repeater {
                model: [
                    { key: "todo",        en: "Todo",        zh: "待办" },
                    { key: "in_progress", en: "In Progress", zh: "进行中" },
                    { key: "review",      en: "Review",      zh: "待审阅" }
                ]
                delegate: Rectangle {
                    id: colBox
                    required property var modelData
                    readonly property var colTasks: root.filteredByColumn(modelData.key)

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 100
                    radius: 9
                    color: root.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0.08, 0.08, 0.12, 0.025)
                    border.width: 1
                    border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0.08, 0.08, 0.12, 0.07)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: root.lang === "zh" ? colBox.modelData.zh : colBox.modelData.en
                                color: root.textPrimary
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: String(colBox.colTasks.length)
                                color: root.textMuted
                                font.family: root.monoFont
                                font.pixelSize: 10
                            }
                        }

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: cardsCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: cardsCol
                                width: parent.width
                                spacing: 6

                                Repeater {
                                    model: colBox.colTasks
                                    delegate: Rectangle {
                                        id: card
                                        required property var modelData
                                        readonly property string src: String(modelData.source || "local")
                                        readonly property bool isReview: String(modelData.kind || "") === "review_request"

                                        Layout.fillWidth: true
                                        implicitHeight: cardInner.implicitHeight + 14
                                        radius: 7
                                        color: cardMa.containsMouse
                                            ? (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : "#FFFFFF")
                                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(1, 1, 1, 0.78))
                                        border.width: 1
                                        border.color: card.isReview
                                            ? (root.isDark ? Qt.rgba(0.357, 0.553, 0.937, 0.42) : Qt.rgba(0.231, 0.420, 0.769, 0.36))
                                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

                                        MouseArea {
                                            id: cardMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (card.modelData.url) root.openTaskRequested(String(card.modelData.id || ""))
                                                else root.moveTaskRequested(String(card.modelData.id || ""), root.nextColumn(colBox.modelData.key))
                                            }
                                        }

                                        ColumnLayout {
                                            id: cardInner
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 7
                                            spacing: 5

                                            Text {
                                                Layout.fillWidth: true
                                                text: String(card.modelData.title || "")
                                                color: root.textPrimary
                                                font.family: root.fontFamily
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide: Text.ElideRight
                                            }

                                            // Distinct Source Origin Badge (Local / GitHub / GitLab) + Review Pill
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 4

                                                // Origin Pill
                                                Rectangle {
                                                    height: 16
                                                    radius: 4
                                                    width: srcBadgeRow.implicitWidth + 8
                                                    color: card.src === "local"
                                                        ? (root.isDark ? Qt.rgba(0.831, 0.686, 0.216, 0.14) : Qt.rgba(0.612, 0.463, 0.078, 0.11))
                                                        : (card.src === "gitlab"
                                                            ? (root.isDark ? Qt.rgba(0.851, 0.510, 0.271, 0.16) : Qt.rgba(0.722, 0.388, 0.153, 0.12))
                                                            : (root.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.08)))
                                                    border.width: card.src === "local" ? 1 : 0
                                                    border.color: root.goldPrimary

                                                    Row {
                                                        id: srcBadgeRow
                                                        anchors.centerIn: parent
                                                        spacing: 3

                                                        Image {
                                                            visible: card.src === "github" || card.src === "gitlab"
                                                            width: 9; height: 9; sourceSize: Qt.size(18, 18)
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            source: card.src === "github"
                                                                ? (root.isDark ? "../icons/github.svg" : "../icons/github-dark.svg")
                                                                : (root.isDark ? "../icons/gitlab.svg" : "../icons/gitlab-dark.svg")
                                                        }

                                                        Text {
                                                            text: {
                                                                if (card.src === "local") return root.lang === "zh" ? "本地" : "Local"
                                                                var r = String(card.modelData.ref_label || "")
                                                                return r.length > 0 ? r : (card.src === "github" ? "GH" : "GL")
                                                            }
                                                            color: card.src === "local"
                                                                ? (root.isDark ? "#F0D785" : "#8A6710")
                                                                : (card.src === "gitlab"
                                                                    ? (root.isDark ? "#EBA16E" : "#A6531A")
                                                                    : root.textPrimary)
                                                            font.family: card.src === "local" ? root.fontFamily : root.monoFont
                                                            font.pixelSize: 9
                                                            font.weight: Font.Medium
                                                        }
                                                    }
                                                }

                                                // Review Request Pill (Cool Slate Blue)
                                                Rectangle {
                                                    visible: card.isReview
                                                    height: 16; radius: 4
                                                    width: revLbl.implicitWidth + 8
                                                    color: root.isDark ? Qt.rgba(0.357, 0.553, 0.937, 0.18) : Qt.rgba(0.231, 0.420, 0.769, 0.12)
                                                    Text {
                                                        id: revLbl; anchors.centerIn: parent
                                                        text: root.lang === "zh" ? "待审" : "Review"
                                                        color: root.isDark ? "#8EB6FA" : "#2D5CB3"
                                                        font.family: root.fontFamily
                                                        font.pixelSize: 8
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Item { Layout.fillWidth: true }

                                                // Subtle advance button
                                                Rectangle {
                                                    visible: cardMa.containsMouse
                                                    width: 16; height: 16; radius: 4
                                                    color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: colBox.modelData.key === "review" ? "✓" : "→"
                                                        color: root.textPrimary
                                                        font.pixelSize: 10
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.moveTaskRequested(String(card.modelData.id || ""), root.nextColumn(colBox.modelData.key))
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
