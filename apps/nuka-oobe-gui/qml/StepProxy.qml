import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    function badgeFill(tone) {
        if (tone === "green") return "#14271C"
        if (tone === "gold") return "#221D11"
        return "#1B1B26"
    }

    function badgeBorder(tone) {
        if (tone === "green") return "#28583B"
        if (tone === "gold") return "#574720"
        return "#2F2F3E"
    }

    function badgeText(tone) {
        if (tone === "green") return "#66CC8A"
        if (tone === "gold") return "#E6C665"
        return "#B0B0C0"
    }

    function badgeDot(tone) {
        if (tone === "green") return "#54C47C"
        if (tone === "gold") return "#D4AF37"
        return "#7E7E92"
    }

    FileDialog {
        id: clashYamlDialog
        title: "Import Clash / Mihomo YAML"
        nameFilters: ["Clash / Mihomo YAML (*.yaml *.yml)", "All files (*)"]
        onAccepted: oobeBridge.importClashYaml(selectedFile.toString())
    }

    Connections {
        target: oobeBridge
        function onOpenClashFileDialogRequested() {
            clashYamlDialog.open()
        }
    }

    Column {
        width: 620
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -2
        spacing: 12

        // ==================== HEADER + LIVE STATUS BADGE ====================
        Item {
            width: parent.width
            height: 34

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Proxy & Clash"
                color: "#F4F4F6"
                font.family: oobeBridge.uiFont
                font.pixelSize: 21
                font.weight: Font.DemiBold
            }

            // Live mode / import status badge
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: statusBadgeRow.implicitWidth + 18
                height: 25
                radius: 12.5
                color: root.badgeFill(oobeBridge.proxyHeaderTone)
                border.width: 1
                border.color: root.badgeBorder(oobeBridge.proxyHeaderTone)

                Row {
                    id: statusBadgeRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5
                        height: 5
                        radius: 2.5
                        color: root.badgeDot(oobeBridge.proxyHeaderTone)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.proxyHeaderBadge
                        color: root.badgeText(oobeBridge.proxyHeaderTone)
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // ==================== TOP CARD: MIHOMO TUN + MODE ====================
        Rectangle {
            width: parent.width
            height: 54
            radius: 10
            color: "#181822"
            border.width: 1
            border.color: "#282834"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 12

                // Left: Mihomo TUN toggle
                Text {
                    text: "Mihomo TUN"
                    color: "#F0F0F5"
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    Layout.preferredWidth: tunTagText.implicitWidth + 12
                    Layout.preferredHeight: 20
                    radius: 5
                    color: "#12121A"
                    border.width: 1
                    border.color: "#272736"

                    Text {
                        id: tunTagText
                        anchors.centerIn: parent
                        text: "nuka-tun0"
                        color: "#8E8EA0"
                        font.family: oobeBridge.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }

                NukaSwitch {
                    checked: oobeBridge.proxyTunEnabled
                    onToggled: oobeBridge.setProxyTunEnabled(checked)
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 22
                    color: "#262634"
                }

                Item { Layout.preferredWidth: 2 }

                // Right: Segmented Rule / Global / Direct selector
                Text {
                    text: "Mode"
                    color: "#8E8E9E"
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Rectangle {
                    Layout.preferredWidth: modeSegRow.implicitWidth + 6
                    Layout.preferredHeight: 30
                    radius: 7
                    color: "#111118"
                    border.width: 1
                    border.color: "#282836"

                    Row {
                        id: modeSegRow
                        anchors.centerIn: parent
                        spacing: 3

                        Repeater {
                            model: [
                                { id: "rule", label: "Rule" },
                                { id: "global", label: "Global" },
                                { id: "direct", label: "Direct" }
                            ]
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: oobeBridge.proxyMode === modelData.id
                                width: 60
                                height: 24

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: active
                                           ? "#D4AF37"
                                           : (segMouse.containsMouse ? "#1D1D2A" : "transparent")
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: active ? "#111116" : (segMouse.containsMouse ? "#DCDCE8" : "#9696A8")
                                    font.family: oobeBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }

                                MouseArea {
                                    id: segMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: oobeBridge.setProxyMode(modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ==================== MIDDLE CARD: CLASH / MIHOMO YAML IMPORT ====================
        Rectangle {
            width: parent.width
            height: importCardCol.implicitHeight + 26
            radius: 10
            color: "#181822"
            border.width: 1
            border.color: "#282834"

            Column {
                id: importCardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 13
                spacing: 10

                // Section micro-header
                Item {
                    width: parent.width
                    height: 16

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "CLASH / MIHOMO YAML IMPORT"
                        color: "#8E8E9E"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.85
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.detectedClashProfiles.length > 0
                              ? (oobeBridge.detectedClashProfiles.length + " local " + (oobeBridge.detectedClashProfiles.length === 1 ? "profile" : "profiles") + " detected")
                              : "Optional"
                        color: "#767688"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }

                // Detected local Clash profiles list (up to 3 crisp rows; zero private filenames/IPs)
                Rectangle {
                    visible: oobeBridge.topDetectedClashProfiles.length > 0
                    width: parent.width
                    height: detectedCol.implicitHeight + 2
                    radius: 8
                    color: "#13131B"
                    border.width: 1
                    border.color: "#242432"

                    Column {
                        id: detectedCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 1
                        spacing: 0

                        Repeater {
                            model: oobeBridge.topDetectedClashProfiles
                            delegate: Item {
                                required property var modelData
                                required property int index
                                readonly property bool isImported: oobeBridge.importedClashIndex === index
                                width: detectedCol.width
                                height: 40

                                Rectangle {
                                    visible: index > 0
                                    x: 12
                                    y: 0
                                    width: parent.width - 24
                                    height: 1
                                    color: "#22222F"
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.topMargin: index > 0 ? 1 : 0
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Image {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        sourceSize: Qt.size(28, 28)
                                        source: oobeBridge.iconUrl("globe")
                                        opacity: 0.86
                                        smooth: true
                                    }

                                    Text {
                                        Layout.preferredWidth: 128
                                        text: modelData.client
                                        color: "#EFEFF4"
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.detail_line
                                        color: "#9696A8"
                                        font.family: oobeBridge.monoFont
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }

                                    // Gold-accented 1-click Import button (or green Imported pill)
                                    Item {
                                        Layout.preferredWidth: isImported ? importedTagRow.implicitWidth + 16 : 64
                                        Layout.preferredHeight: 25

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6
                                            color: isImported
                                                   ? "#14271C"
                                                   : (rowImpMouse.pressed ? "#2F2715" : (rowImpMouse.containsMouse ? "#2A2313" : "#211C11"))
                                            border.width: 1
                                            border.color: isImported
                                                          ? "#28583B"
                                                          : (rowImpMouse.containsMouse ? "#D4AF37" : "#675423")
                                        }

                                        Row {
                                            id: importedTagRow
                                            visible: isImported
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Image {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 11
                                                height: 11
                                                sourceSize: Qt.size(22, 22)
                                                source: oobeBridge.iconUrl("check-green")
                                                smooth: true
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Imported"
                                                color: "#66CC8A"
                                                font.family: oobeBridge.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Text {
                                            visible: !isImported
                                            anchors.centerIn: parent
                                            text: "Import"
                                            color: "#E6C665"
                                            font.family: oobeBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        MouseArea {
                                            id: rowImpMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: oobeBridge.importDetectedClash(index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Clean subtle hint when no local Clash profiles are auto-detected
                Rectangle {
                    visible: oobeBridge.topDetectedClashProfiles.length === 0
                    width: parent.width
                    height: 38
                    radius: 8
                    color: "#13131B"
                    border.width: 1
                    border.color: "#242432"

                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "No local Clash profiles found — import a .yaml/.yml file or paste a subscription URL below."
                        color: "#848496"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                // Unified File Picker + Subscription URL / Path Input + Import CTA
                RowLayout {
                    width: parent.width
                    height: 34
                    spacing: 8

                    // Import YAML File... button (FileDialog)
                    Item {
                        Layout.preferredWidth: fileBtnRow.implicitWidth + 20
                        Layout.preferredHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: fileBtnMouse.pressed
                                   ? "#242434"
                                   : (fileBtnMouse.containsMouse ? "#212130" : "#1C1C27")
                            border.width: 1
                            border.color: fileBtnMouse.containsMouse ? "#D4AF37" : "#343448"
                        }

                        Row {
                            id: fileBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13
                                height: 13
                                sourceSize: Qt.size(26, 26)
                                source: oobeBridge.iconUrl("upload")
                                smooth: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Import YAML File..."
                                color: "#EAEAF2"
                                font.family: oobeBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: fileBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: oobeBridge.importClashYamlDialog()
                        }
                    }

                    // Subscription URL or local YAML path input
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 180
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
                                placeholderText: "https://... or /path/to/clash.yaml"
                                text: oobeBridge.subscriptionUrl
                                onTextEdited: oobeBridge.setSubscriptionUrl(text)
                                onAccepted: oobeBridge.submitProxyInput()
                                background: Item {}
                            }
                        }
                    }

                    // Action Import Button
                    Item {
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: submitBtnMouse.pressed
                                   ? "#2E2614"
                                   : (submitBtnMouse.containsMouse ? "#292213" : "#201B11")
                            border.width: 1
                            border.color: submitBtnMouse.containsMouse ? "#D4AF37" : "#675423"
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Import"
                            color: "#E8C96B"
                            font.family: oobeBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: submitBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: oobeBridge.submitProxyInput()
                        }
                    }
                }
            }
        }

        // ==================== BOTTOM STRIP: OPEN PROXY SETTINGS ====================
        Item {
            width: parent.width
            height: 30

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Lossless protocol import · vless / hy2 / anytls / ss / trojan"
                color: "#6C6C7E"
                font.family: oobeBridge.uiFont
                font.pixelSize: 11
            }

            Item {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: proxyLinkRow.implicitWidth + 20
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: proxyLinkMouse.pressed
                           ? "#20202E"
                           : (proxyLinkMouse.containsMouse ? "#1D1D2A" : "#15151E")
                    border.width: 1
                    border.color: proxyLinkMouse.containsMouse ? "#45455A" : "#2A2A38"
                }

                Row {
                    id: proxyLinkRow
                    anchors.centerIn: parent
                    spacing: 6

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        sourceSize: Qt.size(26, 26)
                        source: oobeBridge.iconUrl("sliders")
                        opacity: 0.88
                        smooth: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Open Proxy Settings"
                        color: "#D2D2DE"
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: proxyLinkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oobeBridge.openProxySettings()
                }
            }
        }
    }
}
