// Default fallback palette (overwritten at runtime by `nuka-theme apply`)
pragma Singleton
import QtQuick

QtObject {
    readonly property string mode: "dark"
    readonly property bool isDark: true

    readonly property color bgStart: "#08080A"
    readonly property color bgMid: "#141418"
    readonly property color bgEnd: "#24242C"
    readonly property color surface0: "#0B0B0F"
    readonly property color surface1: "#14141A"
    readonly property color surface2: "#1E1E26"
    readonly property color edgeHighlight: "#2C2C36"

    readonly property color goldPrimary: "#D4AF37"
    readonly property color goldLow: "#9A7412"
    readonly property color goldMid: "#D4AF37"
    readonly property color goldHigh: "#F1D882"

    readonly property color textPrimary: "#F2F2F4"
    readonly property color textSecondary: "#C8C8D2"
    readonly property color textMuted: "#8A8A98"

    readonly property color statusOk: "#46AE6B"
    readonly property color statusWarn: "#E2B544"
    readonly property color statusDanger: "#D96B6B"

    readonly property string fontSans: "Inter"
    readonly property string fontMono: "JetBrains Mono"
    readonly property int fontSizeBase: 12
    readonly property int radiusSm: 6
    readonly property int radiusMd: 10
    readonly property int radiusLg: 12
    readonly property real panelOpacity: 0.94
    readonly property int animDurationMs: 160
}
