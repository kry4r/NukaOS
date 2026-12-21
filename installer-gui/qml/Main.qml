import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    width: 1280
    height: 800
    minimumWidth: 800
    minimumHeight: 600
    title: "NukaOS Installer"
    color: "#08080A"

    property int currentStep: 0
    property string uiLang: "zh"

    function tr(enText, zhText) {
        return win.uiLang === "zh" ? zhText : enText
    }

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

    readonly property var installStagesList: [
        { num: 1, en: "Pre-flight & Clock", zh: "环境预检与校时" },
        { num: 2, en: "GPT Partitioning", zh: "GPT 磁盘分区" },
        { num: 3, en: "LUKS2 Encryption", zh: "LUKS2 全盘加密" },
        { num: 4, en: "Btrfs Subvolumes", zh: "Btrfs 子卷布局" },
        { num: 5, en: "System & Desktop", zh: "安装系统与桌面套件" },
        { num: 6, en: "Base Config & ZRAM", zh: "基础配置与 ZRAM" },
        { num: 7, en: "User & Dotfiles", zh: "用户账户与默认配置" },
        { num: 8, en: "Limine & Plymouth", zh: "Limine 引导与启动动画" },
        { num: 9, en: "Snapper & Services", zh: "系统快照与核心服务" },
        { num: 10, en: "Verify & Unmount", zh: "完整性校验与卸载" }
    ]

    readonly property var featureSlides: [
        {
            icon: "cpu",
            title_en: "AI-Native",
            title_zh: "AI 原生接入",
            tag_en: "MCP · Guardd",
            tag_zh: "MCP · 快照护栏"
        },
        {
            icon: "shield",
            title_en: "Auto-Routing",
            title_zh: "自动智能分流",
            tag_en: "Clash · Chains",
            tag_zh: "Clash · 链式代理"
        },
        {
            icon: "layers",
            title_en: "High-Perf OS",
            title_zh: "一体化高性能",
            tag_en: "Rust · Btrfs",
            tag_zh: "Rust · Hyprland"
        }
    ]

    // Installer form state
    property var enabledQuirks: ({})
    property var enabledOptimizations: ({})
    property bool optimizationsInitialized: false
    property int selectedDiskIndex: 0
    property string partitionMode: "wipe-and-install"
    property string customEfiPartition: ""
    property string customRootPartition: ""
    property string customHomePartition: ""
    property bool formatCustomEfi: false
    property bool showPartitionGuide: false
    property int espSizeMib: 2048
    property string kernelSelection: "all-recommended"
    property var extraMounts: []
    property string extraMountDeviceInput: ""
    property string extraMountPathInput: "/mnt/data"
    property string extraMountFsInput: "auto"

    // Compact 2K/1080p HiDPI workstation proportions (never bloated or zoomed-in)
    readonly property int stagePadX: win.width < 980 ? 20 : 28
    readonly property int sidebarWidth: win.width < 980 ? 172 : 192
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
            return tr("No eligible storage device (>= 40 GiB) detected", "未检测到可用磁盘（需 ≥ 40 GiB）")
        }
        var d = selectedDisk()
        var count = installer.disks.length
        if (win.uiLang === "zh") {
            return "已识别 " + count + " 块可用磁盘 · 可用容量 " + (d ? d.size_gib : "")
        }
        return count + (count === 1 ? " drive detected · " : " drives detected · ") + (d ? d.size_gib : "") + " available"
    }

    function isEraseConfirmed() {
        var trimmed = diskConfirmInput.trim()
        return trimmed.toLowerCase() === "confirm" || trimmed === "确认"
    }

    function collectForm() {
        return {
            diskIndex: selectedDiskIndex,
            partitionMode: partitionMode,
            customEfiPartition: customEfiPartition,
            customRootPartition: customRootPartition,
            customHomePartition: customHomePartition,
            formatCustomEfi: formatCustomEfi,
            espSizeMib: espSizeMib,
            zram: zramEnabled,
            limineOverlay: limineOverlayEnabled,
            kernelSelection: kernelSelection,
            extraMounts: extraMounts,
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

    function syncHardwareSelections() {
        var activeQuirks = []
        for (var qk in enabledQuirks) {
            if (enabledQuirks[qk]) activeQuirks.push(qk)
        }
        var activeOpts = []
        for (var ok in enabledOptimizations) {
            if (enabledOptimizations[ok]) activeOpts.push(ok)
        }
        installer.updateHardwareSelections(activeQuirks.join(","), activeOpts.join(","), true)
    }

    function initDefaultOptimizations() {
        var opts = installer.optimizations || []
        var next = {}
        for (var i = 0; i < opts.length; i++) {
            next[opts[i].id] = !!opts[i].recommended
        }
        enabledOptimizations = next
        optimizationsInitialized = true
    }

    function toggleOptimization(id) {
        var next = Object.assign({}, enabledOptimizations)
        next[id] = !next[id]
        enabledOptimizations = next
        syncHardwareSelections()
    }

    function setAllOptimizations(enableRecommendedOnly) {
        var opts = installer.optimizations || []
        var next = {}
        for (var i = 0; i < opts.length; i++) {
            next[opts[i].id] = enableRecommendedOnly ? !!opts[i].recommended : false
        }
        enabledOptimizations = next
        syncHardwareSelections()
    }

    function toggleQuirk(id) {
        var next = Object.assign({}, enabledQuirks)
        next[id] = !next[id]
        enabledQuirks = next
        syncHardwareSelections()
    }

    function canAdvanceFromStep(step) {
        localError = ""
        if (step === 2) {
            var d = selectedDisk()
            if (!d) {
                localError = tr("No eligible block device (>= 40 GiB) detected.", "未检测到可用磁盘（至少需要 40 GiB）。")
                return false
            }
            if (d.is_live_media) {
                localError = tr("Selected device is the running Live ISO medium.", "所选设备是当前运行中的 Live 安装介质，无法覆盖安装。")
                return false
            }
            if (encryptEnabled && !installer.dryRun && luksPassphrase.length < 6) {
                localError = tr("LUKS2 passphrase must be at least 6 characters.", "LUKS2 磁盘加密口令至少需要 6 位字符。")
                return false
            }
        } else if (step === 3) {
            if (!hostname.trim() || !username.trim()) {
                localError = tr("Hostname and username are required.", "请填写主机名与用户名。")
                return false
            }
            if (!installer.dryRun && password.length < 4) {
                localError = tr("Password must be at least 4 characters.", "登录密码至少需要 4 位字符。")
                return false
            }
            if (password !== passwordConfirm) {
                localError = tr("Password and confirmation do not match.", "两次输入的登录密码不一致。")
                return false
            }
        } else if (step === 4) {
            var target = selectedDisk()
            if (!target) {
                localError = tr("No target drive selected.", "尚未选择目标安装磁盘。")
                return false
            }
            if (!installer.dryRun && !isEraseConfirmed()) {
                localError = tr(
                    "Type 'confirm' (or '确认') in the confirmation field to unlock live installation.",
                    "请在确认框中输入“确认”或 confirm 以解锁真盘安装。"
                )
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

    // ==================== LAYER 1: COMPACT 28PX TOP PANEL ====================
    Rectangle {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 28
        color: Qt.rgba(0.043, 0.043, 0.055, 0.88)
        z: 10

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Qt.rgba(1, 1, 1, 0.06)
        }

        // Left: Crisp flat NukaOS emblem + title
        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            Image {
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
                sourceSize: Qt.size(32, 32)
                source: installer.flatLogoUrl
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                text: installer.dryRun ? "NukaOS Live · Preview" : "NukaOS"
                color: "#E8E8EE"
                font.family: installer.uiFont
                font.pixelSize: 11
                font.weight: Font.Medium
            }
        }

        // Center: Live Clock
        Text {
            anchors.centerIn: parent
            text: installer.clockText
            color: "#E8E8EE"
            font.family: installer.uiFont
            font.pixelSize: 11
            font.weight: Font.Medium
        }

        // Right: Language Switch (中文 / EN) + Minimal line system icons (Network, Volume, Power)
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            // Compact Obsidian-Gold Language Switcher (中文 / EN)
            Rectangle {
                implicitHeight: 20
                implicitWidth: langRow.implicitWidth + 12
                radius: 10
                color: langArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: Qt.rgba(0.831, 0.686, 0.216, 0.28)

                RowLayout {
                    id: langRow
                    anchors.centerIn: parent
                    spacing: 4

                    NukaIcon {
                        iconName: "translate"
                        size: 11
                        opacity: 0.9
                    }
                    Text {
                        text: win.uiLang === "zh" ? "中文 / EN" : "EN / 中文"
                        color: "#E8E8EE"
                        font.family: installer.uiFont
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: langArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.uiLang = (win.uiLang === "zh" ? "en" : "zh")
                }
            }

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
                                { icon: "terminal", label: win.tr("Open Rescue Shell", "打开救援终端"), action: "shell" },
                                { icon: "power", label: win.tr("Reboot System", "重启系统"), action: "reboot" },
                                { icon: "close", label: win.tr("Power Off", "关闭电源"), action: "poweroff" }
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

    // ==================== LAYER 2: COMPACT CENTERED WORKSTATION INSTALLER WINDOW ====================
    Item {
        id: windowContainer
        width: win.width < 900
               ? Math.max(760, win.width - 24)
               : Math.min(Math.round(win.width * 0.72), 1020)
        height: win.height < 640
                ? Math.max(520, win.height - topBar.height - 20)
                : Math.min(Math.round((win.height - topBar.height) * 0.84), 620)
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
                width: win.sidebarWidth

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
                        Layout.preferredHeight: 62

                        RowLayout {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            spacing: 10

                            Image {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                sourceSize: Qt.size(96, 96)
                                source: installer.logoUrl
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Text {
                                text: "NukaOS"
                                color: "#F5F5F7"
                                font.family: installer.uiFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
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
                        Layout.topMargin: 14
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        spacing: 4

                        Repeater {
                            model: win.stepNames.length
                            delegate: Rectangle {
                                required property int index
                                readonly property bool isActive: win.currentStep === index
                                readonly property bool isDone: win.currentStep > index || (index === 5 && installer.installDone && installer.installOk)

                                Layout.fillWidth: true
                                height: 35
                                radius: 9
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
                                    ? (installer.dryRun ? win.tr("Installing · Dry-Run", "正在模拟安装") : win.tr("Installing · Live", "正在实盘安装"))
                                    : (installer.networkOnline
                                       ? win.tr(installer.networkSummary, installer.activeNetworkMode === "wifi" ? "在线 · Wi-Fi" : "在线 · 有线网络")
                                       : win.tr("Offline", "未联网"))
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
                            x: win.stagePadX
                            y: 18
                            width: Math.max(300, stageFlick.width - win.stagePadX * 2)
                            currentIndex: win.currentStep

                            // ==================== STEP 01: WELCOME & PREFLIGHT ====================
                            ColumnLayout {
                                spacing: 14

                                Text {
                                    text: win.tr("Welcome to NukaOS", "欢迎安装 NukaOS")
                                    color: "#F5F5F7"
                                    font.family: installer.uiFont
                                    font.pixelSize: 21
                                    font.weight: Font.DemiBold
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
                                                        text: win.tr("UEFI Firmware", "UEFI 启动固件")
                                                        color: "#F2F2F4"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 14
                                                        font.weight: Font.DemiBold
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: installer.isUefi
                                                            ? win.tr("64-bit EFI active · Secure Boot disabled", "64 位 EFI 已就绪 · 兼容 Limine 引导")
                                                            : win.tr("Legacy BIOS detected — UEFI required for Limine", "检测到传统 BIOS —— NukaOS 需要 UEFI 引导模式")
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
                                                        text: installer.isUefi ? win.tr("Ready", "已就绪") : win.tr("Required", "需要 UEFI")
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
                                                        text: win.tr("Network Connection", "网络连接（有线 / Wi-Fi）")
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
                                                    text: win.tr("Configure Network", "配置网络")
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
                                                        text: win.tr("Eligible Storage", "可用目标磁盘")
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
                                                        text: (installer.disks && installer.disks.length > 0) ? win.tr("Detected", "已识别") : win.tr("None", "无磁盘")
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
                                                text: win.tr("Simulation Mode (Dry-Run)", "安全模拟模式（Dry-Run）")
                                                color: "#F2F2F4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 14
                                                font.weight: Font.DemiBold
                                            }
                                            Text {
                                                text: win.tr(
                                                    "Preview 10-stage plan without modifying disks",
                                                    "仅预演安装流程，不写入真实磁盘"
                                                )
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
                                spacing: 11

                                Text {
                                    text: win.tr("Hardware & Drivers", "硬件与驱动")
                                    color: "#F5F5F7"
                                    font.family: installer.uiFont
                                    font.pixelSize: 21
                                    font.weight: Font.DemiBold
                                }

                                // 3-column Hardware Summary Cards
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    spacing: 12

                                    Repeater {
                                        model: [
                                            { icon: "cpu", label: win.tr("PROCESSOR", "处理器"), head: installer.cpuHeadline, detail: installer.cpuDetail },
                                            { icon: "gpu", label: win.tr("GRAPHICS", "图形显示"), head: installer.gpuHeadline, detail: installer.gpuDetail },
                                            { icon: "laptop", label: win.tr("CHASSIS", "设备形态"), head: installer.chassisHeadline, detail: installer.chassisDetail }
                                        ]
                                        delegate: NukaBoxedGroup {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            implicitHeight: 92

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.margins: 14
                                                spacing: 3

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 6
                                                    NukaIcon {
                                                        iconName: modelData.icon
                                                        size: 20
                                                        opacity: 0.85
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Rectangle {
                                                        visible: modelData.icon === "gpu" && installer.gpuPciFallback
                                                        implicitHeight: 18
                                                        implicitWidth: pciBadgeTxt.implicitWidth + 10
                                                        radius: 9
                                                        color: Qt.rgba(0.851, 0.510, 0.271, 0.18)
                                                        border.width: 1
                                                        border.color: Qt.rgba(0.851, 0.510, 0.271, 0.48)
                                                        Text {
                                                            id: pciBadgeTxt
                                                            anchors.centerIn: parent
                                                            text: win.tr("PCI fallback", "PCI 兜底")
                                                            color: "#E8A66E"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 10
                                                            font.weight: Font.DemiBold
                                                        }
                                                    }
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

                                // Hardware-Specific Opt-In Optimizations (asks user whether to install detected CPU/GPU packs)
                                NukaBoxedGroup {
                                    visible: installer.optimizations && installer.optimizations.length > 0
                                    Layout.fillWidth: true
                                    implicitHeight: optPacksCol.implicitHeight

                                    Component.onCompleted: {
                                        if (!win.optimizationsInitialized && installer.optimizations && installer.optimizations.length > 0) {
                                            win.initDefaultOptimizations()
                                        }
                                    }

                                    Connections {
                                        target: installer
                                        function onPreflightChanged() {
                                            win.initDefaultOptimizations()
                                        }
                                    }

                                    ColumnLayout {
                                        id: optPacksCol
                                        anchors.fill: parent
                                        spacing: 0

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 38

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 8

                                                Text {
                                                    text: win.tr("Detected Hardware Optimizations — Install?", "检测到以下硬件专属优化，是否安装？")
                                                    color: "#F2F2F4"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }

                                                Rectangle {
                                                    visible: installer.cpuGenerationLabel && installer.cpuGenerationLabel.length > 0
                                                    Layout.preferredHeight: 20
                                                    Layout.preferredWidth: genBadgeTxt.implicitWidth + 14
                                                    radius: 10
                                                    color: "#252116"
                                                    border.width: 1
                                                    border.color: Qt.rgba(0.831, 0.686, 0.216, 0.40)

                                                    Text {
                                                        id: genBadgeTxt
                                                        anchors.centerIn: parent
                                                        text: installer.cpuGenerationLabel
                                                        color: "#E8C868"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Item { Layout.fillWidth: true }

                                                Text {
                                                    text: win.tr("Recommended", "恢复推荐")
                                                    color: recOptMa.containsMouse ? "#F3D98B" : "#D4AF37"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    MouseArea {
                                                        id: recOptMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: win.setAllOptimizations(true)
                                                    }
                                                }

                                                Text {
                                                    text: "·"
                                                    color: "#6C6C7B"
                                                    font.pixelSize: 11
                                                }

                                                Text {
                                                    text: win.tr("Skip All", "全部跳过")
                                                    color: skipOptMa.containsMouse ? "#F2F2F4" : "#9A9AA8"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    MouseArea {
                                                        id: skipOptMa
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: win.setAllOptimizations(false)
                                                    }
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: installer.optimizations
                                            delegate: ColumnLayout {
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                spacing: 0

                                                NukaRowDivider {}

                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 46

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 16
                                                        anchors.rightMargin: 16
                                                        spacing: 12

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 2

                                                            RowLayout {
                                                                Layout.fillWidth: true
                                                                spacing: 6

                                                                Text {
                                                                    text: win.uiLang === "zh" ? (modelData.title_zh || modelData.title_en) : (modelData.title_en || modelData.id)
                                                                    color: "#F2F2F4"
                                                                    font.family: installer.uiFont
                                                                    font.pixelSize: 13
                                                                    font.weight: Font.Medium
                                                                }

                                                                Rectangle {
                                                                    visible: !!modelData.recommended
                                                                    Layout.preferredHeight: 17
                                                                    Layout.preferredWidth: recTagTxt.implicitWidth + 10
                                                                    radius: 8.5
                                                                    color: Qt.rgba(0.831, 0.686, 0.216, 0.14)
                                                                    border.width: 1
                                                                    border.color: Qt.rgba(0.831, 0.686, 0.216, 0.35)

                                                                    Text {
                                                                        id: recTagTxt
                                                                        anchors.centerIn: parent
                                                                        text: win.tr("Recommended", "推荐")
                                                                        color: "#DFC36B"
                                                                        font.family: installer.uiFont
                                                                        font.pixelSize: 10
                                                                        font.weight: Font.DemiBold
                                                                    }
                                                                }
                                                            }

                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: win.uiLang === "zh" ? (modelData.summary_zh || modelData.summary_en) : (modelData.summary_en || "")
                                                                color: "#8E8E9C"
                                                                font.family: installer.uiFont
                                                                font.pixelSize: 11
                                                                elide: Text.ElideRight
                                                            }
                                                        }

                                                        NukaSwitch {
                                                            checked: !!win.enabledOptimizations[modelData.id]
                                                            onToggled: win.toggleOptimization(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Categorized Scrollable Driver Package List
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: 152
                                    clip: true

                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 0

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 36

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16

                                                Text {
                                                    text: win.tr("Resolved Driver & Firmware Packages", "动态装配软件包清单")
                                                    color: "#F2F2F4"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: (installer.packageEntries ? installer.packageEntries.length : 0) + win.tr(" packages", " 个软件包")
                                                    color: "#D4AF37"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }

                                        NukaRowDivider {}

                                        Flickable {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            contentWidth: width
                                            contentHeight: pkgListCol.implicitHeight
                                            clip: true
                                            boundsBehavior: Flickable.StopAtBounds

                                            ScrollBar.vertical: ScrollBar {
                                                policy: ScrollBar.AsNeeded
                                                width: 5
                                            }

                                            ColumnLayout {
                                                id: pkgListCol
                                                width: parent.width
                                                spacing: 0

                                                Repeater {
                                                    model: installer.packageEntries
                                                    delegate: ColumnLayout {
                                                        required property var modelData
                                                        required property int index
                                                        Layout.fillWidth: true
                                                        spacing: 0

                                                        NukaRowDivider { visible: index > 0 }

                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.preferredHeight: 34

                                                            RowLayout {
                                                                anchors.fill: parent
                                                                anchors.leftMargin: 16
                                                                anchors.rightMargin: 16
                                                                spacing: 10

                                                                Text {
                                                                    Layout.preferredWidth: 168
                                                                    text: modelData.name
                                                                    color: "#F2F2F4"
                                                                    font.family: installer.monoFont
                                                                    font.pixelSize: 12
                                                                    font.weight: Font.Medium
                                                                    elide: Text.ElideRight
                                                                }

                                                                Rectangle {
                                                                    Layout.preferredHeight: 20
                                                                    Layout.preferredWidth: pkgCatTxt.implicitWidth + 14
                                                                    radius: 10
                                                                    color: "#252530"
                                                                    border.width: 1
                                                                    border.color: Qt.rgba(0.831, 0.686, 0.216, 0.24)

                                                                    Text {
                                                                        id: pkgCatTxt
                                                                        anchors.centerIn: parent
                                                                        text: win.uiLang === "zh" ? modelData.category_zh : modelData.category_en
                                                                        color: "#DFC36B"
                                                                        font.family: installer.uiFont
                                                                        font.pixelSize: 10
                                                                        font.weight: Font.Medium
                                                                    }
                                                                }

                                                                Text {
                                                                    Layout.fillWidth: true
                                                                    text: win.uiLang === "zh" ? modelData.desc_zh : modelData.desc_en
                                                                    color: "#9292A2"
                                                                    font.family: installer.uiFont
                                                                    font.pixelSize: 11
                                                                    elide: Text.ElideRight
                                                                    horizontalAlignment: Text.AlignRight
                                                                }
                                                            }
                                                        }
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
                                                text: win.tr("Optional Hardware Quirks", "可选特定硬件补丁（Quirks）")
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
                                                    Layout.preferredHeight: 44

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

                            // ==================== STEP 03: STORAGE (FEDORA 42 ANACONDA WEBUI) ====================
                            ColumnLayout {
                                spacing: 9

                                // Clean compact header (zero gray subtitle clutter)
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.rightMargin: 38
                                    spacing: 12

                                    Text {
                                        Layout.fillWidth: true
                                        text: win.tr("Storage", "磁盘与分区")
                                        color: "#F5F5F7"
                                        font.family: installer.uiFont
                                        font.pixelSize: 21
                                        font.weight: Font.DemiBold
                                    }

                                    GhostButton {
                                        compact: true
                                        iconName: "refresh"
                                        text: win.tr("Rescan", "重新扫描")
                                        onClicked: installer.refreshPreflight()
                                    }
                                }

                                // 1. Target Disks — Fedora 42 2-column compact visual disk tiles
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: win.tr("Target Disks", "目标磁盘")
                                        color: "#B4B4C2"
                                        font.family: installer.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: installer.disks && installer.disks.length > 1 ? 2 : 1
                                        columnSpacing: 10
                                        rowSpacing: 8

                                        Repeater {
                                            model: installer.disks
                                            delegate: Rectangle {
                                                required property var modelData
                                                required property int index
                                                readonly property bool isSelected: win.selectedDiskIndex === index
                                                readonly property string shortName: modelData.path ? modelData.path.replace("/dev/", "") : ("disk" + index)

                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 1
                                                Layout.preferredHeight: 52
                                                radius: 10
                                                color: isSelected ? "#1D1B17" : "#1B1B22"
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

                                                ColumnLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 13
                                                    anchors.rightMargin: 13
                                                    anchors.topMargin: 10
                                                    anchors.bottomMargin: 10
                                                    spacing: 8

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 8

                                                        NukaIcon {
                                                            iconName: isSelected ? "drive-gold" : "drive"
                                                            size: 16
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: shortName
                                                            color: "#F2F2F4"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 13
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            text: modelData.size_gib || ""
                                                            color: isSelected ? "#DFC36B" : "#9A9AA8"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 11
                                                            font.weight: Font.Medium
                                                        }
                                                    }

                                                    // Clean Fedora-style thin allocation bar
                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 5
                                                        radius: 2.5
                                                        color: "#2B2B35"

                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.top: parent.top
                                                            anchors.bottom: parent.bottom
                                                            width: parent.width * (isSelected ? 0.68 : 0.48)
                                                            radius: 2.5
                                                            color: isSelected ? "#D4AF37" : "#626272"
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 2. Installation Method — Fedora 42 3-row boxed radio list
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: win.tr("Installation Method", "安装方式")
                                        color: "#B4B4C2"
                                        font.family: installer.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    NukaBoxedGroup {
                                        Layout.fillWidth: true
                                        implicitHeight: methodCol.implicitHeight

                                        ColumnLayout {
                                            id: methodCol
                                            anchors.fill: parent
                                            spacing: 0

                                            Repeater {
                                                model: [
                                                    { id: "wipe-and-install", en: "Use entire disk", zh: "使用整块磁盘", badge_en: "Automatic Btrfs", badge_zh: "自动 Btrfs" },
                                                    { id: "reuse-efi-and-free-space", en: "Share disk with other OS", zh: "与其他系统共存（保留原 EFI）", badge_en: "", badge_zh: "" },
                                                    { id: "custom-partitions", en: "Mount point assignment", zh: "自定义挂载点分配", badge_en: "", badge_zh: "" }
                                                ]
                                                delegate: ColumnLayout {
                                                    required property var modelData
                                                    required property int index
                                                    readonly property bool active: win.partitionMode === modelData.id
                                                    Layout.fillWidth: true
                                                    spacing: 0

                                                    NukaRowDivider { visible: index > 0 }

                                                    Item {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 33

                                                        Rectangle {
                                                            anchors.fill: parent
                                                            anchors.margins: 2
                                                            radius: 8
                                                            color: active ? Qt.rgba(0.831, 0.686, 0.216, 0.06) : (radioArea.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent")
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 14
                                                            anchors.rightMargin: 14
                                                            spacing: 10

                                                            Rectangle {
                                                                Layout.preferredWidth: 14
                                                                Layout.preferredHeight: 14
                                                                radius: 7
                                                                color: "transparent"
                                                                border.width: 1.5
                                                                border.color: active ? "#D4AF37" : "#555564"

                                                                Rectangle {
                                                                    visible: active
                                                                    anchors.centerIn: parent
                                                                    width: 6
                                                                    height: 6
                                                                    radius: 3
                                                                    color: "#D4AF37"
                                                                }
                                                            }

                                                            Text {
                                                                Layout.fillWidth: true
                                                                text: win.uiLang === "zh" ? modelData.zh : modelData.en
                                                                color: active ? "#F5F5F7" : "#B4B4C2"
                                                                font.family: installer.uiFont
                                                                font.pixelSize: 12
                                                                font.weight: active ? Font.DemiBold : Font.Normal
                                                            }

                                                            Rectangle {
                                                                visible: modelData.badge_en !== ""
                                                                Layout.preferredHeight: 20
                                                                Layout.preferredWidth: methodBadgeTxt.implicitWidth + 14
                                                                radius: 6
                                                                color: active ? "#272113" : "#22222B"
                                                                border.width: 1
                                                                border.color: active ? Qt.rgba(0.831, 0.686, 0.216, 0.45) : Qt.rgba(1, 1, 1, 0.08)

                                                                Text {
                                                                    id: methodBadgeTxt
                                                                    anchors.centerIn: parent
                                                                    text: win.uiLang === "zh" ? modelData.badge_zh : modelData.badge_en
                                                                    color: active ? "#E2C466" : "#8E8E9C"
                                                                    font.family: installer.uiFont
                                                                    font.pixelSize: 10
                                                                    font.weight: Font.Medium
                                                                }
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: radioArea
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: win.partitionMode = modelData.id
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 3. Mount Point Preview (turns into inline editors in Dual-Boot / Custom modes)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: win.tr("Mount Point Preview", "挂载点预览")
                                        color: "#B4B4C2"
                                        font.family: installer.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    NukaBoxedGroup {
                                        Layout.fillWidth: true
                                        implicitHeight: mountCol.implicitHeight

                                        ColumnLayout {
                                            id: mountCol
                                            anchors.fill: parent
                                            spacing: 0

                                            // Compact Table Header
                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 25

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10

                                                    Text {
                                                        Layout.preferredWidth: 96
                                                        text: win.tr("Mount", "挂载点")
                                                        color: "#7C7C8C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: win.tr("Device / Subvol", "设备 / 子卷")
                                                        color: "#7C7C8C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                    }
                                                    Text {
                                                        Layout.preferredWidth: 140
                                                        text: win.tr("Format", "格式 / 用途")
                                                        color: "#7C7C8C"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                    }
                                                }
                                            }

                                            NukaRowDivider {}

                                            // Row 1: /boot
                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: win.partitionMode !== "wipe-and-install" ? 36 : 29

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10

                                                    Text {
                                                        Layout.preferredWidth: 96
                                                        text: "/boot"
                                                        color: "#F2F2F4"
                                                        font.family: installer.monoFont
                                                        font.pixelSize: 12
                                                    }

                                                    Text {
                                                        visible: win.partitionMode === "wipe-and-install"
                                                        Layout.fillWidth: true
                                                        text: "EFI (" + Math.round(win.espSizeMib / 1024) + " GiB)"
                                                        color: "#C4C4D0"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }

                                                    NukaInput {
                                                        visible: win.partitionMode !== "wipe-and-install"
                                                        Layout.fillWidth: true
                                                        implicitHeight: 28
                                                        monospace: true
                                                        placeholderText: win.selectedDisk() ? (win.selectedDisk().path + "p1") : "/dev/nvme0n1p1"
                                                        text: win.customEfiPartition
                                                        onTextChanged: win.customEfiPartition = text
                                                    }

                                                    Text {
                                                        Layout.preferredWidth: 140
                                                        text: "FAT32"
                                                        color: "#B4B4C2"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }
                                            }

                                            NukaRowDivider {}

                                            // Row 2: /
                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: win.partitionMode === "custom-partitions" ? 36 : 29

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10

                                                    Text {
                                                        Layout.preferredWidth: 96
                                                        text: "/"
                                                        color: "#F2F2F4"
                                                        font.family: installer.monoFont
                                                        font.pixelSize: 12
                                                    }

                                                    Text {
                                                        visible: win.partitionMode !== "custom-partitions"
                                                        Layout.fillWidth: true
                                                        text: "@ (Btrfs)"
                                                        color: "#C4C4D0"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }

                                                    NukaInput {
                                                        visible: win.partitionMode === "custom-partitions"
                                                        Layout.fillWidth: true
                                                        implicitHeight: 28
                                                        monospace: true
                                                        placeholderText: win.selectedDisk() ? (win.selectedDisk().path + "p2") : "/dev/nvme0n1p2"
                                                        text: win.customRootPartition
                                                        onTextChanged: win.customRootPartition = text
                                                    }

                                                    Text {
                                                        Layout.preferredWidth: 140
                                                        text: win.tr("Snapshots", "可快照回滚")
                                                        color: "#B4B4C2"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }
                                            }

                                            NukaRowDivider {}

                                            // Row 3: /home
                                            Item {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: win.partitionMode === "custom-partitions" ? 36 : 29

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10

                                                    Text {
                                                        Layout.preferredWidth: 96
                                                        text: "/home"
                                                        color: "#F2F2F4"
                                                        font.family: installer.monoFont
                                                        font.pixelSize: 12
                                                    }

                                                    Text {
                                                        visible: win.partitionMode !== "custom-partitions"
                                                        Layout.fillWidth: true
                                                        text: "@home (Btrfs)"
                                                        color: "#C4C4D0"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }

                                                    NukaInput {
                                                        visible: win.partitionMode === "custom-partitions"
                                                        Layout.fillWidth: true
                                                        implicitHeight: 28
                                                        monospace: true
                                                        placeholderText: win.tr("Optional separate /home partition", "可选独立 /home 分区")
                                                        text: win.customHomePartition
                                                        onTextChanged: win.customHomePartition = text
                                                    }

                                                    Text {
                                                        Layout.preferredWidth: 140
                                                        text: win.tr("Keep on rollback", "回滚完整保留")
                                                        color: "#B4B4C2"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 12
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 4. Encryption & Recovery — Single compact interactive pill row
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: win.tr("Encryption & Recovery", "加密与恢复")
                                        color: "#B4B4C2"
                                        font.family: installer.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        // Pill 1: LUKS2 Encryption
                                        Rectangle {
                                            implicitHeight: 28
                                            implicitWidth: luksPillRow.implicitWidth + 22
                                            radius: 7
                                            color: win.encryptEnabled ? "#262114" : "#1C1C23"
                                            border.width: 1
                                            border.color: win.encryptEnabled ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.12)

                                            RowLayout {
                                                id: luksPillRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: win.tr("Encrypt (LUKS2)", "LUKS2 加密")
                                                    color: win.encryptEnabled ? "#E5C86B" : "#C4C4D0"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: win.encryptEnabled ? Font.DemiBold : Font.Normal
                                                }
                                                NukaIcon {
                                                    visible: win.encryptEnabled
                                                    iconName: "check-gold"
                                                    size: 12
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.encryptEnabled = !win.encryptEnabled
                                            }
                                        }

                                        // Pill 2: Limine Snapshots
                                        Rectangle {
                                            implicitHeight: 28
                                            implicitWidth: snapPillRow.implicitWidth + 22
                                            radius: 7
                                            color: win.limineOverlayEnabled ? "#262114" : "#1C1C23"
                                            border.width: 1
                                            border.color: win.limineOverlayEnabled ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.12)

                                            RowLayout {
                                                id: snapPillRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: win.tr("Limine Snapshots", "Limine 快照")
                                                    color: win.limineOverlayEnabled ? "#E5C86B" : "#C4C4D0"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: win.limineOverlayEnabled ? Font.DemiBold : Font.Normal
                                                }
                                                NukaIcon {
                                                    visible: win.limineOverlayEnabled
                                                    iconName: "check-gold"
                                                    size: 12
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.limineOverlayEnabled = !win.limineOverlayEnabled
                                            }
                                        }

                                        // Pill 3: ZRAM
                                        Rectangle {
                                            implicitHeight: 28
                                            implicitWidth: zramPillRow.implicitWidth + 22
                                            radius: 7
                                            color: win.zramEnabled ? "#262114" : "#1C1C23"
                                            border.width: 1
                                            border.color: win.zramEnabled ? "#D4AF37" : Qt.rgba(1, 1, 1, 0.12)

                                            RowLayout {
                                                id: zramPillRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: "ZRAM"
                                                    color: win.zramEnabled ? "#E5C86B" : "#C4C4D0"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: win.zramEnabled ? Font.DemiBold : Font.Normal
                                                }
                                                NukaIcon {
                                                    visible: win.zramEnabled
                                                    iconName: "check-gold"
                                                    size: 12
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.zramEnabled = !win.zramEnabled
                                            }
                                        }

                                        Item { Layout.fillWidth: true }
                                    }

                                    // Inline LUKS2 Passphrase box (appears cleanly ONLY when Encrypt is enabled)
                                    NukaInput {
                                        visible: win.encryptEnabled
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        passwordMode: true
                                        placeholderText: win.tr("LUKS2 passphrase (min 6 characters)", "输入 LUKS2 磁盘加密口令（至少 6 位）")
                                        text: win.luksPassphrase
                                        onTextChanged: win.luksPassphrase = text
                                    }
                                }

                                // 5. Reused ESP Space Guard & Kernel Set (non-wipe modes)
                                NukaBoxedGroup {
                                    visible: win.partitionMode !== "wipe-and-install"
                                    Layout.fillWidth: true
                                    implicitHeight: espGuardCol.implicitHeight

                                    ColumnLayout {
                                        id: espGuardCol
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            NukaIcon { iconName: "warning"; size: 14 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: win.tr(
                                                    "Reused ESP (< 1.5 GiB warning): select kernel set",
                                                    "复用旧 ESP（< 1.5 GiB 空间预警）：选择安装内核数量"
                                                )
                                                color: "#E8A66E"
                                                font.family: installer.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            Repeater {
                                                model: [
                                                    { id: "all-recommended", en: "All", zh: "全部" },
                                                    { id: "dual-main-and-lts", en: "2 Kernels", zh: "双内核" },
                                                    { id: "single-main-only", en: "1 Kernel", zh: "单内核" }
                                                ]
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    readonly property bool active: win.kernelSelection === modelData.id
                                                    implicitHeight: 22
                                                    implicitWidth: kSelTxt.implicitWidth + 14
                                                    radius: 6
                                                    color: active ? "#EAEAF0" : "#22222B"
                                                    border.width: 1
                                                    border.color: active ? "#EAEAF0" : Qt.rgba(1, 1, 1, 0.12)
                                                    Text {
                                                        id: kSelTxt
                                                        anchors.centerIn: parent
                                                        text: win.uiLang === "zh" ? modelData.zh : modelData.en
                                                        color: active ? "#121218" : "#C4C4D0"
                                                        font.family: installer.uiFont
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: win.kernelSelection = modelData.id
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 6. Additional Data Disks (Auto-Mount, No Format, nofail)
                                NukaBoxedGroup {
                                    Layout.fillWidth: true
                                    implicitHeight: extraMountsCol.implicitHeight

                                    ColumnLayout {
                                        id: extraMountsCol
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8
                                            Text {
                                                text: win.tr("Additional Data Disks (Auto-Mount · nofail)", "附加数据盘自动挂载（不格式化 · nofail）")
                                                color: "#D8D8E4"
                                                font.family: installer.uiFont
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: win.extraMounts.length + win.tr(" mounted", " 项")
                                                color: "#8E8E9C"
                                                font.family: installer.monoFont
                                                font.pixelSize: 10
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            NukaInput {
                                                Layout.fillWidth: true
                                                implicitHeight: 28
                                                monospace: true
                                                placeholderText: "/dev/sdb1 or /dev/mapper/vg-data"
                                                text: win.extraMountDeviceInput
                                                onTextChanged: win.extraMountDeviceInput = text
                                            }
                                            NukaInput {
                                                Layout.preferredWidth: 120
                                                implicitHeight: 28
                                                monospace: true
                                                placeholderText: "/mnt/data"
                                                text: win.extraMountPathInput
                                                onTextChanged: win.extraMountPathInput = text
                                            }
                                            NukaInput {
                                                Layout.preferredWidth: 74
                                                implicitHeight: 28
                                                monospace: true
                                                placeholderText: "auto"
                                                text: win.extraMountFsInput
                                                onTextChanged: win.extraMountFsInput = text
                                            }
                                            GhostButton {
                                                compact: true
                                                text: win.tr("Add", "添加")
                                                onClicked: {
                                                    var d = win.extraMountDeviceInput.trim()
                                                    var m = win.extraMountPathInput.trim()
                                                    var f = win.extraMountFsInput.trim() || "auto"
                                                    if (d.length > 0 && m.length > 0) {
                                                        var next = win.extraMounts.slice()
                                                        next.push({ device: d, mountpoint: m, fstype: f, options: "" })
                                                        win.extraMounts = next
                                                        win.extraMountDeviceInput = ""
                                                    }
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: win.extraMounts
                                            delegate: RowLayout {
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Text {
                                                    text: modelData.device + " -> " + modelData.mountpoint + " (" + modelData.fstype + ", nofail)"
                                                    color: "#B4B4C2"
                                                    font.family: installer.monoFont
                                                    font.pixelSize: 11
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: win.tr("Remove", "移除")
                                                    color: "#D95B5B"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 10
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var next = win.extraMounts.slice()
                                                            next.splice(index, 1)
                                                            win.extraMounts = next
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 04: IDENTITY & REGIONAL ====================
                            ColumnLayout {
                                spacing: 11

                                Text {
                                    text: win.tr("Identity & Regional", "用户账户与区域设置")
                                    color: "#F5F5F7"
                                    font.family: installer.uiFont
                                    font.pixelSize: 21
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.topMargin: 4
                                    text: win.tr("Account & Device", "账户与主机")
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
                                                text: win.tr("Hostname", "主机名")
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
                                                text: win.tr("Username", "用户名")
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
                                                text: win.tr("Password", "登录密码")
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                passwordMode: true
                                                placeholderText: win.tr("Minimum 4 characters", "至少 4 位字符")
                                                text: win.password
                                                onTextChanged: win.password = text
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            spacing: 5
                                            Text {
                                                text: win.tr("Confirm Password", "确认密码")
                                                color: "#A4A4B2"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }
                                            NukaInput {
                                                Layout.fillWidth: true
                                                passwordMode: true
                                                placeholderText: win.tr("Repeat password", "再次输入密码")
                                                text: win.passwordConfirm
                                                trailingIcon: (win.password.length >= 4 && win.password === win.passwordConfirm) ? "check-green" : ""
                                                onTextChanged: win.passwordConfirm = text
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.topMargin: 4
                                    text: win.tr("Region & Mirrors", "时区与软件源")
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
                                                    text: win.tr("Timezone", "系统时区")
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
                                                    text: win.tr("System Locale", "系统语言环境")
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
                                                    text: win.tr("Pacman Mirror Region", "Pacman 镜像地区")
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
                                spacing: 14

                                Text {
                                    text: win.tr("Review Installation Plan", "核对安装方案")
                                    color: "#F5F5F7"
                                    font.family: installer.uiFont
                                    font.pixelSize: 21
                                    font.weight: Font.DemiBold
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
                                                    label: win.tr("Target Drive", "目标磁盘"),
                                                    value: (win.selectedDisk() ? (win.selectedDisk().path + " · " + win.selectedDisk().size_gib) : win.tr("None", "未选择"))
                                                        + " (GPT + Btrfs" + (win.encryptEnabled ? " + LUKS2)" : ")")
                                                },
                                                {
                                                    icon: "cpu",
                                                    label: win.tr("Hardware Plan", "硬件与驱动"),
                                                    value: installer.cpuHeadline + " · " + installer.gpuHeadline
                                                },
                                                {
                                                    icon: "user",
                                                    label: win.tr("Identity & Locale", "账户与区域"),
                                                    value: win.username + "@" + win.hostname + " · " + win.timezone + " · " + win.mirrorCountry
                                                },
                                                {
                                                    icon: "shield",
                                                    label: win.tr("Boot & Recovery", "引导与快照"),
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
                                                    ? win.tr(
                                                        "Simulation Mode (Dry-Run) is active. No partition tables or filesystems will be modified.",
                                                        "当前处于安全模拟模式（Dry-Run），不会改写任何分区表或真实数据。"
                                                    )
                                                    : win.tr(
                                                        "All existing data on " + (win.selectedDisk() ? win.selectedDisk().path : "selected disk") + " will be permanently erased when installation begins.",
                                                        "开始安装后，" + (win.selectedDisk() ? win.selectedDisk().path : "所选磁盘") + " 上的所有现有数据将被永久清空。"
                                                    )
                                                color: installer.dryRun ? "#DCDCE4" : "#EBD29B"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }

                                            GhostButton {
                                                compact: true
                                                text: win.tr("Inspect JSON Plan", "查看 JSON 计划")
                                                onClicked: {
                                                    win.jsonPreviewCache = installer.buildPlanPreviewJson(win.collectForm())
                                                    win.showJsonModal = true
                                                }
                                            }
                                        }

                                        // Explicit safety confirmation input in Live destructive mode (`confirm` or `确认`)
                                        RowLayout {
                                            visible: !installer.dryRun && win.selectedDisk() !== null
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 31
                                            spacing: 12

                                            Text {
                                                text: win.tr("Type 'confirm' to authorize erase:", "请输入“确认”或 confirm 确认清空：")
                                                color: "#D8BC7E"
                                                font.family: installer.uiFont
                                                font.pixelSize: 12
                                            }

                                            NukaInput {
                                                Layout.preferredWidth: 190
                                                implicitHeight: 34
                                                placeholderText: win.tr("confirm", "确认 / confirm")
                                                text: win.diskConfirmInput
                                                trailingIcon: win.isEraseConfirmed() ? "check-green" : ""
                                                onTextChanged: win.diskConfirmInput = text
                                            }

                                            Item { Layout.fillWidth: true }
                                        }
                                    }
                                }
                            }

                            // ==================== STEP 06: INSTALLING NUKAOS ====================
                            Item {
                                implicitHeight: Math.max(430, stageFlick.height - 44)

                                ColumnLayout {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(parent.width - 8, 608)
                                    spacing: 14

                                    // Compact Header: Nuka Emblem Ring + Title + Live Percent
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 14

                                        Item {
                                            Layout.preferredWidth: 56
                                            Layout.preferredHeight: 56

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 50
                                                height: 50
                                                radius: 25
                                                color: "#1B1B22"
                                                border.width: 1
                                                border.color: Qt.rgba(0.831, 0.686, 0.216, 0.30)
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
                                                    var r = 25

                                                    ctx.beginPath()
                                                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                                    ctx.strokeStyle = "rgba(212, 175, 55, 0.22)"
                                                    ctx.lineWidth = 2
                                                    ctx.stroke()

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
                                                width: 30
                                                height: 30
                                                sourceSize: Qt.size(64, 64)
                                                source: installer.logoUrl
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 10

                                                Text {
                                                    text: installer.installDone
                                                        ? (installer.installOk ? win.tr("NukaOS Installed", "NukaOS 安装完成") : win.tr("Installation Failed", "安装未完成"))
                                                        : win.tr("Installing NukaOS", "正在安装 NukaOS")
                                                    color: "#F5F5F7"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 21
                                                    font.weight: Font.DemiBold
                                                }

                                                Item { Layout.fillWidth: true }

                                                Text {
                                                    text: installer.installPercent + "%"
                                                    color: "#E8CB6E"
                                                    font.family: installer.monoFont
                                                    font.pixelSize: 15
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            // Brushed Champagne Gold Horizontal Progress Bar
                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 7
                                                radius: 3.5
                                                color: "#272732"

                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    width: parent.width * Math.max(0.02, Math.min(1.0, installer.installPercent / 100.0))
                                                    radius: 3.5
                                                    gradient: Gradient {
                                                        orientation: Gradient.Horizontal
                                                        GradientStop { position: 0.0; color: "#B88E1E" }
                                                        GradientStop { position: 0.65; color: "#D4AF37" }
                                                        GradientStop { position: 1.0; color: "#F1D882" }
                                                    }

                                                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                                }
                                            }
                                        }
                                    }

                                    // 10-Stage Structured Checklist (zero gray small subtitles) — swaps cleanly with Live Log
                                    NukaBoxedGroup {
                                        visible: !win.showLogDrawer
                                        Layout.fillWidth: true
                                        implicitHeight: 222

                                        GridLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            anchors.topMargin: 12
                                            anchors.bottomMargin: 12
                                            columns: 2
                                            columnSpacing: 10
                                            rowSpacing: 6

                                            Repeater {
                                                model: win.installStagesList
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    readonly property bool isDone: (installer.installDone && installer.installOk) || (installer.currentStageIndex > modelData.num)
                                                    readonly property bool isActive: !installer.installDone && installer.currentStageIndex === modelData.num
                                                    readonly property bool isFailed: installer.installDone && !installer.installOk && installer.currentStageIndex === modelData.num

                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 34
                                                    radius: 8
                                                    color: isActive
                                                        ? "#232016"
                                                        : (isFailed ? "#2B191B" : (isDone ? "#161E19" : "#15151C"))
                                                    border.width: 1
                                                    border.color: isActive
                                                        ? "#5E4D1F"
                                                        : (isFailed ? "#6B2D32" : (isDone ? "#254632" : "#22222D"))

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 9

                                                        Rectangle {
                                                            Layout.preferredWidth: 16
                                                            Layout.preferredHeight: 16
                                                            radius: 8
                                                            color: isDone ? "#2E8A52" : (isActive ? "#D4AF37" : (isFailed ? "#C94A4A" : "transparent"))
                                                            border.width: isDone || isActive || isFailed ? 0 : 1
                                                            border.color: "#434354"

                                                            NukaIcon {
                                                                visible: isDone
                                                                anchors.centerIn: parent
                                                                iconName: "check-white"
                                                                size: 10
                                                            }
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: win.uiLang === "zh" ? modelData.zh : modelData.en
                                                            color: isActive
                                                                ? "#F5DF90"
                                                                : (isFailed ? "#F5A0A0" : (isDone ? "#E6ECE8" : "#A2A2B2"))
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 12
                                                            font.weight: isActive ? Font.DemiBold : Font.Medium
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Inline Live Installation Telemetry Panel (replaces checklist cleanly without overlap)
                                    NukaBoxedGroup {
                                        visible: win.showLogDrawer
                                        Layout.fillWidth: true
                                        implicitHeight: 222

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            spacing: 8

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: win.tr("Live Installation Log", "实时安装输出")
                                                    color: "#D4AF37"
                                                    font.family: installer.uiFont
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    text: installer.currentStageIndex + " / 10"
                                                    color: "#C8C8D6"
                                                    font.family: installer.monoFont
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Flickable {
                                                id: logFlick
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                contentWidth: width
                                                contentHeight: logArea.implicitHeight
                                                clip: true
                                                onContentHeightChanged: {
                                                    if (contentHeight > height) {
                                                        contentY = contentHeight - height
                                                    }
                                                }

                                                TextEdit {
                                                    id: logArea
                                                    width: parent.width
                                                    readOnly: true
                                                    selectByMouse: true
                                                    wrapMode: TextEdit.WrapAnywhere
                                                    text: installer.installLogText || "Waiting for installer events..."
                                                    color: "#D6D6E0"
                                                    font.family: installer.monoFont
                                                    font.pixelSize: 11
                                                }
                                            }
                                        }
                                    }

                                    // 3-Pillar System Strip: AI-Native / Smart Auto-Routing / Unified High-Performance
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Repeater {
                                            model: win.featureSlides
                                            delegate: NukaBoxedGroup {
                                                required property var modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                Layout.preferredWidth: 1
                                                implicitHeight: 68

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 10

                                                    NukaBadgeIcon {
                                                        badgeSize: 32
                                                        iconSize: 16
                                                        iconName: modelData.icon
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 3

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: win.uiLang === "zh" ? modelData.title_zh : modelData.title_en
                                                            color: "#F2F2F4"
                                                            font.family: installer.uiFont
                                                            font.pixelSize: 12
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: win.uiLang === "zh" ? modelData.tag_zh : modelData.tag_en
                                                            color: "#CBB05B"
                                                            font.family: installer.uiFont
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
                        Layout.preferredHeight: 54

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: win.stagePadX
                            anchors.rightMargin: win.stagePadX
                            spacing: 12

                            // Left button: Open Terminal on Step 0, Back on Steps 1-4, Back on failed Step 5
                            GhostButton {
                                visible: win.currentStep === 0 || (win.currentStep > 0 && win.currentStep < 5) || (win.currentStep === 5 && installer.installDone && !installer.installOk)
                                text: win.currentStep === 0 ? win.tr("Open Terminal", "打开终端") : win.tr("Back", "上一步")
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
                                        text: win.showLogDrawer ? win.tr("Hide Installation Log", "收起安装日志") : win.tr("View Installation Log", "查看实时日志")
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
                                text: installer.dryRun ? win.tr("Finish Simulation", "完成模拟") : win.tr("Reboot into NukaOS", "重启进入 NukaOS")
                                onClicked: installer.rebootSystem()
                            }

                            // Steps 0-4: Primary Brushed Champagne Gold CTA
                            GoldButton {
                                visible: win.currentStep < 5
                                text: win.currentStep === 4
                                    ? (installer.dryRun ? win.tr("Run Simulation", "开始模拟安装") : win.tr("Install NukaOS", "开始安装 NukaOS"))
                                    : win.tr("Continue", "下一步")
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
                            text: win.tr("Network Connection", "网络连接设置")
                            color: "#F5F5F7"
                            font.family: installer.uiFont
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: win.networkTab === "wired"
                                  ? (installer.networkBusy ? installer.wifiStatus : (installer.networkDetail || win.tr("Select an Ethernet adapter to connect via DHCP", "选择以太网卡通过 DHCP 自动连接")))
                                  : (installer.wifiStatus || win.tr("Choose Wired Ethernet or scan nearby Wi-Fi networks", "选择有线连接或扫描附近 Wi-Fi 热点"))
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
                                    text: win.tr("Wired", "有线网络")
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
                            text: win.tr("Available Networks", "可用无线网络")
                            color: "#EAEAF0"
                            font.family: installer.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        GhostButton {
                            compact: true
                            iconName: "refresh"
                            text: installer.wifiScanning ? win.tr("Scanning...", "扫描中...") : win.tr("Scan Wi-Fi", "扫描 Wi-Fi")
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
                            text: win.tr("Ethernet Adapters", "以太网卡列表")
                            color: "#EAEAF0"
                            font.family: installer.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }

                        GhostButton {
                            compact: true
                            iconName: "refresh"
                            text: win.tr("Refresh", "刷新")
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
                        text: win.showHiddenWifi ? win.tr("Hide Manual SSID", "收起手动输入") : win.tr("Join Hidden Network...", "连接隐藏网络...")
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
                        text: win.tr("Proxy Settings", "安装代理")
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
                    placeholderText: win.tr("Install Proxy URL (e.g. http://192.168.1.2:7890)", "安装代理地址（例如 http://192.168.1.2:7890）")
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
                        text: win.tr("Disconnect", "断开连接")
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
                        text: win.tr("Close", "关闭")
                        onClicked: win.showWifiModal = false
                    }

                    GoldButton {
                        text: installer.networkBusy
                              ? win.tr("Connecting...", "连接中...")
                              : (win.networkTab === "wired"
                                 ? (win.selectedWiredAdapter() && win.selectedWiredAdapter().connected ? win.tr("Reconnect", "重新连接") : win.tr("Connect", "连接"))
                                 : win.tr("Connect", "连接"))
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
