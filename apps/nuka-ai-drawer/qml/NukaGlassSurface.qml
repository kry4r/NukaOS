import QtQuick

// NukaOS Pure Solid-Tone Architectural Frosted Matte Surface (纯色微磨砂材质)
// - Flat, high-craft satin etched glass without distracting wallpaper image baking inside windows
// - Uses clean translucent solid-tone satin base + ultra-fine matte frost grain + crisp 1px etched rim
// - Optional bottom-up progressive depth veil; zero per-frame blur shaders, ~0% CPU/GPU overhead
Item {
    id: glass

    property bool isDark: true
    // Kept for backwards property compatibility; pure solid-tone frost is now default
    property string mip4Url: ""
    property string mip8Url: ""
    property string mip16Url: ""
    property string gaussianUrl: ""
    property real stageWidth: 1280
    property real stageHeight: 720
    property real offsetX: 0
    property real offsetY: 0
    property real weight4: 0.14
    property real weight8: 0.34
    property real pyramidOpacity: 0.0

    // Crisp architectural geometry (supports uniform or per-corner radii)
    property real radius: 10
    property real topLeftRadius: -1
    property real topRightRadius: -1
    property real bottomRightRadius: -1
    property real bottomLeftRadius: -1

    // Pure solid-tone frosted matte palette (satin translucent on desktop, crisp & non-macOS)
    property color veilColor: isDark ? "#101016" : "#F8F7F4"
    property real veilOpacity: isDark ? 0.84 : 0.86
    property real grainOpacity: isDark ? 0.022 : 0.018

    // Crisp 1px etched architectural borders
    property bool showBorder: true
    property color borderColor: isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)
    property bool showTopHairline: true
    property color topHairlineColor: isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.68)

    // Optional bottom-up progressive satin grounding ramp
    property bool progressiveBottom: false
    property real progressiveHeightRatio: 0.34
    property real progressiveStrength: 0.14

    function requestRepaint() {
        canvas.requestPaint()
    }

    onIsDarkChanged: requestRepaint()
    onRadiusChanged: requestRepaint()
    onTopLeftRadiusChanged: requestRepaint()
    onTopRightRadiusChanged: requestRepaint()
    onBottomRightRadiusChanged: requestRepaint()
    onBottomLeftRadiusChanged: requestRepaint()
    onVeilColorChanged: requestRepaint()
    onVeilOpacityChanged: requestRepaint()
    onGrainOpacityChanged: requestRepaint()
    onShowBorderChanged: requestRepaint()
    onBorderColorChanged: requestRepaint()
    onShowTopHairlineChanged: requestRepaint()
    onTopHairlineColorChanged: requestRepaint()
    onProgressiveBottomChanged: requestRepaint()
    onProgressiveHeightRatioChanged: requestRepaint()
    onProgressiveStrengthChanged: requestRepaint()
    onWidthChanged: requestRepaint()
    onHeightChanged: requestRepaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        smooth: true
        renderStrategy: Canvas.Cooperative

        function roundedPath(ctx, x, y, w, h, tl, tr, br, bl) {
            var maxR = Math.min(w * 0.5, h * 0.5)
            tl = Math.max(0, Math.min(tl, maxR))
            tr = Math.max(0, Math.min(tr, maxR))
            br = Math.max(0, Math.min(br, maxR))
            bl = Math.max(0, Math.min(bl, maxR))
            ctx.beginPath()
            ctx.moveTo(x + tl, y)
            ctx.lineTo(x + w - tr, y)
            if (tr > 0) ctx.quadraticCurveTo(x + w, y, x + w, y + tr)
            ctx.lineTo(x + w, y + h - br)
            if (br > 0) ctx.quadraticCurveTo(x + w, y + h, x + w - br, y + h)
            ctx.lineTo(x + bl, y + h)
            if (bl > 0) ctx.quadraticCurveTo(x, y + h, x, y + h - bl)
            ctx.lineTo(x, y + tl)
            if (tl > 0) ctx.quadraticCurveTo(x, y, x + tl, y)
            ctx.closePath()
        }

        function rgbaStr(col, alpha) {
            var r = Math.round(col.r * 255)
            var g = Math.round(col.g * 255)
            var b = Math.round(col.b * 255)
            var a = Math.max(0, Math.min(1, alpha))
            return "rgba(" + r + "," + g + "," + b + "," + a.toFixed(4) + ")"
        }

        onPaint: {
            var w = width
            var h = height
            if (w <= 0 || h <= 0) return

            var ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, w, h)

            var tl = glass.topLeftRadius >= 0 ? glass.topLeftRadius : glass.radius
            var tr = glass.topRightRadius >= 0 ? glass.topRightRadius : glass.radius
            var br = glass.bottomRightRadius >= 0 ? glass.bottomRightRadius : glass.radius
            var bl = glass.bottomLeftRadius >= 0 ? glass.bottomLeftRadius : glass.radius

            ctx.save()
            roundedPath(ctx, 0, 0, w, h, tl, tr, br, bl)
            ctx.clip()

            // 1. Pure Solid-Tone Translucent Frosted Matte Base (subtle vertical calm, zero glossy flare)
            var baseOp = Math.max(0.15, Math.min(0.98, glass.veilOpacity))
            var baseGrad = ctx.createLinearGradient(0, 0, 0, h)
            baseGrad.addColorStop(0.0, rgbaStr(glass.veilColor, Math.max(0.0, baseOp - 0.02)))
            baseGrad.addColorStop(1.0, rgbaStr(glass.veilColor, Math.min(0.98, baseOp + 0.03)))
            ctx.fillStyle = baseGrad
            ctx.fillRect(0, 0, w, h)

            // 2. Subtle Frosted Ceramic / Acid-Etched Micro-Texture (deterministic low-cost stipple)
            var gA = glass.grainOpacity
            if (gA > 0.002) {
                var lightTone = glass.isDark ? "rgba(255,255,255," + gA.toFixed(4) + ")" : "rgba(20,20,28," + gA.toFixed(4) + ")"
                var darkTone = glass.isDark ? "rgba(0,0,0," + (gA * 1.1).toFixed(4) + ")" : "rgba(255,255,255," + (gA * 1.4).toFixed(4) + ")"
                var step = 6
                var seed = 1337
                ctx.fillStyle = lightTone
                for (var gy = 1; gy < h; gy += step) {
                    for (var gx = 1; gx < w; gx += step) {
                        seed = (seed * 1664525 + 1013904223) & 0x7fffffff
                        var jx = gx + (seed & 3)
                        var jy = gy + ((seed >> 2) & 3)
                        if ((seed & 15) < 5) {
                            ctx.fillRect(jx, jy, 1, 1)
                        }
                    }
                }
                ctx.fillStyle = darkTone
                seed = 7331
                for (var gy2 = 2; gy2 < h; gy2 += step) {
                    for (var gx2 = 2; gx2 < w; gx2 += step) {
                        seed = (seed * 1664525 + 1013904223) & 0x7fffffff
                        var jx2 = gx2 + (seed & 3)
                        var jy2 = gy2 + ((seed >> 2) & 3)
                        if ((seed & 15) < 4) {
                            ctx.fillRect(jx2, jy2, 1, 1)
                        }
                    }
                }
            }

            // 3. Optional Bottom-Up Progressive Grounding Veil (smoothstep 5-stop ramp)
            if (glass.progressiveBottom && glass.progressiveHeightRatio > 0.01) {
                var bandH = Math.max(24, h * glass.progressiveHeightRatio)
                var y0 = h - bandH
                var progGrad = ctx.createLinearGradient(0, y0, 0, h)
                var s = Math.max(0, Math.min(0.65, glass.progressiveStrength))
                var toneCol = glass.isDark ? Qt.rgba(0.03, 0.03, 0.05, 1) : Qt.rgba(0.88, 0.875, 0.86, 1)
                progGrad.addColorStop(0.00, rgbaStr(toneCol, 0.0))
                progGrad.addColorStop(0.28, rgbaStr(toneCol, s * 0.18))
                progGrad.addColorStop(0.58, rgbaStr(toneCol, s * 0.52))
                progGrad.addColorStop(0.82, rgbaStr(toneCol, s * 0.84))
                progGrad.addColorStop(1.00, rgbaStr(toneCol, s))
                ctx.fillStyle = progGrad
                ctx.fillRect(0, y0, w, bandH)
            }

            // 4. Restrained 1px Flat Architectural Top Edge Hairline (zero glossy shine)
            if (glass.showTopHairline && w > 12) {
                var insetL = Math.max(1, tl * 0.7)
                var insetR = Math.max(1, tr * 0.7)
                ctx.fillStyle = rgbaStr(glass.topHairlineColor, glass.topHairlineColor.a)
                ctx.fillRect(insetL, 1, Math.max(0, w - insetL - insetR), 1)
            }

            ctx.restore()

            // 5. Crisp 1px Etched Outer Border
            if (glass.showBorder) {
                ctx.save()
                roundedPath(ctx, 0.5, 0.5, w - 1, h - 1, Math.max(0, tl - 0.5), Math.max(0, tr - 0.5), Math.max(0, br - 0.5), Math.max(0, bl - 0.5))
                ctx.strokeStyle = rgbaStr(glass.borderColor, glass.borderColor.a)
                ctx.lineWidth = 1
                ctx.stroke()
                ctx.restore()
            }
        }

        Component.onCompleted: requestPaint()
    }
}
