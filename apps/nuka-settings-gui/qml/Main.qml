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
    title: "nuka-settings"
    color: "#09090C"

    // Set to true only during offscreen 1280x720 preview captures to frame the 1120x680 window
    property bool previewBackdrop: false

    // -------------------- Optional Offscreen Preview Backdrop --------------------
    Item {
        visible: win.previewBackdrop
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: "#08080B"
        }

        Image {
            anchors.fill: parent
            source: settingsBridge.wallpaperUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: false
            opacity: 0.72
        }

        Rectangle {
            anchors.fill: parent
            color: "#4406060A"
        }
    }

    // -------------------- Main Settings Application Frame --------------------
    Rectangle {
        id: appFrame
        anchors.centerIn: win.previewBackdrop ? parent : undefined
        anchors.fill: win.previewBackdrop ? undefined : parent
        width: win.previewBackdrop ? Math.min(1120, win.width - 36) : win.width
        height: win.previewBackdrop ? Math.min(680, win.height - 28) : win.height
        radius: win.previewBackdrop ? 12 : 0
        color: "#0E0E13"
        border.width: win.previewBackdrop ? 1 : 0
        border.color: "#282834"

        // Top Window Title Bar (34px matte strip, inset safely inside rounded border)
        Item {
            id: titleBar
            x: win.previewBackdrop ? 1 : 0
            y: win.previewBackdrop ? 1 : 0
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: 34

            Rectangle {
                anchors.fill: parent
                radius: win.previewBackdrop ? 11 : 0
                color: "#121218"
            }

            Rectangle {
                visible: win.previewBackdrop
                x: 0
                y: 12
                width: parent.width
                height: parent.height - 12
                color: "#121218"
            }

            Text {
                anchors.centerIn: parent
                text: settingsBridge.activeTab === "ai-harnesses" ? "Settings — AI Harnesses" : "nuka-settings"
                color: "#C4C4D2"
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
                        { icon: "minimize", action: "min" },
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
                                   ? (modelData.action === "close" ? "#3A1E24" : "#22222E")
                                   : "transparent"
                        }

                        NukaIcon {
                            anchors.centerIn: parent
                            iconName: modelData.icon
                            size: 12
                            opacity: winBtnArea.containsMouse ? 1.0 : 0.72
                        }

                        MouseArea {
                            id: winBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "close") win.close()
                                else if (modelData.action === "min") win.showMinimized()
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
                color: "#22222C"
            }
        }

        // -------------------- Split Body: Sidebar (192px) + Content --------------------
        Item {
            id: bodyContainer
            x: win.previewBackdrop ? 1 : 0
            y: titleBar.y + titleBar.height
            width: parent.width - (win.previewBackdrop ? 2 : 0)
            height: parent.height - titleBar.height - (win.previewBackdrop ? 2 : 0)

            // Sidebar background (inset cleanly with rounded bottom-left corner when framed)
            Rectangle {
                id: sidebarBg
                x: 0
                y: 0
                width: 192
                height: parent.height
                radius: win.previewBackdrop ? 11 : 0
                color: "#111116"

                // Cover top-left, top-right, bottom-right corners so only bottom-left stays rounded
                Rectangle {
                    visible: win.previewBackdrop
                    x: 0
                    y: 0
                    width: parent.width
                    height: 14
                    color: "#111116"
                }
                Rectangle {
                    visible: win.previewBackdrop
                    x: parent.width - 14
                    y: 0
                    width: 14
                    height: parent.height
                    color: "#111116"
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
                        placeholderText: "Search..."
                        text: settingsBridge.searchQuery
                        onTextChanged: settingsBridge.setSearchQuery(text)
                    }

                    // Filtered Navigation Items
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Repeater {
                            model: settingsBridge.filteredModules
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: settingsBridge.activeTab === modelData.id
                                Layout.fillWidth: true
                                implicitHeight: 34

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: active ? "#1B1B24" : (navMouse.containsMouse ? "#171720" : "transparent")
                                    border.width: active ? 1 : 0
                                    border.color: active ? "#282834" : "transparent"
                                }

                                // Restrained Champagne Gold active left indicator bar
                                Rectangle {
                                    visible: active
                                    x: 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: 18
                                    radius: 1.5
                                    color: "#D4AF37"
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 8
                                    spacing: 9

                                    NukaIcon {
                                        iconName: active ? (modelData.icon + "-active") : modelData.icon
                                        size: 15
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: active ? "#F2F2F4" : "#A2A2B2"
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
                            text: "No matching modules"
                            color: "#6C6C7B"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // Vertical divider between sidebar and stage
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: "#22222C"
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
                    onOpenAddChainModal: modals.openAddChain()
                    onOpenAddHarnessModal: modals.openAddHarness()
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

                PowerPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "power"
                }

                SystemSnapshotsPage {
                    anchors.fill: parent
                    visible: settingsBridge.activeTab === "system"
                }

                // Subtle bottom-right toast banner
                Rectangle {
                    visible: settingsBridge.toastMessage !== ""
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 20
                    anchors.bottomMargin: 16
                    implicitWidth: toastRow.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: "#1B1B24"
                    border.width: 1
                    border.color: settingsBridge.toastKind === "error"
                                  ? "#7A343B"
                                  : (settingsBridge.toastKind === "ok" ? "#4E411E" : "#30303E")
                    z: 20

                    RowLayout {
                        id: toastRow
                        anchors.centerIn: parent
                        spacing: 8

                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: settingsBridge.toastKind === "error"
                                   ? "#D96B6B"
                                   : (settingsBridge.toastKind === "ok" ? "#D4AF37" : "#8E8EA0")
                        }

                        Text {
                            text: settingsBridge.toastMessage
                            color: "#EFEFF4"
                            font.family: settingsBridge.uiFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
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
