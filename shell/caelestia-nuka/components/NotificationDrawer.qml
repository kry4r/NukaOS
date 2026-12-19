import QtQuick
import QtQuick.Layouts

Rectangle {
    id: drawer

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textSecondary: isDark ? "#B8B8C4" : "#4A4A56"
    property color textMuted: isDark ? "#8A8A98" : "#626270"
    property color statusOk: "#46AE6B"
    property color statusDanger: "#D96B6B"

    // Array of { id, summary, body, severity, actionLabel, actionKey, time }
    property var notifications: []

    signal clearAllRequested()
    signal dismissNotification(string notificationId)
    signal actionTriggered(string notificationId, string actionKey)

    function t(en, zh) {
        return drawer.lang === "zh" ? zh : en
    }

    function accentFor(sev) {
        var s = String(sev || "normal").toLowerCase()
        if (s === "ok" || s === "success") return drawer.statusOk
        if (s === "critical" || s === "error") return drawer.statusDanger
        return drawer.goldPrimary
    }

    width: 324
    implicitHeight: drawerCol.implicitHeight + 28
    radius: 16
    color: "transparent"

    // Luminous crystalline frosted glass surface
    Rectangle {
        anchors.fill: parent
        radius: drawer.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: drawer.isDark ? Qt.rgba(0.11, 0.11, 0.15, 0.68) : Qt.rgba(1.0, 1.0, 1.0, 0.72) }
            GradientStop { position: 1.0; color: drawer.isDark ? Qt.rgba(0.07, 0.07, 0.10, 0.76) : Qt.rgba(0.96, 0.965, 0.985, 0.66) }
        }
        border.width: 1
        border.color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0.08, 0.08, 0.14, 0.12)
    }

    // Crisp luminous top specular hairline
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        height: 1
        color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.95)
    }

    ColumnLayout {
        id: drawerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        // Header: Notifications + Count badge + Clear All action
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: drawer.t("Notifications", "通知中心")
                color: drawer.textPrimary
                font.family: drawer.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: drawer.notifications.length > 0
                implicitHeight: 18
                implicitWidth: Math.max(20, countTxt.implicitWidth + 10)
                radius: 9
                color: drawer.isDark ? Qt.rgba(0.83, 0.69, 0.22, 0.22) : Qt.rgba(0.61, 0.46, 0.08, 0.14)
                border.width: 1
                border.color: Qt.rgba(drawer.goldPrimary.r, drawer.goldPrimary.g, drawer.goldPrimary.b, 0.45)

                Text {
                    id: countTxt
                    anchors.centerIn: parent
                    text: String(drawer.notifications.length)
                    color: drawer.goldPrimary
                    font.family: drawer.monoFont
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                visible: drawer.notifications.length > 0
                implicitHeight: 22
                implicitWidth: clearTxt.implicitWidth + 16
                radius: 7
                color: clearArea.containsMouse
                    ? (drawer.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08))
                    : (drawer.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04))
                border.width: 1
                border.color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.10)

                Text {
                    id: clearTxt
                    anchors.centerIn: parent
                    text: drawer.t("Clear All", "全部清空")
                    color: clearArea.containsMouse ? drawer.textPrimary : drawer.textMuted
                    font.family: drawer.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: drawer.clearAllRequested()
                }
            }
        }

        // Hairline divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
        }

        // Minimal clean empty state
        Item {
            visible: drawer.notifications.length === 0
            Layout.fillWidth: true
            Layout.preferredHeight: 84

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8

                Image {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    sourceSize: Qt.size(40, 40)
                    source: drawer.isDark ? "../icons/bell.svg" : "../icons/bell-dark.svg"
                    opacity: 0.45
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: drawer.t("No Notifications", "暂无通知")
                    color: drawer.textMuted
                    font.family: drawer.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
            }
        }

        // Scrollable notification history list
        Flickable {
            visible: drawer.notifications.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(340, listCol.implicitHeight)
            contentWidth: width
            contentHeight: listCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: listCol
                width: parent.width
                spacing: 8

                Repeater {
                    model: drawer.notifications
                    delegate: Rectangle {
                        id: entryCard
                        required property var modelData
                        readonly property string entryId: String(modelData.id || "")
                        readonly property string entrySummary: String(modelData.summary || "")
                        readonly property string entryBody: String(modelData.body || "")
                        readonly property string entryAction: String(modelData.actionLabel || "")
                        readonly property string entryActionKey: String(modelData.actionKey || "default")
                        readonly property string entryTime: String(modelData.time || "")

                        Layout.fillWidth: true
                        implicitHeight: entryCol.implicitHeight + 20
                        radius: 10
                        color: drawer.isDark ? Qt.rgba(0.18, 0.18, 0.215, 0.56) : Qt.rgba(1, 1, 1, 0.78)
                        border.width: 1
                        border.color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 1
                            anchors.topMargin: 6
                            anchors.bottomMargin: 6
                            width: 3
                            radius: 1.5
                            color: drawer.accentFor(modelData.severity)
                        }

                        ColumnLayout {
                            id: entryCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 14
                            anchors.rightMargin: 11
                            anchors.topMargin: 10
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: entryCard.entrySummary
                                    color: drawer.textPrimary
                                    font.family: drawer.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: entryCard.entryTime.length > 0
                                    text: entryCard.entryTime
                                    color: drawer.textMuted
                                    font.family: drawer.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                visible: entryCard.entryBody.length > 0
                                Layout.fillWidth: true
                                text: entryCard.entryBody
                                color: drawer.textSecondary
                                font.family: drawer.fontFamily
                                font.pixelSize: 11
                                maximumLineCount: 1
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                spacing: 6

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    visible: entryCard.entryAction.length > 0
                                    implicitHeight: 22
                                    implicitWidth: Math.max(54, histActTxt.implicitWidth + 18)
                                    radius: 6
                                    color: drawer.goldPrimary

                                    Text {
                                        id: histActTxt
                                        anchors.centerIn: parent
                                        text: entryCard.entryAction
                                        color: drawer.isDark ? "#0D0C08" : "#FFFFFF"
                                        font.family: drawer.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: drawer.actionTriggered(entryCard.entryId, entryCard.entryActionKey)
                                    }
                                }

                                Rectangle {
                                    implicitHeight: 22
                                    implicitWidth: Math.max(52, histDismTxt.implicitWidth + 16)
                                    radius: 6
                                    color: histDismArea.containsMouse
                                        ? (drawer.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08))
                                        : (drawer.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04))
                                    border.width: 1
                                    border.color: drawer.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.10)

                                    Text {
                                        id: histDismTxt
                                        anchors.centerIn: parent
                                        text: drawer.t("Dismiss", "忽略")
                                        color: drawer.textMuted
                                        font.family: drawer.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: histDismArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: drawer.dismissNotification(entryCard.entryId)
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
