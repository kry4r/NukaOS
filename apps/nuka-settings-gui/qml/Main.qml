import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1120
    height: 680
    minimumWidth: 920
    minimumHeight: 600
    title: settingsBridge.trMap["app.title"] || "Settings"
    color: settingsBridge.bgWindow

    function tr(key) {
        return settingsBridge.trMap[key] || settingsBridge.t(key)
    }

    // Set to true only during offscreen 1280x720 preview captures to frame the 1120x680 window
    property bool previewBackdrop: false

    // -------------------- Optional Offscreen Preview Backdrop --------------------
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: settingsBridge.bgWindow
        }

        Image {
            anchors.fill: parent
            source: settingsBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
            opacity: settingsBridge.isDark ? 0.72 : 0.88
        }

        Rectangle {
            anchors.fill: parent
            color: settingsBridge.bgBackdropScrim
        }
    }

    // Analytical Rounded-Box SDF Window Shadow (preview frame)
    NukaSdfShadow {
        visible: win.previewBackdrop
        x: appFrame.x - spread
        y: appFrame.y - spread + 8
        targetWidth: appFrame.width
        targetHeight: appFrame.height
        radius: 12
        spread: 26
        shadowColor: settingsBridge.isDark ? "#040408" : "#12121A"
        shadowOpacity: settingsBridge.isDark ? 0.46 : 0.15
    }

    // -------------------- Main Settings Application Frame --------------------
    Rectangle {
        id: appFrame
        anchors.centerIn: win.previewBackdrop ? parent : undefined
        anchors.fill: win.previewBackdrop ? undefined : parent
        width: win.previewBackdrop ? Math.min(1120, win.width - 36) : win.width
        height: win.previewBackdrop ? Math.min(680, win.height - 28) : win.height
        radius: win.previewBackdrop ? 12 : 0
        color: settingsBridge.bgFrame
        border.width: win.previewBackdrop ? 1 : 0
        border.color: settingsBridge.borderStrong

        // Top Window Title Bar (34px Architectural Etched Matte Glass strip)
        Item {
            id: titleBar
            x: win.previewBackdrop ? 1 : 0
            y: win.previewBackdrop ? 1 : 0
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: 34

            NukaGlassSurface {
                anchors.fill: parent
                isDark: settingsBridge.isDark
                mip4Url: settingsBridge.glassMip4Url
                mip8Url: settingsBridge.glassMip8Url
                mip16Url: settingsBridge.glassMip16Url
                gaussianUrl: settingsBridge.glassGaussianUrl
                stageWidth: win.previewBackdrop ? win.width : 1920
                stageHeight: win.previewBackdrop ? win.height : 1080
                offsetX: win.previewBackdrop ? (appFrame.x + 1) : 120
                offsetY: win.previewBackdrop ? (appFrame.y + 1) : 80
                radius: 0
                topLeftRadius: win.previewBackdrop ? 11 : 0
                topRightRadius: win.previewBackdrop ? 11 : 0
                bottomLeftRadius: 0
                bottomRightRadius: 0
                weight4: 0.18
                weight8: 0.36
                veilColor: settingsBridge.isDark ? "#0D0D13" : "#F6F5F2"
                veilOpacity: settingsBridge.isDark ? 0.76 : 0.78
                showBorder: false
                showTopHairline: true
                topHairlineColor: settingsBridge.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.70)
            }

            Text {
                anchors.centerIn: parent
                text: settingsBridge.activeTab === "ai-harnesses"
                      ? win.tr("app.title_ai")
                      : win.tr("app.title")
                color: settingsBridge.textSecondary
                font.family: settingsBridge.uiFont
                font.pixelSize: 12
                font.weight: Font.Medium
            }

            RowLayout {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: [
                        { icon: "maximize", action: "max" },
                        { icon: "close", action: "close" }
                    ]
                    delegate: Item {
                        required property var modelData
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 22

                        Rectangle {
                            anchors.fill: parent
                            radius: 5
                            color: winBtnArea.containsMouse
                                   ? (modelData.action === "close"
                                      ? settingsBridge.statusDangerBg
                                      : settingsBridge.bgHover)
                                   : "transparent"
                        }

                        NukaIcon {
                            anchors.centerIn: parent
                            iconName: modelData.icon
                            size: 12
                            opacity: winBtnArea.containsMouse ? 1.0 : 0.78
                        }

                        MouseArea {
                            id: winBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "close") win.close()
                                else if (win.visibility === Window.Maximized) win.showNormal()
                                else win.showMaximized()
                            }
                        }
                    }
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

        // -------------------- Split Body: Sidebar (192px) + Content --------------------
        Item {
            id: bodyContainer
            x: win.previewBackdrop ? 1 : 0
            y: titleBar.y + titleBar.height
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: parent.height - titleBar.height - (win.previewBackdrop ? 2 : 0)

            // Sidebar background: Architectural Etched Matte Glass (4x/8x/16x pyramid + bottom-up progressive grounding)
            Item {
                id: sidebarBg
                x: 0
                y: 0
                width: 192
                height: parent.height

                NukaGlassSurface {
                    anchors.fill: parent
                    isDark: settingsBridge.isDark
                    mip4Url: settingsBridge.glassMip4Url
                    mip8Url: settingsBridge.glassMip8Url
                    mip16Url: settingsBridge.glassMip16Url
                    gaussianUrl: settingsBridge.glassGaussianUrl
                    stageWidth: win.previewBackdrop ? win.width : 1920
                    stageHeight: win.previewBackdrop ? win.height : 1080
                    offsetX: win.previewBackdrop ? (appFrame.x + 1) : 120
                    offsetY: win.previewBackdrop ? (appFrame.y + 1 + titleBar.height) : 114
                    radius: 0
                    topLeftRadius: 0
                    topRightRadius: 0
                    bottomRightRadius: 0
                    bottomLeftRadius: win.previewBackdrop ? 11 : 0
                    weight4: 0.14
                    weight8: 0.34
                    veilColor: settingsBridge.isDark ? "#0D0D13" : "#F6F5F2"
                    veilOpacity: settingsBridge.isDark ? 0.74 : 0.76
                    showBorder: false
                    showTopHairline: false
                    progressiveBottom: true
                    progressiveHeightRatio: 0.34
                    progressiveStrength: 0.18
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 14
                    anchors.bottomMargin: 14
                    spacing: 12

                    // Live Search Input
                    NukaInput {
                        id: searchBox
                        Layout.fillWidth: true
                        implicitHeight: 32
                        leadingIcon: "search"
                        placeholderText: win.tr("app.search")
                        text: settingsBridge.searchQuery
                        onTextEdited: function(v) { settingsBridge.setSearchQuery(v) }
                    }

                    // Filtered Navigation Items (Scrollable for 20 modules)
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: navListCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            width: 4
                        }

                        ColumnLayout {
                            id: navListCol
                            width: parent.width
                            spacing: 2

                            Repeater {
                                model: settingsBridge.filteredModules
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool active: settingsBridge.activeTab === modelData.id
                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    activeFocusOnTab: true
                                    Keys.onReturnPressed: settingsBridge.setActiveTab(modelData.id)
                                    Keys.onSpacePressed: settingsBridge.setActiveTab(modelData.id)

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: active
                                               ? settingsBridge.bgSelected
                                               : (navMouse.containsMouse ? settingsBridge.bgHover : "transparent")
                                        border.width: active ? 1 : 0
                                        border.color: active ? settingsBridge.borderSubtle : "transparent"
                                    }

                                    // Restrained Champagne Gold active left indicator bar
                                    Rectangle {
                                        visible: active
                                        x: 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: 16
                                        radius: 1.5
                                        color: settingsBridge.goldPrimary
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 11
                                        anchors.rightMargin: 8
                                        spacing: 9

                                        NukaIcon {
                                            iconName: active ? (modelData.icon + "-active") : modelData.icon
                                            size: 14
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: active ? settingsBridge.textPrimary : settingsBridge.textSecondary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 12
                                            font.weight: active ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: navMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: settingsBridge.setActiveTab(modelData.id)
                                    }
                                }
                            }

                            Text {
                                visible: settingsBridge.filteredModules.length === 0
                                Layout.fillWidth: true
                                Layout.topMargin: 8
                                horizontalAlignment: Text.AlignHCenter
                                text: win.tr("app.no_modules")
                                color: settingsBridge.textMuted
                                font.family: settingsBridge.uiFont
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                // Vertical divider between sidebar and stage
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: settingsBridge.divider
                }
            }

            // -------------------- Content Stage --------------------
            Item {
                id: contentStage
                x: sidebarBg.width
                y: 0
                width: parent.width - sidebarBg.width
                height: parent.height

                ProxyPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "proxy"
                    onOpenImportYamlModal: modals.openImportYaml()
                    onOpenEditYamlModal: function(profileId) { modals.openYamlEditor(profileId) }
                    onOpenAddChainModal: modals.openAddChain()
                    onOpenAddRuleModal: modals.openAddRule()
                }

                AiHarnessesPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "ai-harnesses"
                    onOpenProfileEditor: function(harnessData) { modals.openProfileEditor(harnessData) }
                }

                AppearancePage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "appearance"
                }

                DisplaysPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "displays"
                }

                AudioPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "audio"
                }

                KeybindingsPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "keybindings"
                    onOpenAddKeybindModal: modals.openAddKeybind()
                    onOpenEditKeybindModal: function(kbData) { modals.openKeybindEditor(kbData) }
                }

                InputDevicesPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "input"
                }

                LanguageRegionPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "language"
                }

                DefaultAppsPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "default-apps"
                }

                VaultPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "vault"
                    onOpenAddVaultKeyModal: modals.openAddVaultKey()
                }

                PowerPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "power"
                }

                SystemSnapshotsPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "system"
                }

                PluginsPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "plugins"
                }

                NetworkPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "network"
                }

                BluetoothPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "bluetooth"
                }

                UsersAuthPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "users"
                }

                StorageDisksPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "storage"
                }

                PrintersPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "printers"
                }

                PrivacyFirewallPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "privacy"
                }

                AccessibilityPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "accessibility"
                }

                // Understated floating status capsule (bottom-center, short-lived, click to dismiss)
                Rectangle {
                    id: toastCapsule
                    visible: opacity > 0.01
                    opacity: settingsBridge.toastMessage !== "" ? 1.0 : 0.0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 16
                    implicitWidth: Math.min(parent.width - 64, toastRow.implicitWidth + 24)
                    implicitHeight: 30
                    radius: 15
                    color: settingsBridge.isDark ? "#EE1C1D26" : "#EE1B1C22"
                    border.width: 1
                    border.color: settingsBridge.toastKind === "error"
                                  ? "#66D96B6B"
                                  : (settingsBridge.toastKind === "ok"
                                     ? "#44FFFFFF"
                                     : "#28FFFFFF")
                    z: 20

                    Behavior on opacity {
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: toastRow
                        anchors.centerIn: parent
                        spacing: 7

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: settingsBridge.toastKind === "error"
                                   ? "#EF7A7A"
                                   : (settingsBridge.toastKind === "ok"
                                      ? "#78C995"
                                      : "#A6A8B8")
                        }

                        Text {
                            text: settingsBridge.toastMessage
                            color: "#F3F3F7"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsBridge.clearToast()
                    }
                }
            }
        }

        // -------------------- Interactive Modals Overlay --------------------
        SettingsModals {
            id: modals
            z: 50
        }
    }
}
