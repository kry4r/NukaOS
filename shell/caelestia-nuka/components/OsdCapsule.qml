import QtQuick
import QtQuick.Layouts

Rectangle {
    id: osd

    property bool isDark: true
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#A6A6B4" : "#575763"

    // Supported kinds: "volume" | "mute" | "brightness" | "proxy" | "theme" | "scheduler" | "dnd" | "mcp"
    property string kind: "volume"
    property int value: 72
    property bool showBar: true
    property string label: ""
    property string valueText: ""

    function resolveIcon() {
        var k = String(osd.kind || "volume").toLowerCase()
        if (k === "mute" || (k === "volume" && osd.value <= 0)) {
            return osd.isDark ? "../icons/volume-mute.svg" : "../icons/volume-mute-dark.svg"
        }
        if (k === "brightness") {
            return osd.isDark ? "../icons/brightness.svg" : "../icons/brightness-dark.svg"
        }
        if (k === "proxy") {
            return osd.isDark ? "../icons/router.svg" : "../icons/router-dark.svg"
        }
        if (k === "mcp") {
            return osd.isDark ? "../icons/mcp-chip.svg" : "../icons/mcp-chip-dark.svg"
        }
        if (k === "scheduler") {
            return osd.isDark ? "../icons/gauge.svg" : "../icons/gauge-dark.svg"
        }
        if (k === "dnd") {
            return osd.isDark ? "../icons/dnd-gold.svg" : "../icons/dnd-gold-dark.svg"
        }
        if (k === "theme") {
            return osd.isDark ? "../icons/theme-sun-gold.svg" : "../icons/theme-moon-gold-dark.svg"
        }
        return osd.isDark ? "../icons/volume.svg" : "../icons/volume-dark.svg"
    }

    function displayValue() {
        if (osd.valueText.length > 0) return osd.valueText
        if (String(osd.kind).toLowerCase() === "mute") return "0%"
        if (!osd.showBar && osd.value < 0) return ""
        return Math.max(0, Math.min(100, osd.value)) + "%"
    }

    // Multi-scale 4x/8x/16x frosted glass pyramid props
    property string glassMip4Url: ""
    property string glassMip8Url: ""
    property string glassMip16Url: ""
    property real glassStageWidth: 1280
    property real glassStageHeight: 720
    property real glassOffsetX: 528
    property real glassOffsetY: 648
    property real glassPyramidOpacity: 1.0

    width: 224
    height: 40
    radius: 10
    color: "transparent"

    // Architectural Etched Matte Glass OSD Capsule
    NukaGlassSurface {
        anchors.fill: parent
        isDark: osd.isDark
        mip4Url: osd.glassMip4Url
        mip8Url: osd.glassMip8Url
        mip16Url: osd.glassMip16Url
        stageWidth: osd.glassStageWidth
        stageHeight: osd.glassStageHeight
        offsetX: osd.glassOffsetX
        offsetY: osd.glassOffsetY
        radius: osd.radius
        weight4: 0.14
        weight8: 0.34
        pyramidOpacity: osd.glassPyramidOpacity
        veilColor: osd.isDark ? "#0D0D13" : "#F7F6F3"
        veilOpacity: osd.isDark ? 0.76 : 0.78
        borderColor: osd.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.08, 0.08, 0.12, 0.11)
        topHairlineColor: osd.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.68)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 11

        Image {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            sourceSize: Qt.size(32, 32)
            source: osd.resolveIcon()
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: 0.92
        }

        // Smooth champagne-gold progress bar (volume / brightness)
        Rectangle {
            visible: osd.showBar
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 2.5
            color: osd.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.11)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                readonly property real pct: String(osd.kind).toLowerCase() === "mute"
                    ? 0.0
                    : Math.max(0, Math.min(100, osd.value)) / 100.0
                width: Math.max(pct > 0 ? 5 : 0, parent.width * pct)
                radius: 2.5
                color: osd.isDark ? "#DCE1EC" : "#2D3240"

                Behavior on width {
                    NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                }
            }
        }

        // Mode label fallback (proxy / theme / scheduler / dnd)
        Text {
            visible: !osd.showBar
            Layout.fillWidth: true
            text: osd.label
            color: osd.textPrimary
            font.family: osd.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        Text {
            visible: text.length > 0
            Layout.minimumWidth: visible ? 34 : 0
            horizontalAlignment: Text.AlignRight
            text: osd.displayValue()
            color: osd.textPrimary
            font.family: osd.monoFont
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }
}
