import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1280
    height: 800
    minimumWidth: 960
    minimumHeight: 640
    title: "NukaOS Installer"
    color: "#08080A"

    property int currentStep: 0
    readonly property var stepMeta: [
        { code: "01", title: "Welcome", subtitle: "Preflight & Network" },
        { code: "02", title: "Hardware", subtitle: "Dynamic Capability Plan" },
        { code: "03", title: "Storage", subtitle: "Btrfs Subvolumes & LUKS2" },
        { code: "04", title: "Identity", subtitle: "Account & Regional" },
        { code: "05", title: "Review", subtitle: "Verify Plan & Confirm" },
        { code: "06", title: "Install", subtitle: "10-Stage Execution" }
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
    property string locale: "en_US.UTF-8"
    property string mirrorCountry: "CN"
    property bool showWifiDrawer: false
    property string wifiSsid: ""
    property string wifiPassword: ""
    property bool showRawJson: false
    property bool showLogDrawer: true
    property string localError: ""

    function selectedDisk() {
        if (!installer.disks || installer.disks.length === 0) return null
        var idx = Math.max(0, Math.min(selectedDiskIndex, installer.disks.length - 1))
        return installer.disks[idx]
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
            locale: locale,
            mirrorCountry: mirrorCountry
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
            if (!installer.dryRun && diskConfirmInput.trim() !== d.basename) {
                localError = "Type '" + d.basename + "' in the confirmation box to unlock live disk wipe."
                return false
            }
            if (encryptEnabled && !installer.dryRun && luksPassphrase.length < 6) {
                localError = "LUKS2 passphrase must be at least 6 characters."
                return false
            }
        } else if (step === 3) {
            if (!hostname.trim() || !username.trim()) {
                localError = "Hostname and primary username are required."
                return false
            }
            if (!installer.dryRun && password.length < 4) {
                localError = "User password must be at least 4 characters."
                return false
            }
            if (password !== passwordConfirm) {
                localError = "Password and confirmation do not match."
                return false
            }
        }
        return true
    }

    // Obsidian -> Graphite -> Dark Silver full-bleed architectural background
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "#08080A" }
            GradientStop { position: 0.55; color: "#131318" }
            GradientStop { position: 1.0; color: "#23232C" }
        }

        // Subtle ambient Champagne Gold corner glow
        Rectangle {
            width: 520
            height: 520
            radius: 260
            x: -170
            y: -170
            color: Qt.rgba(0.831, 0.686, 0.216, 0.075)
        }

        // Subtle secondary silver sheen bottom-right
        Rectangle {
            width: 600
            height: 600
            radius: 300
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -220
            anchors.bottomMargin: -220
            color: Qt.rgba(0.93, 0.93, 0.95, 0.04)
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 28
        spacing: 24

        // ==================== LEFT ARCHITECTURAL SIDEBAR ====================
        Rectangle {
            Layout.preferredWidth: 276
            Layout.fillHeight: true
            radius: 18
            color: Qt.rgba(0.08, 0.08, 0.10, 0.88)
            border.width: 1
            border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 18

                // Brand header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    Image {
                        Layout.preferredWidth: 48
                        Layout.preferredHeight: 48
                        sourceSize: Qt.size(128, 128)
                        source: installer.logoUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    ColumnLayout {
                        spacing: 2
                        Text {
                            text: "NUKAOS"
                            color: "#F2F2F4"
                            font.family: "Inter"
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                            font.letterSpacing: 4.0
                        }
                        Text {
                            text: installer.dryRun ? "INSTALLER · DRY-RUN" : "SYSTEM INSTALLER"
                            color: "#D4AF37"
                            font.family: "Inter"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.letterSpacing: 2.0
                        }
                    }
                }

                // Brushed gold hairline divider
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#D4AF37" }
                        GradientStop { position: 0.65; color: Qt.rgba(0.831, 0.686, 0.216, 0.25) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // Vertical 6-step timeline
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: win.stepMeta.length
                        delegate: Rectangle {
                            required property int index
                            readonly property var item: win.stepMeta[index]
                            readonly property bool isActive: win.currentStep === index
                            readonly property bool isDone: win.currentStep > index || (index === 5 && installer.installDone && installer.installOk)

                            Layout.fillWidth: true
                            height: 54
                            radius: 12
                            color: isActive ? Qt.rgba(0.831, 0.686, 0.216, 0.13) : "transparent"
                            border.width: isActive ? 1 : 0
                            border.color: Qt.rgba(0.831, 0.686, 0.216, 0.45)

                            MouseArea {
                                anchors.fill: parent
                                enabled: !installer.installing && index < 5 && index <= win.currentStep
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: win.currentStep = index
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 12
                                spacing: 12

                                Rectangle {
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: isDone
                                        ? "#7FB88A"
                                        : (isActive ? "#D4AF37" : "#1C1C23")
                                    border.width: 1
                                    border.color: isDone
                                        ? "#7FB88A"
                                        : (isActive ? "#F7E5A8" : Qt.rgba(0.93, 0.93, 0.94, 0.14))

                                    Text {
                                        anchors.centerIn: parent
                                        text: isDone ? "✓" : item.code
                                        color: (isDone || isActive) ? "#08080A" : "#8E8E9C"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                }

                                ColumnLayout {
                                    spacing: 1
                                    Text {
                                        text: item.title
                                        color: isActive ? "#F7E5A8" : (isDone ? "#F2F2F4" : "#9A9AA6")
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.weight: isActive ? Font.DemiBold : Font.Medium
                                    }
                                    Text {
                                        text: item.subtitle
                                        color: "#6E6E7C"
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Bottom live telemetry & escape hatch
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(0.93, 0.93, 0.94, 0.08)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: installer.isUefi ? "#7FB88A" : "#D96B6B"
                        }
                        Text {
                            text: installer.isUefi ? "UEFI Firmware Ready" : "Legacy BIOS (Unsupported)"
                            color: "#B8B8C4"
                            font.pixelSize: 12
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: installer.networkOnline ? "#7FB88A" : "#E5B54F"
                        }
                        Text {
                            text: installer.networkOnline ? "Network Online" : "Offline (Click to Connect)"
                            color: "#B8B8C4"
                            font.pixelSize: 12
                            Layout.fillWidth: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: installer.isLinuxLive && !installer.installing
                        Text {
                            text: "Dry-Run Simulation"
                            color: "#9A9AA6"
                            font.pixelSize: 12
                            Layout.fillWidth: true
                        }
                        NukaSwitch {
                            checked: installer.dryRun
                            onToggled: installer.setDryRun(checked)
                        }
                    }

                    GhostButton {
                        Layout.fillWidth: true
                        implicitHeight: 36
                        text: "Open Rescue Shell (zsh)"
                        enabled: !installer.installing
                        onClicked: installer.exitToShell()
                    }
                }
            }
        }

        // ==================== RIGHT FLOATING GLASS STAGE ====================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 18
            border.width: 1
            border.color: Qt.rgba(0.93, 0.93, 0.94, 0.13)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.rgba(0.11, 0.11, 0.14, 0.94) }
                GradientStop { position: 1.0; color: Qt.rgba(0.08, 0.08, 0.10, 0.96) }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 32
                spacing: 20

                // Error alert banner
                Rectangle {
                    Layout.fillWidth: true
                    visible: win.localError.length > 0 || installer.validationError.length > 0
                    height: 44
                    radius: 10
                    color: Qt.rgba(0.85, 0.42, 0.42, 0.16)
                    border.width: 1
                    border.color: "#D96B6B"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 14
                        text: win.localError.length > 0 ? win.localError : installer.validationError
                        color: "#F6B4B4"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }

                // Active step pages
                StackLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: win.currentStep

                    // ---------- STEP 0: WELCOME & PREFLIGHT ----------
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 22

                            RowLayout {
                                spacing: 20
                                Image {
                                    Layout.preferredWidth: 78
                                    Layout.preferredHeight: 78
                                    sourceSize: Qt.size(192, 192)
                                    source: installer.logoUrl
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }
                                ColumnLayout {
                                    spacing: 6
                                    Text {
                                        text: "Welcome to NukaOS"
                                        color: "#F2F2F4"
                                        font.pixelSize: 30
                                        font.weight: Font.Light
                                        font.letterSpacing: 1.0
                                    }
                                    Text {
                                        text: "Obsidian · Alabaster · Champagne Gold — Arch Linux engineered for developers & AI agents."
                                        color: "#9A9AA6"
                                        font.pixelSize: 14
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 16
                                rowSpacing: 16

                                // Card 1: Firmware
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 104
                                    radius: 14
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        spacing: 6
                                        Text { text: "FIRMWARE & BOOT"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                        Text { text: installer.isUefi ? "UEFI 64-bit Active" : "Legacy BIOS Detected"; color: "#F2F2F4"; font.pixelSize: 16; font.weight: Font.Medium }
                                        Text { text: "Limine + 2 GiB ESP + Btrfs Snapper 3s rollback"; color: "#8E8E9C"; font.pixelSize: 12 }
                                    }
                                }

                                // Card 2: Network + Quick Wi-Fi
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 104
                                    radius: 14
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: installer.networkOnline ? Qt.rgba(0.498, 0.722, 0.541, 0.35) : Qt.rgba(0.898, 0.710, 0.310, 0.45)
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text { text: "NETWORK"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                            Text { text: installer.networkOnline ? "Connected" : "Offline"; color: installer.networkOnline ? "#7FB88A" : "#E5B54F"; font.pixelSize: 16; font.weight: Font.Medium }
                                            Text { text: "Official Arch + embedded /opt/nuka-repo"; color: "#8E8E9C"; font.pixelSize: 12 }
                                        }
                                        GhostButton {
                                            text: win.showWifiDrawer ? "Hide Wi-Fi" : "Wi-Fi"
                                            implicitWidth: 92
                                            implicitHeight: 36
                                            onClicked: {
                                                win.showWifiDrawer = !win.showWifiDrawer
                                                if (win.showWifiDrawer) installer.scanWifi()
                                            }
                                        }
                                    }
                                }

                                // Card 3: Storage
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 104
                                    radius: 14
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        spacing: 6
                                        Text { text: "STORAGE"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                        Text { text: installer.disks.length + " Eligible Disk(s) Ready"; color: "#F2F2F4"; font.pixelSize: 16; font.weight: Font.Medium }
                                        Text { text: "5 flat Btrfs subvolumes (@, @home, @snapshots, @pkg, @log)"; color: "#8E8E9C"; font.pixelSize: 12 }
                                    }
                                }

                                // Card 4: Hardware Auto-Synthesis
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 104
                                    radius: 14
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        spacing: 6
                                        Text { text: "HARDWARE SYNTHESIS"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                        Text {
                                            text: (installer.hardware.cpu_vendor || "x86_64").toUpperCase() + " · " + (installer.hardware.hypervisor && installer.hardware.hypervisor !== "none" ? installer.hardware.hypervisor : "bare-metal")
                                            color: "#F2F2F4"
                                            font.pixelSize: 16
                                            font.weight: Font.Medium
                                        }
                                        Text {
                                            text: "Early KMS: " + ((installer.hardwarePlan.mkinitcpio_modules || []).join(", ") || "auto")
                                            color: "#8E8E9C"
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }

                            // Inline Wi-Fi Quick Connect Drawer
                            Rectangle {
                                Layout.fillWidth: true
                                visible: win.showWifiDrawer
                                implicitHeight: wifiCol.implicitHeight + 32
                                radius: 14
                                color: "#111116"
                                border.width: 1
                                border.color: Qt.rgba(0.831, 0.686, 0.216, 0.35)

                                ColumnLayout {
                                    id: wifiCol
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 12

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Wi-Fi Quick Connect"; color: "#F7E5A8"; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                        Text { text: installer.wifiStatus; color: "#9A9AA6"; font.pixelSize: 12 }
                                        GhostButton { text: "Rescan"; implicitWidth: 82; implicitHeight: 32; onClicked: installer.scanWifi() }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Repeater {
                                            model: installer.wifiNetworks
                                            delegate: GhostButton {
                                                required property var modelData
                                                text: modelData.ssid + " (" + modelData.signal + "%)"
                                                implicitHeight: 32
                                                onClicked: win.wifiSsid = modelData.ssid
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10
                                        NukaInput {
                                            Layout.fillWidth: true
                                            placeholderText: "Wi-Fi SSID"
                                            text: win.wifiSsid
                                            onTextEdited: win.wifiSsid = text
                                        }
                                        NukaInput {
                                            Layout.fillWidth: true
                                            placeholderText: "Password"
                                            echoMode: TextInput.Password
                                            text: win.wifiPassword
                                            onTextEdited: win.wifiPassword = text
                                        }
                                        GoldButton {
                                            text: "Connect"
                                            implicitWidth: 110
                                            implicitHeight: 42
                                            onClicked: installer.connectWifi(win.wifiSsid, win.wifiPassword)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- STEP 1: HARDWARE SYNTHESIS ----------
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 18

                            Text { text: "Dynamic Hardware Capability Synthesis"; color: "#F2F2F4"; font.pixelSize: 24; font.weight: Font.Light }
                            Text {
                                text: "Resolved directly from live CPU vendor, sysfs DRM drivers, battery form factor, and virtualization — no hardcoded machine profiles."
                                color: "#9A9AA6"
                                font.pixelSize: 13
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: hwInfoCol.implicitHeight + 32
                                radius: 14
                                color: "#15151C"
                                border.width: 1
                                border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

                                ColumnLayout {
                                    id: hwInfoCol
                                    anchors.fill: parent
                                    anchors.margins: 18
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Host Platform"; color: "#8E8E9C"; font.pixelSize: 13; Layout.preferredWidth: 160 }
                                        Text { text: (installer.hardware.dmi_vendor || "") + " " + (installer.hardware.dmi_product || ""); color: "#F2F2F4"; font.pixelSize: 13; font.weight: Font.Medium }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Early KMS Modules"; color: "#8E8E9C"; font.pixelSize: 13; Layout.preferredWidth: 160 }
                                        Text {
                                            text: "MODULES=(" + ((installer.hardwarePlan.mkinitcpio_modules || []).join(" ")) + ")"
                                            color: "#F7E5A8"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Kernel Parameters"; color: "#8E8E9C"; font.pixelSize: 13; Layout.preferredWidth: 160 }
                                        Text {
                                            text: (installer.hardwarePlan.kernel_params || []).join(" ")
                                            color: "#D4D4DC"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Extra Services"; color: "#8E8E9C"; font.pixelSize: 13; Layout.preferredWidth: 160 }
                                        Text {
                                            text: (installer.hardwarePlan.systemd_services || []).length > 0
                                                ? installer.hardwarePlan.systemd_services.join(", ")
                                                : "Common base defaults (sddm, NetworkManager, bluetooth, power-profiles-daemon)"
                                            color: "#D4D4DC"
                                            font.pixelSize: 13
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Resolved Packages"; color: "#8E8E9C"; font.pixelSize: 13; Layout.preferredWidth: 160 }
                                        Text {
                                            text: (installer.hardwarePlan.packages || []).join(", ")
                                            color: "#9A9AA6"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                }
                            }

                            Text { text: "Optional Hardware Quirks (hardware/quirks.toml)"; color: "#D4AF37"; font.pixelSize: 12; font.letterSpacing: 1.5; font.weight: Font.DemiBold }

                            Repeater {
                                model: installer.quirks
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 66
                                    radius: 12
                                    color: "#15151C"
                                    border.width: 1
                                    border.color: win.enabledQuirks[modelData.id] ? "#D4AF37" : Qt.rgba(0.93, 0.93, 0.94, 0.08)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3
                                            Text { text: modelData.id; color: "#F2F2F4"; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: modelData.description; color: "#8E8E9C"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                        }
                                        NukaSwitch {
                                            checked: Boolean(win.enabledQuirks[modelData.id])
                                            onToggled: win.toggleQuirk(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- STEP 2: STORAGE & LUKS2 ----------
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 18

                            Text { text: "Storage, Btrfs Layout & Encryption"; color: "#F2F2F4"; font.pixelSize: 24; font.weight: Font.Light }

                            // Disk selector cards
                            Repeater {
                                model: installer.disks
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: win.selectedDiskIndex === index

                                    Layout.fillWidth: true
                                    height: 76
                                    radius: 14
                                    color: selected ? Qt.rgba(0.831, 0.686, 0.216, 0.12) : "#15151C"
                                    border.width: selected ? 1.5 : 1
                                    border.color: selected ? "#D4AF37" : Qt.rgba(0.93, 0.93, 0.94, 0.10)

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.selectedDiskIndex = index
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 18
                                        spacing: 16

                                        Rectangle {
                                            width: 18; height: 18; radius: 9
                                            color: selected ? "#D4AF37" : "transparent"
                                            border.width: 2
                                            border.color: selected ? "#F7E5A8" : "#6E6E7C"
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3
                                            Text {
                                                text: modelData.path + "  ·  " + modelData.model
                                                color: "#F2F2F4"
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                text: "Bus: " + modelData.transport.toUpperCase() + (modelData.is_live_media ? "  ·  LIVE ISO (DO NOT WIPE)" : "  ·  GPT + " + win.espSizeMib + " MiB ESP + Btrfs")
                                                color: modelData.is_live_media ? "#D96B6B" : "#8E8E9C"
                                                font.pixelSize: 12
                                            }
                                        }

                                        Text {
                                            text: modelData.size_gib
                                            color: selected ? "#F7E5A8" : "#C6C6D0"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 16
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }

                            // Btrfs 5 subvolumes pill strip
                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                Repeater {
                                    model: installer.subvolumes
                                    delegate: Rectangle {
                                        required property var modelData
                                        height: 30
                                        width: svLbl.implicitWidth + 22
                                        radius: 8
                                        color: "#171720"
                                        border.width: 1
                                        border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)
                                        Text {
                                            id: svLbl
                                            anchors.centerIn: parent
                                            text: modelData.subvol + " → " + modelData.mountpoint
                                            color: "#B8B8C4"
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                        }
                                    }
                                }
                            }

                            // Options row (ESP / ZRAM / LUKS2)
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: optCol.implicitHeight + 32
                                radius: 14
                                color: "#15151C"
                                border.width: 1
                                border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

                                ColumnLayout {
                                    id: optCol
                                    anchors.fill: parent
                                    anchors.margins: 18
                                    spacing: 14

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "EFI System Partition Size"; color: "#F2F2F4"; font.pixelSize: 13; Layout.fillWidth: true }
                                        GhostButton {
                                            text: "2 GiB (Default)"
                                            implicitHeight: 34
                                            onClicked: win.espSizeMib = 2048
                                            opacity: win.espSizeMib === 2048 ? 1.0 : 0.55
                                        }
                                        GhostButton {
                                            text: "4 GiB (Multi-Kernel)"
                                            implicitHeight: 34
                                            onClicked: win.espSizeMib = 4096
                                            opacity: win.espSizeMib === 4096 ? 1.0 : 0.55
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Enable ZRAM Compressed Swap (zstd, 50% RAM)"; color: "#F2F2F4"; font.pixelSize: 13; Layout.fillWidth: true }
                                        NukaSwitch { checked: win.zramEnabled; onToggled: win.zramEnabled = checked }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "Enable LUKS2 Full-Disk Encryption (argon2id)"; color: "#F2F2F4"; font.pixelSize: 13; Layout.fillWidth: true }
                                        NukaSwitch { checked: win.encryptEnabled; onToggled: win.encryptEnabled = checked }
                                    }

                                    NukaInput {
                                        Layout.fillWidth: true
                                        visible: win.encryptEnabled
                                        echoMode: TextInput.Password
                                        placeholderText: "Enter LUKS2 encryption passphrase (min 6 characters)"
                                        text: win.luksPassphrase
                                        onTextEdited: win.luksPassphrase = text
                                    }
                                }
                            }

                            // Destructive disk confirmation
                            Rectangle {
                                Layout.fillWidth: true
                                visible: !installer.dryRun
                                implicitHeight: 84
                                radius: 14
                                color: Qt.rgba(0.85, 0.42, 0.42, 0.08)
                                border.width: 1
                                border.color: (win.selectedDisk() && win.diskConfirmInput.trim() === win.selectedDisk().basename) ? "#7FB88A" : Qt.rgba(0.85, 0.42, 0.42, 0.45)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 16
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: "Destructive Disk Wipe Confirmation"; color: "#F6B4B4"; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text {
                                            text: "Type '" + (win.selectedDisk() ? win.selectedDisk().basename : "nvme0n1") + "' to confirm wiping all data on the target disk."
                                            color: "#B8B8C4"
                                            font.pixelSize: 12
                                        }
                                    }
                                    NukaInput {
                                        Layout.preferredWidth: 210
                                        placeholderText: win.selectedDisk() ? win.selectedDisk().basename : "nvme0n1"
                                        text: win.diskConfirmInput
                                        onTextEdited: win.diskConfirmInput = text
                                    }
                                }
                            }
                        }
                    }

                    // ---------- STEP 3: IDENTITY & REGIONAL ----------
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 18

                            Text { text: "System Identity & Regional Preferences"; color: "#F2F2F4"; font.pixelSize: 24; font.weight: Font.Light }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 18
                                rowSpacing: 16

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "HOSTNAME"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    NukaInput { Layout.fillWidth: true; text: win.hostname; onTextEdited: win.hostname = text }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "PRIMARY USERNAME (wheel + nuka-proxy)"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    NukaInput { Layout.fillWidth: true; text: win.username; onTextEdited: win.username = text }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "PASSWORD"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    NukaInput { Layout.fillWidth: true; echoMode: TextInput.Password; placeholderText: "Minimum 4 characters"; text: win.password; onTextEdited: win.password = text }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "CONFIRM PASSWORD"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    NukaInput {
                                        Layout.fillWidth: true
                                        echoMode: TextInput.Password
                                        placeholderText: "Re-enter password"
                                        text: win.passwordConfirm
                                        validState: win.passwordConfirm.length === 0 || win.password === win.passwordConfirm
                                        onTextEdited: win.passwordConfirm = text
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "TIMEZONE"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    NukaInput { Layout.fillWidth: true; text: win.timezone; onTextEdited: win.timezone = text }
                                    RowLayout {
                                        spacing: 8
                                        GhostButton { text: "Asia/Shanghai"; implicitHeight: 30; onClicked: win.timezone = "Asia/Shanghai" }
                                        GhostButton { text: "UTC"; implicitHeight: 30; onClicked: win.timezone = "UTC" }
                                        GhostButton { text: "Asia/Tokyo"; implicitHeight: 30; onClicked: win.timezone = "Asia/Tokyo" }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "LOCALE & MIRROR"; color: "#D4AF37"; font.pixelSize: 11; font.letterSpacing: 1.5; font.weight: Font.DemiBold }
                                    RowLayout {
                                        spacing: 8
                                        GhostButton { text: "en_US.UTF-8"; implicitHeight: 36; opacity: win.locale === "en_US.UTF-8" ? 1.0 : 0.55; onClicked: win.locale = "en_US.UTF-8" }
                                        GhostButton { text: "zh_CN.UTF-8"; implicitHeight: 36; opacity: win.locale === "zh_CN.UTF-8" ? 1.0 : 0.55; onClicked: win.locale = "zh_CN.UTF-8" }
                                    }
                                    RowLayout {
                                        spacing: 8
                                        GhostButton { text: "Mirror: CN"; implicitHeight: 32; opacity: win.mirrorCountry === "CN" ? 1.0 : 0.55; onClicked: win.mirrorCountry = "CN" }
                                        GhostButton { text: "Mirror: Auto"; implicitHeight: 32; opacity: win.mirrorCountry === "Auto" ? 1.0 : 0.55; onClicked: win.mirrorCountry = "Auto" }
                                    }
                                }
                            }
                        }
                    }

                    // ---------- STEP 4: REVIEW & CONFIRM ----------
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width
                            spacing: 18

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "Review Installation Plan"; color: "#F2F2F4"; font.pixelSize: 24; font.weight: Font.Light; Layout.fillWidth: true }
                                GhostButton {
                                    text: win.showRawJson ? "Hide Raw JSON" : "Inspect Plan JSON"
                                    implicitHeight: 34
                                    onClicked: win.showRawJson = !win.showRawJson
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: sumCol.implicitHeight + 36
                                radius: 14
                                color: "#15151C"
                                border.width: 1
                                border.color: Qt.rgba(0.831, 0.686, 0.216, 0.35)

                                ColumnLayout {
                                    id: sumCol
                                    anchors.fill: parent
                                    anchors.margins: 20
                                    spacing: 12

                                    Repeater {
                                        model: [
                                            { k: "Mode", v: installer.dryRun ? "DRY-RUN SIMULATION (Safe — No Disk Writes)" : "LIVE INSTALLATION (Wipe & Install)" },
                                            { k: "Target Disk", v: (win.selectedDisk() ? win.selectedDisk().path + " (" + win.selectedDisk().size_gib + ")" : "/dev/nvme0n1") },
                                            { k: "Storage Stack", v: win.espSizeMib + " MiB FAT32 ESP + Btrfs (@/@home/@snapshots/@pkg/@log) · " + (win.encryptEnabled ? "LUKS2 Encrypted" : "Unencrypted") },
                                            { k: "Boot & Rollback", v: "Limine (Obsidian-Gold) + Plymouth 48-frame + SDDM Qt6 QML + Snapper + snap-pac" },
                                            { k: "Hardware KMS", v: "MODULES=(" + (installer.hardwarePlan.mkinitcpio_modules || []).join(" ") + ") · " + (installer.hardwarePlan.packages || []).length + " resolved packages" },
                                            { k: "Identity", v: win.username + "@" + win.hostname + "  ·  " + win.timezone + "  ·  " + win.locale }
                                        ]
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Text { text: modelData.k; color: "#D4AF37"; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.preferredWidth: 160 }
                                            Text { text: modelData.v; color: "#F2F2F4"; font.pixelSize: 13; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                visible: win.showRawJson
                                height: 220
                                radius: 12
                                color: "#0B0B0F"
                                border.width: 1
                                border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

                                ScrollView {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    TextArea {
                                        readOnly: true
                                        color: "#B8B8C4"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 11
                                        text: win.showRawJson ? installer.buildPlanPreviewJson(win.collectForm()) : ""
                                        background: null
                                    }
                                }
                            }
                        }
                    }

                    // ---------- STEP 5: LIVE 10-STAGE EXECUTION ----------
                    ColumnLayout {
                        spacing: 18

                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    text: installer.installDone
                                        ? (installer.installOk ? "NukaOS Installed Successfully" : "Installation Interrupted")
                                        : "Installing NukaOS..."
                                    color: "#F2F2F4"
                                    font.pixelSize: 26
                                    font.weight: Font.Light
                                }
                                Text {
                                    text: installer.currentStageTitle
                                    color: installer.installDone && !installer.installOk ? "#D96B6B" : "#D4AF37"
                                    font.pixelSize: 14
                                }
                            }
                            Text {
                                text: installer.installPercent + "%"
                                color: "#F7E5A8"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 28
                                font.weight: Font.DemiBold
                            }
                        }

                        // Glowing Champagne Gold gradient progress bar
                        Rectangle {
                            Layout.fillWidth: true
                            height: 10
                            radius: 5
                            color: "#1B1B23"
                            border.width: 1
                            border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

                            Rectangle {
                                height: parent.height
                                width: Math.max(12, parent.width * (installer.installPercent / 100.0))
                                radius: 5
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#B88E1E" }
                                    GradientStop { position: 0.55; color: "#E8C967" }
                                    GradientStop { position: 1.0; color: "#F7E5A8" }
                                }
                                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "Execution Console Stream"; color: "#8E8E9C"; font.pixelSize: 12; Layout.fillWidth: true }
                            GhostButton {
                                text: win.showLogDrawer ? "Hide Log" : "Show Log"
                                implicitHeight: 30
                                implicitWidth: 94
                                onClicked: win.showLogDrawer = !win.showLogDrawer
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: win.showLogDrawer
                            radius: 12
                            color: "#09090C"
                            border.width: 1
                            border.color: Qt.rgba(0.93, 0.93, 0.94, 0.10)

                            ScrollView {
                                id: logScroll
                                anchors.fill: parent
                                anchors.margins: 12
                                TextArea {
                                    id: logArea
                                    readOnly: true
                                    wrapMode: TextArea.WrapAnywhere
                                    color: "#C6C6D0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    text: installer.installLogText
                                    background: null
                                    onTextChanged: cursorPosition = length
                                }
                            }
                        }
                    }
                }

                // ==================== BOTTOM NAVIGATION BAR ====================
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    GhostButton {
                        text: "← Back"
                        visible: win.currentStep > 0 && win.currentStep < 5
                        enabled: !installer.installing
                        onClicked: {
                            win.localError = ""
                            win.currentStep -= 1
                        }
                    }

                    Item { Layout.fillWidth: true }

                    GoldButton {
                        visible: win.currentStep < 4
                        text: win.currentStep === 0 ? "Begin Setup →" : "Continue →"
                        onClicked: {
                            if (win.canAdvanceFromStep(win.currentStep)) {
                                win.currentStep += 1
                            }
                        }
                    }

                    GoldButton {
                        visible: win.currentStep === 4
                        text: installer.dryRun ? "Run Dry-Run Simulation" : "Install NukaOS"
                        onClicked: {
                            if (installer.startInstallation(win.collectForm())) {
                                win.currentStep = 5
                            }
                        }
                    }

                    GhostButton {
                        visible: win.currentStep === 5 && installer.installDone
                        text: "Exit to Shell"
                        onClicked: installer.exitToShell()
                    }

                    GoldButton {
                        visible: win.currentStep === 5 && installer.installDone && installer.installOk
                        text: installer.dryRun ? "Finish Preview" : "Reboot into NukaOS"
                        onClicked: installer.rebootSystem()
                    }
                }
            }
        }
    }
}
