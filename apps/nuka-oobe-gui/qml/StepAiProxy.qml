import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    function authFill(tone) {
        if (tone === "green") return "#14271C"
        if (tone === "gold") return "#252014"
        return "#1E1E29"
    }

    function authBorder(tone) {
        if (tone === "green") return "#28583B"
        if (tone === "gold") return "#574720"
        return "#2F2F3E"
    }

    function authText(tone) {
        if (tone === "green") return "#66CC8A"
        if (tone === "gold") return "#E6C665"
        return "#A8A8B8"
    }

    function authDot(tone) {
        if (tone === "green") return "#54C47C"
        if (tone === "gold") return "#D4AF37"
        return "#7E7E92"
    }

    Column {
        width: 576
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -2
        spacing: 16

        // ==================== HEADER + SCAN NOW ====================
        Item {
            width: parent.width
            height: 34

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "AI Harnesses & Proxy"
                color: "#F4F4F6"
                font.family: oobeBridge.uiFont
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }

            // Compact Scan Now button (outer Item wraps MouseArea safely)
            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: scanRow.implicitWidth + 22
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: scanMouse.pressed ? "#222230" : (scanMouse.containsMouse ? "#20202D" : "#181822")
                    border.width: 1
                    border.color: scanMouse.containsMouse ? "#424256" : "#2D2D3C"
                }

                Row {
                    id: scanRow
                    anchors.centerIn: parent
                    spacing: 7

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        sourceSize: Qt.size(26, 26)
                        source: oobeBridge.iconUrl("refresh")
                        smooth: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Scan Now"
                        color: "#E4E4EE"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: scanMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oobeBridge.scanHarnesses()
                }
            }
        }

        // ==================== 4-ROW DETECTED HARNESSES CARD ====================
        Rectangle {
            width: parent.width
            height: harnessCol.implicitHeight
            radius: 10
            color: "#181822"
            border.width: 1
            border.color: "#282834"

            Column {
                id: harnessCol
                width: parent.width
                spacing: 0

                Repeater {
                    model: oobeBridge.aiHarnesses
                    delegate: Item {
                        required property var modelData
                        required property int index
                        width: harnessCol.width
                        height: index > 0 ? 49 : 48

                        Rectangle {
                            visible: index > 0
                            x: 16
                            y: 0
                            width: parent.width - 32
                            height: 1
                            color: "#242430"
                        }

                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: index > 0 ? 1 : 0
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12

                            Image {
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                sourceSize: Qt.size(30, 30)
                                source: oobeBridge.iconUrl(modelData.icon)
                                smooth: true
                            }

                            Text {
                                Layout.preferredWidth: 124
                                text: modelData.label
                                color: "#F2F2F4"
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            // Live Auth Status Pill
                            Rectangle {
                                Layout.preferredWidth: authRow.implicitWidth + 16
                                Layout.preferredHeight: 23
                                radius: 11.5
                                color: root.authFill(modelData.auth_tone)
                                border.width: 1
                                border.color: root.authBorder(modelData.auth_tone)

                                Row {
                                    id: authRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 5
                                        height: 5
                                        radius: 2.5
                                        color: root.authDot(modelData.auth_tone)
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.auth_badge
                                        color: root.authText(modelData.auth_tone)
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Mapped nuka-proxy Group Pill
                            Rectangle {
                                Layout.preferredWidth: groupRow.implicitWidth + 18
                                Layout.preferredHeight: 24
                                radius: 6
                                color: "#12121A"
                                border.width: 1
                                border.color: "#2A2A38"

                                Row {
                                    id: groupRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 5
                                        height: 5
                                        radius: 2.5
                                        color: modelData.proxy_group === "AI-CN-Direct" ? "#7C7C90" : "#D4AF37"
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.proxy_group
                                        color: "#CFCFD9"
                                        font.family: oobeBridge.monoFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== MIHOMO SUBSCRIPTION & PROXY SETTINGS CARD ====================
        Rectangle {
            width: parent.width
            height: 86
            radius: 10
            color: "#181822"
            border.width: 1
            border.color: "#282834"

            Column {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 13
                anchors.bottomMargin: 13
                spacing: 10

                Item {
                    width: parent.width
                    height: 14

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "MIHOMO SUBSCRIPTION URL"
                        color: "#8E8E9E"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.85
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Optional"
                        color: "#6C6C7D"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                RowLayout {
                    width: parent.width
                    height: 34
                    spacing: 10

                    // Subscription URL Input
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 7
                        color: "#111118"
                        border.width: 1
                        border.color: subInput.activeFocus ? "#D4AF37" : "#2B2B3A"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                                sourceSize: Qt.size(26, 26)
                                source: oobeBridge.iconUrl("link")
                                smooth: true
                            }

                            TextField {
                                id: subInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                padding: 0
                                leftPadding: 0
                                rightPadding: 0
                                topPadding: 0
                                bottomPadding: 0
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#ECECF2"
                                placeholderTextColor: "#5E5E70"
                                selectionColor: "#4A3E1B"
                                selectedTextColor: "#FFFFFF"
                                font.family: oobeBridge.monoFont
                                font.pixelSize: 11
                                placeholderText: "https://..."
                                text: oobeBridge.subscriptionUrl
                                onTextEdited: oobeBridge.setSubscriptionUrl(text)
                                background: Item {}
                            }
                        }
                    }

                    // Open Full Proxy Settings CTA
                    Item {
                        Layout.preferredWidth: proxyBtnRow.implicitWidth + 24
                        Layout.preferredHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: proxyBtnMouse.pressed ? "#242434" : (proxyBtnMouse.containsMouse ? "#212130" : "#1C1C27")
                            border.width: 1
                            border.color: proxyBtnMouse.containsMouse ? "#45455A" : "#303042"
                        }

                        Row {
                            id: proxyBtnRow
                            anchors.centerIn: parent
                            spacing: 7

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13
                                height: 13
                                sourceSize: Qt.size(26, 26)
                                source: oobeBridge.iconUrl("sliders")
                                smooth: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Open Full Proxy Settings"
                                color: "#E4E4EE"
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: proxyBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: oobeBridge.openProxySettings()
                        }
                    }
                }
            }
        }
    }
}
