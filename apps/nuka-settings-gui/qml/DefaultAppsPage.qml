import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page

    property string filterText: ""
    property string newExtInput: ""
    property string newAppDesktop: "nuka-player.desktop"

    readonly property bool isZh: String(settingsBridge.uiLang || "").toLowerCase().indexOf("zh") === 0
    function txt(en, zh) { return isZh ? zh : en }

    readonly property var dataObj: settingsBridge.defaultAppsData || ({})
    readonly property var categoryRows: dataObj.categories || []
    readonly property var extensionRows: dataObj.extensions || []
    readonly property var appOptions: dataObj.app_options || []

    function filteredExtensions() {
        var q = filterText.trim().toLowerCase()
        var out = []
        for (var i = 0; i < extensionRows.length; i++) {
            var row = extensionRows[i]
            if (!q
                || String(row.ext || "").toLowerCase().indexOf(q) >= 0
                || String(row.mime || "").toLowerCase().indexOf(q) >= 0
                || String(row.app_label || "").toLowerCase().indexOf(q) >= 0) {
                out.push(row)
            }
        }
        return out
    }

    Flickable {
        id: scrollView
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainCol.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            width: 6
        }

        ColumnLayout {
            id: mainCol
            x: 24
            y: 16
            width: Math.max(420, scrollView.width - 48)
            spacing: 16

            // -------------------- Header --------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: page.txt("Default Apps & File Associations", "默认应用与文件关联")
                        color: settingsBridge.textPrimary
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: page.txt(
                            "Managed via Freedesktop XDG ~/.config/mimeapps.list & xdg-mime",
                            "通过 Freedesktop XDG ~/.config/mimeapps.list 与 xdg-mime 实时同步"
                        )
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: 11
                    }
                }

                GhostButton {
                    text: page.txt("Rescan Apps", "重新扫描")
                    iconName: "refresh"
                    onClicked: settingsBridge.refreshDefaultApps()
                }

                GhostButton {
                    text: page.txt("Reset Defaults", "恢复默认")
                    onClicked: settingsBridge.resetDefaultAssociations()
                }
            }

            // -------------------- Section 1: Core Category Defaults --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: page.txt("DEFAULT APPLICATIONS", "默认核心应用")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: catCol.implicitHeight

                    ColumnLayout {
                        id: catCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: page.categoryRows
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { visible: index > 0 }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 16
                                    Layout.rightMargin: 16
                                    Layout.topMargin: 10
                                    Layout.bottomMargin: 10
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: page.isZh ? (modelData.label_zh || modelData.label) : modelData.label
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            text: modelData.mimes_hint || ""
                                            color: settingsBridge.textMuted
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    NukaSelect {
                                        Layout.preferredWidth: 230
                                        options: modelData.options || page.appOptions
                                        currentValue: modelData.current_desktop || ""
                                        onSelected: function(val) {
                                            settingsBridge.setDefaultCategoryApp(modelData.id, val)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Section 2: File Extension / MIME Rules --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: page.txt("FILE EXTENSIONS & MIME TYPES", "文件扩展名与 MIME 打开方式")
                        color: settingsBridge.textMuted
                        font.family: settingsBridge.uiFont
                        font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                    }

                    Item { Layout.fillWidth: true }

                    NukaInput {
                        Layout.preferredWidth: 220
                        implicitHeight: 30
                        leadingIcon: "search"
                        placeholderText: page.txt("Filter .mkv, pdf, mime...", "筛选 .mkv / pdf / MIME...")
                        text: page.filterText
                        onTextEdited: function(v) { page.filterText = v }
                    }
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: extCol.implicitHeight

                    ColumnLayout {
                        id: extCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 0

                        Repeater {
                            model: page.filteredExtensions()
                            delegate: ColumnLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0

                                NukaRowDivider { visible: index > 0 }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 16
                                    Layout.rightMargin: 16
                                    Layout.topMargin: 9
                                    Layout.bottomMargin: 9
                                    spacing: 12

                                    Rectangle {
                                        Layout.preferredWidth: 64
                                        Layout.preferredHeight: 24
                                        radius: 5
                                        color: settingsBridge.bgCard
                                        border.width: 1
                                        border.color: settingsBridge.borderSubtle

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.ext || ""
                                            color: settingsBridge.goldPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: modelData.mime || ""
                                            color: settingsBridge.textPrimary
                                            font.family: settingsBridge.monoFont
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: page.isZh ? (modelData.desc_zh || modelData.desc || "") : (modelData.desc || "")
                                            color: settingsBridge.textMuted
                                            font.family: settingsBridge.uiFont
                                            font.pixelSize: 10
                                        }
                                    }

                                    NukaSelect {
                                        Layout.preferredWidth: 220
                                        options: page.appOptions
                                        currentValue: modelData.desktop || ""
                                        onSelected: function(val) {
                                            settingsBridge.setMimeAssociation(modelData.mime, val)
                                        }
                                    }

                                    Item {
                                        visible: Boolean(modelData.custom)
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 5
                                            color: rmMa.containsMouse ? settingsBridge.bgHover : "transparent"
                                        }

                                        NukaIcon {
                                            anchors.centerIn: parent
                                            iconName: "trash"
                                            size: 13
                                            opacity: rmMa.containsMouse ? 1.0 : 0.7
                                        }

                                        MouseArea {
                                            id: rmMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: settingsBridge.removeCustomAssociation(modelData.mime)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // -------------------- Section 3: Add Custom Extension / MIME Rule --------------------
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: page.txt("ADD CUSTOM ASSOCIATION", "新增自定义文件关联")
                    color: settingsBridge.textMuted
                    font.family: settingsBridge.uiFont
                    font.pixelSize: settingsBridge.isCjkLocale ? 11 : 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: settingsBridge.isCjkLocale ? 0.4 : 0.9
                }

                NukaBoxedGroup {
                    Layout.fillWidth: true
                    implicitHeight: addRowWrap.implicitHeight

                    RowLayout {
                        id: addRowWrap
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 10
                        height: 56

                        NukaInput {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            placeholderText: page.txt("Extension (.log, .ass) or MIME (text/x-toml)", "输入后缀（如 .log / .ass）或 MIME 类型")
                            text: page.newExtInput
                            onTextEdited: function(v) { page.newExtInput = v }
                        }

                        NukaSelect {
                            Layout.preferredWidth: 210
                            options: page.appOptions
                            currentValue: page.newAppDesktop
                            onSelected: function(val) { page.newAppDesktop = val }
                        }

                        GoldButton {
                            text: page.txt("Bind", "添加关联")
                            onClicked: {
                                if (page.newExtInput.trim().length > 0 && page.newAppDesktop.length > 0) {
                                    settingsBridge.addCustomAssociation(page.newExtInput, page.newAppDesktop)
                                    page.newExtInput = ""
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
