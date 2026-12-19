import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root
    anchors.fill: parent
    visible: activeModal !== ""

    property string activeModal: "" // "import-yaml" | "yaml-editor" | "chain" | "rule" | "profile" | "keybind" | "vault-key"

    // Add Vault Key form
    property string vaultNamespace: "nuka-ai-hub"
    property string vaultLabel: ""
    property string vaultValue: ""

    // Import / Subscribe Clash YAML form
    property string importTab: "subscription" // "subscription" | "local"
    property string subUrl: ""
    property string subName: ""
    property string yamlPath: ""
    property string yamlAlias: ""

    // Raw YAML Editor form
    property string editYamlProfileId: ""
    property string editYamlProfileName: ""
    property string editYamlContent: ""

    // Add Chain form
    property string chainName: "Chain-Exit"
    property string chainEntry: "DIRECT"
    property string chainType: "socks5"
    property string chainServer: ""
    property string chainPort: "1080"
    property string chainUser: ""
    property string chainPass: ""
    property bool chainTls: false

    // Add Override Rule form
    property string ruleType: "DOMAIN-SUFFIX"
    property string rulePattern: ""
    property string ruleTarget: "DIRECT"

    // Profile Editor form (AI Harnesses tab)
    property string profHarnessId: ""
    property string profHarnessLabel: ""
    property string profId: ""
    property string profLabel: ""
    property bool profUseAccount: true
    property string profBaseUrl: ""
    property string profApiKey: ""
    property string profModel: ""

    // Keybinding Editor form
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
    property bool kbRecording: false

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    function qtKeyToHyprKey(key, text) {
        var map = {}
        map[Qt.Key_Return] = "Return"
        map[Qt.Key_Enter] = "Return"
        map[Qt.Key_Space] = "Space"
        map[Qt.Key_Tab] = "Tab"
        map[Qt.Key_Backspace] = "BackSpace"
        map[Qt.Key_Delete] = "Delete"
        map[Qt.Key_Insert] = "Insert"
        map[Qt.Key_Home] = "Home"
        map[Qt.Key_End] = "End"
        map[Qt.Key_PageUp] = "Prior"
        map[Qt.Key_PageDown] = "Next"
        map[Qt.Key_Left] = "left"
        map[Qt.Key_Right] = "right"
        map[Qt.Key_Up] = "up"
        map[Qt.Key_Down] = "down"
        map[Qt.Key_Comma] = "comma"
        map[Qt.Key_Period] = "period"
        map[Qt.Key_Slash] = "slash"
        map[Qt.Key_Backslash] = "backslash"
        map[Qt.Key_Minus] = "minus"
        map[Qt.Key_Equal] = "equal"
        map[Qt.Key_Semicolon] = "semicolon"
        map[Qt.Key_QuoteLeft] = "grave"
        map[Qt.Key_BracketLeft] = "bracketleft"
        map[Qt.Key_BracketRight] = "bracketright"
        map[Qt.Key_Print] = "Print"
        if (map[key]) return map[key]
        if (key >= Qt.Key_F1 && key <= Qt.Key_F12) return "F" + (key - Qt.Key_F1 + 1)
        if (key >= Qt.Key_A && key <= Qt.Key_Z) return String.fromCharCode(65 + (key - Qt.Key_A))
        if (key >= Qt.Key_0 && key <= Qt.Key_9) return String.fromCharCode(48 + (key - Qt.Key_0))
        if (text && text.trim().length === 1) return text.trim().toUpperCase()
        return ""
    }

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

    function openAddVaultKey() {
        vaultNamespace = "nuka-ai-hub"
        vaultLabel = ""
        vaultValue = ""
        activeModal = "vault-key"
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
        kbRecording = false
        activeModal = "keybind"
    }

    function openKeybindEditor(kbData) {
        kbId = String(kbData.id || "")
        kbCategory = String(kbData.category || "Launchers & Apps")
        kbLabel = String(kbData.display_label || kbData.label || "")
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
        kbRecording = false
        activeModal = "keybind"
    }

    function defaultNodeValue(nodesList) {
        if (nodesList && nodesList.length > 0 && nodesList[0].value) {
            return String(nodesList[0].value)
        }
        return "DIRECT"
    }

    function openImportYaml() {
        subUrl = ""
        subName = ""
        yamlPath = ""
        yamlAlias = ""
        var detected = settingsBridge.detectedClashProfiles
        if (detected && detected.length > 0) {
            importTab = "local"
            yamlPath = String(detected[0].path || "")
            yamlAlias = String(detected[0].client || "")
        } else {
            importTab = "subscription"
        }
        activeModal = "import-yaml"
    }

    function openYamlEditor(profileId) {
        var pid = String(profileId || settingsBridge.activeProfileId || "")
        if (!pid) return
        editYamlProfileId = pid
        editYamlProfileName = settingsBridge.getProfileName(pid)
        editYamlContent = settingsBridge.readProfileYaml(pid)
        yamlTextArea.text = editYamlContent
        activeModal = "yaml-editor"
    }

    function openAddChain() {
        chainName = "Chain-Exit"
        chainEntry = defaultNodeValue(settingsBridge.entryHopNodes)
        chainType = "socks5"
        chainServer = ""
        chainPort = "1080"
        chainUser = ""
        chainPass = ""
        chainTls = false
        activeModal = "chain"
    }

    function openAddRule() {
        ruleType = "DOMAIN-SUFFIX"
        rulePattern = ""
        var opts = settingsBridge.ruleTargetOptions
        ruleTarget = (opts && opts.length > 0) ? String(opts[0].value) : "DIRECT"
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
        kbRecording = false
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

    // Matte scrim (no blur)
    Rectangle {
        anchors.fill: parent
        color: settingsBridge.bgModalScrim

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // Modal Card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: root.activeModal === "yaml-editor"
               ? Math.min(720, root.width - 80)
               : ((root.activeModal === "import-yaml" || root.activeModal === "keybind") ? 516 : 468)
        implicitHeight: modalBody.implicitHeight + 36
        radius: 11
        color: settingsBridge.bgSurface
        border.width: 1
        border.color: settingsBridge.borderStrong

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
                          ? "Import / Subscribe Clash YAML"
                          : (root.activeModal === "yaml-editor"
                             ? ("Edit YAML · " + root.editYamlProfileName)
                             : (root.activeModal === "chain"
                                ? "Add Chained Proxy (dialer-proxy)"
                                : (root.activeModal === "rule"
                                   ? "Add Override Rule"
                                   : (root.activeModal === "keybind"
                                      ? (root.kbId === "" ? root.tr("kb.modal_add") : root.tr("kb.modal_edit"))
                                      : (root.activeModal === "vault-key"
                                         ? "Add Secret to Vault"
                                         : ("Edit Profile · " + root.profHarnessLabel))))))
                    color: settingsBridge.textPrimary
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
                        color: closeBtnArea.containsMouse ? settingsBridge.bgHover : "transparent"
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

            // ==================== MODAL 0: IMPORT / SUBSCRIBE CLASH YAML ====================
            ColumnLayout {
                visible: root.activeModal === "import-yaml"
                Layout.fillWidth: true
                spacing: 10

                NukaSegmented {
                    Layout.alignment: Qt.AlignLeft
                    implicitHeight: 28
                    options: [
                        { label: "Subscription URL", value: "subscription" },
                        { label: "Local YAML File", value: "local" }
                    ]
                    currentValue: root.importTab
                    onSelected: function(v) { root.importTab = v }
                }

                // Tab 0A: Remote Clash / Mihomo Subscription URL
                ColumnLayout {
                    visible: root.importTab === "subscription"
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "Subscription URL (Clash / Mihomo YAML)"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        NukaInput {
                            Layout.fillWidth: true
                            text: root.subUrl
                            monospace: true
                            placeholderText: "https://provider.example.com/sub?flag=clash"
                            onTextEdited: function(v) { root.subUrl = v }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "Profile Name"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        NukaInput {
                            Layout.fillWidth: true
                            text: root.subName
                            placeholderText: "Airport-Main"
                            onTextEdited: function(v) { root.subName = v }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "NukaOS preserves all proxy-groups, rule-providers, rules, and DNS blocks directly from your subscription YAML without injecting fixed routing overrides."
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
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
                            text: "Download & Activate"
                            enabled: root.subUrl.trim().length > 8
                            onClicked: {
                                settingsBridge.addSubscriptionUrl(root.subName, root.subUrl)
                                root.close()
                            }
                        }
                    }
                }

                // Tab 0B: Local YAML File + Auto-Detected Clash Profiles
                ColumnLayout {
                    visible: root.importTab === "local"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "Auto-Detected Local Profiles"
                            color: settingsBridge.textMuted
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
                        color: settingsBridge.bgCard
                        border.width: 1
                        border.color: settingsBridge.borderSubtle

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            text: "No local Clash Verge / FlClash / Mihomo profiles found — browse a .yaml file below."
                            color: settingsBridge.textMuted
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
                                    color: isSelected
                                           ? settingsBridge.bgGoldTint
                                           : (detMouse.containsMouse ? settingsBridge.bgHover : settingsBridge.bgCard)
                                    border.width: 1
                                    border.color: isSelected ? settingsBridge.goldPrimary : settingsBridge.borderSubtle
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
                                                color: settingsBridge.textPrimary
                                                font.family: settingsBridge.uiFont
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }

                                            Rectangle {
                                                implicitWidth: dCnt.implicitWidth + 10
                                                implicitHeight: 17
                                                radius: 4
                                                color: settingsBridge.bgPill

                                                Text {
                                                    id: dCnt
                                                    anchors.centerIn: parent
                                                    text: modelData.node_count + " nodes"
                                                    color: settingsBridge.textSecondary
                                                    font.family: settingsBridge.monoFont
                                                    font.pixelSize: 9
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.protocols_display
                                            color: settingsBridge.textMuted
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        text: isSelected ? "Selected" : "Use"
                                        color: isSelected ? settingsBridge.goldText : settingsBridge.textSecondary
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

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "YAML File Path (.yaml / .yml)"
                            color: settingsBridge.textMuted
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
                                onTextEdited: function(v) { root.yamlPath = v }
                            }

                            GhostButton {
                                text: "Browse…"
                                compact: false
                                implicitHeight: 32
                                onClicked: clashFileDialog.open()
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: "Profile Name (Optional)"
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        NukaInput {
                            Layout.fillWidth: true
                            text: root.yamlAlias
                            placeholderText: "Airport-Main"
                            onTextEdited: function(v) { root.yamlAlias = v }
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
                            text: "Import & Activate"
                            enabled: root.yamlPath.trim().length > 0
                            onClicked: {
                                if (settingsBridge.importClashYaml(root.yamlPath, root.yamlAlias, false)) {
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }

            // ==================== MODAL 0C: RAW YAML EDITOR ====================
            ColumnLayout {
                visible: root.activeModal === "yaml-editor"
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 360
                    radius: 8
                    color: settingsBridge.bgInput
                    border.width: 1
                    border.color: settingsBridge.borderSubtle
                    clip: true

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 8

                        TextArea {
                            id: yamlTextArea
                            text: root.editYamlContent
                            color: settingsBridge.textPrimary
                            selectionColor: settingsBridge.goldPrimary
                            selectedTextColor: settingsBridge.goldFg
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 11
                            wrapMode: TextEdit.NoWrap
                            background: Item {}
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Changes take effect immediately after Save & Apply."
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Cancel"
                        compact: false
                        onClicked: root.close()
                    }

                    GoldButton {
                        text: "Save & Apply"
                        onClicked: {
                            if (settingsBridge.saveProfileYaml(root.editYamlProfileId, yamlTextArea.text)) {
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
                        Text { text: "Chain Name"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainName
                            placeholderText: "Chain-Exit"
                            onTextEdited: function(v) { root.chainName = v }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 196
                        spacing: 4
                        Text { text: "Entry Hop (dialer-proxy)"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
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
                        Text { text: "Protocol"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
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
                        Text { text: "Exit Server"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainServer
                            monospace: true
                            placeholderText: "198.51.100.42"
                            onTextEdited: function(v) { root.chainServer = v }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 82
                        spacing: 4
                        Text { text: "Port"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainPort
                            monospace: true
                            placeholderText: "1080"
                            onTextEdited: function(v) { root.chainPort = v }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Username (Optional)"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainUser
                            monospace: true
                            placeholderText: "user"
                            onTextEdited: function(v) { root.chainUser = v }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "Password (Optional)"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.chainPass
                            passwordMode: true
                            placeholderText: "••••••••"
                            onTextEdited: function(v) { root.chainPass = v }
                        }
                    }

                    ColumnLayout {
                        spacing: 6
                        Text { text: "TLS"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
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
                                ""
                            )
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 2: ADD OVERRIDE RULE ====================
            ColumnLayout {
                visible: root.activeModal === "rule"
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Rule Type"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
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
                    Text { text: "Pattern"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.rulePattern
                        monospace: true
                        placeholderText: "example.com or 100.64.0.0/10"
                        onTextEdited: function(v) { root.rulePattern = v }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Target Policy (YAML Group / Action)"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaSelect {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        monospace: true
                        options: settingsBridge.ruleTargetOptions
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
                        text: "Add Override"
                        onClicked: {
                            settingsBridge.addCustomRule(root.ruleType, root.rulePattern, root.ruleTarget)
                            root.close()
                        }
                    }
                }
            }

            // ==================== MODAL 3: AI HARNESS PROFILE EDITOR ====================
            ColumnLayout {
                visible: root.activeModal === "profile"
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Profile Name"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.profLabel
                        placeholderText: "Official Account or Relay Name"
                        onTextEdited: function(v) { root.profLabel = v }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: settingsBridge.bgCard
                    border.width: 1
                    border.color: settingsBridge.borderSubtle

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        Text {
                            text: "Account Login (OAuth / Official)"
                            color: settingsBridge.textPrimary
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
                        Text { text: "Custom Base URL"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.profBaseUrl
                            monospace: true
                            placeholderText: "https://api.example.com/v1"
                            onTextEdited: function(v) { root.profBaseUrl = v }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text { text: "API Key"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.profApiKey
                            passwordMode: true
                            monospace: true
                            placeholderText: "sk-..."
                            onTextEdited: function(v) { root.profApiKey = v }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Model"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.profModel
                        monospace: true
                        placeholderText: "claude-opus-4-1"
                        onTextEdited: function(v) { root.profModel = v }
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

            // ==================== MODAL 4: KEYBINDING EDITOR ====================
            ColumnLayout {
                visible: root.activeModal === "keybind"
                Layout.fillWidth: true
                spacing: 10

                // Hidden focusable key-combo recorder sink
                Item {
                    id: keyRecorderSink
                    width: 0
                    height: 0
                    focus: root.kbRecording
                    Keys.onPressed: function(event) {
                        if (!root.kbRecording) return
                        if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                            root.kbRecording = false
                            event.accepted = true
                            return
                        }
                        if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta
                            || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Shift) {
                            event.accepted = true
                            return
                        }
                        var mapped = root.qtKeyToHyprKey(event.key, event.text)
                        if (mapped !== "") {
                            root.kbModSuper = Boolean(event.modifiers & Qt.MetaModifier)
                            root.kbModCtrl = Boolean(event.modifiers & Qt.ControlModifier)
                            root.kbModAlt = Boolean(event.modifiers & Qt.AltModifier)
                            root.kbModShift = Boolean(event.modifiers & Qt.ShiftModifier)
                            root.kbKey = mapped
                            root.kbRecording = false
                            event.accepted = true
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 240
                        spacing: 4
                        Text { text: root.tr("kb.desc"); color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaInput {
                            Layout.fillWidth: true
                            text: root.kbLabel
                            placeholderText: root.tr("kb.desc_ph")
                            onTextEdited: function(v) { root.kbLabel = v }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: false
                        Layout.minimumWidth: 176
                        Layout.preferredWidth: 176
                        Layout.maximumWidth: 176
                        spacing: 4
                        Text { text: root.tr("kb.category"); color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                        NukaSelect {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            options: [
                                { label: root.tr("kb.group_apps"), value: "Launchers & Apps" },
                                { label: root.tr("kb.group_windows"), value: "Window Management" },
                                { label: root.tr("kb.group_workspaces"), value: "Workspaces" },
                                { label: root.tr("kb.group_system"), value: "System & Media" }
                            ]
                            currentValue: root.kbCategory
                            onSelected: function(v) { root.kbCategory = v }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text { text: root.tr("kb.mods_key"); color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: root.kbRecording ? root.tr("kb.recording_hint") : root.kbPreviewCombo()
                            color: root.kbRecording ? settingsBridge.statusOk : settingsBridge.goldText
                            font.family: settingsBridge.monoFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }

                        GhostButton {
                            text: root.kbRecording ? root.tr("kb.recording_stop") : root.tr("kb.record")
                            compact: true
                            onClicked: {
                                root.kbRecording = !root.kbRecording
                                if (root.kbRecording) keyRecorderSink.forceActiveFocus()
                            }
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
                                    color: modChip.active
                                           ? settingsBridge.bgGoldTint
                                           : (modMouse.containsMouse ? settingsBridge.bgHover : settingsBridge.bgCard)
                                    border.width: 1
                                    border.color: modChip.active ? settingsBridge.goldPrimary : settingsBridge.borderSubtle
                                }

                                Text {
                                    id: modLbl
                                    anchors.centerIn: parent
                                    text: modChip.modelData.label
                                    color: modChip.active ? settingsBridge.goldText : settingsBridge.textMuted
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
                                        root.kbRecording = false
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
                            onTextEdited: function(v) { root.kbRecording = false; root.kbKey = v }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: root.kbActionType === "exec" ? root.tr("kb.cmd_exec") : root.tr("kb.cmd_dispatcher")
                            color: settingsBridge.textMuted
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }

                        Item { Layout.fillWidth: true }

                        NukaSegmented {
                            itemPaddingH: 8
                            options: [
                                { label: root.tr("kb.action_exec"), value: "exec" },
                                { label: root.tr("kb.action_dispatcher"), value: "dispatcher" }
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
                        onTextEdited: function(v) { root.kbCommand = v }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    GhostButton {
                        visible: root.kbId !== "" && (root.kbIsCustom || root.kbIsModified)
                        text: root.kbIsCustom ? root.tr("kb.delete") : root.tr("kb.revert")
                        compact: false
                        danger: root.kbIsCustom
                        onClicked: {
                            if (root.kbIsCustom) settingsBridge.deleteKeybind(root.kbId)
                            else settingsBridge.revertKeybind(root.kbId)
                            root.close()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton { text: root.tr("kb.cancel"); compact: false; onClicked: root.close() }
                    GoldButton {
                        text: root.tr("kb.save_binding")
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

            // ==================== MODAL 5: ADD VAULT SECRET ====================
            ColumnLayout {
                visible: root.activeModal === "vault-key"
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Category"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaSelect {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        options: [
                            { label: "AI API Key (nuka-ai-hub)", value: "nuka-ai-hub" },
                            { label: "Mail Credential (nuka-mail)", value: "nuka-mail" },
                            { label: "Custom Secret (nuka-custom)", value: "nuka-custom" }
                        ]
                        currentValue: root.vaultNamespace
                        onSelected: function(v) { root.vaultNamespace = v }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Key Name"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.vaultLabel
                        placeholderText: "Anthropic API Key"
                        onTextEdited: function(v) { root.vaultLabel = v }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "Secret Value"; color: settingsBridge.textMuted; font.family: settingsBridge.uiFont; font.pixelSize: 11 }
                    NukaInput {
                        Layout.fillWidth: true
                        text: root.vaultValue
                        passwordMode: true
                        monospace: true
                        placeholderText: "sk-..."
                        onTextEdited: function(v) { root.vaultValue = v }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Item { Layout.fillWidth: true }

                    GhostButton { text: "Cancel"; compact: false; onClicked: root.close() }
                    GoldButton {
                        text: "Save Key"
                        enabled: root.vaultLabel.trim().length > 0 && root.vaultValue.trim().length > 0
                        onClicked: {
                            settingsBridge.addVaultSecret(
                                root.vaultNamespace,
                                "",
                                root.vaultLabel,
                                root.vaultValue
                            )
                            root.close()
                        }
                    }
                }
            }
        }
    }
}
