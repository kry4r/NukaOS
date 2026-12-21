import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    signal openImportYamlModal()
    signal openEditYamlModal(string profileId)
    signal openAddChainModal()
    signal openAddRuleModal()

    property string detailView: "group" // "group" | "profiles" | "connections" | "rules" | "core"

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    function latencyColor(ms) {
        var val = Number(ms)
        if (!val || val <= 0) return settingsBridge.textMuted
        if (val < 100) return settingsBridge.statusOk
        if (val < 220) return settingsBridge.statusWarn
        return settingsBridge.statusDanger
    }

    Timer {
        interval: 4000
        running: root.visible && settingsBridge.proxyConnected
        repeat: true
        onTriggered: settingsBridge.refreshConnections()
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
                spacing: 11

                Text {
                    text: root.tr("proxy.title")
                    color: settingsBridge.textPrimary
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                // Mihomo Core live status pill (matches design mockup)
                Rectangle {
                    implicitWidth: corePillRow.implicitWidth + 16
                    implicitHeight: 24
                    radius: 12
                    color: settingsBridge.proxyConnected ? settingsBridge.statusOkBg : settingsBridge.bgPill
                    border.width: 1
                    border.color: settingsBridge.proxyConnected ? settingsBridge.statusOkBorder : settingsBridge.borderSubtle

                    RowLayout {
                        id: corePillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: settingsBridge.proxyConnected ? settingsBridge.statusOk : settingsBridge.textDisabled
                        }

                        Text {
                            text: settingsBridge.proxyConnected
                                  ? root.tr("proxy.core_running")
                                  : root.tr("proxy.core_offline")
                            color: settingsBridge.proxyConnected ? settingsBridge.statusOk : settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }
                }

                // TUN label + tactile switch
                RowLayout {
                    spacing: 7

                    Text {
                        text: "TUN"
                        color: settingsBridge.tunEnabled ? settingsBridge.textPrimary : settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    NukaSwitch {
                        checked: settingsBridge.tunEnabled
                        onToggled: settingsBridge.setTunEnabled(checked)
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
                    text: root.tr("proxy.import_subscribe")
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

            // -------------------- Left Vertical Inner Rail (YAML GROUPS + MIHOMO) --------------------
            Item {
                Layout.preferredWidth: 214
                Layout.minimumWidth: 214
                Layout.maximumWidth: 214
                Layout.fillHeight: true

                Flickable {
                    id: railFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: railCol.implicitHeight + 32
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: railCol
                        x: 12
                        y: 16
                        width: railFlick.width - 24
                        spacing: 3

                        // YAML GROUPS micro-header
                        Text {
                            Layout.leftMargin: 10
                            Layout.bottomMargin: 4
                            text: root.tr("proxy.sec_yaml_groups")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.8
                        }

                        Text {
                            visible: settingsBridge.proxyGroups.length === 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 10
                            Layout.rightMargin: 8
                            Layout.topMargin: 2
                            Layout.bottomMargin: 6
                            text: root.tr("proxy.no_yaml_groups")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }

                        // Dynamic YAML Proxy Groups Vertical List (zero hardcoded AI groups)
                        Repeater {
                            model: settingsBridge.proxyGroups
                            delegate: Item {
                                id: grpRow
                                required property var modelData
                                readonly property bool isActive: root.detailView === "group"
                                                                 && settingsBridge.activeProxyGroup === modelData.name
                                Layout.fillWidth: true
                                implicitHeight: 44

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
                                    height: 24
                                    radius: 1.5
                                    color: settingsBridge.goldPrimary
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 8
                                    anchors.topMargin: 6
                                    anchors.bottomMargin: 6
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: grpRow.modelData.name || ""
                                        color: grpRow.isActive ? settingsBridge.textPrimary : settingsBridge.textSecondary
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: grpRow.isActive ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: grpRow.modelData.subtitle || grpRow.modelData.now || ""
                                        color: settingsBridge.textMuted
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 10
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

                        NukaRowDivider {
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            Layout.topMargin: 10
                            Layout.bottomMargin: 10
                        }

                        // MIHOMO micro-header
                        Text {
                            Layout.leftMargin: 10
                            Layout.bottomMargin: 4
                            text: root.tr("proxy.sec_mihomo")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.8
                        }

                        // Profiles & Subscriptions / Connections / Rules / Core Settings
                        Repeater {
                            model: [
                                { id: "profiles", label: root.tr("proxy.nav_profiles"), count: settingsBridge.localProfiles.length, showCount: true },
                                { id: "connections", label: root.tr("proxy.nav_connections"), count: settingsBridge.liveConnections.length, showCount: true },
                                { id: "rules", label: root.tr("proxy.nav_rules"), count: settingsBridge.totalProxyRuleCount, showCount: true },
                                { id: "core", label: root.tr("proxy.nav_core"), count: 0, showCount: false }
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
                                    height: 20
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
                                        text: mgrRow.modelData.label
                                        color: mgrRow.isActive ? settingsBridge.textPrimary : settingsBridge.textSecondary
                                        font.family: settingsBridge.uiFont
                                        font.pixelSize: 12
                                        font.weight: mgrRow.isActive ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        visible: Boolean(mgrRow.modelData.showCount)
                                        implicitWidth: Math.max(22, cntLbl.implicitWidth + 10)
                                        implicitHeight: 19
                                        radius: 9.5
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
                                    onClicked: {
                                        root.detailView = mgrRow.modelData.id
                                        if (mgrRow.modelData.id === "connections") {
                                            settingsBridge.refreshConnections()
                                        } else if (mgrRow.modelData.id === "rules") {
                                            settingsBridge.refreshLiveRules()
                                        }
                                    }
                                }
                            }
                        }
                    }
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
                    // VIEW A: ACTIVE YAML GROUP — ACTIVE YAML STRIP + 2-COL NODE GRID
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "group"
                        Layout.fillWidth: true
                        spacing: 14

                        // Active Profile + Live Traffic & Connection Telemetry + Icon Actions Strip
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 42
                            radius: 9
                            color: settingsBridge.bgSurface
                            border.width: 1
                            border.color: settingsBridge.borderSubtle

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 8
                                spacing: 10

                                Text {
                                    text: settingsBridge.activeProfileDisplayName
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 190
                                }

                                Item { Layout.fillWidth: true }

                                // Live Traffic & Connection Stats (clickable -> Live Connections view)
                                Rectangle {
                                    visible: settingsBridge.proxyConnected
                                    implicitWidth: statsRow.implicitWidth + 16
                                    implicitHeight: 26
                                    radius: 7
                                    color: statsArea.containsMouse ? settingsBridge.bgHover : settingsBridge.bgPill
                                    border.width: 1
                                    border.color: statsArea.containsMouse ? settingsBridge.borderStrong : settingsBridge.borderSubtle

                                    RowLayout {
                                        id: statsRow
                                        anchors.centerIn: parent
                                        spacing: 10

                                        Text {
                                            text: "↑ " + settingsBridge.uploadTotalDisplay
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            text: "↓ " + settingsBridge.downloadTotalDisplay
                                            color: settingsBridge.textSecondary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }

                                        Rectangle {
                                            width: 1
                                            height: 11
                                            color: settingsBridge.borderSubtle
                                        }

                                        RowLayout {
                                            spacing: 4
                                            Rectangle {
                                                width: 5
                                                height: 5
                                                radius: 2.5
                                                color: settingsBridge.liveConnectionCount > 0
                                                       ? settingsBridge.statusOk
                                                       : settingsBridge.textMuted
                                            }
                                            Text {
                                                text: settingsBridge.liveConnectionCount + " " + root.tr("proxy.nav_connections")
                                                color: settingsBridge.textPrimary
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.Medium
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: statsArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.detailView = "connections"
                                            settingsBridge.refreshConnections()
                                        }
                                    }
                                }

                                // Icon Button: Edit YAML
                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 7
                                    opacity: settingsBridge.activeProfileId !== "" ? 1.0 : 0.4
                                    color: editYamlArea.containsMouse && settingsBridge.activeProfileId !== ""
                                           ? settingsBridge.bgHover
                                           : "transparent"
                                    border.width: 1
                                    border.color: editYamlArea.containsMouse && settingsBridge.activeProfileId !== ""
                                                  ? settingsBridge.borderStrong
                                                  : settingsBridge.borderSubtle

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "edit"
                                        size: 14
                                    }

                                    MouseArea {
                                        id: editYamlArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: settingsBridge.activeProfileId !== ""
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: root.openEditYamlModal(settingsBridge.activeProfileId)
                                    }

                                    ToolTip.visible: editYamlArea.containsMouse
                                    ToolTip.delay: 350
                                    ToolTip.text: root.tr("proxy.edit_yaml")
                                }
                            }
                        }

                        // Empty state when no Clash/Mihomo YAML is loaded yet
                        Rectangle {
                            visible: settingsBridge.proxyGroups.length === 0
                            Layout.fillWidth: true
                            implicitHeight: 168
                            radius: 10
                            color: settingsBridge.bgSurface
                            border.width: 1
                            border.color: settingsBridge.borderSubtle

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 10
                                width: Math.min(parent.width - 48, 460)

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.tr("proxy.empty_title")
                                    color: settingsBridge.textPrimary
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: root.tr("proxy.empty_desc")
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 4
                                    spacing: 10

                                    GoldButton {
                                        text: root.tr("proxy.import_subscribe")
                                        implicitHeight: 30
                                        onClicked: root.openImportYamlModal()
                                    }

                                    GhostButton {
                                        visible: settingsBridge.detectedClashProfiles.length > 0
                                        text: settingsBridge.detectedClashProfiles.length > 0
                                              ? ("Import " + settingsBridge.detectedClashProfiles[0].client)
                                              : ""
                                        compact: false
                                        implicitHeight: 30
                                        onClicked: {
                                            if (settingsBridge.detectedClashProfiles.length > 0) {
                                                var first = settingsBridge.detectedClashProfiles[0]
                                                settingsBridge.importClashYaml(first.path, first.client, false)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Group Header Row (Group name + type/node count pill + selected node status pill)
                        RowLayout {
                            visible: settingsBridge.proxyGroups.length > 0
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: settingsBridge.activeProxyGroup
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                implicitWidth: grpTypeTxt.implicitWidth + 14
                                implicitHeight: 22
                                radius: 11
                                color: settingsBridge.bgPill
                                border.width: 1
                                border.color: settingsBridge.borderSubtle

                                Text {
                                    id: grpTypeTxt
                                    anchors.centerIn: parent
                                    text: (settingsBridge.activeProxyGroupData.group_type || "select").toLowerCase()
                                          + " · " + settingsBridge.activeGroupCards.length + " " + root.tr("proxy.nodes_unit")
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Subtle active-node summary (no loud green box) + Icon Latency Test button
                            RowLayout {
                                spacing: 10

                                RowLayout {
                                    visible: (settingsBridge.activeProxyGroupData.now || "") !== ""
                                    spacing: 6

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: settingsBridge.statusOk
                                    }

                                    Text {
                                        text: settingsBridge.activeProxyGroupData.selected_summary
                                              || settingsBridge.activeProxyGroupData.now
                                              || ""
                                        color: settingsBridge.textSecondary
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }

                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 7
                                    opacity: (!settingsBridge.proxyTestingLatency && settingsBridge.proxyGroups.length > 0) ? 1.0 : 0.45
                                    color: delayIconArea.containsMouse && !settingsBridge.proxyTestingLatency
                                           ? settingsBridge.bgHover
                                           : settingsBridge.bgSurface
                                    border.width: 1
                                    border.color: delayIconArea.containsMouse && !settingsBridge.proxyTestingLatency
                                                  ? settingsBridge.goldPrimary
                                                  : settingsBridge.borderSubtle

                                    NukaIcon {
                                        anchors.centerIn: parent
                                        iconName: "bolt"
                                        size: 14
                                    }

                                    MouseArea {
                                        id: delayIconArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !settingsBridge.proxyTestingLatency && settingsBridge.proxyGroups.length > 0
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: settingsBridge.testProxyLatency()
                                    }

                                    ToolTip.visible: delayIconArea.containsMouse
                                    ToolTip.delay: 350
                                    ToolTip.text: settingsBridge.proxyTestingLatency
                                                  ? root.tr("proxy.testing")
                                                  : root.tr("proxy.test_latency")
                                }
                            }
                        }

                        // Compact 2-Column Tactile Node Card Grid
                        GridLayout {
                            visible: settingsBridge.proxyGroups.length > 0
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
                                    readonly property bool isGroup: String(modelData.kind || "") === "group"
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 100
                                    implicitHeight: 68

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
                                                implicitHeight: 20
                                                radius: 5
                                                color: nodeCard.isSelected
                                                       ? settingsBridge.bgGoldTintHover
                                                       : settingsBridge.bgPill
                                                border.width: 1
                                                border.color: nodeCard.isSelected
                                                              ? settingsBridge.borderGoldSubtle
                                                              : settingsBridge.borderSubtle

                                                Text {
                                                    id: protoBadgeTxt
                                                    anchors.centerIn: parent
                                                    text: nodeCard.modelData.badge || "NODE"
                                                    color: nodeCard.isSelected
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
                    // VIEW B: PROFILES & SUBSCRIPTIONS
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

                            GoldButton {
                                text: root.tr("proxy.import_subscribe")
                                implicitHeight: 28
                                onClicked: root.openImportYamlModal()
                            }
                        }

                        // Auto-detected local Clash profiles banner
                        Rectangle {
                            id: detectedBanner
                            visible: settingsBridge.detectedClashProfiles.length > 0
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
                                    text: root.tr("proxy.detected_banner")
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
                            implicitHeight: Math.max(48, profilesCol.implicitHeight)

                            ColumnLayout {
                                id: profilesCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.localProfiles.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: root.tr("proxy.no_profiles")
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: settingsBridge.localProfiles
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        readonly property bool isActiveProfile: modelData.id === settingsBridge.activeProfileId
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
                                            implicitHeight: 54

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Rectangle {
                                                    implicitWidth: profBadgeTxt.implicitWidth + 12
                                                    implicitHeight: 20
                                                    radius: 5
                                                    color: isActiveProfile ? settingsBridge.bgGoldTint : settingsBridge.bgPill
                                                    border.width: 1
                                                    border.color: isActiveProfile ? settingsBridge.borderGoldSubtle : settingsBridge.borderSubtle

                                                    Text {
                                                        id: profBadgeTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.subscription_url ? "SUB" : "YAML"
                                                        color: isActiveProfile ? settingsBridge.goldText : settingsBridge.textSecondary
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 9
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    RowLayout {
                                                        spacing: 8

                                                        Text {
                                                            text: modelData.name
                                                            color: settingsBridge.textPrimary
                                                            font.family: settingsBridge.uiFont
                                                            font.pixelSize: 13
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }

                                                        Rectangle {
                                                            visible: isActiveProfile
                                                            implicitWidth: actLbl.implicitWidth + 10
                                                            implicitHeight: 17
                                                            radius: 4
                                                            color: settingsBridge.statusOkBg
                                                            border.width: 1
                                                            border.color: settingsBridge.statusOkBorder

                                                            Text {
                                                                id: actLbl
                                                                anchors.centerIn: parent
                                                                text: root.tr("proxy.active")
                                                                color: settingsBridge.statusOk
                                                                font.family: settingsBridge.uiFont
                                                                font.pixelSize: 9
                                                                font.weight: Font.DemiBold
                                                            }
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: (modelData.group_count || 0) + " groups · "
                                                              + (modelData.node_count || 0) + " " + root.tr("proxy.nodes_unit")
                                                              + " · " + (modelData.rule_count || 0) + " rules"
                                                        color: settingsBridge.textMuted
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                GhostButton {
                                                    visible: !isActiveProfile
                                                    text: root.tr("proxy.use_profile")
                                                    compact: true
                                                    onClicked: settingsBridge.useProfile(modelData.id)
                                                }

                                                GhostButton {
                                                    visible: Boolean(modelData.subscription_url)
                                                    text: root.tr("proxy.refresh")
                                                    iconName: "refresh"
                                                    compact: true
                                                    onClicked: settingsBridge.refreshSubscriptionProfile(modelData.id)
                                                }

                                                GhostButton {
                                                    text: root.tr("proxy.edit_yaml")
                                                    compact: true
                                                    onClicked: root.openEditYamlModal(modelData.id)
                                                }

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
                    // VIEW C: LIVE CONNECTIONS (MIHOMO UDS)
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "connections"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.nav_connections")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                implicitWidth: trafficTxt.implicitWidth + 14
                                implicitHeight: 22
                                radius: 11
                                color: settingsBridge.bgPill
                                border.width: 1
                                border.color: settingsBridge.borderSubtle

                                Text {
                                    id: trafficTxt
                                    anchors.centerIn: parent
                                    text: settingsBridge.connectionsTrafficSummary
                                    color: settingsBridge.textSecondary
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                }
                            }

                            Item { Layout.fillWidth: true }

                            GhostButton {
                                text: root.tr("proxy.refresh")
                                iconName: "refresh"
                                compact: true
                                onClicked: settingsBridge.refreshConnections()
                            }

                            GhostButton {
                                text: root.tr("proxy.close_all")
                                danger: true
                                compact: true
                                enabled: settingsBridge.liveConnections.length > 0
                                onClicked: settingsBridge.closeAllConnections()
                            }
                        }

                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(54, connsCol.implicitHeight)

                            ColumnLayout {
                                id: connsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.liveConnections.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: settingsBridge.proxyConnected
                                          ? root.tr("proxy.no_connections")
                                          : root.tr("proxy.core_offline_hint")
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: settingsBridge.liveConnections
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
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.host || ""
                                                        color: settingsBridge.textPrimary
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: (modelData.network || "TCP") + " · " + (modelData.rule || "MATCH") + " · " + (modelData.chain || "")
                                                        color: settingsBridge.textMuted
                                                        font.family: settingsBridge.uiFont
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Text {
                                                    text: modelData.traffic_display || ""
                                                    color: settingsBridge.textSecondary
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 10
                                                }

                                                Item {
                                                    Layout.preferredWidth: 24
                                                    Layout.preferredHeight: 24

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 5
                                                        color: closeConnMouse.containsMouse ? settingsBridge.statusDangerBg : "transparent"
                                                    }

                                                    NukaIcon {
                                                        anchors.centerIn: parent
                                                        iconName: "close"
                                                        size: 12
                                                    }

                                                    MouseArea {
                                                        id: closeConnMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: settingsBridge.closeConnection(modelData.id)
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
                    // VIEW D: YAML RULES + OPTIONAL OVERRIDES
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "rules"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.nav_rules")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            NukaInput {
                                Layout.preferredWidth: 210
                                implicitHeight: 28
                                leadingIcon: "search"
                                placeholderText: root.tr("proxy.filter_rules")
                                text: settingsBridge.proxyRuleSearch
                                onTextEdited: function(v) { settingsBridge.setProxyRuleSearch(v) }
                            }

                            GhostButton {
                                text: root.tr("proxy.add_rule")
                                iconName: "plus"
                                compact: true
                                implicitHeight: 28
                                onClicked: root.openAddRuleModal()
                            }
                        }

                        // Persistent Direct Bypass Presets (Remote Desktop P2P + Intranet Suffixes — Issue #6)
                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: directPresetCol.implicitHeight

                            ColumnLayout {
                                id: directPresetCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 40

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: settingsBridge.isCjkLocale ? "远程桌面直连" : "Remote Desktop Direct"
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        NukaSwitch {
                                            checked: Boolean(settingsBridge.directPresetsState.remote_desktop_p2p)
                                            onToggled: settingsBridge.setRemoteDesktopDirectPreset(checked)
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12 }

                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 42

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 8

                                        Text {
                                            text: settingsBridge.isCjkLocale ? "内网直连域名" : "Intranet Suffix"
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        NukaInput {
                                            id: intranetSuffixInput
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            monospace: true
                                            placeholderText: "corp.local, company.internal"
                                        }

                                        GhostButton {
                                            text: settingsBridge.isCjkLocale ? "添加 DIRECT" : "Add DIRECT"
                                            compact: true
                                            onClicked: {
                                                if (intranetSuffixInput.inputText.trim().length > 0) {
                                                    settingsBridge.addDirectIntranetSuffix(intranetSuffixInput.inputText.trim())
                                                    intranetSuffixInput.clearInput()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Optional User Override Rules (shown when configured)
                        ColumnLayout {
                            visible: settingsBridge.filteredCustomRules.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: root.tr("proxy.sec_override_rules")
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.7
                            }

                            NukaBoxedGroup {
                                Layout.fillWidth: true
                                implicitHeight: ovRulesCol.implicitHeight

                                ColumnLayout {
                                    id: ovRulesCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    spacing: 0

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

                                                    Rectangle {
                                                        implicitWidth: ovTok.implicitWidth + 12
                                                        implicitHeight: 20
                                                        radius: 5
                                                        color: settingsBridge.bgGoldTint
                                                        border.width: 1
                                                        border.color: settingsBridge.borderGoldSubtle

                                                        Text {
                                                            id: ovTok
                                                            anchors.centerIn: parent
                                                            text: modelData.match_token
                                                            color: settingsBridge.goldText
                                                            font.family: settingsBridge.monoFont
                                                            font.pixelSize: 9
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.pattern
                                                        color: modelData.enabled ? settingsBridge.textPrimary : settingsBridge.textDisabled
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.preferredWidth: 116
                                                        text: modelData.target_policy
                                                        color: modelData.enabled ? settingsBridge.textSecondary : settingsBridge.textDisabled
                                                        font.family: settingsBridge.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                        elide: Text.ElideRight
                                                    }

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

                        // YAML Rules (read directly from active Clash YAML / Mihomo UDS)
                        Text {
                            text: root.tr("proxy.sec_yaml_rules") + " (" + settingsBridge.yamlRulesCount + ")"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.7
                        }

                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(46, yamlRulesCol.implicitHeight)

                            ColumnLayout {
                                id: yamlRulesCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.filteredYamlRules.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 14
                                    text: root.tr("proxy.no_yaml_rules")
                                    color: settingsBridge.textMuted
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 12
                                }

                                Repeater {
                                    model: settingsBridge.filteredYamlRules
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
                                            implicitHeight: 34

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10

                                                Rectangle {
                                                    implicitWidth: Math.max(94, yRuleTok.implicitWidth + 12)
                                                    implicitHeight: 19
                                                    radius: 4
                                                    color: settingsBridge.bgPill
                                                    border.width: 1
                                                    border.color: settingsBridge.borderSubtle

                                                    Text {
                                                        id: yRuleTok
                                                        anchors.centerIn: parent
                                                        text: modelData.rule_type || "RULE"
                                                        color: settingsBridge.textSecondary
                                                        font.family: settingsBridge.monoFont
                                                        font.pixelSize: 9
                                                        font.weight: Font.Medium
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.payload || "*"
                                                    color: settingsBridge.textPrimary
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    Layout.preferredWidth: 124
                                                    horizontalAlignment: Text.AlignRight
                                                    text: modelData.proxy || ""
                                                    color: settingsBridge.goldText
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // -----------------------------------------------------------------
                    // VIEW E: MIHOMO CORE SETTINGS (+ OPTIONAL CHAINS)
                    // -----------------------------------------------------------------
                    ColumnLayout {
                        visible: root.detailView === "core"
                        Layout.fillWidth: true
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.tr("proxy.nav_core")
                                color: settingsBridge.textPrimary
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillWidth: true }

                            GhostButton {
                                text: root.tr("proxy.flush_dns")
                                compact: true
                                onClicked: settingsBridge.flushFakeIpDns()
                            }
                        }

                        NukaBoxedGroup {
                            Layout.fillWidth: true
                            implicitHeight: coreSettingsCol.implicitHeight

                            ColumnLayout {
                                id: coreSettingsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                // Mixed Port
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 46

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14
                                        spacing: 10

                                        Text {
                                            text: root.tr("proxy.mixed_port")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaInput {
                                            id: mixedPortInput
                                            Layout.preferredWidth: 96
                                            implicitHeight: 28
                                            monospace: true
                                            text: String(settingsBridge.proxyCoreConfig.mixed_port || 7890)
                                        }

                                        GhostButton {
                                            text: root.tr("system.apply")
                                            compact: true
                                            onClicked: settingsBridge.updateProxyCoreConfig("mixed_port", mixedPortInput.inputText)
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                // Allow LAN
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 44

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14

                                        Text {
                                            text: root.tr("proxy.allow_lan")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaSwitch {
                                            checked: Boolean(settingsBridge.proxyCoreConfig.allow_lan)
                                            onToggled: settingsBridge.updateProxyCoreConfig("allow_lan", checked ? "true" : "false")
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                // IPv6
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 44

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14

                                        Text {
                                            text: root.tr("proxy.ipv6")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaSwitch {
                                            checked: Boolean(settingsBridge.proxyCoreConfig.ipv6)
                                            onToggled: settingsBridge.updateProxyCoreConfig("ipv6", checked ? "true" : "false")
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                // TUN Stack
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 46

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14

                                        Text {
                                            text: root.tr("proxy.tun_stack")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaSegmented {
                                            implicitHeight: 28
                                            options: [
                                                { label: "mixed", value: "mixed" },
                                                { label: "system", value: "system" },
                                                { label: "gvisor", value: "gvisor" }
                                            ]
                                            currentValue: String(settingsBridge.proxyCoreConfig.tun_stack || "mixed")
                                            onSelected: function(v) { settingsBridge.updateProxyCoreConfig("tun_stack", v) }
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                // Log Level
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 46

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14

                                        Text {
                                            text: root.tr("proxy.log_level")
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        NukaSegmented {
                                            implicitHeight: 28
                                            options: [
                                                { label: "info", value: "info" },
                                                { label: "warning", value: "warning" },
                                                { label: "error", value: "error" },
                                                { label: "silent", value: "silent" }
                                            ]
                                            currentValue: String(settingsBridge.proxyCoreConfig.log_level || "warning")
                                            onSelected: function(v) { settingsBridge.updateProxyCoreConfig("log_level", v) }
                                        }
                                    }
                                }

                                NukaRowDivider { Layout.fillWidth: true; Layout.leftMargin: 14; Layout.rightMargin: 14 }

                                // Control Socket + Kernel Version
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 42

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 14

                                        Text {
                                            text: "Mihomo Control UDS"
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: (settingsBridge.proxyCoreConfig.uds_path || "/run/nuka-proxy/mihomo.sock")
                                                  + (settingsBridge.proxyCoreConfig.version ? (" · " + settingsBridge.proxyCoreConfig.version) : "")
                                            color: settingsBridge.textMuted
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }
                        }

                        // Optional Multi-hop Chains section (dialer-proxy)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4

                            Text {
                                text: root.tr("proxy.chains")
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.7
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
                            implicitHeight: Math.max(44, chainsCol.implicitHeight)

                            ColumnLayout {
                                id: chainsCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 0

                                Text {
                                    visible: settingsBridge.chains.length === 0
                                    Layout.fillWidth: true
                                    Layout.margins: 12
                                    text: root.tr("proxy.no_chains")
                                    color: settingsBridge.textMuted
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
                                            Layout.leftMargin: 14
                                            Layout.rightMargin: 14
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 44

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Text {
                                                    text: modelData.name
                                                    color: settingsBridge.textPrimary
                                                    font.family: settingsBridge.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.route_display
                                                    color: settingsBridge.textMuted
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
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
                }
            }
        }
    }
}
