import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1280
    height: 800
    minimumWidth: 800
    minimumHeight: 600
    title: "NukaOS Installer"
    color: "#08080A"

    property int currentStep: 0
    readonly property var stepNames: [
        "Welcome",
        "Hardware",
        "Storage",
        "Identity",
        "Review",
        "Install"
    ]

    readonly property var timezoneOptions: [
        { label: "Asia/Shanghai", value: "Asia/Shanghai" },
        { label: "UTC", value: "UTC" },
        { label: "Asia/Tokyo", value: "Asia/Tokyo" },
        { label: "America/Los_Angeles", value: "America/Los_Angeles" },
        { label: "America/New_York", value: "America/New_York" },
        { label: "Europe/London", value: "Europe/London" }
    ]

    readonly property var localeOptions: [
        { label: "en_US.UTF-8", value: "en_US.UTF-8" },
        { label: "zh_CN.UTF-8", value: "zh_CN.UTF-8" }
    ]

    readonly property var mirrorOptions: [
        { label: "China (CN)", value: "CN" },
        { label: "United States (US)", value: "US" },
        { label: "Japan (JP)", value: "JP" },
        { label: "Germany (DE)", value: "DE" },
        { label: "Global", value: "GLOBAL" }
    ]

    readonly property var featureSlides: [
        {
            icon: "shield",
            title: "Bootable Btrfs Snapshots",
            body: "Limine and Snapper automatically protect every system update with an instant rollback entry at boot."
        },
        {
            icon: "cpu",
            title: "Dynamic Hardware Synthesis",
            body: "Zero static device profiles — NukaOS composes microcode, GPU drivers, and services live from your silicon."
        },
        {
            icon: "layers",
            title: "Obsidian & Champagne Gold",
            body: "Single-source design tokens compile synchronized dark and light themes across desktop, shell, and terminal."
        }
    ]

    // Installer form state
    property var enabledQuirks: ({})
    property int selectedDiskIndex: 0
    property int espSizeMib: 2048
    property bool zramEnabled: true
    property bool limineOverlayEnabled: true
    property bool encryptEnabled: false
    property string luksPassphrase: ""
    property string diskConfirmInput: ""
    property string hostname: "nukaos"
    property string username: "nuka"
    property string password: ""
    property string passwordConfirm: ""
    property string timezone: "Asia/Shanghai"
    property string systemLocale: "en_US.UTF-8"
    property string mirrorCountry: "CN"

    // Overlay & interactive states
    property bool showWifiModal: false
    property string networkTab: "wifi"
    property string wifiSsid: ""
    property bool wifiSelectedSecured: true
    property bool wifiSelectedInUse: false
    property bool showHiddenWifi: false
    property bool showProxyConfig: false
    property string wifiPassword: ""
    property string selectedWiredDevice: ""
    property string installProxy: ""
    property bool showJsonModal: false
    property string jsonPreviewCache: ""
    property bool showLogDrawer: false
    property int activeSlide: 0
    property string localError: ""

    function openNetworkModal() {
        installer.refreshNetworkDevices()
        if (installer.hasWifiAdapter) {
            win.networkTab = "wifi"
            installer.scanWifi()
        } else {
            win.networkTab = "wired"
        }
        if (installer.wiredAdapters && installer.wiredAdapters.length > 0 && win.selectedWiredDevice === "") {
            win.selectedWiredDevice = installer.wiredAdapters[0].device
        }
        win.showWifiModal = true
    }

    function selectedWiredAdapter() {
        if (!installer.wiredAdapters || installer.wiredAdapters.length === 0) return null
        for (var i = 0; i < installer.wiredAdapters.length; i++) {
            if (installer.wiredAdapters[i].device === win.selectedWiredDevice) {
                return installer.wiredAdapters[i]
            }
        }
        return installer.wiredAdapters[0]
    }

    Connections {
        target: installer
        function onWifiNetworksChanged() {
            if (installer.wifiNetworks && installer.wifiNetworks.length > 0) {
                var matched = null
                for (var i = 0; i < installer.wifiNetworks.length; i++) {
                    if (installer.wifiNetworks[i].ssid === win.wifiSsid) {
                        matched = installer.wifiNetworks[i]
                        break
                    }
                }
                if (!matched) {
                    matched = installer.wifiNetworks[0]
                    win.wifiSsid = matched.ssid
                }
                win.wifiSelectedSecured = matched.secured
                win.wifiSelectedInUse = matched.in_use
            }
        }
        function onWiredAdaptersChanged() {
            if (installer.wiredAdapters && installer.wiredAdapters.length > 0) {
                var found = false
                for (var i = 0; i < installer.wiredAdapters.length; i++) {
                    if (installer.wiredAdapters[i].device === win.selectedWiredDevice) {
                        found = true
                        break
                    }
                }
                if (!found) {
                    win.selectedWiredDevice = installer.wiredAdapters[0].device
                }
            }
        }
    }

    Timer {
        interval: 8000
        running: win.currentStep === 5 && installer.installing
        repeat: true
        onTriggered: win.activeSlide = (win.activeSlide + 1) % win.featureSlides.length
    }

    function selectedDisk() {
        if (!installer.disks || installer.disks.length === 0) return null
        var idx = Math.max(0, Math.min(selectedDiskIndex, installer.disks.length - 1))
        return installer.disks[idx]
    }

    function eligibleDiskSummary() {
        if (!installer.disks || installer.disks.length === 0) {
            return "No eligible storage device (>= 40 GiB) detected"
        }
        var d = selectedDisk()
        var count = installer.disks.length
        return count + (count === 1 ? " drive detected · " : " drives detected · ") + (d ? d.size_gib : "") + " available"
    }

    function collectForm() {
        return {
            diskIndex: selectedDiskIndex,
            espSizeMib: espSizeMib,
            zram: zramEnabled,
            limineOverlay: limineOverlayEnabled,
            encrypt: encryptEnabled,
            luksPassphrase: luksPassphrase,
            hostname: hostname,
            username: username,
            password: password,
            timezone: timezone,
            locale: systemLocale,
            mirrorCountry: mirrorCountry,
            installProxy: installProxy
        }
    }

    function toggleQuirk(id) {
        var next = Object.assign({}, enabledQuirks)
        next[id] = !next[id]
        enabledQuirks = next
        var active = []
        for (var k in next) {
            if (next[k]) active.push(k)
        }
        installer.updateQuirks(active.join(","))
    }

    function canAdvanceFromStep(step) {
        localError = ""
        if (step === 2) {
            var d = selectedDisk()
            if (!d) {
                localError = "No eligible block device (>= 40 GiB) detected."
                return false
            }
            if (d.is_live_media) {
                localError = "Selected device is the running Live ISO medium."
                return false
            }
            if (encryptEnabled && !installer.dryRun && luksPassphrase.length < 6) {
                localError = "LUKS2 passphrase must be at least 6 characters."
                return false
            }
        } else if (step === 3) {
            if (!hostname.trim() || !username.trim()) {
                localError = "Hostname and username are required."
                return false
            }
            if (!installer.dryRun && password.length < 4) {
                localError = "Password must be at least 4 characters."
                return false
            }
            if (password !== passwordConfirm) {
                localError = "Password and confirmation do not match."
                return false
            }
        } else if (step === 4) {
            var target = selectedDisk()
            if (!target) {
                localError = "No target drive selected."
                return false
            }
            if (!installer.dryRun && diskConfirmInput.trim() !== target.basename) {
                localError = "Type '" + target.basename + "' in the confirmation field to unlock live installation."
                return false
            }
        }
        return true
    }

    // ==================== LAYER 0: BESPOKE OBSIDIAN-GOLD WALLPAPER ====================
    Rectangle {
        anchors.fill: parent
        color: "#08080A"

        Image {
            anchors.fill: parent
            source: installer.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
        }

        // Subtle atmospheric vignette to frame the floating installer window calmly
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.03, 0.03, 0.04, 0.16)
        }
    }

    // ==================== LAYER 1: FEDORA-STYLE LIVE TOP PANEL ====================
    Rectangle {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 32
        color: Qt.rgba(0.043, 0.043, 0.055, 0.84)
        z: 10

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Qt.rgba(1, 1, 1, 0.06)
        }

        // Left: NukaOS Live pill
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: livePillText.implicitWidth + 18
            radius: 11
            color: Qt.rgba(1, 1, 1, 0.09)

            Text {
                id: livePillText
                anchors.centerIn: parent
                text: installer.dryRun ? "NukaOS Live · Preview" : "NukaOS Live"
                color: "#F2F2F4"
                font.family: installer.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        // Center: Live Clock
        Text {
            anchors.centerIn: parent
            text: installer.clockText
            color: "#F2F2F4"
            font.family: installer.uiFont
            font.pixelSize: 12
            font.weight: Font.Medium
        }

        // Right: Minimal line system icons (Wi-Fi, Volume, Power)
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: 26
                height: 22
                radius: 6
                color: wifiTopArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                NukaIcon {
                    anchors.centerIn: parent
                    iconName: installer.networkOnline ? "wifi" : "wifi-off"
                    size: 14
                }

                MouseArea {
                    id: wifiTopArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.openNetworkModal()
                }
            }

            Rectangle {
                width: 26
                height: 22
                radius: 6
                color: "transparent"

                NukaIcon {
                    anchors.centerIn: parent
                    iconName: "volume"
                    size: 14
                    opacity: 0.85
                }
            }

            Rectangle {
                id: powerTrigger
                width: 26
                height: 22
                radius: 6
                color: powerTopArea.containsMouse || powerPopup.opened ? Qt.rgba(1, 1, 1, 0.10) : "transparent"

                NukaIcon {
                    anchors.centerIn: parent
                    iconName: "power"
                    size: 14
                }

                MouseArea {
                    id: powerTopArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: powerPopup.opened ? powerPopup.close() : powerPopup.open()
                }

                Popup {
                    id: powerPopup
                    x: parent.width - width
                    y: parent.height + 8
                    width: 184
                    padding: 6

                    background: Rectangle {
                        radius: 12
                        color: "#1B1B22"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.12)
                    }

                    contentItem: ColumnLayout {
                        spacing: 2

                        Repeater {
                            model: [
                                { icon: "terminal", label: "Open Rescue Shell", action: "shell" },
                                { icon: "power", label: "Reboot System", action: "reboot" },
                                { icon: "close", label: "Power Off", action: "poweroff" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 34
                                radius: 8
                                color: pArea.containsMouse ? "#282833" : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    NukaIcon { iconName: modelData.icon; size: 15 }
                                    Text {
                                        text: modelData.label
                                        color: "#E8E8F0"
                                        font.family: installer.uiFont
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: pArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        powerPopup.close()
                                        if (modelData.action === "shell") installer.exitToShell()
                                        else if (modelData.action === "reboot") installer.rebootSystem()
                                        else installer.poweroffSystem()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== LAYER 2: CENTERED FLOATING INSTALLER WINDOW ====================
    Item {
        id: windowContainer
        width: Math.min(Math.max(760, Math.round(win.width * 0.78)), 1060)
        height: Math.min(Math.max(540, Math.round((win.height - topBar.height) * 0.84)), 676)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: topBar.height / 2

        // Pure software-safe soft ambient multi-layer drop shadow (works in VMware software rasterizer)
        Rectangle {
            anchors.fill: parent
            anchors.margins: -14
            anchors.topMargin: -6
            anchors.bottomMargin: -22
            radius: 32
            color: Qt.rgba(0, 0, 0, 0.22)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -7
            anchors.topMargin: -2
            anchors.bottomMargin: -12
            radius: 26
            color: Qt.rgba(0, 0, 0, 0.30)
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            anchors.bottomMargin: -4
            radius: 22
            color: Qt.rgba(0, 0, 0, 0.36)
        }

        // Main rounded window frame
        Rectangle {
            id: mainFrame
            anchors.fill: parent
            radius: 20
            color: "#17171D"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.11)
            clip: true

            // ---------- LEFT SLIM NAVIGATION SIDEBAR ----------
            Item {
                id: sidebar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 1
                width: 224

                // Software-safe left-rounded matte panel
                Rectangle {
                    anchors.fill: parent
                    radius: 19
                    color: "#111115"
                }
                Rectangle {
                    x: 20
                    y: 0
                    width: parent.width - 20
                    height: parent.height
                    color: "#111115"
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Brand header
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 82

                        RowLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 22
                            spacing: 12

                            Image {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                sourceSize: Qt.size(96, 96)
                                source: installer.logoUrl
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            ColumnLayout {
                                spacing: 1
                                Text {
                                    text: "NukaOS"
                                    color: "#F5F5F7"
                                    font.family: installer.uiFont
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: "Installer"
                                    color: "#8E8E9C"
                                    font.family: installer.uiFont
                                    font.pixelSize: 12
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }
                    }

                    // 6-step Fedora Anaconda WebUI quiet vertical stepper
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 18
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        spacing: 6

                        Repeater {
                            model: win.stepNames.length
                            delegate: Rectangle {
                                required property int index
                                readonly property bool isActive: win.currentStep === index
                                readonly property bool isDone: win.currentStep > index || (index === 5 && installer.installDone && installer.installOk)

                                Layout.fillWidth: true
                                height: 40
                                radius: 10
                                color: isActive ? "#202028" : (stepMouse.containsMouse && stepMouse.enabled ? Qt.rgba(1, 1, 1, 0.03) : "transparent")

                                MouseArea {
                                    id: stepMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !installer.installing && index < 5 && index <= win.currentStep
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        win.localError = ""
                                        win.currentStep = index
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    // Step dot / check indicator
                                    Item {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: isDone ? 16 : 12
                                            height: isDone ? 16 : 12
                                            radius: width / 2
                                            color: isDone ? "#46AE6B" : (isActive ? "#D4AF37" : "transparent")
                                            border.width: (!isDone && !isActive) ? 1.5 : 0
                                            border.color: "#555563"

                                            NukaIcon {
                                                visible: isDone
                                                anchors.centerIn: parent
                                                iconName: "check-white"
                                                size: 10
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: win.stepNames[index]
                                        color: isActive ? "#F5F5F7" : (isDone ? "#B6B6C2" : "#7C7C8B")
                                        font.family: installer.uiFont
                                        font.pixelSize: 13
                                        font.weight: isActive ? Font.DemiBold : Font.Normal
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // Quiet bottom connection / mode status
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }

                        RowLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 22
                            spacing: 9

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: installer.installing
                                    ? "#46AE6B"
                                    : (installer.networkOnline ? "#46AE6B" : "#D96B6B")
                            }

                            Text {
                                text: installer.installing
                                    ? (installer.dryRun ? "Installing · Dry-Run" : "Installing · Live")
                                    : installer.networkSummary
                                color: "#9C9CA8"
                                font.family: installer.uiFont
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            // ---------- RIGHT MAIN STAGE ----------
            Item {
                id: mainStage
                anchors.left: sidebar.right
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 1
                anchors.leftMargin: 0

                // Quiet top-right window close button (exits to shell cleanly)
                Rectangle {
                    id: closeBtn
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 16
                    anchors.rightMargin: 18
                    width: 28
                    height: 28
                    radius: 14
                    z: 5
                    color: closeMouse.containsMouse ? "#2B2B36" : "#22222B"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.06)
                    visible: !installer.installing

                    NukaIcon {
                        anchors.centerIn: parent
                        iconName: "close"
                        size: 13
                        opacity: 0.78
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: installer.exitToShell()
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Scrollable airy page body
                    Flickable {
                        id: stageFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: {
                            var activeItem = stageStack.children[win.currentStep]
                            return (activeItem ? activeItem.implicitHeight : stageStack.implicitHeight) + 52
                        }
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: 6
                        }

                        StackLayout {
                            id: stageStack
                            x: 38
                            y: 26
                            width: Math.max(300, stageFlick.width - 76)
                            currentIndex: win.currentStep

                            // ==================== STEP 01: WELCOME & PREFLIGHT ====================
                            ColumnLayout {
                                spacing: 18

                                ColumnLayout {
                                    spacing: 6
                                    Text {
                                        text: "Welcome to NukaOS"
                                        color: "#F5F5F7"
                                        font.family: installer.uiFont
                                        font.pixelSize: 26
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "Verify system readiness and network connectivity before installation."
                                        color: "#9A9AA8"
                                        font.family: installer.uiFont
                                        font.pixelSize: 13
                                    }
                                }

                                // Boxed-list #1: System Readiness (UEFI / Network / Storage)
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                    implicitHeight: preflightCol.implicitHeight

                                    ColumnLayout {
                                        id: preflightCol
                                        anchors.fill: parent
                                        spacing: 0

                                        // Row 1: UEFI Firmware
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 68

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 18
                                                anchors.rightMargin: 18
                                                spacing: 14

                                                NukaBadgeIcon { iconName: "cpu" }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "UEFI Firmware"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 14
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: installer.isUefi
                                                            ? "64-bit EFI active · Secure Boot disabled"
                                                            : "Legacy BIOS detected — UEFI required for Limine"
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.preferredHeight: 26
                                                    Layout.preferredWidth: uefiStatusTxt.implicitWidth + 24
                                                    radius: 13
                                                    color: installer.isUefi ? "#1C3325" : "#382124"
                                                    border.width: 1
                                                    border.color: installer.isUefi ? Qt.rgba(0.36, 0.78, 0.50, 0.30) : Qt.rgba(0.85, 0.42, 0.42, 0.35)

                                                    Text {
                                                        id: uefiStatusTxt
                                                        anchors.centerIn: parent
                                                        text: installer.isUefi ? "Ready" : "Required"
                                                        color: installer.isUefi ? "#6FD190" : "#E88484"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: Font.Medium
                                                    }
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 2: Network Connection
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 68

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 18
                                                anchors.rightMargin: 18
                                                spacing: 14

                                                NukaBadgeIcon { iconName: installer.networkOnline ? "wifi" : "wifi-off" }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    Text {
                                                        text: "Network Connection"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 14
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        text: installer.networkDetail
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }
                                                }

                                                GhostButton {
                                                    compact: true
                                                    text: "Configure Network"
                                                    onClicked: win.openNetworkModal()
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 3: Eligible Storage
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 68

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 18
                                                anchors.rightMargin: 18
                                                spacing: 14

                                                NukaBadgeIcon { iconName: "drive" }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "Eligible Storage"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 14
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: win.eligibleDiskSummary()
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.preferredHeight: 26
                                                    Layout.preferredWidth: diskBadgeTxt.implicitWidth + 24
                                                    radius: 13
                                                    color: (installer.disks && installer.disks.length > 0) ? "#2B2B36" : "#382124"
                                                    border.width: 1
                                                    border.color: Qt.rgba(1, 1, 1, 0.08)

                                                    Text {
                                                        id: diskBadgeTxt
                                                        anchors.centerIn: parent
                                                        text: (installer.disks && installer.disks.length > 0) ? "Detected" : "None"
                                                        color: (installer.disks && installer.disks.length > 0) ? "#DCDCE4" : "#E88484"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                        font.weight: Font.Medium
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Boxed-list #2: Simulation Mode (Dry-Run)
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: 68

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 18
                                        anchors.rightMargin: 18
                                        spacing: 14

                                        NukaBadgeIcon { iconName: "flask" }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text {
                                                text: "Simulation Mode (Dry-Run)"
                                                color: "#F2F2F4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                text: "Run full preflight and preview 10-stage plan without modifying disks"
                                                color: "#8E8E9C"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        NukaSwitch {
                                            checked: installer.dryRun
                                            enabled: installer.isLinuxLive
                                            onToggled: installer.setDryRun(checked)
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 02: HARDWARE & DRIVERS ====================
                            ColumnLayout {
                                spacing: 12

                                ColumnLayout {
                                    spacing: 4
                                    Text {
                                        text: "Hardware & Drivers"
                                        color: "#F5F5F7"
                                        font.family: installer.uiFont
                                        font.pixelSize: 26
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "Dynamically synthesized from live hardware probing — no static device profiles."
                                        color: "#9A9AA8"
                                        font.family: installer.uiFont
                                        font.pixelSize: 13
                                    }
                                }

                                // 3-column Hardware Summary Cards
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    spacing: 12

                                    Repeater {
                                        model: [
                                            { icon: "cpu", label: "PROCESSOR", head: installer.cpuHeadline, detail: installer.cpuDetail },
                                            { icon: "gpu", label: "GRAPHICS", head: installer.gpuHeadline, detail: installer.gpuDetail },
                                            { icon: "laptop", label: "CHASSIS", head: installer.chassisHeadline, detail: installer.chassisDetail }
                                        ]
                                        delegate: NukaBoxedGroup {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            implicitHeight: 110

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 14
                                                spacing: 3

                                                NukaIcon {
                                                    iconName: modelData.icon
                                                    size: 20
                                                    opacity: 0.85
                                                }

                                                Item { Layout.fillHeight: true }

                                                Text {
                                                    text: modelData.label
                                                    color: "#7E7E8C"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    font.letterSpacing: 0.8
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.head
                                                    color: "#F5F5F7"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.detail
                                                    color: "#8E8E9C"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }
                                }

                                // Synthesized Driver Stack Pills
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: driverStackCol.implicitHeight + 24

                                    ColumnLayout {
                                        id: driverStackCol
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 9

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "Synthesized Driver Stack"
                                                color: "#F2F2F4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: (installer.hardwarePlan.packages ? installer.hardwarePlan.packages.length : 0) + " packages"
                                                color: "#8E8E9C"
                                                font.family: installer.uiFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: installer.hardwarePlan.packages || []
                                                delegate: Rectangle {
                                                    required property string modelData
                                                    height: 23
                                                    width: pkgChipTxt.implicitWidth + 18
                                                    radius: 12
                                                    color: "#272732"
                                                    border.width: 1
                                                    border.color: Qt.rgba(1, 1, 1, 0.08)

                                                    Text {
                                                        id: pkgChipTxt
                                                        anchors.centerIn: parent
                                                        text: modelData
                                                        color: "#DCDCE4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Optional Hardware Quirks
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: quirksCol.implicitHeight

                                    ColumnLayout {
                                        id: quirksCol
                                        anchors.fill: parent
                                        spacing: 0

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: parent.left
                                                anchors.leftMargin: 16
                                                text: "Optional Hardware Quirks"
                                                color: "#F2F2F4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Repeater {
                                            model: installer.quirks
                                            delegate: ColumnLayout {
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                spacing: 0

                                                NukaRowDivider {}

                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 50

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 16
                                                        anchors.rightMargin: 16
                                                        spacing: 14

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 2
                                                            Text {
                                                                text: modelData.title || modelData.id
                                                                color: "#F2F2F4"
                                                                font.family: installer.uiFont
                                                                font.pixelSize: 13
                                                                font.weight: Font.Medium
                                                            }
                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: modelData.description || ""
                                                                color: "#8E8E9C"
                                                                font.family: installer.uiFont
                                                                font.pixelSize: 11
                                                                elide: Text.ElideRight
                                                            }
                                                        }

                                                        NukaSwitch {
                                                            checked: !!win.enabledQuirks[modelData.id]
                                                            onToggled: win.toggleQuirk(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 03: STORAGE & ENCRYPTION ====================
                            ColumnLayout {
                                spacing: 11

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Text {
                                            Layout.fillWidth: true
                                            text: "Storage & Encryption"
                                            color: "#F5F5F7"
                                            font.family: installer.uiFont
                                            font.pixelSize: 26
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Select your target drive and configure Btrfs snapshots and LUKS2 protection."
                                            color: "#9A9AA8"
                                            font.family: installer.uiFont
                                            font.pixelSize: 13
                                        }
                                    }

                                    GhostButton {
                                        compact: true
                                        Layout.alignment: Qt.AlignBottom
                                        text: "Rescan Drives"
                                        onClicked: installer.refreshPreflight()
                                    }
                                }

                                // Selectable Destination Disk Cards (gold ring when selected)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    spacing: 8

                                    Repeater {
                                        model: installer.disks
                                        delegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            readonly property bool isSelected: win.selectedDiskIndex === index

                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 56
                                            radius: 14
                                            color: "#202028"
                                            border.width: isSelected ? 1.5 : 1
                                            border.color: isSelected ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.08)

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    win.selectedDiskIndex = index
                                                    win.diskConfirmInput = ""
                                                }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 14

                                                NukaBadgeIcon { iconName: "drive"; badgeSize: 34; iconSize: 17 }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: (modelData.model || "Block Device") + " · " + modelData.path
                                                        color: "#F5F5F7"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.subtitle || (modelData.size_gib + " · Automatic GPT + Btrfs")
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.preferredWidth: 22
                                                    Layout.preferredHeight: 22
                                                    radius: 11
                                                    color: isSelected ? "#D4AF37" : "transparent"
                                                    border.width: isSelected ? 0 : 1.5
                                                    border.color: "#525260"

                                                    NukaIcon {
                                                        visible: isSelected
                                                        anchors.centerIn: parent
                                                        iconName: "check"
                                                        size: 13
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Monochrome + Gold Btrfs Subvolume Visualization Card
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: 82

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 13
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 9

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: "Btrfs Subvolume Layout"
                                                color: "#F2F2F4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: "2 GiB ESP + 5 Flat Subvolumes"
                                                color: "#8E8E9C"
                                                font.family: installer.uiFont
                                                font.pixelSize: 11
                                            }
                                        }

                                        // Harmonious monochrome-alabaster + gold segmented bar
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 10
                                            radius: 5
                                            color: "#2A2A35"
                                            clip: true

                                            RowLayout {
                                                anchors.fill: parent
                                                spacing: 2

                                                Rectangle { Layout.preferredWidth: 26; Layout.fillHeight: true; color: "#D4AF37"; radius: 4 }
                                                Rectangle { Layout.fillWidth: true; Layout.preferredWidth: 28; Layout.fillHeight: true; color: "#E2E2E8" }
                                                Rectangle { Layout.fillWidth: true; Layout.preferredWidth: 42; Layout.fillHeight: true; color: "#9A9AA8" }
                                                Rectangle { Layout.fillWidth: true; Layout.preferredWidth: 18; Layout.fillHeight: true; color: "#686876" }
                                                Rectangle { Layout.fillWidth: true; Layout.preferredWidth: 12; Layout.fillHeight: true; color: "#484856"; radius: 4 }
                                            }
                                        }

                                        // Clean dot legend
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 16

                                            Repeater {
                                                model: [
                                                    { color: "#D4AF37", label: "EFI 2G" },
                                                    { color: "#E2E2E8", label: "@root" },
                                                    { color: "#9A9AA8", label: "@home" },
                                                    { color: "#686876", label: "@snapshots" },
                                                    { color: "#484856", label: "@pkg / @log" }
                                                ]
                                                delegate: RowLayout {
                                                    required property var modelData
                                                    spacing: 6
                                                    Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: modelData.color }
                                                    Text {
                                                        text: modelData.label
                                                        color: "#A4A4B2"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                    }
                                                }
                                            }
                                            Item { Layout.fillWidth: true }
                                        }
                                    }
                                }

                                // Libadwaita 3-row Protection & Recovery card
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: storageOptsCol.implicitHeight

                                    ColumnLayout {
                                        id: storageOptsCol
                                        anchors.fill: parent
                                        spacing: 0

                                        // Row 1: LUKS2 Encryption
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 50

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 14

                                                NukaIcon { iconName: "lock"; size: 18; opacity: 0.85 }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "Encrypt Disk with LUKS2"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: "Argon2id full-disk encryption at boot"
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                    }
                                                }

                                                NukaSwitch {
                                                    checked: win.encryptEnabled
                                                    onToggled: win.encryptEnabled = checked
                                                }
                                            }
                                        }

                                        // Expandable inline LUKS2 Passphrase row when toggled ON
                                        Item {
                                            visible: win.encryptEnabled
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: win.encryptEnabled ? 54 : 0

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 48
                                                anchors.rightMargin: 16
                                                spacing: 12

                                                Text {
                                                    text: "Passphrase"
                                                    color: "#A8A8B6"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                }

                                                NukaInput {
                                                    Layout.fillWidth: true
                                                    passwordMode: true
                                                    placeholderText: "Enter LUKS2 disk unlock passphrase (min 6 chars)"
                                                    text: win.luksPassphrase
                                                    onTextChanged: win.luksPassphrase = text
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 2: Limine Bootable Snapshots
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 50

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 14

                                                NukaIcon { iconName: "layers"; size: 18; opacity: 0.85 }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "Limine Bootable Snapshots"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: "Expose Btrfs snapshots directly in Limine bootloader"
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                    }
                                                }

                                                NukaSwitch {
                                                    checked: win.limineOverlayEnabled
                                                    onToggled: win.limineOverlayEnabled = checked
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 3: ZRAM Compressed Swap
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 50

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 14

                                                NukaIcon { iconName: "memory"; size: 18; opacity: 0.85 }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "ZRAM Compressed Swap"
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: "Fast in-memory compressed swap device"
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                    }
                                                }

                                                NukaSwitch {
                                                    checked: win.zramEnabled
                                                    onToggled: win.zramEnabled = checked
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 04: IDENTITY & REGIONAL ====================
                            ColumnLayout {
                                spacing: 14

                                ColumnLayout {
                                    spacing: 6
                                    Text {
                                        text: "Identity & Regional"
                                        color: "#F5F5F7"
                                        font.family: installer.uiFont
                                        font.pixelSize: 26
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "Create your workstation account, hostname, and regional preferences."
                                        color: "#9A9AA8"
                                        font.family: installer.uiFont
                                        font.pixelSize: 13
                                    }
                                }

                                Text {
                                    Layout.topMargin: 4
                                    text: "Account & Device"
                                    color: "#E4E4EC"
                                    font.family: installer.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: 152

                                    GridLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        columns: 2
                                        columnSpacing: 16
                                        rowSpacing: 10

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            spacing: 5
                                            Text {
                                                text: "Hostname"
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                placeholderText: "nukaos"
                                                text: win.hostname
                                                onTextChanged: win.hostname = text
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            spacing: 5
                                            Text {
                                                text: "Username"
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                leadingIcon: "user"
                                                placeholderText: "nuka"
                                                text: win.username
                                                onTextChanged: win.username = text
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            spacing: 5
                                            Text {
                                                text: "Password"
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                passwordMode: true
                                                placeholderText: "Minimum 4 characters"
                                                text: win.password
                                                onTextChanged: win.password = text
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            spacing: 5
                                            Text {
                                                text: "Confirm Password"
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                passwordMode: true
                                                placeholderText: "Repeat password"
                                                text: win.passwordConfirm
                                                trailingIcon: (win.password.length >= 4 && win.password === win.passwordConfirm) ? "check-green" : ""
                                                onTextChanged: win.passwordConfirm = text
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.topMargin: 4
                                    text: "Region & Mirrors"
                                    color: "#E4E4EC"
                                    font.family: installer.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: regionCol.implicitHeight

                                    ColumnLayout {
                                        id: regionCol
                                        anchors.fill: parent
                                        spacing: 0

                                        // Row 1: Timezone
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 48

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 12

                                                NukaIcon { iconName: "globe"; size: 17; opacity: 0.85 }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "Timezone"
                                                    color: "#F2F2F4"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                }
                                                NukaSelect {
                                                    options: win.timezoneOptions
                                                    currentValue: win.timezone
                                                    onSelected: function(val) {
                                                        win.timezone = val
                                                        installer.applyTimezonePreview(val)
                                                    }
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 2: System Locale
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 48

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 12

                                                NukaIcon { iconName: "translate"; size: 17; opacity: 0.85 }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "System Locale"
                                                    color: "#F2F2F4"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                }
                                                NukaSelect {
                                                    options: win.localeOptions
                                                    currentValue: win.systemLocale
                                                    onSelected: function(val) { win.systemLocale = val }
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        // Row 3: Pacman Mirror Region
                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 48

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 12

                                                NukaIcon { iconName: "server"; size: 17; opacity: 0.85 }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "Pacman Mirror Region"
                                                    color: "#F2F2F4"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.Medium
                                                }
                                                NukaSelect {
                                                    options: win.mirrorOptions
                                                    currentValue: win.mirrorCountry
                                                    onSelected: function(val) { win.mirrorCountry = val }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 05: REVIEW & CONFIRM ====================
                            ColumnLayout {
                                spacing: 18

                                ColumnLayout {
                                    spacing: 6
                                    Text {
                                        text: "Review Installation Plan"
                                        color: "#F5F5F7"
                                        font.family: installer.uiFont
                                        font.pixelSize: 26
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "Confirm all configuration details before NukaOS writes to your drive."
                                        color: "#9A9AA8"
                                        font.family: installer.uiFont
                                        font.pixelSize: 13
                                    }
                                }

                                // 4-Row Summary Boxed-List
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    implicitHeight: reviewCol.implicitHeight

                                    ColumnLayout {
                                        id: reviewCol
                                        anchors.fill: parent
                                        spacing: 0

                                        Repeater {
                                            model: [
                                                {
                                                    icon: "drive",
                                                    label: "Target Drive",
                                                    value: (win.selectedDisk() ? (win.selectedDisk().path + " · " + win.selectedDisk().size_gib) : "None")
                                                        + " (GPT + Btrfs" + (win.encryptEnabled ? " + LUKS2)" : ")")
                                                },
                                                {
                                                    icon: "cpu",
                                                    label: "Hardware Plan",
                                                    value: installer.cpuHeadline + " · " + installer.gpuHeadline
                                                },
                                                {
                                                    icon: "user",
                                                    label: "Identity & Locale",
                                                    value: win.username + "@" + win.hostname + " · " + win.timezone + " · " + win.mirrorCountry + " Mirrors"
                                                },
                                                {
                                                    icon: "shield",
                                                    label: "Boot & Recovery",
                                                    value: "Limine EFI · linux + linux-lts" + (win.limineOverlayEnabled ? " · Snapper" : "")
                                                }
                                            ]
                                            delegate: ColumnLayout {
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                spacing: 0

                                                NukaRowDivider { visible: index > 0 }

                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 62

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 18
                                                        anchors.rightMargin: 18
                                                        spacing: 14

                                                        NukaIcon { iconName: modelData.icon; size: 18; opacity: 0.85 }

                                                        Text {
                                                            text: modelData.label
                                                            color: "#F2F2F4"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 14
                                                            font.weight: Font.DemiBold
                                                        }

                                                        Item { Layout.fillWidth: true }

                                                        Text {
                                                            Layout.maximumWidth: 420
                                                            text: modelData.value
                                                            color: "#B4B4C2"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 12
                                                            elide: Text.ElideRight
                                                            horizontalAlignment: Text.AlignRight
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Restrained Warm-Amber Caution Banner + Inline Confirmation + Inspect JSON
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: cautionCol.implicitHeight + 28
                                    radius: 14
                                    color: installer.dryRun ? "#1E222B" : "#261E14"
                                    border.width: 1
                                    border.color: installer.dryRun ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.831, 0.686, 0.216, 0.34)

                                    ColumnLayout {
                                        id: cautionCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 12

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 12

                                            NukaIcon {
                                                iconName: installer.dryRun ? "flask" : "warning"
                                                size: 19
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: installer.dryRun
                                                    ? "Simulation Mode (Dry-Run) is active. No partition tables or filesystems will be modified."
                                                    : ("All existing data on " + (win.selectedDisk() ? win.selectedDisk().path : "selected disk") + " will be permanently erased when installation begins.")
                                                color: installer.dryRun ? "#DCDCE4" : "#EBD29B"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }

                                            GhostButton {
                                                compact: true
                                                text: "Inspect JSON Plan"
                                                onClicked: {
                                                    win.jsonPreviewCache = installer.buildPlanPreviewJson(win.collectForm())
                                                    win.showJsonModal = true
                                                }
                                            }
                                        }

                                        // Explicit safety confirmation input in Live destructive mode
                                        RowLayout {
                                            visible: !installer.dryRun && win.selectedDisk() !== null
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 31
                                            spacing: 12

                                            Text {
                                                text: "Type '" + (win.selectedDisk() ? win.selectedDisk().basename : "") + "' to confirm erase:"
                                                color: "#D8BC7E"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }

                                            NukaInput {
                                                Layout.preferredWidth: 190
                                                implicitHeight: 34
                                                monospace: true
                                                placeholderText: win.selectedDisk() ? win.selectedDisk().basename : ""
                                                text: win.diskConfirmInput
                                                trailingIcon: (win.selectedDisk() && win.diskConfirmInput.trim() === win.selectedDisk().basename) ? "check-green" : ""
                                                onTextChanged: win.diskConfirmInput = text
                                            }

                                            Item { Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 06: INSTALLING NUKAOS ====================
                            Item {
                                implicitHeight: Math.max(410, stageFlick.height - 52)

                                ColumnLayout {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -4
                                    width: Math.min(parent.width - 16, 490)
                                    spacing: 16

                                    // Centered Obsidian Medallion + Brushed Gold Circular Progress Ring
                                    Item {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 112
                                        height: 112

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 102
                                            height: 102
                                            radius: 51
                                            color: "#1B1B22"
                                            border.width: 1
                                            border.color: Qt.rgba(0.831, 0.686, 0.216, 0.28)
                                        }

                                        Canvas {
                                            id: progressRing
                                            anchors.fill: parent
                                            property int pct: installer.installPercent
                                            onPctChanged: requestPaint()
                                            onPaint: {
                                                var ctx = getContext("2d")
                                                ctx.clearRect(0, 0, width, height)
                                                var cx = width / 2
                                                var cy = height / 2
                                                var r = 51

                                                // Subtle base halo
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                ctx.strokeStyle = "rgba(212, 175, 55, 0.22)"
                                                ctx.lineWidth = 2
                                                ctx.stroke()

                                                // Active metallic Champagne Gold arc
                                                var start = -Math.PI / 2
                                                var sweep = Math.max(0.06, pct / 100.0) * Math.PI * 2
                                                ctx.beginPath()
                                                ctx.arc(cx, cy, r, start, start + sweep)
                                                ctx.strokeStyle = installer.installDone && !installer.installOk ? "#D96B6B" : "#E5C55E"
                                                ctx.lineWidth = 2.5
                                                ctx.lineCap = "round"
                                                ctx.stroke()
                                            }
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 58
                                            height: 58
                                            sourceSize: Qt.size(128, 128)
                                            source: installer.logoUrl
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                        }
                                    }

                                    // Centered Title & Stage Caption
                                    ColumnLayout {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: installer.installDone
                                                ? (installer.installOk ? "NukaOS Installed" : "Installation Failed")
                                                : "Installing NukaOS"
                                            color: "#F5F5F7"
                                            font.family: installer.uiFont
                                            font.pixelSize: 25
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: installer.installDone
                                                ? installer.currentStageTitle
                                                : ("Stage " + installer.currentStageIndex + " of 10 · " + installer.currentStageTitle)
                                            color: "#9C9CA8"
                                            font.family: installer.uiFont
                                            font.pixelSize: 13
                                        }
                                    }

                                    // Sleek Brushed Champagne Gold Horizontal Progress Bar + Percentage
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        spacing: 14

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 8
                                            radius: 4
                                            color: "#272732"
                                            clip: true

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: parent.width * Math.max(0.02, Math.min(1.0, installer.installPercent / 100.0))
                                                radius: 4
                                                gradient: Gradient {
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0.0; color: "#B88E1E" }
                                                    GradientStop { position: 0.65; color: "#D4AF37" }
                                                    GradientStop { position: 1.0; color: "#F1D882" }
                                                }

                                                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                            }
                                        }

                                        Text {
                                            Layout.preferredWidth: 38
                                            horizontalAlignment: Text.AlignRight
                                            text: installer.installPercent + "%"
                                            color: "#F2F2F4"
                                            font.family: installer.uiFont
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    // Rotating Fedora-style Feature Highlight Card
                                    NukaBoxedGroup {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 8
                                        implicitHeight: 92

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 18
                                            anchors.rightMargin: 18
                                            spacing: 16

                                            NukaBadgeIcon {
                                                badgeSize: 42
                                                iconSize: 20
                                                iconName: win.featureSlides[win.activeSlide].icon
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text {
                                                    text: win.featureSlides[win.activeSlide].title
                                                    color: "#F5F5F7"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 14
                                                    font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.WordWrap
                                                    text: win.featureSlides[win.activeSlide].body
                                                    color: "#9A9AA8"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                    lineHeight: 1.35
                                                }
                                            }
                                        }
                                    }

                                    // 3 Minimalist Pagination Dots
                                    RowLayout {
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 8

                                        Repeater {
                                            model: win.featureSlides.length
                                            delegate: Rectangle {
                                                required property int index
                                                width: 7
                                                height: 7
                                                radius: 3.5
                                                color: win.activeSlide === index ? "#D4AF37" : "#444452"

                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.margins: -4
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: win.activeSlide = index
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Inline quiet error banner above footer if validation fails
                    Rectangle {
                        visible: (win.localError !== "" || installer.validationError !== "") && win.currentStep < 5
                        Layout.fillWidth: true
                        Layout.leftMargin: 42
                        Layout.rightMargin: 42
                        Layout.bottomMargin: 10
                        implicitHeight: errTxt.implicitHeight + 16
                        radius: 10
                        color: "#331D20"
                        border.width: 1
                        border.color: Qt.rgba(0.85, 0.42, 0.42, 0.40)

                        Text {
                            id: errTxt
                            anchors.fill: parent
                            anchors.margins: 8
                            anchors.leftMargin: 14
                            text: win.localError !== "" ? win.localError : installer.validationError
                            color: "#F2A0A0"
                            font.family: installer.uiFont
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                    }

                    // ---------- PERSISTENT STICKY FOOTER BAR ----------
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 38
                            anchors.rightMargin: 38
                            spacing: 12

                            // Left button: Open Terminal on Step 0, Back on Steps 1-4, Back on failed Step 5
                            GhostButton {
                                visible: win.currentStep === 0 || (win.currentStep > 0 && win.currentStep < 5) || (win.currentStep === 5 && installer.installDone && !installer.installOk)
                                text: win.currentStep === 0 ? "Open Terminal" : "Back"
                                onClicked: {
                                    win.localError = ""
                                    if (win.currentStep === 0) {
                                        installer.exitToShell()
                                    } else {
                                        win.currentStep = Math.max(0, win.currentStep - 1)
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Step 6: Collapsible Installation Log Pill with crisp SVG chevron
                            Rectangle {
                                visible: win.currentStep === 5
                                Layout.preferredHeight: 34
                                Layout.preferredWidth: logBtnRow.implicitWidth + 24
                                radius: 10
                                color: logToggleMouse.containsMouse ? "#2C2C36" : "#24242D"
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.09)

                                RowLayout {
                                    id: logBtnRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        text: win.showLogDrawer ? "Hide Installation Log" : "View Installation Log"
                                        color: "#E4E4EC"
                                        font.family: installer.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                    }
                                    NukaIcon {
                                        iconName: "chevron-down"
                                        size: 13
                                        rotation: win.showLogDrawer ? 180 : 0
                                    }
                                }

                                MouseArea {
                                    id: logToggleMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.showLogDrawer = !win.showLogDrawer
                                }
                            }

                            GoldButton {
                                visible: win.currentStep === 5 && installer.installDone && installer.installOk
                                text: installer.dryRun ? "Finish Simulation" : "Reboot into NukaOS"
                                onClicked: installer.rebootSystem()
                            }

                            // Steps 0-4: Primary Brushed Champagne Gold CTA
                            GoldButton {
                                visible: win.currentStep < 5
                                text: win.currentStep === 4
                                    ? (installer.dryRun ? "Run Simulation" : "Install NukaOS")
                                    : "Continue"
                                onClicked: {
                                    if (!win.canAdvanceFromStep(win.currentStep)) return
                                    if (win.currentStep === 4) {
                                        if (installer.startInstallation(win.collectForm())) {
                                            win.currentStep = 5
                                            win.showLogDrawer = false
                                        }
                                    } else {
                                        win.currentStep += 1
                                        stageFlick.contentY = 0
                                    }
                                }
                            }
                        }
                    }
                }

                // ---------- COLLAPSIBLE LIVE INSTALLATION LOG DRAWER (Step 6) ----------
                Rectangle {
                    visible: win.currentStep === 5 && win.showLogDrawer
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 28
                    anchors.rightMargin: 28
                    anchors.bottomMargin: 76
                    height: 230
                    radius: 14
                    color: "#111116"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.12)
                    z: 8

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "Live Installation Telemetry"
                                color: "#D4AF37"
                                font.family: installer.uiFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "Stage " + installer.currentStageIndex + "/10"
                                color: "#8E8E9C"
                                font.family: installer.monoFont
                                font.pixelSize: 11
                            }
                        }

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: logArea.implicitHeight
                            clip: true

                            TextEdit {
                                id: logArea
                                width: parent.width
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.WrapAnywhere
                                text: installer.installLogText || "Waiting for installer events..."
                                color: "#D2D2DC"
                                font.family: installer.monoFont
                                font.pixelSize: 12
                                onTextChanged: {
                                    if (parent.contentHeight > parent.height) {
                                        parent.contentY = parent.contentHeight - parent.height
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== MODAL 1: NETWORK CONNECTION (WI-FI SCAN + WIRED) ====================
    Rectangle {
        visible: win.showWifiModal
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.56)
        z: 30

        MouseArea {
            anchors.fill: parent
            onClicked: win.showWifiModal = false
        }

        // Software-safe drop shadow behind modal
        Rectangle {
            anchors.centerIn: networkModalCard
            anchors.verticalCenterOffset: 8
            width: networkModalCard.width + 18
            height: networkModalCard.height + 18
            radius: 26
            color: Qt.rgba(0, 0, 0, 0.36)
        }

        Rectangle {
            id: networkModalCard
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 508)
            implicitHeight: Math.min(parent.height - 56, networkModalCol.implicitHeight + 44)
            radius: 20
            color: "#1B1B22"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: networkModalCol
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // Header Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    NukaBadgeIcon {
                        iconName: win.networkTab === "wired" ? "ethernet" : "wifi"
                        badgeSize: 38
                        iconSize: 18
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: "Network Connection"
                            color: "#F5F5F7"
                            font.family: installer.uiFont
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: win.networkTab === "wired"
                                  ? (installer.networkBusy ? installer.wifiStatus : (installer.networkDetail || "Select an Ethernet adapter to connect via DHCP"))
                                  : (installer.wifiStatus || "Choose Wired Ethernet or scan nearby Wi-Fi networks")
                            color: "#8E8E9C"
                            font.family: installer.uiFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        Layout.alignment: Qt.AlignTop
                        radius: 14
                        color: closeNetArea.containsMouse ? "#32323E" : "#262630"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.08)

                        NukaIcon {
                            anchors.centerIn: parent
                            iconName: "close"
                            size: 13
                        }

                        MouseArea {
                            id: closeNetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.showWifiModal = false
                        }
                    }
                }

                // Segmented Mode Switcher: Wi-Fi | Wired
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 10
                    color: "#121218"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 4

                        // Tab 1: Wi-Fi
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            radius: 8
                            color: win.networkTab === "wifi" ? "#24242E" : (wifiTabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                            border.width: win.networkTab === "wifi" ? 1 : 0
                            border.color: "#D4AF37"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 7

                                NukaIcon {
                                    iconName: win.networkTab === "wifi" ? "wifi-gold" : "wifi"
                                    size: 15
                                    opacity: win.networkTab === "wifi" ? 1.0 : 0.72
                                }

                                Text {
                                    text: "Wi-Fi"
                                    color: win.networkTab === "wifi" ? "#D4AF37" : "#9A9AA8"
                                    font.family: installer.uiFont
                                    font.pixelSize: 13
                                    font.weight: win.networkTab === "wifi" ? Font.DemiBold : Font.Medium
                                }
                            }

                            MouseArea {
                                id: wifiTabArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.networkTab = "wifi"
                                    if (!installer.wifiNetworks || installer.wifiNetworks.length === 0) {
                                        installer.scanWifi()
                                    }
                                }
                            }
                        }

                        // Tab 2: Wired
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1
                            radius: 8
                            color: win.networkTab === "wired" ? "#24242E" : (wiredTabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                            border.width: win.networkTab === "wired" ? 1 : 0
                            border.color: "#D4AF37"

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 7

                                NukaIcon {
                                    iconName: win.networkTab === "wired" ? "ethernet-gold" : "ethernet"
                                    size: 15
                                    opacity: win.networkTab === "wired" ? 1.0 : 0.72
                                }

                                Text {
                                    text: "Wired"
                                    color: win.networkTab === "wired" ? "#D4AF37" : "#9A9AA8"
                                    font.family: installer.uiFont
                                    font.pixelSize: 13
                                    font.weight: win.networkTab === "wired" ? Font.DemiBold : Font.Medium
                                }
                            }

                            MouseArea {
                                id: wiredTabArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.networkTab = "wired"
                                    installer.refreshNetworkDevices()
                                }
                            }
                        }
                    }
                }

                // ==================== TAB A: WI-FI SCANNER ====================
                ColumnLayout {
                    visible: win.networkTab === "wifi"
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: "Available Networks"
                            color: "#EAEAF0"
                            font.family: installer.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        GhostButton {
                            compact: true
                            iconName: "refresh"
                            text: installer.wifiScanning ? "Scanning..." : "Scan Wi-Fi"
                            enabled: !installer.wifiScanning
                            onClicked: installer.scanWifi()
                        }
                    }

                    // Scanned Wi-Fi List Card (primary flow: scan & click)
                    NukaBoxedGroup {
                        Layout.fillWidth: true
                        implicitHeight: (installer.wifiNetworks && installer.wifiNetworks.length > 0)
                                        ? Math.min(180, wifiListCol.implicitHeight)
                                        : 112
                        clip: true

                        // Empty / no-adapter / scanning placeholder
                        ColumnLayout {
                            visible: !installer.wifiNetworks || installer.wifiNetworks.length === 0
                            anchors.centerIn: parent
                            width: parent.width - 32
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: installer.wifiScanning
                                      ? "Scanning nearby Wi-Fi networks..."
                                      : (installer.hasWifiAdapter
                                         ? "No Wi-Fi networks found yet"
                                         : "No Wi-Fi adapter detected on this machine")
                                color: "#B8B8C6"
                                font.family: installer.uiFont
                                font.pixelSize: 13
                                font.weight: Font.Medium
                            }

                            GhostButton {
                                visible: !installer.hasWifiAdapter
                                Layout.alignment: Qt.AlignHCenter
                                compact: true
                                text: "Switch to Wired"
                                onClicked: {
                                    win.networkTab = "wired"
                                    installer.refreshNetworkDevices()
                                }
                            }
                        }

                        Flickable {
                            visible: installer.wifiNetworks && installer.wifiNetworks.length > 0
                            anchors.fill: parent
                            contentWidth: width
                            contentHeight: wifiListCol.implicitHeight
                            clip: true

                            ColumnLayout {
                                id: wifiListCol
                                width: parent.width
                                spacing: 0

                                Repeater {
                                    model: installer.wifiNetworks
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 0

                                        NukaRowDivider { visible: index > 0 }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 44

                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.leftMargin: 3
                                                anchors.rightMargin: 3
                                                anchors.topMargin: index === 0 ? 3 : 1
                                                anchors.bottomMargin: 1
                                                radius: 9
                                                color: win.wifiSsid === modelData.ssid
                                                       ? Qt.rgba(0.831, 0.686, 0.216, 0.14)
                                                       : (wifiRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent")
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10

                                                NukaIcon {
                                                    iconName: "wifi"
                                                    size: 16
                                                    opacity: modelData.signal >= 70 ? 0.96 : (modelData.signal >= 45 ? 0.72 : 0.46)
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.ssid
                                                    color: "#F5F5F7"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: (win.wifiSsid === modelData.ssid || modelData.in_use) ? Font.DemiBold : Font.Normal
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: Boolean(modelData.in_use)
                                                    implicitHeight: 22
                                                    implicitWidth: wifiConnLbl.implicitWidth + 16
                                                    radius: 11
                                                    color: "#172C22"
                                                    border.width: 1
                                                    border.color: "#2E6A4C"

                                                    Text {
                                                        id: wifiConnLbl
                                                        anchors.centerIn: parent
                                                        text: "Connected"
                                                        color: "#4CC38A"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                NukaIcon {
                                                    visible: Boolean(modelData.secured)
                                                    iconName: "lock"
                                                    size: 13
                                                    opacity: 0.72
                                                }

                                                Text {
                                                    text: modelData.security + " · " + modelData.signal + "%"
                                                    color: "#8E8E9C"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 11
                                                }
                                            }

                                            MouseArea {
                                                id: wifiRowArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    win.wifiSsid = modelData.ssid
                                                    win.wifiSelectedSecured = Boolean(modelData.secured)
                                                    win.wifiSelectedInUse = Boolean(modelData.in_use)
                                                    win.showHiddenWifi = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Hidden SSID input — ONLY displayed when user explicitly requests it
                    NukaInput {
                        visible: win.showHiddenWifi
                        Layout.fillWidth: true
                        placeholderText: "Hidden Network SSID"
                        text: win.wifiSsid
                        onTextChanged: win.wifiSsid = text
                    }

                    // Inline passphrase input for selected encrypted network (or hidden network)
                    NukaInput {
                        visible: win.showHiddenWifi || (win.wifiSsid !== "" && win.wifiSelectedSecured)
                        Layout.fillWidth: true
                        passwordMode: true
                        placeholderText: win.wifiSsid !== ""
                                         ? ("Enter password for " + win.wifiSsid + "...")
                                         : "Wi-Fi Passphrase (leave empty if open)"
                        text: win.wifiPassword
                        onTextChanged: win.wifiPassword = text
                    }
                }

                // ==================== TAB B: WIRED ETHERNET ====================
                ColumnLayout {
                    visible: win.networkTab === "wired"
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: "Ethernet Adapters"
                            color: "#EAEAF0"
                            font.family: installer.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        GhostButton {
                            compact: true
                            iconName: "refresh"
                            text: "Refresh"
                            enabled: !installer.networkBusy
                            onClicked: installer.refreshNetworkDevices()
                        }
                    }

                    NukaBoxedGroup {
                        Layout.fillWidth: true
                        implicitHeight: (installer.wiredAdapters && installer.wiredAdapters.length > 0)
                                        ? Math.min(180, wiredListCol.implicitHeight)
                                        : 100
                        clip: true

                        Text {
                            visible: !installer.wiredAdapters || installer.wiredAdapters.length === 0
                            anchors.centerIn: parent
                            text: "No Ethernet adapter detected"
                            color: "#8E8E9C"
                            font.family: installer.uiFont
                            font.pixelSize: 13
                        }

                        Flickable {
                            visible: installer.wiredAdapters && installer.wiredAdapters.length > 0
                            anchors.fill: parent
                            contentWidth: width
                            contentHeight: wiredListCol.implicitHeight
                            clip: true

                            ColumnLayout {
                                id: wiredListCol
                                width: parent.width
                                spacing: 0

                                Repeater {
                                    model: installer.wiredAdapters
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        spacing: 0

                                        NukaRowDivider { visible: index > 0 }

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: 56

                                            Rectangle {
                                                anchors.fill: parent
                                                anchors.leftMargin: 3
                                                anchors.rightMargin: 3
                                                anchors.topMargin: index === 0 ? 3 : 1
                                                anchors.bottomMargin: 1
                                                radius: 9
                                                color: win.selectedWiredDevice === modelData.device
                                                       ? Qt.rgba(0.831, 0.686, 0.216, 0.14)
                                                       : (wiredRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent")
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 12

                                                NukaIcon {
                                                    iconName: "ethernet"
                                                    size: 18
                                                    opacity: modelData.available ? 0.92 : 0.45
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.device
                                                        color: "#F5F5F7"
                                                        font.family: installer.monoFont
                                                        font.pixelSize: 13
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.subtitle
                                                        color: "#8E8E9C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Rectangle {
                                                    implicitHeight: 22
                                                    implicitWidth: wiredBadgeLbl.implicitWidth + 16
                                                    radius: 11
                                                    color: modelData.connected
                                                           ? "#172C22"
                                                           : (modelData.available ? "#24242E" : "#1F1F26")
                                                    border.width: 1
                                                    border.color: modelData.connected
                                                                  ? "#2E6A4C"
                                                                  : Qt.rgba(1, 1, 1, 0.10)

                                                    Text {
                                                        id: wiredBadgeLbl
                                                        anchors.centerIn: parent
                                                        text: modelData.connected ? "Connected" : (modelData.available ? "Ready" : "Unplugged")
                                                        color: modelData.connected ? "#4CC38A" : (modelData.available ? "#D2D2DC" : "#7A7A88")
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.DemiBold
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: wiredRowArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.selectedWiredDevice = modelData.device
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Utility Row: Hidden Network link (Wi-Fi tab) + Proxy Settings toggle (Both tabs)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        visible: win.networkTab === "wifi"
                        text: win.showHiddenWifi ? "Hide Manual SSID" : "Join Hidden Network..."
                        color: hiddenHover.containsMouse ? "#D4AF37" : "#8E8E9C"
                        font.family: installer.uiFont
                        font.pixelSize: 12

                        MouseArea {
                            id: hiddenHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.showHiddenWifi = !win.showHiddenWifi
                                if (win.showHiddenWifi) {
                                    win.wifiSelectedSecured = true
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "Proxy Settings"
                        color: "#A4A4B4"
                        font.family: installer.uiFont
                        font.pixelSize: 12
                    }

                    NukaSwitch {
                        checked: win.showProxyConfig
                        onToggled: win.showProxyConfig = checked
                    }
                }

                // Optional Install Proxy input (shown when Proxy Settings toggle is enabled)
                NukaInput {
                    visible: win.showProxyConfig
                    Layout.fillWidth: true
                    monospace: true
                    placeholderText: "Install Proxy URL (e.g. http://192.168.1.2:7890)"
                    text: win.installProxy
                    onTextChanged: win.installProxy = text
                }

                // Footer Action Bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 10

                    // Optional Disconnect button when active adapter/network is connected
                    GhostButton {
                        visible: Boolean(
                            (win.networkTab === "wifi" && win.wifiSelectedInUse)
                            || (win.networkTab === "wired" && win.selectedWiredAdapter() && win.selectedWiredAdapter().connected)
                        )
                        text: "Disconnect"
                        enabled: !installer.networkBusy
                        onClicked: {
                            if (win.networkTab === "wifi") {
                                installer.disconnectWifi()
                            } else if (win.selectedWiredAdapter()) {
                                installer.disconnectWired(win.selectedWiredAdapter().device)
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GhostButton {
                        text: "Close"
                        onClicked: win.showWifiModal = false
                    }

                    GoldButton {
                        text: installer.networkBusy
                              ? "Connecting..."
                              : (win.networkTab === "wired"
                                 ? (win.selectedWiredAdapter() && win.selectedWiredAdapter().connected ? "Reconnect" : "Connect")
                                 : "Connect")
                        enabled: !installer.networkBusy && (
                            win.networkTab === "wifi"
                            ? (win.wifiSsid.trim() !== "")
                            : Boolean(win.selectedWiredAdapter() && win.selectedWiredAdapter().available)
                        )
                        onClicked: {
                            if (win.networkTab === "wifi") {
                                installer.connectWifi(win.wifiSsid, win.wifiPassword, win.showHiddenWifi)
                            } else if (win.selectedWiredAdapter()) {
                                installer.connectWired(win.selectedWiredAdapter().device)
                            }
                        }
                    }
                }
            }
        }
    }

    // ==================== MODAL 2: INSPECT JSON PLAN ====================
    Rectangle {
        visible: win.showJsonModal
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.56)
        z: 30

        MouseArea {
            anchors.fill: parent
            onClicked: win.showJsonModal = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 680)
            height: Math.min(parent.height - 80, 520)
            radius: 18
            color: "#1B1B22"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "InstallPlan JSON (Secrets Redacted)"
                        color: "#F5F5F7"
                        font.family: installer.uiFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    GhostButton {
                        compact: true
                        text: "Close"
                        onClicked: win.showJsonModal = false
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: "#111116"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 14
                        contentWidth: width
                        contentHeight: jsonTextArea.implicitHeight
                        clip: true

                        TextEdit {
                            id: jsonTextArea
                            width: parent.width
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            text: win.jsonPreviewCache
                            color: "#D8D8E4"
                            font.family: installer.monoFont
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
