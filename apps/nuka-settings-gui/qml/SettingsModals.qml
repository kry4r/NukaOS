import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root
    anchors.fill: parent
    visible: activeModal !== ""

    property string activeModal: "" // "import-yaml" | "chain" | "harness" | "rule" | "profile" | "keybind"

    // Import Clash YAML form
    property string yamlPath: ""
    property string yamlAlias: ""
    property bool yamlImportRules: false

    // Add Chain form
    property string chainName: "Chain-US-Residential"
    property string chainEntry: "PROXY"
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
    property string harnessNode: "PROXY"

    // Add Rule form
    property string ruleType: "DOMAIN"
    property string rulePattern: ""
    property string ruleTarget: "AI-Claude"

    // Profile Editor form (pure AI Harness configuration — no proxy coupling)
    property string profHarnessId: ""
    property string profHarnessLabel: ""
    property string profId: ""
    property string profLabel: ""
    property bool profUseAccount: true
    property string profBaseUrl: ""
    property string profApiKey: ""
    property string profModel: ""

    // Keybinding Editor form (Hyprland 0.57+ Lua)
    property string kbId: ""
    property string kbCategory: "Launchers & Apps"
    property string kbLabel: ""
    property bool kbModSuper: true
    property bool kbModCtrl: false
    property bool kbModAlt: false
    property bool kbModShift: false
    property string kbKey: ""
    property string kbActionType: "exec"
    property string kbCommand: ""
    property bool kbIsCustom: true
    property bool kbIsModified: false

    function kbCurrentModsString() {
        var parts = []
        if (kbModSuper) parts.push("SUPER")
        if (kbModCtrl) parts.push("CTRL")
        if (kbModAlt) parts.push("ALT")
        if (kbModShift) parts.push("SHIFT")
        return parts.join(" + ")
    }

    function kbPreviewCombo() {
        var m = kbCurrentModsString()
        var k = (kbKey || "").trim()
        if (m && k) return m + " + " + k
        return k || m || "Unbound"
    }

    function openAddKeybind() {
        kbId = ""
        kbCategory = "Launchers & Apps"
        kbLabel = ""
        kbModSuper = true
        kbModCtrl = false
        kbModAlt = false
        kbModShift = false
        kbKey = ""
        kbActionType = "exec"
        kbCommand = ""
        kbIsCustom = true
        kbIsModified = false
        activeModal = "keybind"
    }

    function openKeybindEditor(kbData) {
        kbId = String(kbData.id || "")
        kbCategory = String(kbData.category || "Launchers & Apps")
        kbLabel = String(kbData.label || "")
        var modsUpper = String(kbData.mods || "").toUpperCase()
        kbModSuper = modsUpper.indexOf("SUPER") >= 0
        kbModCtrl = modsUpper.indexOf("CTRL") >= 0
        kbModAlt = modsUpper.indexOf("ALT") >= 0
        kbModShift = modsUpper.indexOf("SHIFT") >= 0
        kbKey = String(kbData.key || "")
        kbActionType = String(kbData.action_type || "exec")
        kbCommand = String(kbData.command || "")
        kbIsCustom = Boolean(kbData.is_custom)
        kbIsModified = Boolean(kbData.is_modified)
        activeModal = "keybind"
    }

    function defaultNodeValue(nodesList) {
        if (nodesList && nodesList.length > 0 && nodesList[0].value) {
            return String(nodesList[0].value)
        }
        return "PROXY"
    }

    function openImportYaml() {
        yamlPath = ""
        yamlAlias = ""
        yamlImportRules = false
        var detected = settingsBridge.detectedClashProfiles
        if (detected && detected.length > 0) {
            yamlPath = String(detected[0].path || "")
            yamlAlias = String(detected[0].client || "")
        }
        activeModal = "import-yaml"
    }

    function openAddChain() {
        chainName = "Chain-US-Clean"
        chainEntry = defaultNodeValue(settingsBridge.entryHopNodes)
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
        harnessNode = defaultNodeValue(settingsBridge.availableNodes)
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
        activeModal = "profile"
    }

    function close() {
        activeModal = ""
    }

    FileDialog {
        id: clashFileDialog
        title: "Select Clash / Mihomo YAML Profile"
        nameFilters: ["Clash YAML (*.yaml *.yml)", "All files (*)"]
        onAccepted: {
            var local = settingsBridge.urlToLocalPath(selectedFile.toString())
            if (local) {
                root.yamlPath = local
            }
        }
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
        width: (root.activeModal === "import-yaml" || root.activeModal === "keybind") ? 504 : 468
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
                    text: root.activeModal === "import-yaml"
                          ? "Import Clash / Mihomo YAML"
                          : (root.activeModal === "chain"
                             ? "Add Chained Proxy (dialer-proxy)"
                             : (root.activeModal === "harness"
                                ? "Add Traffic Routing Group"
                                : (root.activeModal === "rule"
                                   ? "Add Custom Routing Rule"
                                   : (root.activeModal === "keybind"
                                      ? (root.kbId === "" ? "Add Hyprland Keybinding" : "Edit Keybinding")
                                      : ("Edit Profile · " + root.profHarnessLabel)))))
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

            // ==================== MODAL 0: IMPORT CLASH YAML ====================
            ColumnLayout {
                visible: root.activeModal === "import-yaml"
                Layout.fillWidth: true
                spacing: 10

                // Auto-detected Clash profiles header + list
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Auto-Detected Local Profiles"
                        color: "#9A9AA8"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Rescan"
                        iconName: "refresh"
                        compact: true
                        onClicked: settingsBridge.detectLocalClash()
                    }
                }

                Rectangle {
                    visible: settingsBridge.detectedClashProfiles.length === 0
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 8
                    color: "#121218"
                    border.width: 1
                    border.color: "#242430"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        text: "No local Clash Verge / Mihomo profiles found — browse a .yaml file below."
                        color: "#767686"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    visible: settingsBridge.detectedClashProfiles.length > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: settingsBridge.detectedClashProfiles.slice(0, 3)
                        delegate: Item {
                            required property var modelData
                            readonly property bool isSelected: root.yamlPath === modelData.path
                            Layout.fillWidth: true
                            implicitHeight: 42

                            Rectangle {
                                anchors.fill: parent
                                radius: 8
                                color: isSelected ? "#201D14" : (detMouse.containsMouse ? "#1D1D27" : "#181822")
                                border.width: 1
                                border.color: isSelected ? "#D4AF37" : "#2A2A38"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 10
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: modelData.client
                                            color: "#F2F2F4"
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        Rectangle {
                                            implicitWidth: dCnt.implicitWidth + 10
                                            implicitHeight: 17
                                            radius: 4
                                            color: "#222230"

                                            Text {
                                                id: dCnt
                                                anchors.centerIn: parent
                                                text: modelData.node_count + " nodes"
                                                color: "#DCDCE6"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 9
                                            }
                                        }

                                        Rectangle {
                                            visible: Boolean(modelData.has_dialer_proxy)
                                            implicitWidth: dHop.implicitWidth + 10
                                            implicitHeight: 17
                                            radius: 4
                                            color: "#221E15"
                                            border.width: 1
                                            border.color: "#524420"

                                            Text {
                                                id: dHop
                                                anchors.centerIn: parent
                                                text: "dialer-proxy"
                                                color: "#E4C565"
                                                font.family: settingsBridge.monoFont
                                                font.pixelSize: 9
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.protocols_display
                                        color: "#8E8E9E"
                                        font.family: settingsBridge.monoFont
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    text: isSelected ? "Selected" : "Use"
                                    color: isSelected ? "#E4C565" : "#9E9EAE"
                                    font.family: settingsBridge.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }

                            MouseArea {
                                id: detMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.yamlPath = String(modelData.path || "")
                                    root.yamlAlias = String(modelData.client || "")
                                }
                            }
                        }
                    }
                }

                // Manual YAML file path + Browse dialog
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "YAML File Path (.yaml / .yml)"
                        color: "#9A9AA8"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        NukaInput {
                            Layout.fillWidth: true
                            text: root.yamlPath
                            monospace: true
                            placeholderText: "/path/to/clash-profile.yaml"
                            onTextChanged: root.yamlPath = text
                        }

                        GhostButton {
                            text: "Browse…"
                            compact: false
                            implicitHeight: 32
                            onClicked: clashFileDialog.open()
                        }
                    }
                }

                // Optional Profile Alias
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "Profile Alias (Optional)"
                        color: "#9A9AA8"
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                    }

                    NukaInput {
                        Layout.fillWidth: true
                        text: root.yamlAlias
                        placeholderText: "Workstation Nodes"
                        onTextChanged: root.yamlAlias = text
                    }
                }

                // Also import Clash rules toggle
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
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: "Also import Clash rules"
                                color: "#E8E8F0"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }

                            Text {
                                text: "Append compatible DOMAIN / IP-CIDR rules to Custom Rules"
                                color: "#808090"
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        NukaSwitch {
                            checked: root.yamlImportRules
                            onToggled: root.yamlImportRules = checked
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
                        text: "Import Profile"
                        enabled: root.yamlPath.trim().length > 0
                        onClicked: {
                            if (settingsBridge.importClashYaml(root.yamlPath, root.yamlAlias, root.yamlImportRules)) {
                                root.close()
                            }
                        }
                    }
                }
            }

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
                        Layout.preferredWidth: 196
                        spacing: 4
                        Text { text: "Entry Hop (Hop 1)"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            monospace: true
                            options: settingsBridge.entryHopNodes
                            currentValue: root.chainEntry
                            onSelected: function(v) { root.chainEntry = v }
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
                        Text { text: "Bind Routing Group"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            monospace: true
                            options: [
                                { label: "AI-Claude", value: "AI-Claude" },
                                { label: "AI-Codex", value: "AI-Codex" },
                                { label: "AI-Gemini", value: "AI-Gemini" },
                                { label: "AI-Copilot", value: "AI-Copilot" },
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
                        options: settingsBridge.availableNodes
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
                        text: "Save Group"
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
                            { label: "AI-Copilot", value: "AI-Copilot" },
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
                                root.profModel
                            )
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 5: KEYBINDING EDITOR ====================
            ColumnLayout {
                visible: root.activeModal === "keybind"
                Layout.fillWidth: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 240
                        spacing: 4
                        Text { text: "Description"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.kbLabel
                            placeholderText: "Open Terminal or Custom Action"
                            onTextChanged: root.kbLabel = text
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: false
                        Layout.minimumWidth: 176
                        Layout.preferredWidth: 176
                        Layout.maximumWidth: 176
                        spacing: 4
                        Text { text: "Category"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            options: [
                                { label: "Launchers & Apps", value: "Launchers & Apps" },
                                { label: "Window Management", value: "Window Management" },
                                { label: "Workspaces", value: "Workspaces" },
                                { label: "System & Media", value: "System & Media" }
                            ]
                            currentValue: root.kbCategory
                            onSelected: function(v) { root.kbCategory = v }
                        }
                    }
                }

                // Modifiers + Key Row
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true

                        Text { text: "Modifiers & Key"; color: "#9A9AA8"; font.family: settingsBridge.uiFont; font.pixelSize: 11 }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.kbPreviewCombo()
                            color: "#E4C565"
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: [
                                { label: "SUPER", prop: "super" },
                                { label: "CTRL", prop: "ctrl" },
                                { label: "ALT", prop: "alt" },
                                { label: "SHIFT", prop: "shift" }
                            ]
                            delegate: Item {
                                id: modChip
                                required property var modelData
                                readonly property bool active: (modelData.prop === "super" && root.kbModSuper)
                                    || (modelData.prop === "ctrl" && root.kbModCtrl)
                                    || (modelData.prop === "alt" && root.kbModAlt)
                                    || (modelData.prop === "shift" && root.kbModShift)
                                Layout.preferredWidth: modLbl.implicitWidth + 18
                                implicitHeight: 30

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: modChip.active ? "#221E15" : (modMouse.containsMouse ? "#21212D" : "#1A1A23")
                                    border.width: 1
                                    border.color: modChip.active ? "#D4AF37" : "#2A2A36"
                                }

                                Text {
                                    id: modLbl
                                    anchors.centerIn: parent
                                    text: modChip.modelData.label
                                    color: modChip.active ? "#F4E096" : "#9A9AA8"
                                    font.family: settingsBridge.monoFont
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                MouseArea {
                                    id: modMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modChip.modelData.prop === "super") root.kbModSuper = !root.kbModSuper
                                        else if (modChip.modelData.prop === "ctrl") root.kbModCtrl = !root.kbModCtrl
                                        else if (modChip.modelData.prop === "alt") root.kbModAlt = !root.kbModAlt
                                        else if (modChip.modelData.prop === "shift") root.kbModShift = !root.kbModShift
                                    }
                                }
                            }
                        }

                        NukaInput {
                            Layout.fillWidth: true
                            implicitHeight: 30
                            monospace: true
                            text: root.kbKey
                            placeholderText: "Return, Space, T, F12..."
                            onTextChanged: root.kbKey = text
                        }
                    }
                }

                // Action Type + Command
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: root.kbActionType === "exec" ? "Shell Command (hl.dsp.exec_cmd)" : "Hyprland Lua Dispatcher"
                            color: "#9A9AA8"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Item { Layout.fillWidth: true }

                        NukaSegmented {
                            itemPaddingH: 8
                            options: [
                                { label: "Exec", value: "exec" },
                                { label: "Dispatcher", value: "dispatcher" }
                            ]
                            currentValue: root.kbActionType
                            onSelected: function(v) { root.kbActionType = v }
                        }
                    }

                    NukaInput {
                        Layout.fillWidth: true
                        monospace: true
                        text: root.kbCommand
                        placeholderText: root.kbActionType === "exec" ? "ghostty" : "hl.dsp.window.close()"
                        onTextChanged: root.kbCommand = text
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    GhostButton {
                        visible: root.kbId !== "" && (root.kbIsCustom || root.kbIsModified)
                        text: root.kbIsCustom ? "Delete" : "Revert"
                        compact: false
                        danger: root.kbIsCustom
                        onClicked: {
                            if (root.kbIsCustom) settingsBridge.deleteKeybind(root.kbId)
                            else settingsBridge.revertKeybind(root.kbId)
                            root.close()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton { text: "Cancel"; compact: false; onClicked: root.close() }
                    GoldButton {
                        text: "Save Binding"
                        onClicked: {
                            settingsBridge.saveKeybind(
                                root.kbId,
                                root.kbCategory,
                                root.kbLabel,
                                root.kbCurrentModsString(),
                                root.kbKey,
                                root.kbActionType,
                                root.kbCommand
                            )
                            root.close()
                        }
                    }
                }
            }
        }
    }
}
