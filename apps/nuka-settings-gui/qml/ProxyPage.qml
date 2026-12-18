import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openImportYamlModal()
    signal openAddChainModal()
    signal openAddHarnessModal()
    signal openAddRuleModal()

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: contentCol
            x: 24
            y: 13
            width: Math.max(400, flick.width - 48)
            spacing: 9

            // -------------------- Page Header --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Network & Proxy"
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: "Import Clash YAML"
                    iconName: "import"
                    compact: false
                    onClicked: root.openImportYamlModal()
                }

                GoldButton {
                    text: "Apply & Reload"
                    onClicked: settingsBridge.applyAndReloadProxy()
                }
            }

            // -------------------- Top Status Bar Card --------------------
            NukaBoxedGroup {
                Layout.fillWidth: true
                implicitHeight: 44

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    RowLayout {
                        spacing: 9

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: settingsBridge.tunEnabled ? "#46AE6B" : "#6A6A78"
                        }

                        Text {
                            text: "Mihomo TUN (nuka-tun0)"
                            color: "#EFEFF4"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        NukaSwitch {
                            checked: settingsBridge.tunEnabled
                            onToggled: settingsBridge.setTunEnabled(checked)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 20
                        color: "#262630"
                    }

                    Item { Layout.fillWidth: true }

                    NukaSegmented {
                        options: [
                            { label: "Rule", value: "rule" },
                            { label: "Global", value: "global" },
                            { label: "Direct", value: "direct" }
                        ]
                        currentValue: settingsBridge.proxyMode
                        itemPaddingH: 11
                        onSelected: function(val) { settingsBridge.setProxyMode(val) }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 20
                        color: "#262630"
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: settingsBridge.subscriptionsSummary
                        color: "#A4A4B4"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                    }

                    GhostButton {
                        text: "Sync"
                        compact: true
                        implicitWidth: 54
                        onClicked: settingsBridge.syncSubscriptions()
                    }
                }
            }

            // -------------------- Imported Clash Profiles Strip --------------------
            NukaBoxedGroup {
                visible: settingsBridge.localProfiles.length > 0
                Layout.fillWidth: true
                implicitHeight: profilesCol.implicitHeight

                ColumnLayout {
                    id: profilesCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 0

                    Repeater {
                        model: settingsBridge.localProfiles
                        delegate: ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 0

                            NukaRowDivider {
                                visible: index > 0
                                Layout.fillWidth: true
                                Layout.leftMargin: 12
                                Layout.rightMargin: 12
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 35

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 13
                                    anchors.rightMargin: 10
                                    spacing: 9

                                    Rectangle {
                                        implicitWidth: yamlTag.implicitWidth + 12
                                        implicitHeight: 19
                                        radius: 4
                                        color: "#221E15"
                                        border.width: 1
                                        border.color: "#524420"

                                        Text {
                                            id: yamlTag
                                            anchors.centerIn: parent
                                            text: "CLASH YAML"
                                            color: "#E4C565"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Text {
                                        text: modelData.name
                                        color: "#F2F2F4"
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        implicitWidth: nodeCntTxt.implicitWidth + 12
                                        implicitHeight: 19
                                        radius: 4
                                        color: "#1D1D27"
                                        border.width: 1
                                        border.color: "#2C2C3A"

                                        Text {
                                            id: nodeCntTxt
                                            anchors.centerIn: parent
                                            text: modelData.node_count + " nodes"
                                            color: "#D8D8E4"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.protocols_display
                                        color: "#9898A8"
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }

                                    Item {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 5
                                            color: delProfMouse.containsMouse ? "#2B1D20" : "transparent"
                                        }

                                        NukaIcon {
                                            anchors.centerIn: parent
                                            iconName: delProfMouse.containsMouse ? "trash-danger" : "trash"
                                            size: 13
                                        }

                                        MouseArea {
                                            id: delProfMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: settingsBridge.removeLocalProfile(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- 1-Click Auto-Detected Clash Profile Pill --------------------
            Rectangle {
                id: detectedBanner
                visible: settingsBridge.localProfiles.length === 0 && settingsBridge.detectedClashProfiles.length > 0
                Layout.fillWidth: true
                implicitHeight: 38
                radius: 10
                color: "#181611"
                border.width: 1
                border.color: "#4A3E1E"

                readonly property var firstDetected: settingsBridge.detectedClashProfiles.length > 0
                                                     ? settingsBridge.detectedClashProfiles[0]
                                                     : null

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 13
                    anchors.rightMargin: 10
                    spacing: 9

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 3.5
                        color: "#D4AF37"
                    }

                    Text {
                        text: "Local Clash profile detected"
                        color: "#EAE6D8"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: detectedBanner.firstDetected ? detectedBanner.firstDetected.protocols_display : ""
                        color: "#9E9578"
                        font.family: settingsBridge.monoFont
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Item {
                        implicitWidth: quickImpRow.implicitWidth + 18
                        implicitHeight: 24

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: quickImpArea.containsMouse ? "#322A16" : "#241E12"
                            border.width: 1
                            border.color: quickImpArea.containsMouse ? "#D4AF37" : "#6B5827"
                        }

                        RowLayout {
                            id: quickImpRow
                            anchors.centerIn: parent
                            spacing: 5

                            NukaIcon {
                                iconName: "import-gold"
                                size: 12
                            }

                            Text {
                                text: detectedBanner.firstDetected
                                      ? ("Import from " + detectedBanner.firstDetected.client
                                         + " (" + detectedBanner.firstDetected.node_count + " nodes)")
                                      : "Import Clash YAML"
                                color: "#ECD078"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }

                        MouseArea {
                            id: quickImpArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (detectedBanner.firstDetected) {
                                    settingsBridge.importClashYaml(
                                        detectedBanner.firstDetected.path,
                                        detectedBanner.firstDetected.client,
                                        false
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Chained Proxies (dialer-proxy) --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Chained Proxies"
                        color: "#EAEAF0"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        implicitWidth: dialerTag.implicitWidth + 12
                        implicitHeight: 19
                        radius: 4
                        color: "#1B1B24"
                        border.width: 1
                        border.color: "#2A2A36"

                        Text {
                            id: dialerTag
                            anchors.centerIn: parent
                            text: "dialer-proxy"
                            color: "#9898A8"
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 10
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Add Chain"
                        iconName: "plus"
                        compact: true
                        onClicked: root.openAddChainModal()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(36, chainsCol.implicitHeight)

                    ColumnLayout {
                        id: chainsCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Text {
                            visible: settingsBridge.chains.length === 0
                            Layout.fillWidth: true
                            Layout.margins: 11
                            text: "No multi-hop chains configured."
                            color: "#7E7E8E"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.chains
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: index > 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 12
                                    Layout.rightMargin: 12
                                }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 36

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        NukaIcon {
                                            iconName: "link-chain"
                                            size: 14
                                        }

                                        Text {
                                            text: modelData.name
                                            color: "#F2F2F4"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            Layout.preferredWidth: 124
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.route_display
                                            color: "#A8A8B8"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            implicitWidth: bindTxt.implicitWidth + 14
                                            implicitHeight: 20
                                            radius: 5
                                            color: "#221E15"
                                            border.width: 1
                                            border.color: "#524420"

                                            Text {
                                                id: bindTxt
                                                anchors.centerIn: parent
                                                text: modelData.bind_label
                                                color: "#E4C565"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        NukaSwitch {
                                            checked: modelData.enabled
                                            onToggled: settingsBridge.toggleChain(modelData.id, checked)
                                        }

                                        Item {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 5
                                                color: delChainMouse.containsMouse ? "#2B1D20" : "transparent"
                                            }

                                            NukaIcon {
                                                anchors.centerIn: parent
                                                iconName: delChainMouse.containsMouse ? "trash-danger" : "trash"
                                                size: 13
                                            }

                                            MouseArea {
                                                id: delChainMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsBridge.removeChain(modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Traffic Routing Groups (2x2 Grid) --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Traffic Routing Groups"
                        color: "#EAEAF0"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Add Group"
                        iconName: "plus"
                        compact: true
                        onClicked: root.openAddHarnessModal()
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 8

                    Repeater {
                        model: settingsBridge.harnessRoutes
                        delegate: NukaBoxedGroup {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 100
                            implicitHeight: 80

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 13
                                anchors.rightMargin: 13
                                anchors.topMargin: 8
                                anchors.bottomMargin: 7
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: modelData.label
                                        color: "#F2F2F4"
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        implicitWidth: grpLabel.implicitWidth + 14
                                        implicitHeight: 19
                                        radius: 5
                                        color: "#1D1D27"
                                        border.width: 1
                                        border.color: "#2C2C3A"

                                        Text {
                                            id: grpLabel
                                            anchors.centerIn: parent
                                            text: modelData.group_name
                                            color: "#B4B4C4"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                        }
                                    }
                                }

                                NukaSelect {
                                    Layout.fillWidth: true
                                    implicitHeight: 27
                                    options: settingsBridge.availableNodes
                                    currentValue: modelData.preferred_node
                                    onSelected: function(val) {
                                        settingsBridge.setHarnessNode(modelData.id, val)
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.domains_display
                                    color: "#7E7E8E"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Custom Routing Rules Table --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: "Custom Routing Rules"
                        color: "#EAEAF0"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Add Rule"
                        iconName: "plus"
                        compact: true
                        onClicked: root.openAddRuleModal()
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: rulesCol.implicitHeight

                    ColumnLayout {
                        id: rulesCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        // Header bar (inset cleanly so rounded corners never clip/protrude)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 27

                            Rectangle {
                                x: 1
                                y: 1
                                width: parent.width - 2
                                height: parent.height - 1
                                radius: 9
                                color: "#1A1A23"
                            }
                            Rectangle {
                                x: 1
                                y: 12
                                width: parent.width - 2
                                height: parent.height - 12
                                color: "#1A1A23"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10

                                Text {
                                    Layout.minimumWidth: 132
                                    Layout.maximumWidth: 132
                                    Layout.preferredWidth: 132
                                    text: "Type"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    text: "Pattern"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 184
                                    Layout.maximumWidth: 184
                                    Layout.preferredWidth: 184
                                    text: "Target"
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.minimumWidth: 74
                                    Layout.maximumWidth: 74
                                    Layout.preferredWidth: 74
                                    text: "State"
                                    horizontalAlignment: Text.AlignRight
                                    color: "#B6B6C4"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }

                            NukaRowDivider {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 1
                                anchors.rightMargin: 1
                            }
                        }

                        Text {
                            visible: settingsBridge.customRules.length === 0
                            Layout.fillWidth: true
                            Layout.margins: 12
                            text: "No custom routing rules configured."
                            color: "#7E7E8E"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: settingsBridge.customRules
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider {
                                    visible: index > 0
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 12
                                    Layout.rightMargin: 12
                                }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 30

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Item {
                                            Layout.minimumWidth: 132
                                            Layout.maximumWidth: 132
                                            Layout.preferredWidth: 132
                                            Layout.fillHeight: true

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: typeTok.implicitWidth + 12
                                                implicitHeight: 19
                                                radius: 4
                                                color: "#1D1D27"
                                                border.width: 1
                                                border.color: "#2C2C3A"

                                                Text {
                                                    id: typeTok
                                                    anchors.centerIn: parent
                                                    text: modelData.match_token
                                                    color: "#C4C4D2"
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 100
                                            text: modelData.pattern
                                            color: modelData.enabled ? "#E8E8F0" : "#6F6F7E"
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.minimumWidth: 184
                                            Layout.maximumWidth: 184
                                            Layout.preferredWidth: 184
                                            text: modelData.target_policy
                                            color: modelData.enabled ? "#D0D0DC" : "#6F6F7E"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }

                                        RowLayout {
                                            Layout.minimumWidth: 74
                                            Layout.maximumWidth: 74
                                            Layout.preferredWidth: 74
                                            spacing: 8

                                            Item { Layout.fillWidth: true }

                                            NukaSwitch {
                                                checked: modelData.enabled
                                                onToggled: settingsBridge.toggleCustomRule(modelData.id, checked)
                                            }

                                            Item {
                                                Layout.preferredWidth: 22
                                                Layout.preferredHeight: 22

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 5
                                                    color: delRuleMouse.containsMouse ? "#2B1D20" : "transparent"
                                                }

                                                NukaIcon {
                                                    anchors.centerIn: parent
                                                    iconName: delRuleMouse.containsMouse ? "trash-danger" : "trash"
                                                    size: 13
                                                }

                                                MouseArea {
                                                    id: delRuleMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: settingsBridge.removeCustomRule(modelData.id)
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
