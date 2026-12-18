# Arch 定制发行版深度对标与 NukaOS 借鉴清单

> 对标对象：**Omarchy**（DHH / Basecamp，Arch + Hyprland + Quickshell）、**CachyOS**、**HyDE（Hyprdots）**、**end-4（`illogical-impulse`）**、**Archcraft**。
> 目标：在不破坏 NukaOS 轻量化（ISO ~1.1 GiB / 空闲内存 <1 GiB）和「AI 原生 + 自动分流 + 哑光黑金克制美学」定位的前提下，提炼高 ROI、可直接落地的工程与体验改进项。

---

## 1. 横向对比矩阵

| 维度 | Omarchy (v4.x Quattro) | CachyOS | HyDE / end-4 (`illogical-impulse`) | NukaOS（当前状态） |
|---|---|---|---|---|
| **定位哲学** | 开发者 "Omakase" 开箱即用，重终端 + 快捷键 + WebApp | 极致性能调度（x86-64-v3/v4、BORE/EEVDF 内核、`ananicy-cpp`、`sysctl`） | 极致视觉与桌效（Quickshell 全景总览、OCR 截屏、动态壁纸取色） | **AI 原生 + Mihomo 智能分流 + 哑光黑/白金克制美学 + 轻量化全栈自研** |
| **底层护栏** | Limine + Snapper 引导回滚 + Plymouth 品牌启动 | `cachyos-zram-generator` + `pacman` 自动清缓存 Hook + `uwsm` | 模块化 XDG 配置隔离，防更新覆盖用户配置 | Limine + 5 扁平 Btrfs 子卷 + Snapper + `nuka-guardd` AI 事务快照护栏 |
| **主题体系** | 预设多套社区主题包（Gruvbox/Solitude 等），CLI 统一切换 | 标准 KDE/Hyprland 配色 | `WallBash` / Material 壁纸自动取色 | **单源 Rust `nuka-theme`（WCAG AA 自动校验 + 24 个目标原子编译热重载 + 默认壁纸自适应切换）** |
| **网络与代理** | 无内置透明分流 | 无内置代理 | 无内置代理 | **原生 `nuka-proxy`（Mihomo TUN + Clash YAML 无损导入 + 链式代理 + 按 AI Harness 独立分流）** |
| **AI 原生集成** | 预置懒加载 CLI Agent 入口（Claude/Codex/OpenCode/Copilot）+ 本地模型入口 | 无 | 侧栏 Gemini/Ollama 对话 + 划词/圈选搜索 | **`nuka-ai-hub` 本机动态探测 + Token/费用看板 + Profile 切换 + `nuka-mcp` 系统级控制面** |
| **原生应用生态** | Neovim + Lazygit + Btop + WebApps（Chrome 独立无框窗口）+ Cliamp | 标准社区应用 | 社区 GTK/Qt 应用 | **自研 Arke 风格 `Nuka Files`、`Nuka Mail`、`Nuka Settings`、`Nuka OOBE` + 定制皮肤 `Zen Browser`** |
| **硬件与生物识别** | 一键开启指纹解锁（`fprintd` 覆盖锁屏/sudo/polkit） | 智能硬件驱动探测 + 游戏/功耗调优 | HiDPI / 字体微调 | **正交动态硬件探测（Intel Xe/AMD/NVIDIA/VM）+ 按硬件精选 `linux-firmware`（减重 400+ MiB）** |

---

## 2. 值得 NukaOS 借鉴的高价值改造清单（按优先级排序）

### P0 — 零膨胀、立竿见影的「系统级爽感」（建议优先做，体积几乎为 0）

1. **CachyOS 级桌面低延迟 `sysctl` 调优包（`/etc/sysctl.d/99-nuka-workstation.conf`，<2 KB）**
   - `vm.swappiness=10`、`vm.vfs_cache_pressure=50`、`vm.dirty_background_ratio=5`、`vm.dirty_ratio=10`（配合已有的 `zram-zstd`，切换大应用/AI 代理编译不卡顿）
   - `net.core.default_qdisc=fq_pie` + `net.ipv4.tcp_congestion_control=bbr`（直连与代理节点吞吐和尾延迟显著优化）
   - `fs.inotify.max_user_watches=524288` + `max_user_instances=1024`（开发项目/IDE/Quickshell/AI CLI 文件监听绝不报 `ENOSPC`）
2. **Pacman 自动维护 Hooks（借鉴 CachyOS，~2 KB）**
   - `90-nuka-paccache.hook`：每次安装/升级后自动 `paccache -rk2`，防止滚动更新把 `@pkg` 撑爆
   - `95-nuka-font-icon-cache.hook`：字体/图标包变更后自动刷新 `fc-cache` 和 `gtk-update-icon-cache`
3. **快捷键速查浮层（借鉴 Omarchy `Super + K` / HyDE Cheatsheet，~5 KB）**
   - 直接读取 `~/.config/hypr/hyprland.lua` + `user-overrides.lua` 的真实绑定，用液态磨砂玻璃浮层（Rofi 或 Quickshell 面板）实时展示并支持关键词模糊检索，新手和老手秒查所有快捷键。
4. **一键配置恢复与漂移自检（借鉴 Omarchy `omarchy reinstall configs` + HyDE 模块化隔离）**
   - `nuka-doctor` / `nuka-settings reset-config <module>`：对比 `/usr/share/nuka/defaults/` 与 `~/.config/`，一键带时间戳备份恢复损坏配置，同时完整保留 `user-overrides.lua` 与 `theme-overrides.toml`。

### P1 — 极高日常生产力，且体积克制（合计仅 ~10–25 MiB）

5. **一键指纹识别（借鉴 Omarchy `Setup > Security > Fingerprint`，`fprintd`，~2 MiB）**
   - 笔记本（Lunar Lake / Panther Lake / Ryzen H255）开箱体验质变：在 `Nuka Settings -> Input & Devices` 增加「指纹录入」入口，自动配置 PAM 覆盖 **Hyprlock 锁屏、`sudo`、Polkit 提权弹窗**（有指纹模块才显示，无硬件时自动隐藏）。
6. **截屏 OCR 识字直达剪贴板（借鉴 HyDE / end-4，~15 MiB）**
   - 绑定 `Super + Shift + O`：`grim -g "$(slurp)" - | tesseract stdin stdout -l chi_sim+eng | wl-copy` + SwayNC 提示，中英文代码/报错/图片文字框选即复制，和现有 `Super + Shift + S`（Satty 标注）完美互补。
7. **极简录屏胶囊（借鉴 Omarchy `omarec`，`wf-recorder` / `gpu-screen-recorder`，~3 MiB）**
   - 绑定 `Super + Shift + R` 选区/全屏录屏，录制期间 Quickshell 顶栏右侧自动浮现一个极简红点计时胶囊，点击即停并自动保存到 `~/Videos/Recordings/`。
8. **一键 WebApp 封装（借鉴 Omarchy `Install > Web App`，零额外运行库）**
   - 复用我们内置的 `Zen Browser` 独立 Profile / 无工具栏窗口，在 `Nuka Settings` 或 Rofi Actions 里输入 URL + 名称即可生成独立 `.desktop` 应用（如线性/Notion/飞书/微信网页版/ChatGPT），直接进 Rofi 搜索启动。
9. **桌面进程优先级守护（借鉴 CachyOS `ananicy-cpp` + 社区规则，~4 MiB）**
   - 编译大型 Rust/C++ 项目或跑本地推理时，自动抬高 `hyprland`、`quickshell`、`pipewire`、`mihomo`、`zen-browser` 的调度优先级，保证窗口动画、音频和代理零掉帧。

### P2 — 进阶可选项（按需通过「可选工具箱」按需安装，绝不塞进基础 ISO）

10. **语言运行时统一管理（借鉴 Omarchy 的 `mise`）**
    - 不预装笨重的多版本 JDK/Node/Python/Go，但在 `Nuka Settings -> Developer / AI` 提供可选安装 `mise` + `uv` + `lazygit`，保持基础系统极度干净。
11. **Hyprland 工作区窗口全景总览（借鉴 end-4 Quickshell Overview）**
    - 在现有 Quickshell 进程内增加一个轻量 `Super + Tab` 窗口缩略/工作区切换浮层，不引入额外常驻进程。
12. **UWSM 会话托管（借鉴 CachyOS）**
    - 将 Hyprland 启动迁移到 `uwsm start hyprland-uwsm.desktop`，让 systemd user session 的环境变量（包括刚刚加入的动态 Locale、IME、Theme）与桌面进程生命周期完全同步，退出登录零孤儿进程。

---

## 3. 明确「不借鉴」的反模式（守住 NukaOS 的护城河）

- **不预装重型全家桶**（如 LibreOffice、Obsidian、Chrome、Docker-Windows VM）：违背 NukaOS 轻量化铁律，需要时用户可自行 `pacman`/`yay` 或经可选面板按需装。
- **不做花哨的多套杂乱壁纸取色主题**：坚持 NukaOS 辨识度最高的 **Obsidian 黑 ↔ Alabaster 白 + 克制香槟金** 单一设计语言，不稀释品牌统一感。
- **不塞入重型侧边栏常驻聊天窗口**：保持 NukaOS「AI Harness 探测 + 分流 + MCP 控制面」的工程师原生路线，把屏幕留给真正的工作内容。
