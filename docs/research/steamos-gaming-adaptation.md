# SteamOS 3.6/3.7+ 游戏适配调研与 NukaOS 落地评估

> 目标：在保持 NukaOS 轻量级 AI-Native 开发工作站定位与精简基础 ISO 体积的前提下，系统梳理 SteamOS 3.6/3.7+ 的核心游戏优化能力，明确哪些零开销底座直接内置、哪些重型组件通过 `nuka-gaming` 按需启用、以及哪些特性刻意不照搬。

## 1. SteamOS 关键游戏适配拆解与 NukaOS 对比矩阵

| 优化维度 | SteamOS 3.6/3.7+ 实现 | NukaOS 现状 | 本次决策与落地路径 |
|---|---|---|---|
| **内核与调度器** | 定制 `linux-neptune` + `scx_lavd` 延迟感知调度器、高频率帧同步 | `linux-cachyos` + `scx-scheds` + `nuka-schedd`（游戏场景已映射 `scx_lavd`） | **已内置并增强**：扩展 `nuka-schedd` 游戏进程/窗口识别（`steam_app_*`、`gamescope`、Lutris/Heroic/Bottles、Proton、主流模拟器），并修正 `scxctl switch` 失败回退 `scxctl start`。 |
| **Wine/Proton 同步原语 (`ntsync`)** | Linux 6.14+ `ntsync` 驱动替代 fsync/esync，大幅降低 Windows 多线程同步开销 | 未默认加载 `ntsync` 与设备权限 | **零开销内置**：新增 `system/modules-load/nuka-gaming.conf` 自动加载 `ntsync`，新增 `system/udev/71-nuka-gaming.rules` 放行 `/dev/ntsync` (`0666`)。 |
| **大内存映射与 Split-Lock 调优** | `vm.max_map_count = 2147483642`（修复 AAA / DX12 / Proton 闪退），`kernel.split_lock_mitigate = 0`（消除 Windows 游戏锁总线微卡顿） | 未配置（默认 65530 / 1） | **零开销内置**：写入 `system/sysctl/99-nuka-workstation.conf`，开机零内存开销，兼顾开发与游戏。 |
| **合成器低延迟与 Tearing / VRR** | Gamescope 独占全屏 Direct Scanout、VRR、允许 Tearing、禁用特效与息屏 | Hyprland 原配置未开 `allow_tearing`，且 `SDL_VIDEODRIVER=wayland` 会导致部分 X11 游戏黑屏 | **零开销内置**：在 `dotfiles/hypr/hyprland.lua` 开启 `general.allow_tearing = true`（仅对匹配游戏窗口通过 `immediate = true` 按需放行）、设置 `SDL_VIDEODRIVER = "wayland,x11"`、为游戏窗口自动关闭 `blur`/`shadow`/`anim`/`rounding` 并启用 `idle_inhibit = "fullscreen"`。 |
| **手柄即插即用 (`uaccess`)** | 内置完整 Steam / DualSense / DualShock / Xbox / Switch / 8BitDo udev 规则，免 root 访问 HIDRAW/陀螺仪/触觉 | 仅依赖系统默认规则，非 root 下 Steam Input 陀螺仪与部分蓝牙手柄受限 | **零开销内置**：在 `system/udev/71-nuka-gaming.rules` 补全 Valve / Sony / Microsoft / Nintendo / 8BitDo / Logitech / HORI `TAG+="uaccess"` 规则。 |
| **音频低延迟与 ZRAM** | PipeWire + WirePlumber + ZRAM 压缩交换 | 已内置 PipeWire + zstd ZRAM + `vm.swappiness=150` | **已有对等能力**，无需重复引入。 |
| **32 位库 (`[multilib]`) + Vulkan + Steam + Gamescope + GameMode + MangoHud** | 预装 32-bit Mesa/RADV/Vulkan、Steam、Gamescope、MangoHud（占用 ~1.5–2.5 GB） | 基础 ISO 刻意不启用 `[multilib]` 以控制镜像大小 | **按需一键开启**：新增 `tools/nuka-gaming` CLI（`nuka-gaming status` / `nuka-gaming enable [--with-session]` / `nuka-gaming launch [--gamescope] [--mangohud] -- <cmd>`），自动开启 `[multilib]` 并按本机 Intel/AMD/NVIDIA 显卡精准安装 `lib32-vulkan-*` + Steam + Gamescope + GameMode + MangoHud。 |
| **专属 Gamescope 会话（类掌机 Gaming Mode）** | 默认启动进 Gamescope Big Picture，桌面模式需手动切换 | 默认进 Hyprland 工作站桌面 | **可选附加**：`nuka-gaming enable --with-session` 可选向 SDDM 写入 `NukaOS Gaming Session (Gamescope)` 会话项，登录时按需切换，不影响工作站日常体验。 |
| **A/B 只读根分区（Immutable RootFS）** | 只读根分区 + A/B 镜像更新 | Btrfs + Snapper + Limine 快照回滚 + `nuka-guardd` 事务锁 | **刻意不照搬**：开发者工作站需要自由 `pacman`/本地自举开发，Btrfs+Snapper+Limine 兼顾原子回滚与可写灵活性。 |
| **掌机专属硬件控制（TDP 滑块 / 风扇曲线 / 帧率上限）** | Steam Deck EC 硬件专属接口 | 面向通用 x86_64 笔记本/台式机 | **暂不引入**：不同主板 EC 差异大，后续仅在需要时通过 `power-profiles-daemon` 与 Gamescope `-r` 帧限参数覆盖。 |

## 2. 用户使用方式

1. **开箱即得的零开销底座**（所有 NukaOS 机器默认具备）：
   - `vm.max_map_count = 2147483642` + `kernel.split_lock_mitigate = 0`
   - Linux 6.14+ `/dev/ntsync` 自动加载与权限放行
   - 主流有线/蓝牙游戏手柄 `uaccess` 免 root 访问
   - Hyprland 游戏窗口低延迟直通（`immediate`、`no_blur`、`no_shadow`、`no_anim`、`idle_inhibit = "fullscreen"`）+ `SDL_VIDEODRIVER = "wayland,x11"`
   - `nuka-schedd` 自动在游戏运行时切换 `scx_lavd` + `performance`
2. **需要玩 Steam / Proton / 32-bit 游戏时按需开启**：
   ```bash
   nuka-gaming status                  # 检查当前系统游戏就绪状态
   nuka-gaming enable                  # 自动创建 Snapper 快照、启用 [multilib] 并按显卡安装 32 位 Vulkan + Steam + Gamescope + GameMode + MangoHud
   nuka-gaming enable --with-session   # 同上，并额外安装 SDDM 下的 Gamescope Big Picture 会话
   nuka-gaming launch --gamescope --mangohud -- %command%   # 作为 Steam 启动选项或命令行游戏封装器
   ```
