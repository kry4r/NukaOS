import QtQuick
import QtQuick.Layouts

// NukaOS v3.0 Bottom Architectural Dock (macOS-inspired fluid hover + NukaOS Frosted Obsidian/Alabaster)
// - Compact 46px height tuned for 2560x1440 workstation density
// - Flat monochrome architectural icons, champagne-gold active focus bar, clean 1px separator
//   between pinned apps and live system plugin triggers, crisp single-word floating tooltip pill.
Item {
    id: dock

    property bool isDark: true
    property string lang: "en"
    property string fontFamily: "Inter"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property bool animateTransitions: true
    property bool magnification: true
    property string focusedAppId: "files"
    property var runningAppIds: ["files", "terminal", "browser"]

    // Plugin utility slots on Dock (Kanban/Probes/Perf live cleanly in Top Bar by default)
    property bool showKanban: false
    property bool showProbes: false
    property bool showPerf: false
    property bool showCapture: true
    property bool showWallpaper: true

    property int hoveredIndex: -1

    readonly property var appItems: [
        { id: "launcher",  label: "Apps",      labelZh: "启动器", icon: "grid",     kind: "app" },
        { id: "files",     label: "Files",     labelZh: "文件",   icon: "folder",   kind: "app" },
        { id: "terminal",  label: "Terminal",  labelZh: "终端",   icon: "terminal", kind: "app" },
        { id: "browser",   label: "Browser",   labelZh: "浏览器", icon: "globe",    kind: "app" },
        { id: "mail",      label: "Mail",      labelZh: "邮件",   icon: "mail",     kind: "app" },
        { id: "player",    label: "Player",    labelZh: "播放器", icon: "music",    kind: "app" },
        { id: "settings",  label: "Settings",  labelZh: "设置",   icon: "sliders",  kind: "app" }
    ]

    readonly property var pluginItems: {
        var list = []
        if (showKanban)    list.push({ id: "kanban",    label: "Kanban",    labelZh: "看板", icon: "kanban",    kind: "plugin" })
        if (showProbes)    list.push({ id: "probes",    label: "Probes",    labelZh: "探针", icon: "server",    kind: "plugin" })
        if (showPerf)      list.push({ id: "perf",      label: "Perf",      labelZh: "性能", icon: "activity",  kind: "plugin" })
        if (showCapture)   list.push({ id: "capture",   label: "Capture",   labelZh: "截屏", icon: "camera",    kind: "plugin" })
        if (showWallpaper) list.push({ id: "wallpaper", label: "Wallpaper", labelZh: "壁纸", icon: "wallpaper", kind: "plugin" })
        return list
    }

    signal itemActivated(string itemId, string kind)

    implicitWidth: dockRow.implicitWidth + 20
    implicitHeight: 74 // includes 28px headroom above dock for crisp hover tooltip + icon lift
    width: implicitWidth
    height: implicitHeight

    function isRunning(appId) {
        if (!runningAppIds) return false
        return runningAppIds.indexOf(appId) >= 0
    }

    function scaleForIndex(globalIdx) {
        if (!dock.magnification || !dock.animateTransitions || dock.hoveredIndex < 0) return 1.0
        var dist = Math.abs(globalIdx - dock.hoveredIndex)
        if (dist === 0) return 1.18
        if (dist === 1) return 1.07
        return 1.0
    }

    // Floating Frosted Capsule Body anchored to bottom
    Item {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: dockRow.implicitWidth + 18
        height: 46

        NukaGlassSurface {
            anchors.fill: parent
            isDark: dock.isDark
            radius: 13
            veilColor: dock.isDark ? "#0E0E14" : "#F8F7F4"
            veilOpacity: dock.isDark ? 0.84 : 0.88
            borderColor: dock.isDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
            topHairlineColor: dock.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.76)
        }

        Row {
            id: dockRow
            anchors.centerIn: parent
            spacing: 4

            // Core Pinned Applications
            Repeater {
                model: dock.appItems
                delegate: Item {
                    id: appSlot
                    required property var modelData
                    required property int index
                    readonly property int globalIdx: index
                    readonly property bool focused: dock.focusedAppId === modelData.id
                    readonly property bool running: dock.isRunning(modelData.id)
                    readonly property bool hovered: dock.hoveredIndex === globalIdx
                    readonly property real iconScale: dock.scaleForIndex(globalIdx)

                    width: 36
                    height: 38

                    // Crisp Single-Word Frosted Hover Tooltip Pill
                    Rectangle {
                        visible: appSlot.hovered
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 8
                        radius: 6
                        width: tipText.implicitWidth + 14
                        height: 20
                        color: dock.isDark ? "#E612121A" : "#F2FAF9F6"
                        border.width: 1
                        border.color: dock.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.12)

                        Text {
                            id: tipText
                            anchors.centerIn: parent
                            text: dock.lang === "zh" ? appSlot.modelData.labelZh : appSlot.modelData.label
                            color: dock.textPrimary
                            font.family: dock.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    Rectangle {
                        id: tile
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: appSlot.hovered ? -4 : -1
                        width: 30
                        height: 30
                        radius: 8
                        scale: appSlot.iconScale
                        color: appSlot.focused
                            ? (dock.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.10))
                            : (appSlot.hovered
                                ? (dock.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0.08, 0.08, 0.12, 0.07))
                                : (dock.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0.08, 0.08, 0.12, 0.035)))
                        border.width: 1
                        border.color: appSlot.focused
                            ? dock.goldPrimary
                            : (dock.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0.08, 0.08, 0.12, 0.08))

                        Behavior on scale { enabled: dock.animateTransitions; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on anchors.verticalCenterOffset { enabled: dock.animateTransitions; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: Qt.size(32, 32)
                            source: dock.isDark
                                ? ("../icons/" + appSlot.modelData.icon + ".svg")
                                : ("../icons/" + appSlot.modelData.icon + "-dark.svg")
                            opacity: (appSlot.focused || appSlot.hovered) ? 1.0 : 0.84
                        }
                    }

                    // Active focus champagne-gold bar or subtle neutral running dot
                    Rectangle {
                        visible: appSlot.focused || appSlot.running
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 0
                        width: appSlot.focused ? 12 : 4
                        height: 2
                        radius: 1
                        color: appSlot.focused
                            ? dock.goldPrimary
                            : (dock.isDark ? Qt.rgba(1, 1, 1, 0.48) : Qt.rgba(0.08, 0.08, 0.12, 0.42))
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: dock.hoveredIndex = appSlot.globalIdx
                        onExited: if (dock.hoveredIndex === appSlot.globalIdx) dock.hoveredIndex = -1
                        onClicked: dock.itemActivated(appSlot.modelData.id, appSlot.modelData.kind)
                    }
                }
            }

            // Crisp 1px Vertical Architectural Separator between Apps & System Plugin Utilities
            Item {
                visible: dock.pluginItems.length > 0
                width: 9
                height: 38
                Rectangle {
                    anchors.centerIn: parent
                    width: 1
                    height: 20
                    color: dock.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.12)
                }
            }

            // System Plugin Utility Triggers (Kanban, Probes, Perf, Capture, Wallpaper)
            Repeater {
                model: dock.pluginItems
                delegate: Item {
                    id: utilSlot
                    required property var modelData
                    required property int index
                    readonly property int globalIdx: dock.appItems.length + index
                    readonly property bool hovered: dock.hoveredIndex === globalIdx
                    readonly property real iconScale: dock.scaleForIndex(globalIdx)

                    width: 36
                    height: 38

                    Rectangle {
                        visible: utilSlot.hovered
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 8
                        radius: 6
                        width: utilTip.implicitWidth + 14
                        height: 20
                        color: dock.isDark ? "#E612121A" : "#F2FAF9F6"
                        border.width: 1
                        border.color: dock.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.12)

                        Text {
                            id: utilTip
                            anchors.centerIn: parent
                            text: dock.lang === "zh" ? utilSlot.modelData.labelZh : utilSlot.modelData.label
                            color: dock.textPrimary
                            font.family: dock.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: utilSlot.hovered ? -4 : -1
                        width: 30
                        height: 30
                        radius: 8
                        scale: utilSlot.iconScale
                        color: utilSlot.hovered
                            ? (dock.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.08))
                            : (dock.isDark ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(0.08, 0.08, 0.12, 0.03))
                        border.width: 1
                        border.color: utilSlot.hovered
                            ? (dock.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0.08, 0.08, 0.12, 0.16))
                            : (dock.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0.08, 0.08, 0.12, 0.07))

                        Behavior on scale { enabled: dock.animateTransitions; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on anchors.verticalCenterOffset { enabled: dock.animateTransitions; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: Qt.size(32, 32)
                            source: dock.isDark
                                ? ("../icons/" + utilSlot.modelData.icon + ".svg")
                                : ("../icons/" + utilSlot.modelData.icon + "-dark.svg")
                            opacity: utilSlot.hovered ? 1.0 : 0.80
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: dock.hoveredIndex = utilSlot.globalIdx
                        onExited: if (dock.hoveredIndex === utilSlot.globalIdx) dock.hoveredIndex = -1
                        onClicked: dock.itemActivated(utilSlot.modelData.id, utilSlot.modelData.kind)
                    }
                }
            }
        }
    }
}
