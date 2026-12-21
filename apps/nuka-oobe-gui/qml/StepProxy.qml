import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    function badgeFill(tone) {
        if (tone === "green") return oobeBridge.statusOkBg
        if (tone === "gold") return oobeBridge.goldTintBg
        return oobeBridge.bgPill
    }

    function badgeBorder(tone) {
        if (tone === "green") return oobeBridge.statusOkBorder
        if (tone === "gold") return oobeBridge.goldTintBorder
        return oobeBridge.border
    }

    function badgeText(tone) {
        if (tone === "green") return oobeBridge.statusOk
        if (tone === "gold") return oobeBridge.goldBright
        return oobeBridge.textSecondary
    }

    function badgeDot(tone) {
        if (tone === "green") return oobeBridge.statusOkDot
        if (tone === "gold") return oobeBridge.gold
        return oobeBridge.textMuted
    }

    FileDialog {
        id: clashYamlDialog
        title: oobeBridge.tr("import_yaml_dialog", oobeBridge.langKey)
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
                text: oobeBridge.tr("proxy_clash_title", oobeBridge.langKey)
                color: oobeBridge.textPrimary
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
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 12

                // Left: Mihomo TUN toggle
                Text {
                    text: oobeBridge.tr("mihomo_tun", oobeBridge.langKey)
                    color: oobeBridge.textPrimary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    Layout.preferredWidth: tunTagText.implicitWidth + 12
                    Layout.preferredHeight: 20
                    radius: 5
                    color: oobeBridge.bgKeycap
                    border.width: 1
                    border.color: oobeBridge.border

                    Text {
                        id: tunTagText
                        anchors.centerIn: parent
                        text: "nuka-tun0"
                        color: oobeBridge.textSecondary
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
                    color: oobeBridge.divider
                }

                Item { Layout.preferredWidth: 2 }

                // Right: Segmented Rule / Global / Direct selector
                Text {
                    text: oobeBridge.tr("mode_label", oobeBridge.langKey)
                    color: oobeBridge.textSecondary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Rectangle {
                    Layout.preferredWidth: modeSegRow.implicitWidth + 6
                    Layout.preferredHeight: 30
                    radius: 7
                    color: oobeBridge.bgInput
                    border.width: 1
                    border.color: oobeBridge.border

                    Row {
                        id: modeSegRow
                        anchors.centerIn: parent
                        spacing: 3

                        Repeater {
                            model: [
                                { id: "rule", key: "mode_rule" },
                                { id: "global", key: "mode_global" },
                                { id: "direct", key: "mode_direct" }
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
                                           ? oobeBridge.gold
                                           : (segMouse.containsMouse ? oobeBridge.bgSurfaceHover : "transparent")
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: oobeBridge.tr(modelData.key, oobeBridge.langKey)
                                    color: active ? oobeBridge.goldFg : (segMouse.containsMouse ? oobeBridge.textPrimary : oobeBridge.textSecondary)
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
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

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
                        text: oobeBridge.tr("clash_import_header", oobeBridge.langKey)
                        color: oobeBridge.textSecondary
                        font.family: oobeBridge.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.85
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.detectedClashProfiles.length > 0
                              ? (oobeBridge.isZh
                                 ? ("检测到 " + oobeBridge.detectedClashProfiles.length + " 个本地配置")
                                 : (oobeBridge.detectedClashProfiles.length + " local " + (oobeBridge.detectedClashProfiles.length === 1 ? "profile" : "profiles") + " detected"))
                              : oobeBridge.tr("optional", oobeBridge.langKey)
                        color: oobeBridge.textMuted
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
                    color: oobeBridge.bgSurfaceAlt
                    border.width: 1
                    border.color: oobeBridge.divider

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
                                    color: oobeBridge.subDivider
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
                                        source: oobeBridge.iconUrl("globe", oobeBridge.themeKey)
                                        opacity: 0.86
                                        smooth: true
                                    }

                                    Text {
                                        Layout.preferredWidth: 128
                                        text: modelData.client
                                        color: oobeBridge.textPrimary
                                        font.family: oobeBridge.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.detail_line
                                        color: oobeBridge.textSecondary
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
                                                   ? oobeBridge.statusOkBg
                                                   : (rowImpMouse.pressed ? oobeBridge.goldTintPressed : (rowImpMouse.containsMouse ? oobeBridge.goldTintHover : oobeBridge.goldTintBg))
                                            border.width: 1
                                            border.color: isImported
                                                          ? oobeBridge.statusOkBorder
                                                          : (rowImpMouse.containsMouse ? oobeBridge.gold : oobeBridge.goldTintBorder)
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
                                                source: oobeBridge.iconUrl("check-green", oobeBridge.themeKey)
                                                smooth: true
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: oobeBridge.tr("imported_btn", oobeBridge.langKey)
                                                color: oobeBridge.statusOk
                                                font.family: oobeBridge.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                        }

                                        Text {
                                            visible: !isImported
                                            anchors.centerIn: parent
                                            text: oobeBridge.tr("import_btn", oobeBridge.langKey)
                                            color: oobeBridge.goldBright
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

                // Clean empty state when no local Clash profiles are auto-detected
                Rectangle {
                    visible: oobeBridge.topDetectedClashProfiles.length === 0
                    width: parent.width
                    height: 38
                    radius: 8
                    color: oobeBridge.bgSurfaceAlt
                    border.width: 1
                    border.color: oobeBridge.divider

                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.tr("no_clash_detected", oobeBridge.langKey)
                        color: oobeBridge.textMuted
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
                                   ? oobeBridge.bgSurfacePressed
                                   : (fileBtnMouse.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgPill)
                            border.width: 1
                            border.color: fileBtnMouse.containsMouse ? oobeBridge.gold : oobeBridge.border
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
                                source: oobeBridge.iconUrl("upload", oobeBridge.themeKey)
                                smooth: true
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: oobeBridge.tr("import_yaml_file", oobeBridge.langKey)
                                color: oobeBridge.textBody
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
                        color: oobeBridge.bgInput
                        border.width: 1
                        border.color: subInput.activeFocus ? oobeBridge.gold : oobeBridge.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                                sourceSize: Qt.size(26, 26)
                                source: oobeBridge.iconUrl("link", oobeBridge.themeKey)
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
                                color: oobeBridge.textPrimary
                                placeholderTextColor: oobeBridge.textMuted
                                selectionColor: oobeBridge.selectionBg
                                selectedTextColor: oobeBridge.selectionFg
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
                        Layout.preferredWidth: Math.max(74, submitBtnTxt.implicitWidth + 24)
                        Layout.preferredHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: submitBtnMouse.pressed
                                   ? oobeBridge.goldTintPressed
                                   : (submitBtnMouse.containsMouse ? oobeBridge.goldTintHover : oobeBridge.goldTintBg)
                            border.width: 1
                            border.color: submitBtnMouse.containsMouse ? oobeBridge.gold : oobeBridge.goldTintBorder
                        }

                        Text {
                            id: submitBtnTxt
                            anchors.centerIn: parent
                            text: oobeBridge.tr("import_btn", oobeBridge.langKey)
                            color: oobeBridge.goldText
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
        // Inbound Firewall Status Bar (Issue #11)
        Rectangle {
            width: parent.width
            height: 44
            radius: 10
            color: oobeBridge.bgSurface
            border.width: 1
            border.color: oobeBridge.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 10

                Text {
                    text: oobeBridge.isZh ? "入站防火墙" : "Inbound Firewall"
                    color: oobeBridge.textPrimary
                    font.family: oobeBridge.uiFont
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: fwTag.implicitWidth + 12
                    Layout.preferredHeight: 20
                    radius: 5
                    color: oobeBridge.bgKeycap
                    border.width: 1
                    border.color: oobeBridge.border

                    Text {
                        id: fwTag
                        anchors.centerIn: parent
                        text: "nftables"
                        color: oobeBridge.textSecondary
                        font.family: oobeBridge.monoFont
                        font.pixelSize: 10
                    }
                }

                NukaSwitch {
                    checked: oobeBridge.firewallEnabled
                    onToggled: oobeBridge.setFirewallEnabled(checked)
                }
            }
        }

        Item {
            width: parent.width
            height: 30

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "vless / hy2 / anytls / ss / trojan"
                color: oobeBridge.textMuted
                font.family: oobeBridge.monoFont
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
                           ? oobeBridge.bgSurfacePressed
                           : (proxyLinkMouse.containsMouse ? oobeBridge.bgSurfaceHover : oobeBridge.bgSurface)
                    border.width: 1
                    border.color: proxyLinkMouse.containsMouse ? oobeBridge.borderHover : oobeBridge.border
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
                        source: oobeBridge.iconUrl("sliders", oobeBridge.themeKey)
                        opacity: 0.88
                        smooth: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: oobeBridge.tr("open_proxy_settings", oobeBridge.langKey)
                        color: oobeBridge.textBody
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
