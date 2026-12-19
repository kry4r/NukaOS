import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1280
    height: 720
    minimumWidth: 960
    minimumHeight: 600
    title: mail.tr("app_title", mail.langKey)
    color: mail.bgWindow

    // Reactive palette tokens — live Obsidian Dark <-> Alabaster Light
    readonly property color colWindowBg: mail.bgWindow
    readonly property color colSidebarBg: mail.bgSidebar
    readonly property color colListBg: mail.bgList
    readonly property color colReadingBg: mail.bgReading
    readonly property color colSurface: mail.bgSurface
    readonly property color colSurfaceHover: mail.bgSurfaceHover
    readonly property color colDivider: mail.divider
    readonly property color colSubDivider: mail.subDivider
    readonly property color colSelectedBg: mail.bgSelected
    readonly property color colGold: mail.gold
    readonly property color colGoldBright: mail.goldBright
    readonly property color colTextPrimary: mail.textPrimary
    readonly property color colTextBody: mail.textBody
    readonly property color colTextSecondary: mail.textSecondary
    readonly property color colTextMuted: mail.textMuted
    readonly property color colTrustBg: mail.statusOkBg
    readonly property color colTrustBorder: mail.statusOkBorder
    readonly property color colTrustText: mail.statusOk
    readonly property color colDangerBg: mail.statusDangerBg
    readonly property color colDangerBorder: mail.statusDangerBorder
    readonly property color colDangerText: mail.statusDanger

    // Modal & interactive UI state (accessible from render_preview.py)
    property bool showAddAccountModal: false
    property bool showComposeModal: false
    property bool privacyCollapsed: false

    // Add Account modal state (progressive single-column onboarding)
    property string presetCategory: "All"
    property string selectedPresetId: "gmail"
    property string addEmail: ""
    property string addDisplayName: ""
    property string addPassword: ""
    property bool addPasswordVisible: false
    property string addImapHost: "imap.gmail.com"
    property int addImapPort: 993
    property string addSmtpHost: "smtp.gmail.com"
    property int addSmtpPort: 465
    property bool addAutoMatched: false
    property bool addIspdbMatched: false
    property bool addIsOAuth: true
    property bool addUseAppPassword: false
    property bool addShowAdvanced: false
    readonly property bool addIsCustom: selectedPresetId === "generic-imap"
    property string addPresetLabel: "Gmail"
    property string addAuthLabel: "App Password"
    property bool addRequiresRfc2971: false
    property string addLegacyCharset: ""
    property string addError: ""

    function providerDisplayTitle(pid, _lk) {
        if (pid === "gmail") return "Gmail"
        if (pid === "outlook") return "Outlook"
        if (pid === "qq") return mail.tr("provider_qq", mail.langKey)
        if (pid === "netease-163") return mail.tr("provider_163", mail.langKey)
        if (pid === "icloud") return "iCloud"
        return mail.tr("custom_title", mail.langKey)
    }

    function providerMonogram(pid) {
        if (pid === "gmail") return "G"
        if (pid === "outlook") return "O"
        if (pid === "qq") return "Q"
        if (pid === "netease-163") return "163"
        return ""
    }

    function providerEmailPlaceholder(pid) {
        if (pid === "gmail") return "you@gmail.com"
        if (pid === "outlook") return "you@outlook.com"
        if (pid === "qq") return "you@qq.com"
        if (pid === "netease-163") return "you@163.com"
        if (pid === "icloud") return "you@icloud.com"
        return "you@example.com"
    }

    // Compose Draft modal state
    property string composeFromAccount: ""
    property string composeTo: ""
    property string composeSubject: ""
    property string composeBody: ""
    property string composeError: ""

    readonly property var categoryOptions: ["All", "Community", "Global", "China", "Enterprise", "Custom"]

    function applyPreset(preset, isAutoMatch) {
        if (!preset) return
        win.selectedPresetId = preset.id || "generic-imap"
        win.addPresetLabel = preset.label || "Custom IMAP / SMTP"
        win.addImapHost = preset.imap_host || ""
        win.addImapPort = preset.imap_port || 993
        win.addSmtpHost = preset.smtp_host || ""
        win.addSmtpPort = preset.smtp_port || 465
        win.addAuthLabel = preset.auth_label || "App Password"
        win.addIsOAuth = (preset.auth_short === "OAuth2") || (preset.id === "gmail") || (preset.id === "outlook")
        win.addRequiresRfc2971 = !!preset.requires_rfc2971_id
        win.addLegacyCharset = preset.legacy_charset || ""
        win.addAutoMatched = !!isAutoMatch
        win.addIspdbMatched = !!preset.ispdb
        if (!isAutoMatch) {
            win.addUseAppPassword = !win.addIsOAuth
            win.addShowAdvanced = (preset.id === "generic-imap")
        }
    }

    function selectPresetById(pid) {
        var p = mail.presetById(pid)
        win.applyPreset(p, false)
    }

    function updateEmailInference(emailText) {
        win.addEmail = emailText
        win.addError = ""
        if (emailText.indexOf("@") !== -1) {
            var p = mail.inferProvider(emailText)
            win.applyPreset(p, !!p.matched)
            if (!p.matched) {
                var dom = emailText.split("@")[1] || ""
                if (dom.indexOf(".") !== -1 && dom.length >= 4) {
                    mail.discoverDomainAsync(emailText)
                }
            }
        }
    }

    function openAddAccountModal(initialEmail) {
        win.presetCategory = "All"
        win.addError = ""
        win.addPassword = ""
        win.addPasswordVisible = false
        win.addUseAppPassword = false
        win.addShowAdvanced = false
        win.addIspdbMatched = false
        if (initialEmail && initialEmail.length > 0) {
            win.addDisplayName = initialEmail.split("@")[0]
            win.updateEmailInference(initialEmail)
        } else {
            win.addEmail = ""
            win.addDisplayName = ""
            win.selectPresetById("gmail")
        }
        win.showAddAccountModal = true
    }

    function escapeStyled(raw) {
        return String(raw || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
    }

    function openComposeModal(toAddr, subjectText, bodyText) {
        var accts = mail.accounts
        if (mail.activeAccount !== "unified") {
            win.composeFromAccount = mail.activeAccount
        } else if (accts && accts.length > 0) {
            win.composeFromAccount = accts[0].id
        } else {
            win.composeFromAccount = ""
        }
        win.composeTo = toAddr || ""
        win.composeSubject = subjectText || ""
        win.composeBody = bodyText || ""
        composeToInput.text = win.composeTo
        composeSubjInput.text = win.composeSubject
        composeBodyInput.text = win.composeBody
        win.composeError = ""
        win.showComposeModal = true
    }

    FileDialog {
        id: emlImportDialog
        title: mail.tr("import_eml_title", mail.langKey)
        nameFilters: ["Email files (*.eml)", "All files (*)"]
        onAccepted: {
            if (selectedFile) {
                mail.importEmlFile(selectedFile.toString())
            }
        }
    }

    Timer {
        id: statusToastTimer
        interval: 6000
        repeat: false
        onTriggered: mail.clearStatusMessage()
    }

    Connections {
        target: mail
        function onStatusMessageChanged() {
            if (mail.statusMessage && mail.statusMessage.length > 0) {
                statusToastTimer.restart()
            } else {
                statusToastTimer.stop()
            }
        }
        function onIspdbDiscovered(found) {
            if (!win.showAddAccountModal) return
            var currentDom = win.addEmail.indexOf("@") >= 0 ? win.addEmail.split("@")[1].toLowerCase() : ""
            if (found && found.domain && found.domain === currentDom) {
                win.applyPreset(found, true)
            }
        }
    }

    function filteredPresets() {
        var all = mail.presets || []
        if (win.presetCategory === "All") return all
        var out = []
        for (var i = 0; i < all.length; i++) {
            var cat = all[i].category || ""
            if (cat === win.presetCategory || (win.presetCategory === "Global" && cat === "Regional")) {
                out.push(all[i])
            }
        }
        return out
    }

    // Inline reusable toolbar action button (software-safe: no MouseArea inside Layout)
    component ToolbarButton: Item {
        id: tbRoot
        property string iconName: ""
        property string label: ""
        property bool active: false
        property bool accentActive: false
        signal clicked()

        implicitWidth: tbRow.implicitWidth + 18
        implicitHeight: 28

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: tbRoot.active
                   ? (tbRoot.accentActive ? mail.goldTintBg : mail.bgSurfaceHover)
                   : (tbMouse.containsMouse ? win.colSurfaceHover : (tbRoot.accentActive ? mail.bgSurface : "transparent"))
            border.width: (tbRoot.active || tbRoot.accentActive) ? 1 : 0
            border.color: tbRoot.active && tbRoot.accentActive ? mail.goldTintBorder : win.colDivider
        }

        Row {
            id: tbRow
            anchors.centerIn: parent
            spacing: 6

            Image {
                visible: tbRoot.iconName.length > 0
                width: 14
                height: 14
                anchors.verticalCenter: parent.verticalCenter
                source: tbRoot.iconName.length > 0 ? mail.iconUrl(tbRoot.iconName, mail.themeKey) : ""
                sourceSize: Qt.size(28, 28)
                smooth: true
                mipmap: true
            }

            Text {
                text: tbRoot.label
                anchors.verticalCenter: parent.verticalCenter
                font.family: mail.uiFont
                font.pixelSize: 12
                font.weight: tbRoot.active ? Font.Medium : Font.Normal
                color: tbRoot.active && tbRoot.accentActive ? win.colGoldBright
                     : (tbMouse.containsMouse ? win.colTextPrimary : mail.textToolbar)
            }
        }

        MouseArea {
            id: tbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tbRoot.clicked()
        }
    }

    // =========================================================================
    // MAIN 3-PANE MATTE OBSIDIAN WORKBENCH
    // =========================================================================
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---------------------------------------------------------------------
        // PANE 1 — LEFT ACCOUNT & FOLDER RAIL (196px Architectural Etched Matte Glass)
        // ---------------------------------------------------------------------
        Item {
            Layout.preferredWidth: 196
            Layout.fillHeight: true

            NukaGlassSurface {
                anchors.fill: parent
                isDark: mail.isDark
                mip4Url: mail.glassMip4Url
                mip8Url: mail.glassMip8Url
                mip16Url: mail.glassMip16Url
                gaussianUrl: mail.glassGaussianUrl
                stageWidth: Math.max(1280, win.width)
                stageHeight: Math.max(720, win.height)
                offsetX: 0
                offsetY: 0
                radius: 0
                weight4: 0.14
                weight8: 0.34
                veilColor: mail.isDark ? "#0D0D13" : "#F6F5F2"
                veilOpacity: mail.isDark ? 0.76 : 0.78
                showBorder: false
                showTopHairline: false
                progressiveBottom: true
                progressiveHeightRatio: 0.34
                progressiveStrength: 0.18
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Pane 1 Clean Minimal Header (logo-free, title-free; aligned across all 3 panes)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48

                    // Compact Sync refresh pill
                    Item {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: syncHeaderRow.implicitWidth + 14
                        height: 26

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: mail.syncing
                                   ? mail.goldTintBg
                                   : (syncHeaderMouse.containsMouse ? win.colSurfaceHover : win.colSurface)
                            border.width: 1
                            border.color: mail.syncing
                                          ? mail.goldTintBorder
                                          : (syncHeaderMouse.containsMouse ? mail.borderHover : win.colDivider)
                        }

                        Row {
                            id: syncHeaderRow
                            anchors.centerIn: parent
                            spacing: 5

                            Image {
                                width: 12
                                height: 12
                                anchors.verticalCenter: parent.verticalCenter
                                source: mail.iconUrl((mail.syncing || syncHeaderMouse.containsMouse) ? "refresh-gold" : "refresh", mail.themeKey)
                                sourceSize: Qt.size(24, 24)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                text: mail.syncing ? mail.tr("syncing", mail.langKey) : mail.tr("sync", mail.langKey)
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: mail.uiFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: mail.syncing
                                       ? win.colGoldBright
                                       : (syncHeaderMouse.containsMouse ? win.colTextPrimary : mail.textSecondary)
                            }
                        }

                        MouseArea {
                            id: syncHeaderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mail.syncActiveAsync()
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: win.colDivider
                    }
                }

                // Pane 1 Body
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 10
                    Layout.topMargin: 12
                    spacing: 0

                    // Gold + Compose Primary CTA
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: composeMouse.containsMouse ? mail.goldHoverStart : mail.gold }
                                GradientStop { position: 1.0; color: composeMouse.containsMouse ? mail.goldHoverEnd : mail.goldEnd }
                            }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                width: 13
                                height: 13
                                anchors.verticalCenter: parent.verticalCenter
                                source: mail.iconUrl("plus-dark", mail.themeKey)
                                sourceSize: Qt.size(26, 26)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                text: mail.tr("compose", mail.langKey)
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: mail.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: mail.goldFg
                            }
                        }

                        MouseArea {
                            id: composeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.openComposeModal("", "", "")
                        }
                    }

                    Item { Layout.preferredHeight: 12 }

                    // Folders List
                    Repeater {
                        model: mail.folders
                        delegate: Item {
                            id: folderItem
                            required property var modelData
                            readonly property bool isActive: mail.activeFolder === modelData.id

                            Layout.fillWidth: true
                            Layout.preferredHeight: 31

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: folderItem.isActive ? win.colSelectedBg
                                     : (folderMouse.containsMouse ? mail.folderHover : "transparent")
                            }

                            // Active folder 2px champagne gold accent bar
                            Rectangle {
                                visible: folderItem.isActive
                                x: 0
                                y: 6
                                width: 2
                                height: parent.height - 12
                                radius: 1
                                color: win.colGold
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 9

                                Image {
                                    Layout.preferredWidth: 14
                                    Layout.preferredHeight: 14
                                    source: mail.iconUrl(folderItem.isActive ? (folderItem.modelData.icon + "-gold") : folderItem.modelData.icon, mail.themeKey)
                                    sourceSize: Qt.size(28, 28)
                                    smooth: true
                                    mipmap: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: folderItem.modelData.label
                                    font.family: mail.uiFont
                                    font.pixelSize: 13
                                    font.weight: folderItem.isActive ? Font.Medium : Font.Normal
                                    color: folderItem.isActive ? win.colTextPrimary : win.colTextSecondary
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: (folderItem.modelData.badge || 0) > 0
                                    Layout.preferredWidth: Math.max(19, badgeTxt.implicitWidth + 10)
                                    Layout.preferredHeight: 17
                                    radius: 8.5
                                    color: folderItem.modelData.accent_badge ? win.colGold : mail.bgBadgeCount

                                    Text {
                                        id: badgeTxt
                                        anchors.centerIn: parent
                                        text: String(folderItem.modelData.badge || 0)
                                        font.family: mail.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: folderItem.modelData.accent_badge ? mail.goldFg : mail.textSecondary
                                    }
                                }
                            }

                            MouseArea {
                                id: folderMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mail.selectFolder(folderItem.modelData.id)
                            }
                        }
                    }

                    Item { Layout.preferredHeight: 12 }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        Layout.preferredHeight: 1
                        color: win.colSubDivider
                    }

                    Item { Layout.preferredHeight: 12 }

                    // ACCOUNTS section header
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.bottomMargin: 6
                        text: mail.tr("accounts", mail.langKey)
                        font.family: mail.uiFont
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.0
                        color: win.colTextMuted
                    }

                    // Unified Inbox Switcher Item
                    Item {
                        id: unifiedAcctItem
                        readonly property bool isActive: mail.activeAccount === "unified"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: unifiedAcctItem.isActive ? mail.bgSelectedNeutral
                                 : (unifiedMouse.containsMouse ? mail.folderHover : "transparent")
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 8
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 13
                                Layout.preferredHeight: 13
                                source: mail.iconUrl(unifiedAcctItem.isActive ? "layers-gold" : "layers", mail.themeKey)
                                sourceSize: Qt.size(26, 26)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: mail.tr("unified_inbox", mail.langKey)
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                font.weight: unifiedAcctItem.isActive ? Font.Medium : Font.Normal
                                color: unifiedAcctItem.isActive ? win.colTextPrimary : win.colTextSecondary
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: unifiedMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mail.selectAccount("unified")
                        }
                    }

                    // Individual Accounts Switcher
                    Repeater {
                        model: mail.accounts
                        delegate: Item {
                            id: acctRow
                            required property var modelData
                            readonly property bool isActive: mail.activeAccount === modelData.id

                            Layout.fillWidth: true
                            Layout.preferredHeight: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: acctRow.isActive ? mail.bgSelectedNeutral
                                     : (acctMouse.containsMouse ? mail.folderHover : "transparent")
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 9

                                Rectangle {
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: acctRow.isActive ? win.colGold : mail.dotInactive
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: acctRow.modelData.email
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    font.weight: acctRow.isActive ? Font.Medium : Font.Normal
                                    color: acctRow.isActive ? win.colTextPrimary : win.colTextSecondary
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: (acctRow.modelData.unread_count || 0) > 0
                                    text: String(acctRow.modelData.unread_count)
                                    font.family: mail.monoFont
                                    font.pixelSize: 10
                                    color: win.colTextMuted
                                }
                            }

                            MouseArea {
                                id: acctMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mail.selectAccount(acctRow.modelData.id)
                            }
                        }
                    }

                    Item { Layout.preferredHeight: 10 }

                    // + Add Account button
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: addAcctBtnMouse.containsMouse ? win.colSurfaceHover : win.colSurface
                            border.width: 1
                            border.color: win.colDivider
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                width: 12
                                height: 12
                                anchors.verticalCenter: parent.verticalCenter
                                source: mail.iconUrl("plus", mail.themeKey)
                                sourceSize: Qt.size(24, 24)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                text: mail.tr("add_account", mail.langKey)
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: mail.textBody
                            }
                        }

                        MouseArea {
                            id: addAcctBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.openAddAccountModal("")
                        }
                    }

                    Item { Layout.preferredHeight: 6 }

                    // Import .eml local CAS action
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: importEmlBtnMouse.containsMouse ? win.colSurfaceHover : mail.bgSurfaceAlt
                            border.width: 1
                            border.color: importEmlBtnMouse.containsMouse ? mail.borderHover : win.colDivider
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                width: 12
                                height: 12
                                anchors.verticalCenter: parent.verticalCenter
                                source: mail.iconUrl("import", mail.themeKey)
                                sourceSize: Qt.size(24, 24)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                text: mail.tr("import_eml", mail.langKey)
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: mail.uiFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: importEmlBtnMouse.containsMouse ? win.colTextPrimary : mail.textSecondary
                            }
                        }

                        MouseArea {
                            id: importEmlBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: emlImportDialog.open()
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }

        // Divider 1 -> 2
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: win.colDivider
        }

        // ---------------------------------------------------------------------
        // PANE 2 — COMPACT THREAD LIST (300px)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.preferredWidth: 300
            Layout.fillHeight: true
            color: win.colListBg

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Pane 2 Top Search & Unread Pill Bar (48px)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        // Search Input Container
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 6
                            color: mail.bgInput
                            border.width: 1
                            border.color: searchInput.activeFocus ? win.colGold : win.colDivider

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 6

                                Image {
                                    Layout.preferredWidth: 13
                                    Layout.preferredHeight: 13
                                    source: mail.iconUrl("search", mail.themeKey)
                                    sourceSize: Qt.size(26, 26)
                                    smooth: true
                                    mipmap: true
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        visible: searchInput.text.length === 0
                                        text: mail.tr("search_placeholder", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 12
                                        color: win.colTextMuted
                                        elide: Text.ElideRight
                                    }

                                    TextInput {
                                        id: searchInput
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        font.family: mail.uiFont
                                        font.pixelSize: 12
                                        color: win.colTextPrimary
                                        selectionColor: mail.selectionBg
                                        selectedTextColor: mail.selectionFg
                                        clip: true
                                        onTextChanged: mail.setSearchQuery(text)
                                    }
                                }

                                Item {
                                    visible: searchInput.text.length > 0
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16

                                    Image {
                                        anchors.centerIn: parent
                                        width: 11
                                        height: 11
                                        source: mail.iconUrl("close", mail.themeKey)
                                        sourceSize: Qt.size(22, 22)
                                        smooth: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: searchInput.text = ""
                                    }
                                }
                            }
                        }

                        // Unread Filter Pill
                        Item {
                            Layout.preferredWidth: Math.max(54, unreadPillTxt.implicitWidth + 18)
                            Layout.preferredHeight: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: mail.unreadOnly ? mail.goldTintBg
                                     : (unreadPillMouse.containsMouse ? win.colSurfaceHover : win.colSurface)
                                border.width: 1
                                border.color: mail.unreadOnly ? win.colGold : win.colDivider
                            }

                            Text {
                                id: unreadPillTxt
                                anchors.centerIn: parent
                                text: mail.tr("unread", mail.langKey)
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                font.weight: mail.unreadOnly ? Font.Medium : Font.Normal
                                color: mail.unreadOnly ? win.colGoldBright : win.colTextSecondary
                            }

                            MouseArea {
                                id: unreadPillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mail.toggleUnreadOnly()
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: win.colDivider
                    }
                }

                // Compact Message List (66px tall rows)
                ListView {
                    id: messageList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: mail.messages
                    spacing: 0

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 4
                    }

                    delegate: Item {
                        id: msgRow
                        required property var modelData
                        readonly property bool isSelected: mail.selectedMessageId === modelData.id

                        width: messageList.width
                        height: 66

                        Rectangle {
                            anchors.fill: parent
                            color: msgRow.isSelected ? win.colSelectedBg
                                 : (rowMouse.containsMouse ? mail.rowHover : "transparent")
                        }

                        // 2px left champagne gold bar on selected thread
                        Rectangle {
                            visible: msgRow.isSelected
                            x: 0
                            y: 0
                            width: 2
                            height: parent.height
                            color: win.colGold
                        }

                        // Subtle row divider
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            anchors.bottom: parent.bottom
                            height: 1
                            color: win.colSubDivider
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            anchors.topMargin: 8
                            anchors.bottomMargin: 7
                            spacing: 2

                            // Line 1: Unread dot + Sender + Timestamp
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 16
                                spacing: 7

                                Rectangle {
                                    visible: !!msgRow.modelData.unread
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: win.colGold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: msgRow.modelData.from_name || ""
                                    font.family: mail.uiFont
                                    font.pixelSize: 13
                                    font.weight: msgRow.modelData.unread ? Font.DemiBold : Font.Medium
                                    color: msgRow.modelData.unread ? win.colTextPrimary : mail.textToolbar
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: msgRow.modelData.time_short || ""
                                    font.family: mail.monoFont
                                    font.pixelSize: 10
                                    color: msgRow.isSelected ? mail.textSelectedTime : win.colTextMuted
                                }
                            }

                            // Line 2: Subject
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 16
                                text: msgRow.modelData.subject || ""
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                font.weight: msgRow.modelData.unread ? Font.DemiBold : Font.Normal
                                color: msgRow.modelData.unread ? win.colTextPrimary : win.colTextSecondary
                                elide: Text.ElideRight
                            }

                            // Line 3: Single-line muted snippet
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 15
                                text: msgRow.modelData.snippet || ""
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                color: win.colTextMuted
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mail.selectMessage(msgRow.modelData.id)
                        }
                    }

                    Column {
                        visible: messageList.count === 0
                        anchors.centerIn: parent
                        width: parent.width - 36
                        spacing: 6

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: (mail.accounts && mail.accounts.length === 0)
                                  ? mail.tr("no_accounts_short", mail.langKey)
                                  : mail.tr("no_messages", mail.langKey)
                            font.family: mail.uiFont
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: win.colTextSecondary
                        }
                    }
                }
            }
        }

        // Divider 2 -> 3
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: win.colDivider
        }

        // ---------------------------------------------------------------------
        // PANE 3 — PURE READING PANE (FILLS REMAINING WIDTH)
        // ---------------------------------------------------------------------
        Rectangle {
            id: readingPane
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: win.colReadingBg

            readonly property var msg: mail.selectedMessage
            readonly property bool hasMsg: !!(msg && msg.id)

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Pane 3 Header Action Toolbar (48px)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 20
                        spacing: 4

                        ToolbarButton {
                            iconName: "reply"
                            label: mail.tr("reply", mail.langKey)
                            enabled: readingPane.hasMsg
                            onClicked: {
                                var m = mail.selectedMessage
                                if (m && m.id) {
                                    var subj = m.subject.indexOf("Re:") === 0 ? m.subject : ("Re: " + m.subject)
                                    win.openComposeModal(m.from_email || "", subj, "")
                                }
                            }
                        }

                        ToolbarButton {
                            iconName: "forward"
                            label: mail.tr("forward", mail.langKey)
                            enabled: readingPane.hasMsg
                            onClicked: {
                                var m = mail.selectedMessage
                                if (m && m.id) {
                                    var subj = m.subject.indexOf("Fwd:") === 0 ? m.subject : ("Fwd: " + m.subject)
                                    win.openComposeModal("", subj, "\n\n--- Forwarded ---\n" + (m.body_plain || ""))
                                }
                            }
                        }

                        ToolbarButton {
                            iconName: "archive-light"
                            label: mail.tr("archive", mail.langKey)
                            onClicked: {
                                if (mail.selectedMessageId) mail.archiveMessage(mail.selectedMessageId)
                            }
                        }

                        ToolbarButton {
                            iconName: "trash-light"
                            label: mail.tr("trash", mail.langKey)
                            onClicked: {
                                if (mail.selectedMessageId) mail.trashMessage(mail.selectedMessageId)
                            }
                        }

                        // Vertical hairline divider
                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            color: win.colDivider
                        }

                        ToolbarButton {
                            iconName: mail.privacyVisible ? "sparkle-gold" : "sparkle"
                            label: mail.tr("privacy_ai", mail.langKey)
                            active: mail.privacyVisible
                            accentActive: true
                            onClicked: mail.togglePrivacyPanel()
                        }

                        Item { Layout.fillWidth: true }

                        // Compact green SPF · DKIM · DMARC Pass trust badge
                        Rectangle {
                            visible: !!(mail.selectedMessage && mail.selectedMessage.id)
                            Layout.preferredWidth: dmarcRow.implicitWidth + 18
                            Layout.preferredHeight: 26
                            radius: 6
                            color: (mail.selectedMessage && mail.selectedMessage.dmarc_trusted) ? win.colTrustBg : mail.statusWarnBg
                            border.width: 1
                            border.color: (mail.selectedMessage && mail.selectedMessage.dmarc_trusted) ? win.colTrustBorder : mail.statusWarnBorder

                            Row {
                                id: dmarcRow
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    width: 13
                                    height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: mail.iconUrl(
                                        (mail.selectedMessage && mail.selectedMessage.dmarc_trusted)
                                            ? "shield-check-green"
                                            : "shield-warn",
                                        mail.themeKey
                                    )
                                    sourceSize: Qt.size(26, 26)
                                    smooth: true
                                    mipmap: true
                                }

                                Text {
                                    text: (mail.selectedMessage && mail.selectedMessage.dmarc_badge) || mail.tr("dmarc_pass", mail.langKey)
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: (mail.selectedMessage && mail.selectedMessage.dmarc_trusted) ? win.colTrustText : mail.statusWarn
                                }
                            }
                        }

                        // Minimal Window Close × Button (consistent with Files & Settings)
                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: mailWinCloseMouse.containsMouse ? win.colDangerBg : "transparent"
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                source: mail.iconUrl("close", mail.themeKey)
                                sourceSize: Qt.size(24, 24)
                                opacity: mailWinCloseMouse.containsMouse ? 1.0 : 0.65
                                smooth: true
                            }

                            MouseArea {
                                id: mailWinCloseMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.close()
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: win.colDivider
                    }
                }

                // Reading Area Container (hosts empty-state card OR scrollable message viewer)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Clean empty-inbox / onboarding state in real store mode
                    Rectangle {
                        visible: !readingPane.hasMsg
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 64, 420)
                        height: emptyStateCol.implicitHeight + 52
                        radius: 10
                        color: mail.bgList
                        border.width: 1
                        border.color: win.colDivider

                        ColumnLayout {
                            id: emptyStateCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 26
                            anchors.rightMargin: 26
                            spacing: 14

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                source: mail.iconUrl("nuka-logo", mail.themeKey)
                                sourceSize: Qt.size(56, 56)
                                smooth: true
                                mipmap: true
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: (mail.accounts && mail.accounts.length === 0)
                                      ? mail.tr("no_accounts_title", mail.langKey)
                                      : (messageList.count === 0 ? mail.tr("folder_empty", mail.langKey) : mail.tr("select_message", mail.langKey))
                                font.family: mail.uiFont
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                                color: win.colTextPrimary
                            }

                            Row {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 4
                                spacing: 10

                                // Primary gold CTA: Add Email Account (or Sync Inbox when accounts exist)
                                Item {
                                    width: emptyPrimaryRow.implicitWidth + 24
                                    height: 34

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 6
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: emptyPrimaryMouse.containsMouse ? mail.goldHoverStart : mail.gold }
                                            GradientStop { position: 1.0; color: emptyPrimaryMouse.containsMouse ? mail.goldHoverEnd : mail.goldEnd }
                                        }
                                    }

                                    Row {
                                        id: emptyPrimaryRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Image {
                                            width: 13
                                            height: 13
                                            anchors.verticalCenter: parent.verticalCenter
                                            source: mail.iconUrl((mail.accounts && mail.accounts.length === 0) ? "plus-dark" : "refresh-dark", mail.themeKey)
                                            sourceSize: Qt.size(26, 26)
                                            smooth: true
                                            mipmap: true
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (mail.accounts && mail.accounts.length === 0)
                                                  ? mail.tr("add_email_account", mail.langKey)
                                                  : mail.tr("sync_inbox", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: mail.goldFg
                                        }
                                    }

                                    MouseArea {
                                        id: emptyPrimaryMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (mail.accounts && mail.accounts.length === 0) {
                                                win.openAddAccountModal("")
                                            } else {
                                                mail.syncActiveAsync()
                                            }
                                        }
                                    }
                                }

                                // Secondary button: Import .eml
                                Item {
                                    width: emptyImportRow.implicitWidth + 22
                                    height: 34

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 6
                                        color: emptyImportMouse.containsMouse ? win.colSurfaceHover : win.colSurface
                                        border.width: 1
                                        border.color: win.colDivider
                                    }

                                    Row {
                                        id: emptyImportRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Image {
                                            width: 13
                                            height: 13
                                            anchors.verticalCenter: parent.verticalCenter
                                            source: mail.iconUrl("import", mail.themeKey)
                                            sourceSize: Qt.size(26, 26)
                                            smooth: true
                                            mipmap: true
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: mail.tr("import_eml", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            color: win.colTextPrimary
                                        }
                                    }

                                    MouseArea {
                                        id: emptyImportMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: emlImportDialog.open()
                                    }
                                }
                            }
                        }
                    }

                    // Scrollable Reading Area Body
                    Flickable {
                        id: readingFlick
                        visible: readingPane.hasMsg
                        anchors.fill: parent
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: width
                        contentHeight: readingCol.implicitHeight + 48

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: 5
                        }

                        ColumnLayout {
                            id: readingCol
                        visible: !!(mail.selectedMessage && mail.selectedMessage.id)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 28
                        anchors.rightMargin: 28
                        anchors.topMargin: 16
                        spacing: 11

                        // Subject + Star button
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                Layout.fillWidth: true
                                text: (mail.selectedMessage && mail.selectedMessage.subject) || ""
                                font.family: mail.uiFont
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                color: win.colTextPrimary
                                wrapMode: Text.WordWrap
                            }

                            Item {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: starToggleMouse.containsMouse ? win.colSurfaceHover : "transparent"
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 15
                                    height: 15
                                    source: mail.iconUrl(
                                        (mail.selectedMessage && mail.selectedMessage.starred)
                                            ? "star-filled-gold"
                                            : "star",
                                        mail.themeKey
                                    )
                                    sourceSize: Qt.size(30, 30)
                                    smooth: true
                                    mipmap: true
                                }

                                MouseArea {
                                    id: starToggleMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (mail.selectedMessageId) mail.toggleStar(mail.selectedMessageId)
                                    }
                                }
                            }
                        }

                        // Sender Avatar + From / To / Date Header Row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 11

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 16
                                color: mail.bgAvatar
                                border.width: 1
                                border.color: mail.borderAvatar

                                Text {
                                    anchors.centerIn: parent
                                    text: (mail.selectedMessage && mail.selectedMessage.initials) || "NM"
                                    font.family: mail.monoFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: win.colGold
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: (mail.selectedMessage && mail.selectedMessage.from_name) || ""
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: win.colTextPrimary
                                    }

                                    Text {
                                        text: (mail.selectedMessage && mail.selectedMessage.from_email)
                                              ? ("<" + mail.selectedMessage.from_email + ">")
                                              : ""
                                        font.family: mail.monoFont
                                        font.pixelSize: 12
                                        color: win.colTextSecondary
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: mail.tr("to_prefix", mail.langKey) + ((mail.selectedMessage && mail.selectedMessage.to_display) || "")
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    color: win.colTextMuted
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                text: (mail.selectedMessage && mail.selectedMessage.date_full) || ""
                                font.family: mail.monoFont
                                font.pixelSize: 12
                                color: win.colTextMuted
                            }
                        }

                        // Subtle inline Remote Images Blocked pill
                        Rectangle {
                            visible: !!((mail.selectedMessage && mail.selectedMessage.blocked_remote_images) > 0)
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 6
                            color: mail.bgSurfaceAlt
                            border.width: 1
                            border.color: win.colDivider

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 11
                                spacing: 8

                                Image {
                                    Layout.preferredWidth: 13
                                    Layout.preferredHeight: 13
                                    source: mail.iconUrl("image-off", mail.themeKey)
                                    sourceSize: Qt.size(26, 26)
                                    smooth: true
                                    mipmap: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: mail.tr("remote_blocked", mail.langKey) + " (" + ((mail.selectedMessage && mail.selectedMessage.blocked_remote_images) || 0) + ")"
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    color: win.colTextSecondary
                                }

                                Item {
                                    Layout.preferredWidth: showOnceTxt.implicitWidth + 14
                                    Layout.preferredHeight: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: showOnceMouse.containsMouse ? mail.goldTintHover : "transparent"
                                    }

                                    Text {
                                        id: showOnceTxt
                                        anchors.centerIn: parent
                                        text: mail.tr("show_once", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: win.colGold
                                    }

                                    MouseArea {
                                        id: showOnceMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mail.allowRemoteImagesOnce(mail.selectedMessageId)
                                    }
                                }
                            }
                        }

                        // PrivacyGuard AI Summary (Allowed) OR Hard-Block Banner (OTP/Bank)
                        Rectangle {
                            visible: mail.privacyVisible && !!(mail.privacyResult && mail.privacyResult.status)
                            readonly property bool isBlocked: (mail.privacyResult && mail.privacyResult.status === "blocked")

                            Layout.fillWidth: true
                            implicitHeight: pgInnerCol.implicitHeight + 24
                            radius: 8
                            color: isBlocked ? win.colDangerBg : mail.bgSurfaceAlt
                            border.width: 1
                            border.color: isBlocked ? win.colDangerBorder : win.colDivider

                            ColumnLayout {
                                id: pgInnerCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 8

                                // Drawer Header Row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Image {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        source: mail.iconUrl(
                                            (mail.privacyResult && mail.privacyResult.status === "blocked")
                                                ? "shield-alert-red"
                                                : "sparkle-gold",
                                            mail.themeKey
                                        )
                                        sourceSize: Qt.size(28, 28)
                                        smooth: true
                                        mipmap: true
                                    }

                                    Text {
                                        text: (mail.privacyResult && mail.privacyResult.status === "blocked")
                                              ? mail.tr("pg_blocked", mail.langKey)
                                              : mail.tr("pg_summary", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: (mail.privacyResult && mail.privacyResult.status === "blocked")
                                               ? win.colDangerText
                                               : win.colTextPrimary
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        visible: !(mail.privacyResult && mail.privacyResult.status === "blocked")
                                        Layout.preferredWidth: pgPillTxt.implicitWidth + 14
                                        Layout.preferredHeight: 20
                                        radius: 4
                                        color: mail.bgBadge
                                        border.width: 1
                                        border.color: win.colDivider

                                        Text {
                                            id: pgPillTxt
                                            anchors.centerIn: parent
                                            text: {
                                                var r = (mail.privacyResult && mail.privacyResult.redactions_applied) || 0
                                                return r > 0 ? (r + " " + mail.tr("pg_redacted_suffix", mail.langKey)) : mail.tr("pg_verified", mail.langKey)
                                            }
                                            font.family: mail.monoFont
                                            font.pixelSize: 10
                                            color: win.colTextSecondary
                                        }
                                    }

                                    Item {
                                        visible: !(mail.privacyResult && mail.privacyResult.status === "blocked")
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22

                                        Image {
                                            anchors.centerIn: parent
                                            width: 13
                                            height: 13
                                            source: mail.iconUrl(win.privacyCollapsed ? "chevron-down" : "chevron-up", mail.themeKey)
                                            sourceSize: Qt.size(26, 26)
                                            smooth: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.privacyCollapsed = !win.privacyCollapsed
                                        }
                                    }
                                }

                                // Blocked reason line
                                Text {
                                    visible: !!(mail.privacyResult && mail.privacyResult.status === "blocked")
                                    Layout.fillWidth: true
                                    text: (mail.privacyResult && mail.privacyResult.reason) || ""
                                    font.family: mail.monoFont
                                    font.pixelSize: 12
                                    color: mail.statusDangerBody
                                    wrapMode: Text.WordWrap
                                }

                                // Allowed local redacted bullets
                                ColumnLayout {
                                    visible: !(mail.privacyResult && mail.privacyResult.status === "blocked") && !win.privacyCollapsed
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Repeater {
                                        model: (mail.privacyResult && mail.privacyResult.bullets) || []
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: 4
                                                Layout.preferredHeight: 4
                                                Layout.alignment: Qt.AlignTop
                                                Layout.topMargin: 6
                                                radius: 2
                                                color: win.colGold
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: String(modelData)
                                                font.family: mail.uiFont
                                                font.pixelSize: 12
                                                lineHeight: 1.42
                                                color: win.colTextBody
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Generous-margin Message Body Viewer
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 8

                            Repeater {
                                model: (mail.selectedMessage && mail.selectedMessage.body_paragraphs) || []
                                delegate: Item {
                                    id: paraItem
                                    required property var modelData
                                    readonly property bool isBullet: modelData.kind === "bullet"

                                    Layout.fillWidth: true
                                    implicitHeight: isBullet ? bulletRow.implicitHeight : plainTxt.implicitHeight

                                    Text {
                                        id: plainTxt
                                        visible: !paraItem.isBullet
                                        width: parent.width
                                        text: paraItem.modelData.text || ""
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        lineHeight: 1.42
                                        color: win.colTextBody
                                        wrapMode: Text.WordWrap
                                    }

                                    RowLayout {
                                        id: bulletRow
                                        visible: paraItem.isBullet
                                        width: parent.width
                                        anchors.leftMargin: 4
                                        spacing: 9

                                        Rectangle {
                                            Layout.preferredWidth: 4
                                            Layout.preferredHeight: 4
                                            Layout.leftMargin: 6
                                            Layout.alignment: Qt.AlignTop
                                            Layout.topMargin: 7
                                            radius: 2
                                            color: mail.bulletDot
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            textFormat: Text.StyledText
                                            text: (paraItem.modelData.lead
                                                   ? ("<b><font color='" + mail.textPrimary + "'>" + win.escapeStyled(paraItem.modelData.lead) + "</font></b> ")
                                                   : "") + win.escapeStyled(paraItem.modelData.text || "")
                                            font.family: mail.uiFont
                                            font.pixelSize: 13
                                            lineHeight: 1.42
                                            color: win.colTextBody
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }

                        // Optional Attachment Chips
                        ColumnLayout {
                            visible: !!((mail.selectedMessage && mail.selectedMessage.attachments && mail.selectedMessage.attachments.length) > 0)
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                color: win.colSubDivider
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: (mail.selectedMessage && mail.selectedMessage.attachments) || []
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: chipRow.implicitWidth + 20
                                        height: 30
                                        radius: 6
                                        color: mail.bgSurfaceAlt
                                        border.width: 1
                                        border.color: win.colDivider

                                        Row {
                                            id: chipRow
                                            anchors.centerIn: parent
                                            spacing: 7

                                            Image {
                                                width: 13
                                                height: 13
                                                anchors.verticalCenter: parent.verticalCenter
                                                source: mail.iconUrl("paperclip", mail.themeKey)
                                                sourceSize: Qt.size(26, 26)
                                                smooth: true
                                                mipmap: true
                                            }

                                            Text {
                                                text: modelData.name || ""
                                                anchors.verticalCenter: parent.verticalCenter
                                                font.family: mail.uiFont
                                                font.pixelSize: 12
                                                color: win.colTextBody
                                            }

                                            Text {
                                                text: modelData.size || ""
                                                anchors.verticalCenter: parent.verticalCenter
                                                font.family: mail.monoFont
                                                font.pixelSize: 11
                                                color: win.colTextMuted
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

    // =========================================================================
    // MODAL 1 — ADD ACCOUNT (18+ PRESETS + LIVE EMAIL DOMAIN AUTO-INFERENCE)
    // =========================================================================
    Item {
        id: addAccountOverlay
        visible: win.showAddAccountModal
        anchors.fill: parent
        z: 50

        Rectangle {
            anchors.fill: parent
            color: mail.bgOverlay

            MouseArea {
                anchors.fill: parent
                onClicked: win.showAddAccountModal = false
            }
        }

        NukaSdfShadow {
            x: addAccountDialog.x - spread
            y: addAccountDialog.y - spread + 8
            targetWidth: addAccountDialog.width
            targetHeight: addAccountDialog.height
            radius: 12
            spread: 24
            shadowColor: mail.isDark ? "#040408" : "#12121A"
            shadowOpacity: mail.isDark ? 0.46 : 0.18
        }

        Item {
            id: addAccountDialog
            anchors.centerIn: parent
            width: 624
            height: 448

            // Crisp opaque two-pane card shell (strict Obsidian/Alabaster + Champagne Gold palette)
            Rectangle {
                id: addDialogShell
                anchors.fill: parent
                radius: 12
                color: mail.isDark ? "#14141C" : "#FCFBF8"

                MouseArea {
                    anchors.fill: parent
                    onClicked: {} // consume clicks inside dialog
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // ── LEFT PANE: WARM STONE PROVIDER RAIL (180px, crisp rounded outer left corners) ──
                    Rectangle {
                        Layout.preferredWidth: 180
                        Layout.fillHeight: true
                        radius: 12
                        color: mail.isDark ? "#0F0F15" : "#F3F1EC"

                        // Square only the inner right edge where left rail meets right workspace
                        Rectangle {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 12
                            color: parent.color
                        }

                        // Right vertical hairline separator
                        Rectangle {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 1
                            color: win.colDivider
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // Sidebar Title Header (56px)
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 56

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 18
                                    text: mail.tr("add_mail_account", mail.langKey)
                                    font.family: mail.uiFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    color: win.colTextPrimary
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: win.colDivider
                                }
                            }

                            // Provider Navigation List
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.leftMargin: 10
                                Layout.rightMargin: 10
                                Layout.topMargin: 12
                                Layout.bottomMargin: 12
                                spacing: 4

                                Repeater {
                                    model: [
                                        { id: "gmail",       label: "Gmail",                                  mono: "G",   icon: "" },
                                        { id: "outlook",     label: "Outlook",                                mono: "O",   icon: "" },
                                        { id: "qq",          label: mail.tr("provider_qq", mail.langKey),     mono: "Q",   icon: "" },
                                        { id: "netease-163", label: mail.tr("provider_163", mail.langKey),    mono: "163", icon: "" },
                                        { id: "icloud",      label: "iCloud",                                 mono: "",    icon: "cloud" }
                                    ]
                                    delegate: Item {
                                        id: pNavItem
                                        required property var modelData
                                        readonly property bool isSel: win.selectedPresetId === modelData.id
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 36

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 8
                                            color: pNavItem.isSel
                                                ? (mail.isDark ? "#1C1C26" : "#FFFFFF")
                                                : (pNavMa.containsMouse ? (mail.isDark ? "#16161F" : "#EAE7E0") : "transparent")
                                            border.width: pNavItem.isSel ? 1 : 0
                                            border.color: mail.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                                        }

                                        // Signature Champagne Gold left indicator bar
                                        Rectangle {
                                            visible: pNavItem.isSel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 3
                                            height: 18
                                            radius: 1.5
                                            color: win.colGold
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            // Monochrome rounded-square emblem badge
                                            Rectangle {
                                                Layout.preferredWidth: 22
                                                Layout.preferredHeight: 22
                                                radius: 6
                                                color: pNavItem.isSel
                                                    ? mail.goldTintBg
                                                    : (mail.isDark ? "#1D1D27" : "#E7E4DC")
                                                border.width: pNavItem.isSel ? 1 : 0
                                                border.color: mail.isDark ? Qt.rgba(0.83, 0.69, 0.22, 0.35) : Qt.rgba(0.70, 0.55, 0.11, 0.30)

                                                Text {
                                                    visible: pNavItem.modelData.mono.length > 0
                                                    anchors.centerIn: parent
                                                    text: pNavItem.modelData.mono
                                                    font.family: mail.uiFont
                                                    font.pixelSize: pNavItem.modelData.mono.length > 1 ? 8 : 11
                                                    font.weight: Font.Bold
                                                    color: pNavItem.isSel ? win.colGold : win.colTextSecondary
                                                }

                                                Image {
                                                    visible: pNavItem.modelData.icon.length > 0
                                                    anchors.centerIn: parent
                                                    width: 13
                                                    height: 13
                                                    source: mail.iconUrl(pNavItem.isSel ? (pNavItem.modelData.icon + "-gold") : pNavItem.modelData.icon, mail.themeKey)
                                                    sourceSize: Qt.size(26, 26)
                                                    smooth: true
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: pNavItem.modelData.label
                                                font.family: mail.uiFont
                                                font.pixelSize: 13
                                                font.weight: pNavItem.isSel ? Font.DemiBold : Font.Medium
                                                color: pNavItem.isSel ? win.colTextPrimary : win.colTextBody
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: pNavMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.selectPresetById(pNavItem.modelData.id)
                                        }
                                    }
                                }

                                // Subtle section separator before Custom IMAP/SMTP
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 6
                                    Layout.rightMargin: 6
                                    Layout.topMargin: 8
                                    Layout.bottomMargin: 8
                                    Layout.preferredHeight: 1
                                    color: win.colDivider
                                }

                                // Dedicated Custom Provider Row
                                Item {
                                    id: customNavItem
                                    readonly property bool isSel: win.addIsCustom
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 36

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: customNavItem.isSel
                                            ? (mail.isDark ? "#1C1C26" : "#FFFFFF")
                                            : (customNavMa.containsMouse ? (mail.isDark ? "#16161F" : "#EAE7E0") : "transparent")
                                        border.width: customNavItem.isSel ? 1 : 0
                                        border.color: mail.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                                    }

                                    Rectangle {
                                        visible: customNavItem.isSel
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: 18
                                        radius: 1.5
                                        color: win.colGold
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: 6
                                            color: customNavItem.isSel
                                                ? mail.goldTintBg
                                                : (mail.isDark ? "#1D1D27" : "#E7E4DC")
                                            border.width: customNavItem.isSel ? 1 : 0
                                            border.color: mail.isDark ? Qt.rgba(0.83, 0.69, 0.22, 0.35) : Qt.rgba(0.70, 0.55, 0.11, 0.30)

                                            Image {
                                                anchors.centerIn: parent
                                                width: 13
                                                height: 13
                                                source: mail.iconUrl(customNavItem.isSel ? "server-gold" : "server", mail.themeKey)
                                                sourceSize: Qt.size(26, 26)
                                                smooth: true
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: mail.tr("custom_tab", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 13
                                            font.weight: customNavItem.isSel ? Font.DemiBold : Font.Medium
                                            color: customNavItem.isSel ? win.colTextPrimary : win.colTextBody
                                        }
                                    }

                                    MouseArea {
                                        id: customNavMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.selectPresetById("generic-imap")
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }
                    }

                    // ── RIGHT PANE: CRISP ALABASTER WORKSPACE (444px) ──
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // Right Workspace Header (56px) — Emblem + Provider Title + Close
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 56

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 24
                                anchors.rightMargin: 16
                                spacing: 11

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 8
                                    color: mail.goldTintBg
                                    border.width: 1
                                    border.color: mail.isDark ? Qt.rgba(0.83, 0.69, 0.22, 0.36) : Qt.rgba(0.70, 0.55, 0.11, 0.28)

                                    Text {
                                        visible: win.providerMonogram(win.selectedPresetId).length > 0
                                        anchors.centerIn: parent
                                        text: win.providerMonogram(win.selectedPresetId)
                                        font.family: mail.uiFont
                                        font.pixelSize: win.providerMonogram(win.selectedPresetId).length > 1 ? 10 : 14
                                        font.weight: Font.Bold
                                        color: win.colGold
                                    }

                                    Image {
                                        visible: win.providerMonogram(win.selectedPresetId).length === 0
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        source: mail.iconUrl(win.selectedPresetId === "icloud" ? "cloud-gold" : "server-gold", mail.themeKey)
                                        sourceSize: Qt.size(32, 32)
                                        smooth: true
                                    }
                                }

                                Text {
                                    text: win.providerDisplayTitle(win.selectedPresetId, mail.langKey)
                                    font.family: mail.uiFont
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    color: win.colTextPrimary
                                }

                                Item { Layout.fillWidth: true }

                                Item {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 6
                                        color: closeAddMouse.containsMouse ? win.colSurfaceHover : "transparent"
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 13
                                        height: 13
                                        source: mail.iconUrl("close", mail.themeKey)
                                        sourceSize: Qt.size(26, 26)
                                        smooth: true
                                    }

                                    MouseArea {
                                        id: closeAddMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.showAddAccountModal = false
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: win.colDivider
                            }
                        }

                        // Right Form Content
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.topMargin: 18
                            Layout.bottomMargin: 14
                            spacing: 14

                            // 1. Sleek 2-Segment Mode Switcher (for Gmail / Outlook only)
                            Rectangle {
                                visible: !win.addIsCustom && win.addIsOAuth
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 8
                                color: mail.isDark ? "#1C1C25" : "#EFECE6"
                                border.width: 1
                                border.color: win.colDivider

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    spacing: 2

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6
                                            color: !win.addUseAppPassword
                                                ? (mail.isDark ? "#282836" : "#FFFFFF")
                                                : (segBrowserMa.containsMouse ? (mail.isDark ? "#21212D" : "#E7E4DC") : "transparent")
                                            border.width: !win.addUseAppPassword ? 1 : 0
                                            border.color: mail.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: mail.tr("tab_browser_signin", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 12
                                            font.weight: !win.addUseAppPassword ? Font.DemiBold : Font.Medium
                                            color: !win.addUseAppPassword ? win.colTextPrimary : win.colTextSecondary
                                        }

                                        MouseArea {
                                            id: segBrowserMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.addUseAppPassword = false
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 6
                                            color: win.addUseAppPassword
                                                ? (mail.isDark ? "#282836" : "#FFFFFF")
                                                : (segAppPwdMa.containsMouse ? (mail.isDark ? "#21212D" : "#E7E4DC") : "transparent")
                                            border.width: win.addUseAppPassword ? 1 : 0
                                            border.color: mail.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.08)
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: mail.tr("tab_app_password", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 12
                                            font.weight: win.addUseAppPassword ? Font.DemiBold : Font.Medium
                                            color: win.addUseAppPassword ? win.colTextPrimary : win.colTextSecondary
                                        }

                                        MouseArea {
                                            id: segAppPwdMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.addUseAppPassword = true
                                        }
                                    }
                                }
                            }

                            // 2. Email Address Field (with crisp inline envelope icon)
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: mail.tr("email_address", mail.langKey)
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: win.colTextSecondary
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: 8
                                    color: mail.bgInput
                                    border.width: addEmailInput.activeFocus ? 1.5 : 1
                                    border.color: addEmailInput.activeFocus ? win.colGold : win.colDivider

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 11
                                        anchors.rightMargin: 11
                                        spacing: 8

                                        Image {
                                            Layout.preferredWidth: 14
                                            Layout.preferredHeight: 14
                                            source: mail.iconUrl("mail", mail.themeKey)
                                            sourceSize: Qt.size(28, 28)
                                            smooth: true
                                            opacity: 0.72
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: addEmailInput.text.length === 0
                                                text: win.providerEmailPlaceholder(win.selectedPresetId)
                                                font.family: mail.uiFont
                                                font.pixelSize: 13
                                                color: win.colTextMuted
                                            }

                                            TextInput {
                                                id: addEmailInput
                                                anchors.fill: parent
                                                verticalAlignment: TextInput.AlignVCenter
                                                text: win.addEmail
                                                font.family: mail.uiFont
                                                font.pixelSize: 13
                                                color: win.colTextPrimary
                                                selectionColor: mail.selectionBg
                                                selectedTextColor: mail.selectionFg
                                                clip: true
                                                onTextEdited: win.updateEmailInference(text)
                                            }
                                        }
                                    }
                                }
                            }

                            // 3. Browser Sign-In Primary Gold CTA (OAuth Browser Mode)
                            Item {
                                visible: !win.addIsCustom && win.addIsOAuth && !win.addUseAppPassword
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                Layout.preferredHeight: 40

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 8
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: oauthBtnMa.containsMouse ? mail.goldHoverStart : mail.gold }
                                        GradientStop { position: 1.0; color: oauthBtnMa.containsMouse ? mail.goldHoverEnd : mail.goldEnd }
                                    }
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: mail.tr("oauth_signin_btn", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: mail.goldFg
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "↗"
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: mail.goldFg
                                    }
                                }

                                MouseArea {
                                    id: oauthBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        mail.startBrowserOAuth(win.selectedPresetId, win.addEmail)
                                        win.addUseAppPassword = true
                                    }
                                }
                            }

                            // 4. Password / App Password Field
                            ColumnLayout {
                                visible: win.addIsCustom || !win.addIsOAuth || win.addUseAppPassword
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true

                                    Text {
                                        text: win.addIsCustom
                                            ? mail.tr("password_label", mail.langKey)
                                            : mail.tr("app_password_label", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: win.colTextSecondary
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        visible: !win.addIsCustom && mail.providerHelpUrl(win.selectedPresetId).length > 0
                                        text: mail.tr("get_app_password", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: helpLinkMa.containsMouse ? win.colGoldBright : win.colGold

                                        MouseArea {
                                            id: helpLinkMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: mail.openProviderHelp(win.selectedPresetId)
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: 8
                                    color: mail.bgInput
                                    border.width: addPwdInput.activeFocus ? 1.5 : 1
                                    border.color: addPwdInput.activeFocus ? win.colGold : win.colDivider

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: addPwdInput.text.length === 0
                                                text: win.addIsCustom
                                                    ? mail.tr("custom_password_placeholder", mail.langKey)
                                                    : mail.tr("password_placeholder", mail.langKey)
                                                font.family: mail.uiFont
                                                font.pixelSize: 13
                                                color: win.colTextMuted
                                            }

                                            TextInput {
                                                id: addPwdInput
                                                anchors.fill: parent
                                                verticalAlignment: TextInput.AlignVCenter
                                                text: win.addPassword
                                                echoMode: win.addPasswordVisible ? TextInput.Normal : TextInput.Password
                                                font.family: mail.monoFont
                                                font.pixelSize: 13
                                                color: win.colTextPrimary
                                                selectionColor: mail.selectionBg
                                                selectedTextColor: mail.selectionFg
                                                clip: true
                                                onTextEdited: win.addPassword = text
                                            }
                                        }

                                        Item {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24

                                            Image {
                                                anchors.centerIn: parent
                                                width: 14
                                                height: 14
                                                source: mail.iconUrl(win.addPasswordVisible ? "eye-off" : "eye", mail.themeKey)
                                                sourceSize: Qt.size(28, 28)
                                                smooth: true
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.addPasswordVisible = !win.addPasswordVisible
                                            }
                                        }
                                    }
                                }
                            }

                            // 5. Tactile Inset Grouped Server Card (Custom IMAP/SMTP Tab)
                            Rectangle {
                                visible: win.addIsCustom
                                Layout.fillWidth: true
                                implicitHeight: customServerCol.implicitHeight + 22
                                radius: 10
                                color: mail.isDark ? "#191922" : "#F6F4EF"
                                border.width: 1
                                border.color: win.colDivider

                                ColumnLayout {
                                    id: customServerCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 11
                                    spacing: 10

                                    // IMAP Row
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: mail.tr("imap_host", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: win.colTextSecondary
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 34
                                                radius: 7
                                                color: mail.bgInput
                                                border.width: imapHostInput.activeFocus ? 1.5 : 1
                                                border.color: imapHostInput.activeFocus ? win.colGold : win.colDivider

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 10
                                                    visible: imapHostInput.text.length === 0
                                                    text: "imap.example.com"
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextMuted
                                                }

                                                TextInput {
                                                    id: imapHostInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: win.addImapHost
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextPrimary
                                                    clip: true
                                                    onTextEdited: win.addImapHost = text
                                                }
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 72
                                                Layout.preferredHeight: 34
                                                radius: 7
                                                color: mail.bgInput
                                                border.width: imapPortInput.activeFocus ? 1.5 : 1
                                                border.color: imapPortInput.activeFocus ? win.colGold : win.colDivider

                                                TextInput {
                                                    id: imapPortInput
                                                    anchors.fill: parent
                                                    horizontalAlignment: TextInput.AlignHCenter
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: String(win.addImapPort)
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextPrimary
                                                    onTextEdited: { var n = parseInt(text, 10); if (!isNaN(n)) win.addImapPort = n }
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 1
                                        color: win.colDivider
                                    }

                                    // SMTP Row
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: mail.tr("smtp_host", mail.langKey)
                                            font.family: mail.uiFont
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: win.colTextSecondary
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 34
                                                radius: 7
                                                color: mail.bgInput
                                                border.width: smtpHostInput.activeFocus ? 1.5 : 1
                                                border.color: smtpHostInput.activeFocus ? win.colGold : win.colDivider

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 10
                                                    visible: smtpHostInput.text.length === 0
                                                    text: "smtp.example.com"
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextMuted
                                                }

                                                TextInput {
                                                    id: smtpHostInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 10
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: win.addSmtpHost
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextPrimary
                                                    clip: true
                                                    onTextEdited: win.addSmtpHost = text
                                                }
                                            }

                                            Rectangle {
                                                Layout.preferredWidth: 72
                                                Layout.preferredHeight: 34
                                                radius: 7
                                                color: mail.bgInput
                                                border.width: smtpPortInput.activeFocus ? 1.5 : 1
                                                border.color: smtpPortInput.activeFocus ? win.colGold : win.colDivider

                                                TextInput {
                                                    id: smtpPortInput
                                                    anchors.fill: parent
                                                    horizontalAlignment: TextInput.AlignHCenter
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    text: String(win.addSmtpPort)
                                                    font.family: mail.monoFont
                                                    font.pixelSize: 12
                                                    color: win.colTextPrimary
                                                    onTextEdited: { var n = parseInt(text, 10); if (!isNaN(n)) win.addSmtpPort = n }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: win.addError.length > 0
                                text: win.addError
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                color: win.colDangerText
                            }

                            Item { Layout.fillHeight: true }
                        }

                        // Refined Bottom Action Footer (54px)
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 1
                                color: win.colDivider
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 24
                                anchors.rightMargin: 24
                                spacing: 10

                                Item { Layout.fillWidth: true }

                                Item {
                                    Layout.preferredWidth: Math.max(68, cancelAddTxt.implicitWidth + 24)
                                    Layout.preferredHeight: 34

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: cancelAddMouse.containsMouse ? win.colSurfaceHover : "transparent"
                                    }

                                    Text {
                                        id: cancelAddTxt
                                        anchors.centerIn: parent
                                        text: mail.tr("cancel", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: win.colTextSecondary
                                    }

                                    MouseArea {
                                        id: cancelAddMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.showAddAccountModal = false
                                    }
                                }

                                Item {
                                    visible: win.addIsCustom || !win.addIsOAuth || win.addUseAppPassword
                                    Layout.preferredWidth: Math.max(98, saveAcctTxt.implicitWidth + 28)
                                    Layout.preferredHeight: 34

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: saveAcctMouse.containsMouse ? mail.goldHoverStart : mail.gold }
                                            GradientStop { position: 1.0; color: saveAcctMouse.containsMouse ? mail.goldHoverEnd : mail.goldEnd }
                                        }
                                    }

                                    Text {
                                        id: saveAcctTxt
                                        anchors.centerIn: parent
                                        text: mail.tr("add_account", mail.langKey)
                                        font.family: mail.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: mail.goldFg
                                    }

                                    MouseArea {
                                        id: saveAcctMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var ok = mail.addAccount(
                                                win.addEmail,
                                                win.addDisplayName,
                                                win.selectedPresetId,
                                                win.addImapHost,
                                                win.addImapPort,
                                                win.addSmtpHost,
                                                win.addSmtpPort,
                                                win.addPassword
                                            )
                                            if (ok) {
                                                win.showAddAccountModal = false
                                            } else {
                                                win.addError = mail.tr("invalid_email", mail.langKey)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Crisp continuous 1px rounded outer border on top of both panes
                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: "transparent"
                    border.width: 1
                    border.color: mail.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
                }
            }
        }
    }

    // =========================================================================
    // MODAL 2 — COMPOSE DRAFT (CALLS `nuka-mail create-draft` · NEVER AUTO-SENDS)
    // =========================================================================
    Item {
        id: composeOverlay
        visible: win.showComposeModal
        anchors.fill: parent
        z: 60

        Rectangle {
            anchors.fill: parent
            color: mail.bgOverlay

            MouseArea {
                anchors.fill: parent
                onClicked: win.showComposeModal = false
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 640
            height: 468
            radius: 10
            color: mail.bgModal
            border.width: 1
            border.color: mail.borderModal

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Header
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 12
                        spacing: 9

                        Image {
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                            source: mail.iconUrl("draft-gold", mail.themeKey)
                            sourceSize: Qt.size(30, 30)
                            smooth: true
                        }

                        Text {
                            text: mail.tr("compose_title", mail.langKey)
                            font.family: mail.uiFont
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: win.colTextPrimary
                        }

                        Rectangle {
                            Layout.preferredWidth: draftSafeTxt.implicitWidth + 14
                            Layout.preferredHeight: 20
                            radius: 4
                            color: mail.bgBadge
                            border.width: 1
                            border.color: win.colDivider

                            Text {
                                id: draftSafeTxt
                                anchors.centerIn: parent
                                text: mail.tr("manual_send_badge", mail.langKey)
                                font.family: mail.monoFont
                                font.pixelSize: 10
                                color: win.colTextSecondary
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28

                            Image {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                source: mail.iconUrl("close", mail.themeKey)
                                sourceSize: Qt.size(28, 28)
                                smooth: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.showComposeModal = false
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: win.colDivider
                    }
                }

                // Body Fields
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 18
                    spacing: 10

                    // From account pill switcher
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 52
                            text: mail.tr("from_label", mail.langKey)
                            font.family: mail.uiFont
                            font.pixelSize: 12
                            color: win.colTextMuted
                        }

                        Row {
                            spacing: 6
                            Repeater {
                                model: mail.accounts
                                delegate: Item {
                                    id: fromChip
                                    required property var modelData
                                    readonly property bool isSel: win.composeFromAccount === modelData.id
                                    width: fromChipTxt.implicitWidth + 16
                                    height: 26

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 5
                                        color: fromChip.isSel ? mail.goldTintBg : win.colSurface
                                        border.width: 1
                                        border.color: fromChip.isSel ? win.colGold : win.colDivider
                                    }

                                    Text {
                                        id: fromChipTxt
                                        anchors.centerIn: parent
                                        text: fromChip.modelData.email
                                        font.family: mail.monoFont
                                        font.pixelSize: 11
                                        color: fromChip.isSel ? win.colGoldBright : win.colTextSecondary
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.composeFromAccount = fromChip.modelData.id
                                    }
                                }
                            }

                            Text {
                                visible: !(mail.accounts && mail.accounts.length > 0)
                                text: mail.tr("no_acct_drafts", mail.langKey)
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                color: win.colTextMuted
                            }
                        }
                    }

                    // To field
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 52
                            text: mail.tr("to_label", mail.langKey)
                            font.family: mail.uiFont
                            font.pixelSize: 12
                            color: win.colTextMuted
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 6
                            color: mail.bgInput
                            border.width: 1
                            border.color: composeToInput.activeFocus ? win.colGold : win.colDivider

                            TextInput {
                                id: composeToInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                text: win.composeTo
                                font.family: mail.monoFont
                                font.pixelSize: 12
                                color: win.colTextPrimary
                                selectionColor: mail.selectionBg
                                selectedTextColor: mail.selectionFg
                                clip: true
                                onTextEdited: win.composeTo = text
                            }
                        }
                    }

                    // Subject field
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 52
                            text: mail.tr("subject_label", mail.langKey)
                            font.family: mail.uiFont
                            font.pixelSize: 12
                            color: win.colTextMuted
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 6
                            color: mail.bgInput
                            border.width: 1
                            border.color: composeSubjInput.activeFocus ? win.colGold : win.colDivider

                            TextInput {
                                id: composeSubjInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                text: win.composeSubject
                                font.family: mail.uiFont
                                font.pixelSize: 13
                                color: win.colTextPrimary
                                selectionColor: mail.selectionBg
                                selectedTextColor: mail.selectionFg
                                clip: true
                                onTextEdited: win.composeSubject = text
                            }
                        }
                    }

                    // Message body editor
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 6
                        color: mail.bgInput
                        border.width: 1
                        border.color: composeBodyInput.activeFocus ? win.colGold : win.colDivider

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 10
                            clip: true
                            contentWidth: width
                            contentHeight: Math.max(height, composeBodyInput.implicitHeight)

                            TextEdit {
                                id: composeBodyInput
                                width: parent.width
                                height: Math.max(parent.height, implicitHeight)
                                text: win.composeBody
                                font.family: mail.uiFont
                                font.pixelSize: 13
                                color: win.colTextBody
                                wrapMode: TextEdit.Wrap
                                selectionColor: mail.selectionBg
                                selectedTextColor: mail.selectionFg
                                onTextChanged: win.composeBody = text
                            }
                        }
                    }
                }

                // Footer
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: win.colDivider
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        spacing: 10

                        Text {
                            visible: win.composeError.length > 0
                            Layout.fillWidth: true
                            text: win.composeError
                            font.family: mail.uiFont
                            font.pixelSize: 12
                            color: win.colDangerText
                            elide: Text.ElideRight
                        }

                        Item {
                            visible: win.composeError.length === 0
                            Layout.fillWidth: true
                        }

                        Item {
                            Layout.preferredWidth: Math.max(78, discardTxt.implicitWidth + 28)
                            Layout.preferredHeight: 32

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: discardMouse.containsMouse ? win.colSurfaceHover : win.colSurface
                                border.width: 1
                                border.color: win.colDivider
                            }

                            Text {
                                id: discardTxt
                                anchors.centerIn: parent
                                text: mail.tr("discard", mail.langKey)
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                color: win.colTextBody
                            }

                            MouseArea {
                                id: discardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.showComposeModal = false
                            }
                        }

                        // Explicit user-triggered SMTP Send button (never called by AI/MCP)
                        Item {
                            Layout.preferredWidth: Math.max(92, sendBtnRow.implicitWidth + 26)
                            Layout.preferredHeight: 32

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                color: sendNowMouse.containsMouse ? mail.goldTintHover : mail.goldTintBg
                                border.width: 1
                                border.color: sendNowMouse.containsMouse ? win.colGold : mail.goldTintBorder
                            }

                            Row {
                                id: sendBtnRow
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    width: 13
                                    height: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: mail.iconUrl("send-gold", mail.themeKey)
                                    sourceSize: Qt.size(26, 26)
                                    smooth: true
                                    mipmap: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mail.tr("send", mail.langKey)
                                    font.family: mail.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: win.colGoldBright
                                }
                            }

                            MouseArea {
                                id: sendNowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var trimmedTo = (win.composeTo || "").trim()
                                    if (trimmedTo.indexOf("@") === -1) {
                                        win.composeError = mail.tr("invalid_recipient", mail.langKey)
                                        return
                                    }
                                    win.composeError = ""
                                    var sent = mail.sendDraftMessage(
                                        win.composeTo,
                                        win.composeSubject,
                                        win.composeBody,
                                        win.composeFromAccount
                                    )
                                    win.showComposeModal = false
                                    mail.selectFolder(sent ? "sent" : "drafts")
                                }
                            }
                        }

                        // Safe default primary CTA: Save Draft
                        Item {
                            Layout.preferredWidth: Math.max(112, saveDraftTxt.implicitWidth + 28)
                            Layout.preferredHeight: 32

                            Rectangle {
                                anchors.fill: parent
                                radius: 6
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: saveDraftMouse.containsMouse ? mail.goldHoverStart : mail.gold }
                                    GradientStop { position: 1.0; color: saveDraftMouse.containsMouse ? mail.goldHoverEnd : mail.goldEnd }
                                }
                            }

                            Text {
                                id: saveDraftTxt
                                anchors.centerIn: parent
                                text: mail.tr("save_draft", mail.langKey)
                                font.family: mail.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: mail.goldFg
                            }

                            MouseArea {
                                id: saveDraftMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.composeError = ""
                                    mail.saveDraft(
                                        win.composeFromAccount,
                                        win.composeTo,
                                        win.composeSubject,
                                        win.composeBody
                                    )
                                    win.showComposeModal = false
                                    mail.selectFolder("drafts")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // FLOATING STATUS TOAST (VISIBLE ONLY WHEN mail.statusMessage IS NON-EMPTY)
    // =========================================================================
    Rectangle {
        id: statusToast
        visible: !!(mail.statusMessage && mail.statusMessage.length > 0)
        z: 80
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 20
        anchors.bottomMargin: 18
        width: Math.min(parent.width - 48, Math.max(220, toastRow.implicitWidth + 28))
        height: Math.max(36, toastText.implicitHeight + 18)
        radius: 8
        color: mail.toastBg
        border.width: 1
        border.color: mail.goldTintBorder

        RowLayout {
            id: toastRow
            anchors.fill: parent
            anchors.leftMargin: 13
            anchors.rightMargin: 10
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 6
                Layout.preferredHeight: 6
                radius: 3
                color: win.colGold
            }

            Text {
                id: toastText
                Layout.fillWidth: true
                text: mail.statusMessage || ""
                font.family: mail.uiFont
                font.pixelSize: 12
                color: win.colTextPrimary
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Item {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20

                Image {
                    anchors.centerIn: parent
                    width: 11
                    height: 11
                    source: mail.iconUrl("close", mail.themeKey)
                    sourceSize: Qt.size(22, 22)
                    smooth: true
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mail.clearStatusMessage()
                }
            }
        }
    }
}
