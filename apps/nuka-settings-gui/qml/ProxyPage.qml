import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal openImportYamlModal()
    signal openAddChainModal()
    signal openAddHarnessModal()
    signal openEditHarnessModal(var routeData)
    signal openAddRuleModal()

    property string detailView: "group" // "group" | "profiles" | "chains" | "rules"

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    function latencyColor(ms) {
        var val = Number(ms)
        if (!val || val <= 0) return settingsBridge.textMuted
        if (val < 80) return settingsBridge.statusOk
        if (val < 200) return settingsBridge.statusWarn
        return settingsBridge.statusDanger
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ==================== Single Slim 1-Line Top Header Bar ====================
        Item {
            Layout.fillWidth: true
            implicitHeight: 54

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 12

                Text {
                    text: root.tr("proxy.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                // Compact clickable TUN toggle pill (green status dot + TUN)
                Item {
                    implicitWidth: tunPillRow.implicitWidth + 18
                    implicitHeight: 26

                    Rectangle {
                        anchors.fill: parent
                        radius: 13
                        color: settingsBridge.tunEnabled
                               ? (tunPillArea.containsMouse ? settingsBridge.bgHover : settingsBridge.bgSurface)
                               : (tunPillArea.containsMouse ? settingsBridge.bgHover : settingsBridge.bgPill)
                        border.width: 1
                        border.color: settingsBridge.tunEnabled
                                      ? settingsBridge.borderStrong
                                      : settingsBridge.borderSubtle
                    }

                    RowLayout {
                        id: tunPillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: settingsBridge.tunEnabled ? settingsBridge.statusOk : settingsBridge.textDisabled
                        }

                        Text {
                            text: "TUN"
                            color: settingsBridge.tunEnabled ? settingsBridge.textPrimary : settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: tunPillArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsBridge.setTunEnabled(!settingsBridge.tunEnabled)
                    }
                }

                NukaSegmented {
                    implicitHeight: 28
                    itemPaddingH: 10
                    options: [
                        { label: root.tr("proxy.rule"), value: "rule" },
                        { label: root.tr("proxy.global"), value: "global" },
                        { label: root.tr("proxy.direct"), value: "direct" }
                    ]
                    currentValue: settingsBridge.proxyMode
                    onSelected: function(val) { settingsBridge.setProxyMode(val) }
                }

                Item { Layout.fillWidth: true }

                GhostButton {
                    text: root.tr("proxy.import_yaml")
                    compact: false
                    implicitHeight: 30
                    onClicked: root.openImportYamlModal()
                }

                GoldButton {
                    text: root.tr("proxy.apply")
                    implicitHeight: 30
                    onClicked: settingsBridge.applyAndReloadProxy()
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: settingsBridge.divider
            }
        }

        // ==================== Seamless Full-Height Master-Detail Split ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // -------------------- Left Vertical Inner Rail (hairline-separated) --------------------
            Item {
                Layout.preferredWidth: 196
                Layout.minimumWidth: 196
                Layout.maximumWidth: 196
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 16
                    anchors.bottomMargin: 16
                    spacing: 3

                    // ROUTING GROUPS micro-header
                    Text {
                        Layout.leftMargin: 10
                        Layout.bottomMargin: 4
                        text: root.tr("proxy.sec_groups")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.8
                    }

                    // Routing Groups Vertical List
                    Repeater {
                        model: settingsBridge.proxyGroups
                        delegate: Item {
                            id: grpRow
                            required property var modelData
                            readonly property bool isActive: root.detailView === "group"
                                                             && settingsBridge.activeProxyGroup === modelData.name
                            Layout.fillWidth: true
                            implicitHeight: 34

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                color: grpRow.isActive
                                       ? settingsBridge.bgGoldTint
                                       : (grpRowMouse.containsMouse ? settingsBridge.bgHover : "transparent")
                            }

                            Rectangle {
                                visible: grpRow.isActive
                                x: 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 22
                                radius: 1.5
                                color: settingsBridge.goldPrimary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: grpRow.modelData.name
                                    color: grpRow.isActive ? settingsBridge.textPrimary : settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: grpRow.isActive ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: grpRowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.detailView = "group"
                                    settingsBridge.setActiveProxyGroup(grpRow.modelData.name)
                                }
                            }
                        }
                    }

                    // + New Group subtle button row
                    Item {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        implicitHeight: 32

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: addGrpMouse.containsMouse ? settingsBridge.bgHover : "transparent"
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 6

                            NukaIcon {
                                iconName: "plus"
                                size: 12
                                opacity: addGrpMouse.containsMouse ? 0.95 : 0.6
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.tr("proxy.new_group")
                                color: addGrpMouse.containsMouse ? settingsBridge.textPrimary : settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: addGrpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openAddHarnessModal()
                        }
                    }

                    NukaRowDivider {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        Layout.topMargin: 12
                        Layout.bottomMargin: 12
                    }

                    // CONFIGURATION micro-header
                    Text {
                        Layout.leftMargin: 10
                        Layout.bottomMargin: 4
                        text: root.tr("proxy.sec_manage")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.8
                    }

                    // Profiles / Chains / Rules vertical rows
                    Repeater {
                        model: [
                            { id: "profiles", label: root.tr("proxy.nav_profiles"), count: settingsBridge.localProfiles.length },
                            { id: "chains", label: root.tr("proxy.nav_chains"), count: settingsBridge.chains.length },
                            { id: "rules", label: root.tr("proxy.nav_rules"), count: settingsBridge.customRules.length }
                        ]
                        delegate: Item {
                            id: mgrRow
                            required property var modelData
                            readonly property bool isActive: root.detailView === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 34

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                color: mgrRow.isActive
                                       ? settingsBridge.bgGoldTint
                                       : (mgrRowMouse.containsMouse ? settingsBridge.bgHover : "transparent")
                            }

                            Rectangle {
                                visible: mgrRow.isActive
                                x: 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 22
                                radius: 1.5
                                color: settingsBridge.goldPrimary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: mgrRow.modelData.label
                                    color: mgrRow.isActive ? settingsBridge.textPrimary : settingsBridge.textSecondary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: mgrRow.isActive ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    implicitWidth: Math.max(20, cntLbl.implicitWidth + 10)
                                    implicitHeight: 20
                                    radius: 10
                                    color: mgrRow.isActive ? settingsBridge.goldPrimary : settingsBridge.bgPill

                                    Text {
                                        id: cntLbl
                                        anchors.centerIn: parent
                                        text: String(mgrRow.modelData.count)
                                        color: mgrRow.isActive ? settingsBridge.goldFg : settingsBridge.textMuted
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            MouseArea {
                                id: mgrRowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.detailView = mgrRow.modelData.id
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // Seamless full-height vertical hairline divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: settingsBridge.divider
                }
            }

            // -------------------- Right Open Detail Canvas --------------------
            Flickable {
                id: detailFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: detailCol.implicitHeight + 36
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: detailCol
                    x: 22
                    y: 16
                    width: Math.max(320, detailFlick.width - 44)
                    spacing: 14

                    // -----------------------------------------------------------------
                    // VIEW A: ACTIVE ROUTING GROUP — 2-COLUMN COMPACT NODE CARDS
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "group"
                        Layout.fillWidth: true
                        spacing: 14

                        // Calm single canvas header row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: settingsBridge.activeProxyGroup
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item {
                                visible: Boolean(settingsBridge.activeProxyGroupData.editable)
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: editGrpCanvasMouse.containsMouse ? settingsBridge.bgHover : "transparent"
                                }

                                NukaIcon {
                                    anchors.centerIn: parent
                                    iconName: "edit"
                                    size: 13
                                    opacity: editGrpCanvasMouse.containsMouse ? 1.0 : 0.65
                                }

                                MouseArea {
                                    id: editGrpCanvasMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openEditHarnessModal(settingsBridge.activeProxyGroupData)
                                }
                            }

                            Item { Layout.fillWidth: true }

                            GhostButton {
                                text: root.tr("proxy.test_latency")
                                iconName: "refresh"
                                compact: true
                                implicitHeight: 28
                                onClicked: settingsBridge.testProxyLatency()
                            }
                        }

                        // Compact 2-Column Tactile Node Card Grid
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 12
                            rowSpacing: 12

                            Repeater {
                                model: settingsBridge.activeGroupCards
                                delegate: Item {
                                    id: nodeCard
                                    required property var modelData
                                    readonly property bool isSelected: Boolean(modelData.selected)
                                    readonly property bool isChain: String(modelData.kind || "") === "chain"
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    implicitHeight: 66

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 10
                                        color: nodeCard.isSelected
                                               ? settingsBridge.bgGoldTint
                                               : (cardArea.containsMouse ? settingsBridge.bgHover : settingsBridge.bgSurface)
                                        border.width: nodeCard.isSelected ? 1.5 : 1
                                        border.color: nodeCard.isSelected
                                                      ? settingsBridge.goldPrimary
                                                      : (cardArea.containsMouse ? settingsBridge.borderStrong : settingsBridge.borderSubtle)
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        anchors.topMargin: 11
                                        anchors.bottomMargin: 11
                                        spacing: 6

                                        // Top Row: Node Name + Active Green Status Dot
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Text {
                                                Layout.fillWidth: true
                                                text: nodeCard.modelData.label || ""
                                                color: settingsBridge.textPrimary
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }

                                            Rectangle {
                                                visible: nodeCard.isSelected
                                                width: 8
                                                height: 8
                                                radius: 4
                                                color: settingsBridge.statusOk
                                            }
                                        }

                                        Item { Layout.fillHeight: true }

                                        // Bottom Row: Protocol Chip (left) + Color-Coded Latency (right)
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                implicitWidth: protoBadgeTxt.implicitWidth + 12
                                                implicitHeight: 19
                                                radius: 5
                                                color: (nodeCard.isSelected || nodeCard.isChain)
                                                       ? settingsBridge.bgGoldTintHover
                                                       : settingsBridge.bgPill
                                                border.width: 1
                                                border.color: (nodeCard.isSelected || nodeCard.isChain)
                                                              ? settingsBridge.borderGoldSubtle
                                                              : settingsBridge.borderSubtle

                                                Text {
                                                    id: protoBadgeTxt
                                                    anchors.centerIn: parent
                                                    text: nodeCard.modelData.badge || ""
                                                    color: (nodeCard.isSelected || nodeCard.isChain)
                                                           ? settingsBridge.goldText
                                                           : settingsBridge.textSecondary
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Item { Layout.fillWidth: true }

                                            Text {
                                                text: nodeCard.modelData.latency_text || "—"
                                                color: root.latencyColor(nodeCard.modelData.latency_ms)
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: cardArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: settingsBridge.setGroupSelection(
                                            settingsBridge.activeProxyGroup,
                                            nodeCard.modelData.value
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // -----------------------------------------------------------------
                    // VIEW B: PROFILES
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "profiles"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.nav_profiles")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            GhostButton {
                                text: root.tr("proxy.sync")
                                iconName: "refresh"
                                compact: true
                                onClicked: settingsBridge.syncSubscriptions()
                            }

                            GhostButton {
                                text: root.tr("proxy.import_yaml")
                                iconName: "plus"
                                compact: true
                                onClicked: root.openImportYamlModal()
                            }
                        }

                        // Auto-detected local Clash banner
                        Rectangle {
                            id: detectedBanner
                            visible: settingsBridge.localProfiles.length === 0 && settingsBridge.detectedClashProfiles.length > 0
                            Layout.fillWidth: true
                            implicitHeight: 42
                            radius: 10
                            color: settingsBridge.bgGoldTint
                            border.width: 1
                            border.color: settingsBridge.borderGoldSubtle

                            readonly property var firstDetected: settingsBridge.detectedClashProfiles.length > 0
                                                                 ? settingsBridge.detectedClashProfiles[0]
                                                                 : null

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: settingsBridge.goldPrimary
                                }

                                Text {
                                    text: "Local Clash profile detected"
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }

                                Item { Layout.fillWidth: true }

                                GhostButton {
                                    text: detectedBanner.firstDetected
                                          ? ("Import " + detectedBanner.firstDetected.client
                                             + " (" + detectedBanner.firstDetected.node_count + ")")
                                          : root.tr("proxy.import_yaml")
                                    iconName: "import-gold"
                                    compact: true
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

                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(46, profilesCol.implicitHeight)

                            ColumnLayout {
                                id: profilesCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.localProfiles.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: "No Clash YAML profiles imported."
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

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
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 46

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Rectangle {
                                                    implicitWidth: yamlTag.implicitWidth + 12
                                                    implicitHeight: 20
                                                    radius: 5
                                                    color: settingsBridge.bgGoldTint
                                                    border.width: 1
                                                    border.color: settingsBridge.borderGoldSubtle

                                                    Text {
                                                        id: yamlTag
                                                        anchors.centerIn: parent
                                                        text: "CLASH YAML"
                                                        color: settingsBridge.goldText
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 9
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    text: modelData.name
                                                    color: settingsBridge.textPrimary
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    implicitWidth: pNodeCntTxt.implicitWidth + 12
                                                    implicitHeight: 20
                                                    radius: 5
                                                    color: settingsBridge.bgPill
                                                    border.width: 1
                                                    border.color: settingsBridge.borderSubtle

                                                    Text {
                                                        id: pNodeCntTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.node_count + " " + root.tr("proxy.nodes_unit")
                                                        color: settingsBridge.textSecondary
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 10
                                                        font.weight: Font.Medium
                                                    }
                                                }

                                                Item { Layout.fillWidth: true }

                                                Item {
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 6
                                                        color: delProfMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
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
                    }

                    // -----------------------------------------------------------------
                    // VIEW C: CHAINS
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "chains"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.chains")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            GhostButton {
                                text: root.tr("proxy.add_chain")
                                iconName: "plus"
                                compact: true
                                onClicked: root.openAddChainModal()
                            }
                        }

                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(46, chainsCol.implicitHeight)

                            ColumnLayout {
                                id: chainsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.chains.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: "No multi-hop chains configured."
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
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
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 48

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                NukaIcon {
                                                    iconName: "link-chain"
                                                    size: 14
                                                }

                                                Text {
                                                    text: modelData.name
                                                    color: settingsBridge.textPrimary
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    Layout.preferredWidth: 124
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.route_display
                                                    color: settingsBridge.textSecondary
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    implicitWidth: bindTxt.implicitWidth + 12
                                                    implicitHeight: 20
                                                    radius: 5
                                                    color: settingsBridge.bgGoldTint
                                                    border.width: 1
                                                    border.color: settingsBridge.borderGoldSubtle

                                                    Text {
                                                        id: bindTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.bind_label
                                                        color: settingsBridge.goldText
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
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 6
                                                        color: delChainMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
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

                    // -----------------------------------------------------------------
                    // VIEW D: RULES
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "rules"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.custom_rules")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            NukaInput {
                                Layout.preferredWidth: 200
                                implicitHeight: 28
                                leadingIcon: "search"
                                placeholderText: root.tr("proxy.filter_rules")
                                text: settingsBridge.proxyRuleSearch
                                onTextChanged: settingsBridge.setProxyRuleSearch(text)
                            }

                            GhostButton {
                                text: root.tr("proxy.add_rule")
                                iconName: "plus"
                                compact: true
                                implicitHeight: 28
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

                                // Header bar
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 30

                                    Rectangle {
                                        x: 1
                                        y: 1
                                        width: parent.width - 2
                                        height: parent.height - 1
                                        radius: 9
                                        color: settingsBridge.bgCard
                                    }
                                    Rectangle {
                                        x: 1
                                        y: 12
                                        width: parent.width - 2
                                        height: parent.height - 12
                                        color: settingsBridge.bgCard
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            Layout.minimumWidth: 124
                                            Layout.maximumWidth: 124
                                            Layout.preferredWidth: 124
                                            text: "Type"
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 100
                                            text: "Pattern"
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.minimumWidth: 126
                                            Layout.maximumWidth: 126
                                            Layout.preferredWidth: 126
                                            text: "Target"
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.minimumWidth: 70
                                            Layout.maximumWidth: 70
                                            Layout.preferredWidth: 70
                                            text: "State"
                                            horizontalAlignment: Text.AlignRight
                                            color: settingsBridge.textSecondary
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
                                    visible: settingsBridge.filteredCustomRules.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: "No matching custom routing rules."
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: settingsBridge.filteredCustomRules
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 0

                                        NukaRowDivider {
                                            visible: index > 0
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 38

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10

                                                Item {
                                                    Layout.minimumWidth: 124
                                                    Layout.maximumWidth: 124
                                                    Layout.preferredWidth: 124
                                                    Layout.fillHeight: true

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        implicitWidth: typeTok.implicitWidth + 12
                                                        implicitHeight: 20
                                                        radius: 5
                                                        color: settingsBridge.bgPill
                                                        border.width: 1
                                                        border.color: settingsBridge.borderSubtle

                                                        Text {
                                                            id: typeTok
                                                            anchors.centerIn: parent
                                                            text: modelData.match_token
                                                            color: settingsBridge.textSecondary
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
                                                    color: modelData.enabled ? settingsBridge.textPrimary : settingsBridge.textDisabled
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.minimumWidth: 126
                                                    Layout.maximumWidth: 126
                                                    Layout.preferredWidth: 126
                                                    text: modelData.target_policy
                                                    color: modelData.enabled ? settingsBridge.textSecondary : settingsBridge.textDisabled
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                RowLayout {
                                                    Layout.minimumWidth: 70
                                                    Layout.maximumWidth: 70
                                                    Layout.preferredWidth: 70
                                                    spacing: 8

                                                    Item { Layout.fillWidth: true }

                                                    NukaSwitch {
                                                        checked: modelData.enabled
                                                        onToggled: settingsBridge.toggleCustomRule(modelData.id, checked)
                                                    }

                                                    Item {
                                                        Layout.preferredWidth: 24
                                                        Layout.preferredHeight: 24

                                                        Rectangle {
                                                            anchors.fill: parent
                                                            radius: 5
                                                            color: delRuleMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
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
    }
}
