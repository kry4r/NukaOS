import QtQuick
import QtQuick.Layouts

Item {
    id: root
    anchors.fill: parent
    visible: activeModal !== ""

    property string activeModal: "" // "chain" | "harness" | "rule" | "profile"

    // Add Chain form
    property string chainName: "Chain-US-Residential"
    property string chainEntry: "HK-IEPL-01"
    property string chainType: "socks5"
    property string chainServer: "198.51.100.88"
    property string chainPort: "1080"
    property string chainUser: ""
    property string chainPass: ""
    property bool chainTls: false
    property string chainBind: "AI-Claude"

    // Add Harness form
    property string harnessId: ""
    property string harnessLabel: ""
    property string harnessGroup: ""
    property string harnessDomains: ""
    property string harnessNode: "US-Clean-01"

    // Add Rule form
    property string ruleType: "DOMAIN"
    property string rulePattern: ""
    property string ruleTarget: "AI-Claude"

    // Profile Editor form
    property string profHarnessId: ""
    property string profHarnessLabel: ""
    property string profId: ""
    property string profLabel: ""
    property bool profUseAccount: true
    property string profBaseUrl: ""
    property string profApiKey: ""
    property string profModel: ""
    property string profProxyNode: "US-Clean-01"

    function openAddChain() {
        chainName = "Chain-US-Clean"
        chainEntry = "HK-IEPL-01"
        chainType = "socks5"
        chainServer = ""
        chainPort = "1080"
        chainUser = ""
        chainPass = ""
        chainTls = false
        chainBind = "AI-Claude"
        activeModal = "chain"
    }

    function openAddHarness() {
        harnessId = ""
        harnessLabel = ""
        harnessGroup = ""
        harnessDomains = ""
        harnessNode = "US-Clean-01"
        activeModal = "harness"
    }

    function openAddRule() {
        ruleType = "DOMAIN"
        rulePattern = ""
        ruleTarget = "AI-Claude"
        activeModal = "rule"
    }

    function openProfileEditor(harnessData) {
        profHarnessId = harnessData.id
        profHarnessLabel = harnessData.label
        var profs = harnessData.profiles || []
        var active = null
        for (var i = 0; i < profs.length; i++) {
            if (profs[i].id === harnessData.active_profile_id) {
                active = profs[i]
                break
            }
        }
        if (!active && profs.length > 0) active = profs[0]
        profId = active ? active.id : "custom"
        profLabel = active ? active.label : "Custom Profile"
        profUseAccount = active ? Boolean(active.use_account_login) : false
        profBaseUrl = active ? (active.base_url || "") : ""
        profApiKey = active ? (active.api_key || "") : ""
        profModel = active ? (active.model || "") : ""
        profProxyNode = active ? (active.proxy_node || harnessData.pinned_proxy_node || "US-Clean-01") : (harnessData.pinned_proxy_node || "US-Clean-01")
        activeModal = "profile"
    }

    function close() {
        activeModal = ""
    }

    // Matte dark scrim (no blur)
    Rectangle {
        anchors.fill: parent
        color: "#B807070A"

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // Modal Card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 468
        implicitHeight: modalBody.implicitHeight + 36
        radius: 11
        color: "#15151C"
        border.width: 1
        border.color: "#323242"

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: modalBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 12

            // Title Row
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: root.activeModal === "chain"
                          ? "Add Chained Proxy (dialer-proxy)"
                          : (root.activeModal === "harness"
                             ? "Add AI Harness Route"
                             : (root.activeModal === "rule"
                                ? "Add Custom Routing Rule"
                                : ("Edit Profile · " + root.profHarnessLabel)))
                    color: "#F2F2F4"
                    font.family: settingsBridge.uiFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }

                Item { Layout.fillWidth: true }

                Item {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: closeBtnArea.containsMouse ? "#252532" : "transparent"
                    }

                    NukaIcon {
                        anchors.centerIn: parent
                        iconName: "close"
                        size: 13
                    }

                    MouseArea {
                        id: closeBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            NukaRowDivider { Layout.fillWidth: true }

            // ==================== MODAL 1: ADD CHAIN ====================
            ColumnLayout {
                visible: root.activeModal === "chain"
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Chain Name"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainName
                            placeholderText: "Chain-US-Clean"
                            onTextChanged: root.chainName = text
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 160
                        spacing: 4
                        Text { text: "Entry Hop"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainEntry
                            monospace: true
                            placeholderText: "HK-IEPL-01"
                            onTextChanged: root.chainEntry = text
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.preferredWidth: 118
                        spacing: 4
                        Text { text: "Protocol"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            monospace: true
                            options: [
                                { label: "socks5", value: "socks5" },
                                { label: "http", value: "http" },
                                { label: "trojan", value: "trojan" },
                                { label: "ss", value: "ss" },
                                { label: "vless", value: "vless" },
                                { label: "hysteria2", value: "hysteria2" }
                            ]
                            currentValue: root.chainType
                            onSelected: function(v) { root.chainType = v }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Exit Server"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainServer
                            monospace: true
                            placeholderText: "198.51.100.42"
                            onTextChanged: root.chainServer = text
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 82
                        spacing: 4
                        Text { text: "Port"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainPort
                            monospace: true
                            placeholderText: "1080"
                            onTextChanged: root.chainPort = text
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Username (Optional)"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainUser
                            monospace: true
                            placeholderText: "user"
                            onTextChanged: root.chainUser = text
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Password (Optional)"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainPass
                            passwordMode: true
                            placeholderText: "••••••••"
                            onTextChanged: root.chainPass = text
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Bind AI Harness Group"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            monospace: true
                            options: [
                                { label: "AI-Claude", value: "AI-Claude" },
                                { label: "AI-Codex", value: "AI-Codex" },
                                { label: "AI-Gemini", value: "AI-Gemini" },
                                { label: "None", value: "None" }
                            ]
                            currentValue: root.chainBind
                            onSelected: function(v) { root.chainBind = v }
                        }
                    }

                    ColumnLayout {
                        spacing: 6
                        Text { text: "TLS"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSwitch {
                            checked: root.chainTls
                            onToggled: root.chainTls = checked
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Cancel"
                        compact: false
                        onClicked: root.close()
                    }

                    GoldButton {
                        text: "Save Chain"
                        onClicked: {
                            var p = parseInt(root.chainPort, 10)
                            settingsBridge.addChain(
                                root.chainName,
                                root.chainEntry,
                                root.chainType,
                                root.chainServer,
                                isNaN(p) ? 1080 : p,
                                root.chainUser,
                                root.chainPass,
                                root.chainTls,
                                root.chainBind
                            )
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 2: ADD HARNESS ====================
            ColumnLayout {
                visible: root.activeModal === "harness"
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Label"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.harnessLabel
                            placeholderText: "Cursor IDE"
                            onTextChanged: root.harnessLabel = text
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 164
                        spacing: 4
                        Text { text: "Group Name"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.harnessGroup
                            monospace: true
                            placeholderText: "AI-Cursor"
                            onTextChanged: root.harnessGroup = text
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Domains (comma-separated)"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.harnessDomains
                        monospace: true
                        placeholderText: "api2.cursor.sh, cursor.sh"
                        onTextChanged: root.harnessDomains = text
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Preferred Node"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaSelect {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        options: settingsBridge.availableProxyNodes
                        currentValue: root.harnessNode
                        onSelected: function(v) { root.harnessNode = v }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    GhostButton { text: "Cancel"; compact: false; onClicked: root.close() }
                    GoldButton {
                        text: "Save Harness"
                        onClicked: {
                            settingsBridge.addHarnessRoute(
                                root.harnessId,
                                root.harnessLabel,
                                root.harnessGroup,
                                root.harnessDomains,
                                root.harnessNode
                            )
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 3: ADD RULE ====================
            ColumnLayout {
                visible: root.activeModal === "rule"
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Rule Type"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaSelect {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        monospace: true
                        options: [
                            { label: "DOMAIN", value: "DOMAIN" },
                            { label: "DOMAIN-SUFFIX", value: "DOMAIN-SUFFIX" },
                            { label: "DOMAIN-KEYWORD", value: "DOMAIN-KEYWORD" },
                            { label: "IP-CIDR", value: "IP-CIDR" },
                            { label: "PROCESS-NAME", value: "PROCESS-NAME" }
                        ]
                        currentValue: root.ruleType
                        onSelected: function(v) { root.ruleType = v }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Pattern"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.rulePattern
                        monospace: true
                        placeholderText: "api.anthropic.com or 100.64.0.0/10"
                        onTextChanged: root.rulePattern = text
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Target Policy"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaSelect {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        monospace: true
                        options: [
                            { label: "AI-Claude", value: "AI-Claude" },
                            { label: "AI-Codex", value: "AI-Codex" },
                            { label: "AI-Gemini", value: "AI-Gemini" },
                            { label: "AI-CN-Direct", value: "AI-CN-Direct" },
                            { label: "DIRECT", value: "DIRECT" },
                            { label: "PROXY", value: "PROXY" },
                            { label: "REJECT", value: "REJECT" }
                        ]
                        currentValue: root.ruleTarget
                        onSelected: function(v) { root.ruleTarget = v }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    GhostButton { text: "Cancel"; compact: false; onClicked: root.close() }
                    GoldButton {
                        text: "Add Rule"
                        onClicked: {
                            settingsBridge.addCustomRule(root.ruleType, root.rulePattern, root.ruleTarget)
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 4: PROFILE EDITOR ====================
            ColumnLayout {
                visible: root.activeModal === "profile"
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Profile Name"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.profLabel
                        placeholderText: "Official Account or Relay Name"
                        onTextChanged: root.profLabel = text
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: "#1B1B24"
                    border.width: 1
                    border.color: "#2A2A36"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        Text {
                            text: "Account Login (OAuth / Official)"
                            color: "#E8E8F0"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        Item { Layout.fillWidth: true }

                        NukaSwitch {
                            checked: root.profUseAccount
                            onToggled: root.profUseAccount = checked
                        }
                    }
                }

                ColumnLayout {
                    visible: !root.profUseAccount
                    Layout.fillWidth: true
                    spacing: 9

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Custom Base URL"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.profBaseUrl
                            monospace: true
                            placeholderText: "https://api.example.com/v1"
                            onTextChanged: root.profBaseUrl = text
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "API Key"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.profApiKey
                            passwordMode: true
                            monospace: true
                            placeholderText: "sk-..."
                            onTextChanged: root.profApiKey = text
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Model"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.profModel
                            monospace: true
                            placeholderText: "claude-opus-4-1"
                            onTextChanged: root.profModel = text
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Bound Proxy Node"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            options: settingsBridge.availableProxyNodes
                            currentValue: root.profProxyNode
                            onSelected: function(v) { root.profProxyNode = v }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    GhostButton {
                        text: "Delete"
                        compact: false
                        danger: true
                        onClicked: {
                            settingsBridge.deleteHarnessProfile(root.profHarnessId, root.profId)
                            root.close()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton { text: "Cancel"; compact: false; onClicked: root.close() }
                    GoldButton {
                        text: "Save Profile"
                        onClicked: {
                            settingsBridge.saveHarnessProfile(
                                root.profHarnessId,
                                root.profId,
                                root.profLabel,
                                root.profUseAccount,
                                root.profBaseUrl,
                                root.profApiKey,
                                root.profModel,
                                root.profProxyNode
                            )
                            root.close()
                        }
                    }
                }
            }
        }
    }
}
