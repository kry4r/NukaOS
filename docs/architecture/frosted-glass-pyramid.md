# NukaOS Multi-Scale Frosted Glass & Progressive Blur Architecture

## 1. Design Goal

Deliver Apple macOS / VisionOS-caliber **Frosted Acrylic Glass (磨砂玻璃)** and **Bottom-Up Progressive Blur (自底向上渐变模糊)** across NukaOS (SDDM, Quickshell HUD, AI Drawer, Settings, Files, Mail, OOBE, Approval UI) with **minimal CPU/GPU/VRAM overhead**, working seamlessly on both bare-metal GPUs and virtualized / software renderers (`VMware SVGA`, `LLVMpipe`, `QT_QUICK_BACKEND=software`).

## 2. Why Full-Resolution Real-Time Blur Bottlenecks

| Method | Per-Frame Cost (1080p) | VRAM Overhead | Software/VM Safety |
|---|---|---|---|
| Direct 2D Gaussian ($R=32$) | ~1,024 taps/px (~2.1B ops/frame) | High | Unusable |
| Separable 2-Pass Gaussian ($R=32$) | ~64 taps/px + 2 full-res FBOs | ~16 MiB | Severe stutter |
| Hyprland Dual-Kawase (3 passes) | 6 full/half-res FBO passes | ~24 MiB | Freezes VMware SVGA |
| **NukaOS 4×/8×/16× Pyramid Blend** | **0 blur passes (3 bilinear reads)** | **~680 KiB total** | **60–120 FPS everywhere** |

## 3. Cascaded 4× / 8× / 16× Mipmap Pyramid

Generated offline for built-in wallpapers (`assets/logo/derive-assets.py` → `assets/wallpapers/glass/{obsidian,alabaster}/`) and baked asynchronously in ~20 ms whenever a user switches to a custom wallpaper (`tools/nuka-glass-bake` invoked by `branding/wallpapers/nuka-wallpaper-sync` → `~/.cache/nuka/glass/current/`):

1. Anti-alias pre-pass: $I_0 \xrightarrow{\text{Lanczos } 2\times} I_2$ ($960 \times 540$)
2. **4× Mip (`mip4.jpg`)**: $I_2 \xrightarrow{\text{Lanczos } 2\times, \; \sigma=1.15} M_4$ ($480 \times 270$, $1/16$ area, effective $\sigma_{\text{eff}} \approx 6.5\text{px}$)
3. **8× Mip (`mip8.jpg`)**: $M_4 \xrightarrow{\text{Lanczos } 2\times, \; \sigma=1.15} M_8$ ($240 \times 135$, $1/64$ area, effective $\sigma_{\text{eff}} \approx 16\text{px}$)
4. **16× Mip (`mip16.jpg`)**: $M_8 \xrightarrow{\text{Lanczos } 2\times, \; \sigma=1.15} M_{16}$ ($120 \times 67$, $1/256$ area, effective $\sigma_{\text{eff}} \approx 36\text{px}$)

Total pyramid pixel area is $\frac{1}{16} + \frac{1}{64} + \frac{1}{256} \approx \mathbf{8.2\%}$ of a single wallpaper (~20–30 KiB on disk, ~680 KiB decoded RGBA).

## 4. Uniform Gaussian Frosted Glass (Direct 3-Mip Interpolation)

A wide frosted-glass point spread function is synthesized as a convex sum of the three pre-filtered mip scales:

$$G_{\text{frost}} = w_4 \cdot \text{Bilinear}(M_4) + w_8 \cdot \text{Bilinear}(M_8) + w_{16} \cdot \text{Bilinear}(M_{16}), \qquad w_4 + w_8 + w_{16} = 1$$

In QML (`NukaGlassBackdrop.qml`), stacking three `Image { smooth: true }` layers with exact algebraic Porter-Duff `SrcOver` opacities reproduces this weighted sum with **zero custom shaders and zero FBO allocations**:

- Bottom layer (`mip16`): $\alpha_{16} = 1.0$
- Middle layer (`mip8`): $\alpha_8 = \dfrac{w_8}{1 - w_4}$
- Top layer (`mip4`): $\alpha_4 = w_4$

Optical material presets share the **exact same 3 textures** in memory:

| Preset | $(w_4, w_8, w_{16})$ | Target Surfaces |
|---|---|---|
| `bar` | `(0.44, 0.36, 0.20)` | Top Bar, Files/Settings Toolbars |
| `chrome` | `(0.22, 0.38, 0.40)` | Settings / Files / Mail Sidebars, ProxyPopup, ControlCenter |
| `deep` | `(0.10, 0.30, 0.60)` | SDDM Auth Card, AI Drawer, OOBE Card, Modals, Approval Card |

## 5. Bottom-Up Progressive Blur (Smoothstep Pyramid Ramp)

Instead of an expensive per-pixel variable-radius shader, progressive blur interpolates continuously across the 4 pyramid scales $(I_0, M_4, M_8, M_{16})$ along vertical progress $p(y) \in [0, 1]$ from top (clear) to bottom (deepest frost):

$$t_4(y) = \text{smoothstep}(0.00, 0.44, p), \quad t_8(y) = \text{smoothstep}(0.24, 0.74, p), \quad t_{16}(y) = \text{smoothstep}(0.52, 1.00, p)$$

$$C_1 = \text{lerp}(I_0, M_4, t_4), \quad C_2 = \text{lerp}(C_1, M_8, t_8), \quad C_{\text{prog}} = \text{lerp}(C_2, M_{16}, t_{16})$$

- **Full-screen backdrops (SDDM, OOBE)**: Rendered directly via `progressive-bottom.jpg`, keeping upper-screen typography razor-sharp while the lower horizon gently dissolves into soft atmospheric depth.
- **Floating glass panels (AI Drawer composer, Settings/Files scroll footer)**: Layered translucent bottom-up frost bands (`NukaProgressiveEdge`) gently deepen blur and specular density toward the lower edge.

## 6. Hybrid Compositor Strategy (Bare-Metal GPU vs. VM)

- **SDDM / Full-Screen Wallpaper Surfaces**: Always uses pixel-aligned `4×/8×/16×` pyramid refraction + `progressive-bottom.jpg` at 100% fidelity (zero compositor needed).
- **Bare-Metal GPU Desktop (Hyprland)**: Uses power-tuned Dual-Kawase blur (`passes = 2, size = 6, new_optimizations = true, ignore_opacity = true, popups = true`) behind translucent frosted windows/layers (`quickshell`, `rofi`, `nuka-ai-drawer`, `nuka-settings`, `nuka-files`, `nuka-mail`, `nuka-oobe`, `nuka-approval-ui`) so **moving windows behind chrome blur dynamically**, combined with glass specular rims and subtle progressive frost.
- **VM / Software Renderer (`IS_VM_OR_SW`)**: Keeps Hyprland compositor blur off (preventing VMware SVGA freezes) while QML glass surfaces activate the cached `4×/8×/16×` wallpaper pyramid underlay — preserving liquid frosted-glass craft at near-zero CPU cost.
