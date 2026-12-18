# NukaOS 系统工程架构设计规格书与实施指南

> **版本**：`v1.0 Engineering Spec`（由 `v0.1 Draft` 深度技术审查与工程化细化升级）  
> **定位**：基于 Arch Linux 的个人极客主力开发机操作系统（单一 Monorepo 驱动，支持平滑扩展为公开分发版本）  
> **视觉基调**：**黑白灰阶渐变（Obsidian ↔ Alabaster Gradient）+ 金属香槟金点缀**  
> **品牌资产**：[nuka-logo.png](file:///D:/Softwares/codes/NukaOS/assets/logo/nuka-logo.png)  
> **硬件适配策略**：采用**通用底座 + 正交硬件能力动态探测**（不按机型/CPU 世代硬编码穷举静态 Profile），天然覆盖 Intel Lunar Lake/Panther Lake、AMD Ryzen 7 H 255 系列、传统 Intel/AMD/NVIDIA 独显与任意双卡/VM 组合；极少数特殊板卡补丁收敛到 `hardware/quirks.toml`

---

## 1. 架构审查修订日志与核心技术栈锁定

### 1.1 从 `v0.1 Draft` 升级至 `v1.0` 修复的 9 项关键工程缺陷

在将概念方案落地为可编码实施的工程规格前，针对真实 Linux 内核权限模型、Arch Linux 打包生态、Wayland 合成器与网络栈，识别并修正了以下 9 项高风险设计隐患：

| 级别 | 模块 | 原 `v0.1` 隐患 | 真实系统根因 | `v1.0` 工程修正方案 |
| :--- | :--- | :--- | :--- | :--- |
| **P0** | `nuka-indexd` | 以 `systemd --user` 运行并使用 `fanotify` 做全盘实时监听 | Linux 内核强制要求 `FAN_MARK_FILESYSTEM` / `FAN_MARK_MOUNT` 持有 `CAP_SYS_ADMIN`，非特权用户调用直接返回 `EPERM` | 拆分为双层权限隔离：极小系统服务 **`nuka-fswatchd`**（仅持 `CAP_SYS_ADMIN`+`CAP_DAC_READ_SEARCH`，只做路径事件过滤与按 UID 授权推送）+ 无特权用户服务 **`nuka-indexd`**（内存索引与查询）；容器/WSL2 自动降级为 `$HOME` 递归 `inotify` |
| **P0** | ESP & `mkinitcpio` | ESP 仅 1GB；未明确 `systemd` initramfs 与只读快照 overlay hook | 双内核（`linux`+`linux-lts`）+ fallback + `limine-snapper-sync` 快照内核副本易突破 1GB；且 `systemd` hook 下误用 `btrfs-overlayfs` 会导致构建失败 | ESP 扩容至 **2 GiB**（挂载 `/boot`）；锁定 `systemd` initramfs 栈与 **`sd-btrfs-overlayfs`**（由 `limine-mkinitcpio-hook` 提供），放在 `filesystems` 之后 |
| **P0** | 硬件包名 | 音频固件写为 `alsa-sof-firmware` | Arch Linux `extra` 仓库正确包名为 `sof-firmware`；且 2025/2026 Arch 将 `linux-firmware` 拆分为厂商子包 | 修正精确包清单：`sof-firmware`、`alsa-ucm-conf`、`linux-firmware-intel`、`linux-firmware-iwlwifi`（或 `linux-firmware` 元包）、`intel-ucode`、`vulkan-intel`、`lib32-vulkan-intel`、`intel-media-driver` |
| **P0** | `nuka-proxy` + Mihomo | 仅授 `CAP_NET_ADMIN` + `CAP_NET_BIND_SERVICE`，未定义 DNS/Docker/进程分流权限与 Socket 安全 | TUN 进程名分流读取 `/proc/<pid>/fd` 需 `CAP_DAC_READ_SEARCH`；`external-controller-unix` 会跳过 HTTP Secret；`fake-ip` 易与 `systemd-resolved`/Docker 网桥回环冲突 | 补齐最小能力集（`CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_DAC_READ_SEARCH`）；`/run/nuka-proxy` 目录权限 `0750` 属 `nuka-proxy` 组；明确 `systemd-resolved` + `nftables` + Docker (`172.16.0.0/12`) / Tailscale (`100.64.0.0/10`) 排除规则 |
| **P0** | `nuka-mcp` & 特权护栏 | 未定义无特权 AI/GUI 如何免卡死调用 root 级 `snapper`/`pacman`/`limine-snapper-sync` | 无交互 TTY 下 `sudo` 会阻塞失败；配置 `NOPASSWD: ALL` 则是高危提权漏洞 | 新增单一审计面特权守护进程 **`nuka-guardd`**（System D-Bus `org.nukaos.Guard1` + Polkit 细粒度策略 + 全局事务锁 `/run/nuka-guard/tx.lock`），所有高危写操作强制走「白名单校验 → 锁 → 前置快照 → 执行 → 审计」 |
| **P1** | `nuka-installer` | 模糊依赖外部 `archinstall` Python CLI | `archinstall` JSON Schema 与 CLI 参数跨版本频繁变动，且对 Limine + 精确 Btrfs 子卷 + `sd-btrfs-overlayfs` 支持滞后 | 放弃耦合 `archinstall`，由 `nuka-installer` 同仓提供确定性 Rust 执行器 **`nuka-install-core`**，封装稳定底层工具（`sgdisk`/`cryptsetup`/`mkfs.btrfs`/`pacstrap`/`genfstab`/`arch-chroot`/`limine`）并支持 `--dry-run` |
| **P1** | Caelestia Polkit | 假设纯 Quickshell QML 承担 Polkit 认证代理 | Quickshell 原生无稳定内置 Polkit C++ 认证绑定，Caelestia 上游实际通过独立 Polkit Agent 完成提权认证 | 采用 Hyprland 官方 **`hyprpolkitagent`**（Qt6/QML 驱动，通过 `systemd --user` 自启，自动继承 `nuka-theme` Qt6/Kvantum 黑白金配色） |
| **P1** | Phase 3 工程量与 GPUI 风险 | `nuka-ui`、`nuka-files`、`nuka-settings` 捆绑在一个阶段交付，且 `gpui` Wayland pre-1.0 风险未设门禁 | 一次性并行开发两大原生 GUI 应用易导致长期不可交付；Wayland IME/DnD/分数缩放可能遇到上游 Bug | 在 Phase 3.0 设立 **72 小时 Wayland 冒烟门禁（Go/No-Go Gate）**，并将 Phase 3 拆分为 **Wave 3A（`nuka-ui` + `nuka-settings` 含代理页）** 与 **Wave 3B（`nuka-fswatchd`/`nuka-indexd` + `nuka-files` + Walker 索引接入）** |
| **P1** | 自建 Pacman 源托管 | 在 GitHub Releases/Pages 与 Cloudflare R2 间未决 | GitHub Releases 对 `nuka.db.tar.zst` 频繁覆盖存在 CDN 缓存与资产名限制，且大包构建触发速率限制 | 锁定 **Cloudflare R2（主推荐，S3 兼容原子上传 + 零出站流量费 + 独立域名）**，并保留 **GitHub Pages/Releases（Phase 0 零成本起步冷启动备选）**，仓库目录结构完全一致可无缝迁移 |

---

### 1.2 全栈最终技术选型总览

| 层级 | 模块 | 精确选型（包 / Crate / 协议） | 进程模型与权限 |
| :--- | :--- | :--- | :--- |
| **L0 交付** | 镜像与软件源 | `archiso` (`releng`) + GPG 签名 `[nuka]` Pacman 源（Cloudflare R2 / GH Pages）+ GitHub Actions (`archlinux:base-devel` 特权容器) | CI 离线构建 + `nuka-keyring` 公钥托管 |
| **L0 安装** | 安装器 & OOBE | **`nuka-installer`**（Rust `ratatui` + `crossterm` TUI）+ **`nuka-install-core`**（确定性 Rust 装机引擎）；首启 **`nuka-oobe`**（GPUI） | Live ISO 下 `root` 运行；OOBE 用户会话一次性运行 |
| **L1 引导** | 引导与快照闭环 | **Limine** + `limine-mkinitcpio-hook` + `limine-snapper-sync` + **Btrfs** + **Snapper** + `snap-pac` + `sd-btrfs-overlayfs` + **Plymouth** | 内核/Initramfs + `systemd` 服务与 ALPM Hook |
| **L1 身份** | 登录与品牌 | **SDDM**（Qt6 QML 黑白金主题）+ `nuka-branding`（`/etc/os-release` + `99-nuka-branding.hook`）+ **Fastfetch**（Kitty Graphics + ASCII 回退） | `sddm.service` 系统服务 |
| **L2 桌面** | 合成器与外壳 | **Hyprland** + **`nuka-shell`**（裁剪 Caelestia Quickshell QML）+ **`hyprpolkitagent`** + `xdg-desktop-portal-hyprland` + `xdg-desktop-portal-gtk` | `systemd --user` 图形会话目标 |
| **L3 搜索** | 独立全局启动器 | **Walker**（GTK4 Layer-Shell 前端）+ **Elephant**（Protobuf/UDS Provider 后台）+ `nuka-files`/`nuka-actions` 自定义 Provider | `elephant.service`（`systemd --user`） |
| **L4 终端** | 终端、Shell 与输入法 | **Ghostty** + **Zsh**（`antidote` 静态缓存 `<50ms` + **Starship** + `fzf`/`zoxide`/`eza`/`bat`/`fd`/`rg`/`delta`）+ **Fcitx5 + Rime（雾凇拼音）** | 用户会话；Wayland `text-input-v3` 原生上屏 |
| **L5 索引** | 全局实时文件索引 | **`nuka-fswatchd`**（Linux `fanotify` 挂载监听）+ **`nuka-indexd`**（FST/Trigram 内存索引 + `redb` 持久化 + UDS 服务） | 系统最小权服务（`CAP_SYS_ADMIN`）+ 用户无特权索引服务 |
| **L5 文件** | 自研文件管理器 | **`nuka-files`**（Rust + `gpui` + `gpui_platform` `wayland` + 共享 **`nuka-ui`** + Tokio 异步线程池 + `zbus` `udisks2`） | 用户无特权 GUI 进程 |
| **L6 视觉** | 单源主题系统 | **`nuka-theme`**（Rust + `toml` + `minijinja` + `csscolorparser` WCAG 校验 + 10 端原子编译与热重载） | 用户 CLI；SDDM/Limine 经 `nuka-guardd` 同步 |
| **L7 设置** | 原生系统设置中心 | **`nuka-settings`**（Rust + GPUI + `nuka-ui` + `zbus` D-Bus + PipeWire CLI/libpipewire + Hyprland IPC） | 用户无特权 GUI；系统写操作经 `nuka-guardd` / Polkit |
| **L7 代理** | 系统级代理与分流 | **`nuka-proxy`**（Rust 订阅清洗 & 规则编译器）+ **`mihomo`**（TUN `mixed` 栈 + `external-controller-unix`） | `nuka-mihomo.service`（专用 `nuka-proxy` 用户 + 4 项最小 Capabilities） |
| **L8 AI** | AI-Native 控制面 | **`nuka-mcp`**（Rust 官方 **`rmcp`** SDK `stdio` Server + `schemars`）+ **`nuka-guardd`**（D-Bus 特权事务与快照护栏）+ `/etc/nuka/AGENTS.md` | `nuka-mcp` 用户级无特权；`nuka-guardd` 系统级白名单执行 |

---

## 2. 系统分层全景架构、进程拓扑与特权边界

### 2.1 分层全景与通信拓扑

```mermaid
flowchart TB
    subgraph L0["Layer 0: 构建交付与安装基础设施"]
        GHA["GitHub Actions (Arch 特权容器)"] --> R2["[nuka] GPG 签名 Pacman 源 (R2 / GH Pages)"]
        GHA --> ISO["NukaOS-x86_64.iso (archiso releng)"]
        ISO --> INST["nuka-installer (ratatui TUI) -> nuka-install-core (Rust 10阶段执行器)"]
    end

    subgraph L1["Layer 1: 硬件、引导与防炸机快照闭环"]
        HW["正交动态硬件探测 (sysfs DRM 自发现 + CPU/GPU/形态组合)<br/>通用兼容 Intel Xe/i915 · AMD RDNA3(R7 H 255) · NVIDIA · VM · 双系统"]
        LIM["Limine Bootloader (2GiB ESP /boot + 黑金主题)"]
        INIT["mkinitcpio (systemd + kms + plymouth + sd-encrypt + sd-btrfs-overlayfs)"]
        BTRFS["Btrfs (@ / @home / @snapshots / @pkg / @log) + Snapper + snap-pac"]
        SDDM["SDDM (Qt6 QML 黑白金登录界面)"]
        HW --> LIM --> INIT --> SDDM
        BTRFS <-->|"limine-snapper-sync"| LIM
    end

    subgraph L2["Layer 2: Hyprland 桌面与交互外壳 (User Session)"]
        HYPR["Hyprland (Wayland Compositor)"]
        SHELL["nuka-shell (Caelestia Quickshell QML 裁剪版)"]
        POLKIT["hyprpolkitagent (Qt6 提权认证弹窗)"]
        WALKER["Walker + Elephant (Protobuf/UDS 全局搜索)"]
        TERM["Ghostty + Zsh + Starship + Fcitx5/Rime"]
        SDDM --> HYPR
        HYPR --- SHELL
        HYPR --- POLKIT
        HYPR --- WALKER
        HYPR --- TERM
    end

    subgraph L3["Layer 3: Rust 原生生态与主题中枢 (User Session)"]
        CORE["nuka-core (Schema / Paths / IPC Codec / Errors)"]
        UI["nuka-ui (Rust + GPUI 黑白渐变+金色组件库)"]
        THEME["nuka-theme (单源 Token 编译器 + 10端热重载)"]
        FILES["nuka-files (GPUI 异步文件管理器)"]
        INDEXD["nuka-indexd (FST/Trigram 内存索引 + redb)"]
        SETTINGS["nuka-settings (GPUI 系统设置 + 代理分流页)"]
        PROXYCLI["nuka-proxy (订阅清洗 + 规则编译器)"]
        UI --> FILES
        UI --> SETTINGS
        FILES <-->|"UDS indexd.sock"| INDEXD
        WALKER <-->|"Elephant Provider -> indexd.sock"| INDEXD
        SETTINGS <--> PROXYCLI
        THEME --> HYPR
        THEME --> SHELL
        THEME --> UI
    end

    subgraph L4["Layer 4: 系统特权与网络后台服务 (System Services / 最小权限隔离)"]
        FSWATCH["nuka-fswatchd (CAP_SYS_ADMIN + CAP_DAC_READ_SEARCH)<br/>fanotify 全盘变更过滤推送"]
        MIHOMO["nuka-mihomo.service (nuka-proxy 用户 + 4 Capabilities)<br/>TUN mixed + /run/nuka-proxy/mihomo.sock"]
        GUARD["nuka-guardd (root / D-Bus org.nukaos.Guard1 + Polkit)<br/>全局事务锁 + 前置 Snapper 快照 + 白名单执行 + 审计"]
        FSWATCH -->|"UDS events.sock (SO_PEERCRED UID校验)"| INDEXD
        PROXYCLI <-->|"UDS mihomo.sock (0660)"| MIHOMO
        SHELL -. "顶栏状态与速切" .-> MIHOMO
        SETTINGS -->|"D-Bus + Polkit"| GUARD
        THEME -->|"sync-system"| GUARD
        GUARD --> BTRFS
    end

    subgraph L5["Layer 5: AI-Native 开放控制面"]
        AGENTS["CLI Agents (Claude Code / Codex / Gemini / OpenCode)"]
        SPEC["/etc/nuka/AGENTS.md + 声明式配置"]
        MCP["nuka-mcp (Rust rmcp stdio Server + Write-Guard)"]
        AGENTS --> SPEC
        AGENTS <-->|"JSON-RPC stdio"| MCP
        MCP --> THEME
        MCP --> PROXYCLI
        MCP --> HYPR
        MCP -->|"D-Bus org.nukaos.Guard1"| GUARD
    end
```

### 2.2 权限分层与 IPC 安全边界矩阵

NukaOS 遵循**「普通桌面与 AI 全程零 Root，特权操作收敛到三个最小审计面系统服务」**的架构铁律：

| 服务/进程 | 运行身份 | 能力集 / 提权机制 | 监听端点与访问控制 | 职责红线（禁止越界） |
| :--- | :--- | :--- | :--- | :--- |
| **`nuka-fswatchd`** | `root`（`systemd` 沙箱加固） | `CAP_SYS_ADMIN`, `CAP_DAC_READ_SEARCH`（只读挂载视图） | `/run/nuka-fswatch/events.sock` (`0666`，连接时通过 `SO_PEERCRED` 读取对端 `uid/gid`，逐路径做 `access()` 权限过滤) | 严禁读取文件内容、严禁写磁盘、严禁把无权访问目录的路径推送给普通用户 |
| **`nuka-mihomo.service`** | 系统用户 `nuka-proxy:nuka-proxy` | `CAP_NET_ADMIN`, `CAP_NET_BIND_SERVICE`, `CAP_NET_RAW`, `CAP_DAC_READ_SEARCH` | `/run/nuka-proxy/mihomo.sock` (`0660`, 目录 `/run/nuka-proxy` `0750`, 仅 `nuka-proxy` 组成员可连) | 禁止监听公网 API 端口；禁止无校验覆盖 `/etc/nuka/proxy/runtime.yaml` |
| **`nuka-guardd`** | `root`（`systemd` 系统服务） | System D-Bus `org.nukaos.Guard1` + Polkit 规则（`/usr/share/polkit-1/actions/org.nukaos.guard.policy`） | D-Bus System Bus + 全局事务锁 `/run/nuka-guard/tx.lock` | **不提供任意 raw shell 执行接口**；仅暴露强类型白名单方法；所有写操作强制前置 Snapper 快照并落盘 `/var/log/nuka/ai-audit.jsonl` |
| **`nuka-indexd`** | 当前登录用户（`systemd --user`） | 无特权 | `$XDG_RUNTIME_DIR/nuka/indexd.sock` (`0600`) | 仅索引当前用户有权读取的路径，严格遵守内存预算上限 |
| **`nuka-mcp`** | 当前登录用户（由 CLI Agent 拉起） | 无特权 | `stdin` / `stdout`（MCP JSON-RPC 2.0） | 写用户配置直接做备份+校验；写系统配置/服务/软件包必须通过 `nuka-guardd` |
| **`nuka-files` / `nuka-settings`** | 当前登录用户 | 无特权 | Wayland + D-Bus + UDS 客户端 | 全部重 IO/网络/缩略图任务在 Tokio 线程池完成，绝不阻塞 GPUI 渲染线程 |

### 2.3 Monorepo 目录规范与 Cargo Workspace 依赖拓扑

#### 仓库完整目录树（`D:\Softwares\codes\NukaOS`）

```text
NukaOS/
├── AGENTS.md                           # 仓库开发 & 系统级 AI 协作入口规范
├── Cargo.toml                          # Rust Workspace（resolver = "2"，集中 workspace.dependencies）
├── Cargo.lock                          # 严格锁定全部 crate（含 gpui / rmcp 精确版本）
├── rust-toolchain.toml                 # 锁定稳定版工具链（1.86+）与 clippy/rustfmt
├── docs/
│   └── ARCHITECTURE.md                 # 本工程架构设计规格书
├── assets/
│   ├── logo/
│   │   ├── nuka-logo.png               # 原始高分徽标
│   │   ├── nuka-logo.svg               # 精确矢量化母版（所有派生物的单一真源）
│   │   └── derive-assets.py            # 自动化资产派生脚本（PNG/Plymouth帧/ASCII/图标）
│   └── wallpapers/                     # 官方黑白渐变+极简金色 4K 壁纸
├── theme/
│   ├── tokens.toml                     # 单源 Design Tokens（暗/亮双模式 + 语义色 + 渐变 + 字阶）
│   └── templates/                      # minijinja 目标模板目录（hypr/qml/gpui/walker/ghostty/gtk/qt/fcitx5/sddm/limine）
├── hardware/                           # 仅存极少数可选板卡/面板补丁（不再按 CPU 型号穷举 Profile）
│   └── quirks.toml                     # 例如可选 AMD/Intel eDP PSR 防闪烁开关
├── crates/
│   ├── nuka-core/                      # 零 GUI 依赖的共享契约层（Config Schema / Paths / IPC Codec / Audit / Errors）
│   ├── nuka-theme/                     # 单源 Token 编译器、WCAG 校验器与 10 端热重载 CLI
│   ├── nuka-proxy/                     # 订阅清洗、规则模板编译器、Mihomo UDS 客户端、健康校验
│   ├── nuka-guardd/                    # 系统特权事务守护进程（D-Bus + Polkit + Snapper 护栏 + 审计）
│   ├── nuka-fswatchd/                  # 最小特权 fanotify 全盘事件过滤守护进程
│   ├── nuka-indexd/                    # 用户级内存 FST/Trigram 索引守护进程（支持 inotify 降级）
│   ├── nuka-mcp/                       # 基于 rmcp 的系统级 AI MCP Server + Write-Guard
│   ├── nuka-install-core/              # 确定性 10 阶段装机引擎（分区/LUKS2/Btrfs/pacstrap/Limine/Snapper）
│   ├── nuka-installer/                 # ratatui 黑金键盘 TUI（仅做交互与生成 InstallPlan）
│   ├── nuka-ui/                        # 共享 Rust + GPUI 黑白渐变+金色设计系统与基础组件库
│   ├── nuka-files/                     # Arke 风格异步 GPUI 文件管理器
│   ├── nuka-settings/                  # GPUI 原生系统设置中心（含代理分流一等模块）
│   └── nuka-oobe/                      # GPUI 首次进桌面个性化引导向导
├── shell/
│   ├── caelestia-nuka/                 # 裁剪黑金化 Quickshell (QML) 配置与定制模块
│   └── elephant-plugins/               # Elephant 自定义 Provider（nuka-files / nuka-actions）
├── branding/
│   ├── os-release/                     # os-release / lsb-release / issue / 99-nuka-branding.hook
│   ├── limine/                         # limine.conf 模板 + 黑金背景资源
│   ├── plymouth/                       # nuka-gold.plymouth + nuka-gold.script 动画脚本
│   ├── sddm/                           # sddm-theme-nuka (Qt6 QML)
│   └── fastfetch/                      # config.jsonc + Kitty/ASCII 自动探测包装器
├── dotfiles/
│   ├── hypr/                           # 模块化 Hyprland 配置
│   ├── walker/                         # Walker 配置与黑白金 GTK4 CSS
│   ├── ghostty/                        # Ghostty 配置与主题
│   ├── zsh/                            # .zshrc / .zshenv / plugins.txt / starship.toml
│   ├── fcitx5/                         # Fcitx5 + Rime 雾凇拼音 + nuka-gold 皮肤 + Ozone flags
│   └── gtk-qt/                         # GTK3/4 CSS + Kvantum SVG + qt6ct.conf
├── system/
│   ├── systemd/                        # 系统与用户 unit 文件（nuka-mihomo/nuka-guardd/nuka-fswatchd/nuka-indexd）
│   ├── polkit/                         # org.nukaos.guard.policy & 50-nuka-wheel.rules
│   ├── nftables/                       # /etc/nftables.d/50-nuka-proxy.nft
│   └── sysctl/                         # /etc/sysctl.d/90-nuka-base.conf（inotify watches/bbr/vm）
├── packages/                           # 自建 [nuka] 源的全部 PKGBUILD
│   ├── nuka-keyring/
│   ├── nuka-branding/
│   ├── nuka-boot-themes/
│   ├── nuka-system-services/           # 打包 systemd units + polkit + nftables + sysctl + profiles
│   ├── nuka-shell/
│   ├── nuka-dotfiles/
│   ├── nuka-cli-suite/                 # nuka-theme / nuka-proxy / nuka-guardd / nuka-fswatchd / nuka-indexd / nuka-mcp
│   ├── nuka-gui-suite/                 # nuka-files / nuka-settings / nuka-oobe（隔离重度 GPUI 编译依赖）
│   ├── nuka-installer/
│   └── nuka-meta/                      # 元包：一键将纯 Arch 转为完整 NukaOS
├── iso/                                # archiso releng 定制 Profile
│   ├── profiledef.sh
│   ├── pacman.conf
│   ├── packages.x86_64
│   ├── airootfs/
│   └── efiboot/
└── .github/
    └── workflows/
        ├── ci-rust.yml                 # PR 级 cargo fmt / clippy / test / schema 校验
        ├── build-repo.yml              # 增量构建变更 PKGBUILD + GPG 签名 + 发布到 R2 / Pages
        └── build-iso.yml               # 特权容器 mkarchiso + QEMU 无头启动冒烟验证 + Release
```

#### Cargo Workspace 依赖有向无环图（DAG）

> **拆包原则**：将无 GUI 依赖的 CLI/Daemon（`nuka-cli-suite`）与依赖 `gpui`/`wgpu` 的重型桌面应用（`nuka-gui-suite`）严格解耦，避免修改一行 `nuka-proxy` 代码触发 GPUI 重编；所有跨进程协议与配置模型单向依赖 `nuka-core`。

```mermaid
flowchart BT
    CORE["nuka-core<br/>(serde / schemars / thiserror / dirs / tracing)"]
    THEME["nuka-theme"] --> CORE
    PROXY["nuka-proxy"] --> CORE
    GUARD["nuka-guardd"] --> CORE
    GUARD --> THEME
    GUARD --> PROXY
    FSW["nuka-fswatchd"] --> CORE
    IDXD["nuka-indexd"] --> CORE
    MCP["nuka-mcp"] --> CORE
    MCP --> THEME
    MCP --> PROXY
    ICORE["nuka-install-core"] --> CORE
    INST["nuka-installer (ratatui)"] --> ICORE
    UI["nuka-ui (gpui + gpui_platform)"] --> CORE
    FILES["nuka-files"] --> UI
    FILES --> CORE
    SET["nuka-settings"] --> UI
    SET --> CORE
    SET --> THEME
    SET --> PROXY
    OOBE["nuka-oobe"] --> UI
    OOBE --> CORE
    OOBE --> THEME
    OOBE --> PROXY
```

#### `crates/nuka-core` 核心代码契约定义

`nuka-core` 是全系统的唯一类型真源，避免各 crate 间手写路径或重复定义协议：

```rust
// crates/nuka-core/src/paths.rs
use std::path::PathBuf;

pub struct NukaPaths;

impl NukaPaths {
    pub const SYSTEM_DEFAULTS_DIR: &'static str = "/usr/share/nuka/defaults";
    pub const SYSTEM_CONFIG_DIR: &'static str   = "/etc/nuka";
    pub const AGENTS_DOC_PATH: &'static str     = "/etc/nuka/AGENTS.md";
    pub const GUARD_LOCK_PATH: &'static str     = "/run/nuka-guard/tx.lock";
    pub const AUDIT_LOG_PATH: &'static str      = "/var/log/nuka/ai-audit.jsonl";
    pub const FSWATCH_SOCK: &'static str        = "/run/nuka-fswatch/events.sock";
    pub const MIHOMO_SOCK: &'static str         = "/run/nuka-proxy/mihomo.sock";

    /// 按优先级解析配置：~/.config/nuka/<rel> -> /etc/nuka/<rel> -> /usr/share/nuka/defaults/<rel>
    pub fn resolve_config(rel: &str) -> PathBuf {
        let user = Self::user_config_dir().join(rel);
        if user.exists() { return user; }
        let sys = PathBuf::from(Self::SYSTEM_CONFIG_DIR).join(rel);
        if sys.exists() { return sys; }
        PathBuf::from(Self::SYSTEM_DEFAULTS_DIR).join(rel)
    }

    pub fn user_config_dir() -> PathBuf {
        dirs::config_dir().unwrap_or_else(|| PathBuf::from("~/.config")).join("nuka")
    }

    pub fn indexd_socket() -> PathBuf {
        dirs::runtime_dir()
            .unwrap_or_else(|| PathBuf::from("/tmp"))
            .join("nuka")
            .join("indexd.sock")
    }
}
```

```rust
// crates/nuka-core/src/ipc.rs — 全系统 UDS 通用长度前缀帧协议（4-byte BE length + JSON/MessagePack payload）
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IpcEnvelope<T> {
    pub protocol_version: u16, // 当前锁定为 1
    pub request_id: u64,
    pub payload: T,
}

#[derive(Debug, Clone, Serialize, Deserialize, thiserror::Error)]
#[serde(tag = "code", content = "detail")]
pub enum NukaError {
    #[error("配置校验失败: {0}")]
    ValidationFailed(String),
    #[error("权限不足或 Polkit 拒绝: {0}")]
    PermissionDenied(String),
    #[error("全局事务锁被占用（当前持有者: {0}）")]
    BusyLock(String),
    #[error("前置快照创建失败，已中止写操作: {0}")]
    SnapshotGuardAborted(String),
    #[error("后端守护进程不可达: {0}")]
    DaemonUnavailable(String),
    #[error("操作失败且已触发自动回滚: {0}")]
    RolledBack(String),
}
```

---

## 3. 视觉设计系统与单源 Token 编译器（`nuka-theme`）

### 3.1 品牌资产矢量派生管线（`assets/logo/derive-assets.py`）

1. **矢量母版绘制**：以 [nuka-logo.png](file:///D:/Softwares/codes/NukaOS/assets/logo/nuka-logo.png) 为底图，用精确贝塞尔路径重绘 `assets/logo/nuka-logo.svg`（`viewBox="0 0 512 512"`），保留两个独立命名图层：`#ribbon-silver`（黑白银渐变主体）与 `#ribbon-gold-accent`（香槟金高光边缘）。
2. **构建期自动派生**：使用 `resvg`（或 `rsvg-convert`）+ Python `Pillow` 一键生成全部介质资产，确保像素级品牌一致：
   - `/usr/share/pixmaps/nukaos.svg` & `hicolor` 图标（`16/32/48/64/128/256/512px` PNG）
   - `branding/limine/nuka-bg-1920x1080.png`（曜石黑到暗银对角径向渐变底 + 居左/中拉丝金徽标 + 1px 金色分隔线）
   - `branding/plymouth/frames/logo_00.png .. logo_47.png`（48 帧透明 PNG：银光描边入场 → 120° 香槟金高光扫过，单帧压缩后总包体 `<1.5 MB`）
   - `branding/fastfetch/nuka-logo-256.png`（Ghostty Kitty Graphics 协议渲染）+ `branding/fastfetch/nuka-ascii.txt`（纯 TTY/SSH 自动回退）

### 3.2 `theme/tokens.toml` 完整 Schema 与用户覆写合并

采用 **双层配置合并**：系统真源 `theme/tokens.toml`（打包到 `/usr/share/nuka/defaults/tokens.toml`） + 用户覆写 `~/.config/nuka/theme-overrides.toml`（仅覆盖用户改动字段，升级不丢失个人偏好）。

```toml
# theme/tokens.toml
schema_version = 1
active_mode = "dark" # "dark" (Obsidian-White-Gold) | "light" (Alabaster-Black-Gold)

[meta]
name = "NukaOS Obsidian Gold"
font_sans = "Inter Variable, Noto Sans CJK SC"
font_mono = "JetBrainsMono Nerd Font, Maple Mono NF CN"
font_size_base = 14
radius_sm = 6
radius_md = 10
radius_lg = 14
blur_radius = 12
panel_opacity = 0.86
anim_duration_ms = 180

[modes.dark]
bg_start       = "#08080A"  # 曜石黑
bg_mid         = "#18181D"  # 深石墨
bg_end         = "#2E2E36"  # 暗银
surface_0      = "#0D0D10"
surface_1      = "#1F1F26"
surface_2      = "#34343E"
edge_highlight = "#EDEDEF"  # 象牙白低透明边线
gold_primary   = "#D4AF37"  # 经典拉丝金
gold_low       = "#B88E1E"
gold_mid       = "#E8C967"
gold_high      = "#F7E5A8"
text_primary   = "#F2F2F4"
text_secondary = "#B8B8C4"
text_muted     = "#9A9AA6"
status_ok      = "#7FB88A"
status_warn    = "#E5B54F"
status_danger  = "#D96B6B"
surface_grad   = "linear-gradient(135deg, #0D0D10 0%, #1F1F26 65%, #34343E 100%)"
gold_grad      = "linear-gradient(120deg, #B88E1E 0%, #E8C967 50%, #F7E5A8 100%)"

[modes.light]
bg_start       = "#F5F5F7"  # 雪花白
bg_mid         = "#E4E4EA"  # 云雾灰
bg_end         = "#C6C6D0"  # 浅银
surface_0      = "#FAFAFC"
surface_1      = "#E8E8EE"
surface_2      = "#CFCFD8"
edge_highlight = "#111114"
gold_primary   = "#B38B1D"  # 深古铜金（保障亮底对比度）
gold_low       = "#9A7412"
gold_mid       = "#C9A227"
gold_high      = "#E3C152"
text_primary   = "#121216"
text_secondary = "#3E3E48"
text_muted     = "#5C5C68"
status_ok      = "#3B7A4B"
status_warn    = "#A67C1E"
status_danger  = "#B54545"
surface_grad   = "linear-gradient(135deg, #FAFAFC 0%, #E8E8EE 70%, #CFCFD8 100%)"
gold_grad      = "linear-gradient(120deg, #9A7412 0%, #C9A227 55%, #E3C152 100%)"
```

### 3.3 `crates/nuka-theme` 编译器实现与 10 端真实热重载机制

- **使用 Crate**：`toml`、`serde`、`minijinja`（模板渲染）、`csscolorparser`（RGB/HSV/Hex/Hyprland `rgba(rrggbbaa)` 换算）、`sha2`（内容哈希幂等去重）、`tempfile`（同目录临时文件 + `fsync` + `rename` 原子替换）、`clap`（CLI：`apply` / `set-mode <dark|light>` / `validate` / `diff` / `sync-system`）。
- **编译管线代码逻辑**：
  1. 加载 `tokens.toml` 并递归 merge `theme-overrides.toml`；
  2. **WCAG AA 对比度编译期校验**：自动计算 `text_primary` / `text_muted` / `gold_primary` 与 `surface_0`/`surface_1` 的相对亮度比（正文 `>= 4.5:1`，大字/边框 `>= 3.0:1`），若用户覆写破坏可读性，返回警告或 `--strict` 报错；
  3. 派生成套格式上下文（如 `gold_hypr = "rgba(d4af37ff)"`、`bg_rgb = "8, 8, 10"`）；
  4. 并行遍历 10 个 `ThemeTarget` trait 实现：渲染输出字符串 → 比对目标文件 SHA-256（未变更则跳过写入，避免无意义闪烁）→ 原子写盘 → 触发对应目标的真实热重载钩子：

| # | 目标子系统 | 精确产物路径 | 真实热重载触发机制（无重启） |
| :-: | :--- | :--- | :--- |
| 1 | **Hyprland** | `~/.config/hypr/generated/colors.conf` | 调用 `hyprctl reload`（或直接写 `$HYPRLAND_INSTANCE_SIGNATURE/.socket.sock` 发送 `reload`） |
| 2 | **Caelestia Quickshell** | `~/.config/quickshell/nuka/theme/Palette.qml` | Quickshell 原生 `FileView` / QML 引擎监听文件变更自动热重载，零闪屏 |
| 3 | **Rust + GPUI (`nuka-ui`)** | `~/.config/nuka/gpui-theme.json` | `nuka-ui` 内置 `notify` crate 监听该文件，变更后更新 `cx.set_global(NukaTheme)` 并 `cx.refresh_windows()` |
| 4 | **Walker** | `~/.config/walker/themes/nuka/style.css` | 下次唤出即时加载；若以 `--gapplication-service` 常驻则通过 `walker --reload` 刷新样式 |
| 5 | **Ghostty** | `~/.config/ghostty/themes/nuka` | 向运行中的 `ghostty` 进程发送 `SIGUSR2`（Ghostty 原生支持的实时配置/主题热重载信号） |
| 6 | **Starship** | `~/.config/starship.toml` | 下一次回车绘制 Prompt 自动读取，零额外开销 |
| 7 | **GTK3 / GTK4** | `~/.config/gtk-3.0/gtk.css` + `~/.config/gtk-4.0/gtk.css` | 同步执行 `gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'`（或 `prefer-light`），经 `xdg-desktop-portal` 实时广播到已运行的 GTK4/Libadwaita/Electron/Firefox 应用 |
| 8 | **Qt5 / Qt6 (`Kvantum` + `qt6ct`)** | `~/.config/Kvantum/NukaGold/NukaGold.kvconfig` + `NukaGold.svg` + `~/.config/qt6ct/colors/nuka.conf` | 更新 `~/.config/Kvantum/kvantum.kvconfig` 指向 `NukaGoldDark`/`NukaGoldLight`；对新启 Qt6 应用（含 `hyprpolkitagent`）即时生效 |
| 9 | **Fcitx5** | `~/.local/share/fcitx5/themes/nuka-gold/theme.conf` | 调用 `fcitx5-remote -r` 热重载候选窗皮肤，不丢输入状态 |
| 10 | **SDDM & Limine（系统级）** | `/usr/share/sddm/themes/nuka/theme.conf.user` + `/boot/limine.conf` 配色段 | 用户执行 `nuka-theme sync-system` 时通过 D-Bus 调用 `nuka-guardd.SyncSystemTheme()`（Polkit 授权 + 前置快照 + 校验写盘） |

---

## 4. Layer 0 — 交付基建、自建 Pacman 源、构建流水线与安装器

### 4.1 双轨混合构建流水线（Windows 本地开发 + Linux VM 验证 + GHA 自动发布）

```mermaid
flowchart LR
    WIN["Windows 主机 (D:\\Softwares\\codes\\NukaOS)<br/>编辑 Rust / QML / Dotfiles / PKGBUILD"]
    WSL["本地 WSL2 (Arch WSL) / QEMU-KVM<br/>cargo check & test / 本地 makepkg / ISO 启动实测"]
    GH["Git Push / Release Tag (v0.x.y)"]
    CI_CHECK["GHA Job 0: ci-rust.yml<br/>fmt + clippy + unit tests + JSON Schema check"]
    CI_PKG["GHA Job 1: build-repo.yml<br/>archlinux:base-devel 容器 + devtools/makepkg<br/>仅增量构建变更包 + GPG 离线签名"]
    R2["Cloudflare R2 (主源) / GH Pages (备选)<br/>https://repo.nukaos.dev/x86_64/<br/>nuka.db.tar.zst + *.pkg.tar.zst{.sig}"]
    CI_ISO["GHA Job 2: build-iso.yml<br/>特权容器 mkarchiso + 拉取官方源 & [nuka] 源<br/>+ QEMU/OVMF 60秒自动引导冒烟测试"]
    REL["GitHub Release<br/>NukaOS-x86_64.iso + SHA256SUMS + .sig"]

    WIN --> WSL
    WIN --> GH --> CI_CHECK --> CI_PKG --> R2 --> CI_ISO --> REL
    REL -. "本地下载 / Ventoy U盘 / QEMU 启动" .-> WSL
```

#### 构建流水线核心实现细节

1. **增量包构建策略（`build-repo.yml`）**：
   - 使用 `git diff` 识别自上次发布以来改动的 `packages/*` 或对应 `crates/*`，仅重编受影响的 `PKGBUILD`（将 `nuka-cli-suite` 与重度编译的 `nuka-gui-suite` 拆包，并借助 `sccache` + GitHub Actions Cache 缓存 Cargo `target/`，将非 GPUI 变更构建压缩至 `<3 分钟`）。
   - 使用非 root 构建用户 `builder` 执行 `makepkg -s --noconfirm --sign --key "$NUKA_GPG_KEY_ID"`（GPG 签名私钥加密存于 GHA Secrets，使用专用无主密钥权限的 **Signing Subkey**，支持随时吊销轮换）。
   - 原子发布到 Cloudflare R2（通过 `rclone` 或 `aws s3 sync`）：
     1. 先上传新的 `*.pkg.tar.zst` 和 `*.pkg.tar.zst.sig`；
     2. 拉取旧的 `nuka.db.tar.zst`（含 `.files`），执行 `repo-add -s -v -R nuka.db.tar.zst *.pkg.tar.zst`（`-R` 自动清理旧版索引，`-s` 签名数据库）；
     3. 最后覆盖上传 `nuka.db` / `nuka.db.tar.zst` / `nuka.db.tar.zst.sig` / `nuka.files*`（先传包、后传索引，彻底杜绝并发 `pacman -Syu` 读到 404 的窗口期）。
2. **`nuka-keyring` 包安装钩子（`nuka-keyring.install`）**：
   ```bash
   post_install() {
     if [ -x /usr/bin/pacman-key ]; then
       pacman-key --populate nuka
     fi
   }
   post_upgrade() { post_install; }
   ```
   将公钥放到 `/usr/share/pacman/keyrings/nuka.gpg`，受信任指纹放到 `nuka-trusted`，吊销列表放到 `nuka-revoked`。在 `/etc/pacman.conf` 中注册：
   ```ini
   [nuka]
   SigLevel = Required DatabaseRequired
   Server = https://repo.nukaos.dev/$arch
   ```

### 4.2 `archiso` (`iso/`) 定制实现规格

基于 Arch 官方 `releng` profile 裁剪构建：
- **`iso/profiledef.sh`**：
  - `iso_name="nukaos"`、`iso_label="NUKAOS_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"`
  - `bootmodes=('uefi.grub')` 或 **`bootmodes=('uefi.systemd-boot')`**（Live ISO 本身使用 `archiso` 官方原生最稳定的 `uefi-x64.systemd-boot.esp` + `uefi-x64.systemd-boot.eltorito` 引导进入 Live 环境，避免 Live CD 阶段踩自定义引导坑；装到硬盘的目标系统则 100% 使用 Limine）。
  - `airootfs_image_type="squashfs"`，`airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')`。
- **`iso/packages.x86_64`**：包含跨 Intel/AMD 通用 Live 装机最小集（`linux`、`intel-ucode`、`amd-ucode`、`linux-firmware`（覆盖 Intel/AMD 核显及 MediaTek/Realtek/Intel 无线网卡）、`sof-firmware`、`iwd`、`networkmanager`、`gptfdisk`、`cryptsetup`、`btrfs-progs`、`dosfstools`、`arch-install-scripts`、`limine`、`nuka-keyring`、`nuka-branding`、`nuka-installer`、`terminus-font`），保证同一张 ISO 可在 Intel 与 AMD Ryzen 7 H 255 机器零改造启动装机。
- **`iso/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf`**：配置 `tty1` 自动以 root 登录并拉起 `/usr/local/bin/nuka-live-entry`（检测终端宽高校正字体 → 若联网失败提示快速连 Wi-Fi (`iwctl`) → 启动 `nuka-installer` TUI；退出后可退回 `zsh` 应急排障）。

### 4.3 `nuka-installer`（`ratatui` TUI）+ `nuka-install-core` 自研确定性安装引擎

#### 为什么放弃耦合 `archinstall` 而自研 `nuka-install-core`？
- `archinstall` 是快速演进的 Python 项目，其 `--config` JSON schema 与内部插件接口在 Arch 滚动更新中频繁破坏性调整，且难以精确控制 **Limine + `limine-mkinitcpio-hook` + `sd-btrfs-overlayfs` + 自定义 5 子卷 + `[nuka]` 自建源 + Hardware Profile**。
- 自研 `crates/nuka-install-core`（约 1,200 行纯 Rust）只编排最稳定、二十年不变的 Linux 原生命令（`sgdisk`、`cryptsetup`、`mkfs.fat`、`mkfs.btrfs`、`btrfs`、`pacstrap`、`genfstab`、`arch-chroot`、`limine`、`snapper`），**确定性 100%、可完整日志回放、支持 `--dry-run` 离线单测**。

#### `InstallPlan` 核心 Schema（`crates/nuka-install-core/src/plan.rs`）

```rust
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct InstallPlan {
    pub target_disk: PathBuf,              // 例: /dev/nvme0n1（强制校验非 Live 启动盘）
    pub partition_mode: PartitionMode,     // P0: WipeAndInstall; P1+: ReuseEfiAndFreeSpace
    pub esp_size_mib: u32,                 // 默认 2048 (2 GiB)
    pub encryption: EncryptionConfig,      // None | Luks2 { cipher: "aes-xts-plain64", pbkdf: "argon2id", passphrase_fd }
    pub swap: SwapConfig,                  // 默认 Zram { fraction: 0.5, max_mib: 16384 }（无休眠交换文件冲突）
    pub hostname: String,
    pub timezone: String,                  // 例: "Asia/Shanghai"
    pub locale: String,                    // 例: "zh_CN.UTF-8" / "en_US.UTF-8"
    pub mirror_country: String,            // 例: "CN" / "Auto"
    pub user: UserSpec,                    // username, password_hash(SHA-512/yescrypt), wheel=true, groups=["wheel","nuka-proxy"]
    pub hardware_plan: HardwarePlan,       // 由 nuka-core::resolve_hardware_plan(probe, quirks) 动态正交合成
    pub kernels: Vec<String>,              // 默认 ["linux", "linux-lts"]
    pub dry_run: bool,                     // true 时仅打印命令计划与校验，不碰磁盘
}
```

#### `ratatui` TUI 交互状态机（`crates/nuka-installer`）
- **视觉语言**：24-bit TrueColor 黑白灰阶背景（`#08080A` → `#18181D`）+ 香槟金（`#D4AF37`）选中高亮与进度条，顶部固定 Nuka ASCII 徽标与步骤进度条，底部快捷键提示栏（`↑/↓` / `j/k` 移动、`Tab` 切焦、`Enter` 确认、`Esc` 返回、`Ctrl+L` 查看实时日志）。
- **7 步纯键盘向导**：`Welcome & Network Check` → `Hardware Profile Auto-Detect` → `Disk & LUKS2 Selection`（强制二次输入盘符名确认防误删）→ `Identity (Host/User/Locale)` → `Mirror & Kernel Options` → `Plan Review (JSON Diff)` → `Execution Progress + Live Tail Log` → `Reboot / Chroot Shell`。

#### `nuka-install-core` 10 阶段确定性装机执行流

每阶段记录结构化日志到 `/tmp/nuka-install.log`（装机完成后拷贝到 `/mnt/var/log/nuka/install.log`）：

1. **Stage 1 — Pre-flight Guard**：校验 UEFI 模式（`/sys/firmware/efi/efivars`）、时间同步（`timedatectl set-ntp true`）、网络连通性（探测官方源与 `[nuka]` 源）、目标磁盘容量 `>= 40 GiB` 且非 Live 介质。
2. **Stage 2 — GPT 分区（`sgdisk`）**：
   - `wipefs -af <disk>` && `sgdisk --zap-all <disk>`
   - 分区 1（ESP）：`2048 MiB`，类型 `ef00`，卷标 `NUKA_ESP`
   - 分区 2（Root）：剩余全部空间，类型 `8300`（或加密 `8309`），卷标 `NUKA_ROOT`
3. **Stage 3 — LUKS2 加密（可选）**：
   - `cryptsetup luksFormat --type luks2 --cipher aes-xts-plain64 --key-size 512 --hash sha512 --pbkdf argon2id --batch-mode <part2>`
   - `cryptsetup open --allow-discards --perf-no_read_workqueue --perf-no_write_workqueue <part2> cryptroot`
4. **Stage 4 — Btrfs 格式化与标准 5 子卷布局**：
   - `mkfs.fat -F32 -n NUKA_ESP <part1>`
   - `mkfs.btrfs -f -L NUKA_ROOT <root_dev>`
   - 临时挂载根卷，创建扁平子卷：
     | 子卷 | 目标挂载点 | 挂载参数 | 设计目的 |
     | :--- | :--- | :--- | :--- |
     | `@` | `/` | `rw,noatime,compress=zstd:1,ssd,discard=async,space_cache=v2,subvol=@` | 根系统，快照回滚主体 |
     | `@home` | `/home` | 同上 `subvol=@home` | 独立个人数据，系统回滚不丢失用户代码 |
     | `@snapshots` | `/.snapshots` | 同上 `subvol=@snapshots` | 扁平独立快照卷，匹配 Snapper + `limine-snapper-sync` |
     | `@pkg` | `/var/cache/pacman/pkg` | 同上 `subvol=@pkg` | 隔离包缓存，防止快照体积膨胀 |
     | `@log` | `/var/log` | 同上 `subvol=@log` | 系统崩溃回滚后仍完整保留现场日志与 AI 审计日志 |
   - 按顺序挂载 `@` → 创建目录 → 挂载其余子卷与 `/mnt/boot`（ESP，`umask=0077`）。
5. **Stage 5 — 注入镜像源与 `pacstrap`**：
   - 先将 `[nuka]` 源配置与密钥环配置写入 Live pacman 配置，按 `HardwareProfile` 合并基础包 + 硬件驱动包 + `nuka-meta` 执行 `pacstrap -K /mnt ...`。
6. **Stage 6 — `fstab` 与基础系统配置**：
   - `genfstab -U /mnt >> /mnt/etc/fstab`
   - 配置 `/etc/hostname`、`/etc/hosts`、`/etc/locale.gen` + `locale-gen`、`/etc/vconsole.conf`、`/etc/systemd/zram-generator.conf`（开启 `zstd` ZRAM 压缩内存）。
7. **Stage 7 — 用户、组与默认 Dotfiles 初始化**：
   - 创建用户、加入 `wheel`、`nuka-proxy`、`video`、`input` 组、写入密码哈希、同步 `/etc/skel` 骨架配置、放置首次登录触发标记 `~/.local/state/nuka/oobe.pending`。
8. **Stage 8 — `mkinitcpio` + Plymouth + Limine 安装与配置**：
   - 按动态合成的 `HardwarePlan` 写入 `/etc/mkinitcpio.conf`（直接追随 Live 内核已在 `/sys/class/drm/card*/device/driver` 绑定的早期 KMS 模块，如 `xe` / `i915` / `amdgpu` / `virtio_gpu`，并统一附加 `sd-btrfs-overlayfs`）
   - 执行 `plymouth-set-default-theme -R nuka-gold`（自动重建 initramfs）
   - 安装 Limine EFI 二进制至 `/boot/EFI/limine/BOOTX64.EFI` 并用 `efibootmgr` 注册 UEFI 启动项 `NukaOS (Limine)`
   - 写入 `/etc/default/limine` 与黑金配色 `/boot/limine.conf`（带 `comment: machine-id=<id>`、`//Snapshots` 锚点及动态合成内核参数，如 AMD 注入 `amd_pstate=active`、笔记本电池形态注入 `mem_sleep_default=s2idle`）。
9. **Stage 9 — Snapper + `limine-snapper-sync` + `snap-pac` 闭环初始化**：
   - 在 `arch-chroot` 中初始化 `snapper -c root create-config /`（先卸载/移除 snapper 自动建的嵌套 `.snapshots` 再挂载独立 `@snapshots` 子卷，权限 `0750`）
   - 写入保守配额（`NUMBER_LIMIT="15"`、`NUMBER_LIMIT_IMPORTANT="10"`、`TIMELINE_CREATE="no"`，由 `snap-pac` + `nuka-guardd` 语义触发，杜绝无用每小时垃圾快照）
   - 创建 0 号基线快照：`snapper -c root create -d "baseline-fresh-install" --userdata "important=yes"`
   - 运行 `limine-snapper-sync` 并启用公共服务（`limine-snapper-sync.service sddm NetworkManager bluetooth power-profiles-daemon nuka-guardd nuka-fswatchd nuka-mihomo`）+ `HardwarePlan.systemd_services`（如 Intel 启用 `thermald`、NVIDIA 启用 `nvidia-{suspend,hibernate,resume}`、VM 启用 `qemu-guest-agent`，AMD 自动不启 `thermald`）。
10. **Stage 10 — 收尾校验与卸载**：
    - 校验 `/boot/limine.conf` 至少包含 1 个主内核项 + 1 个 LTS 项 + 1 个基线快照项；校验 `os-release` 含 `ID=nukaos`；安全 `umount -R /mnt`（及 `cryptsetup close cryptroot`）。

---

## 5. Layer 1 — 全链路开机闭环、快照防炸机与品牌防覆盖

### 5.1 无闪烁帧缓冲交接链路

```mermaid
sequenceDiagram
    participant UEFI as UEFI Firmware
    participant Limine as Limine (黑金主题 /boot)
    participant Kernel as Linux Kernel (xe Early KMS)
    participant Initrd as systemd initramfs (sd-encrypt + Plymouth)
    participant SDDM as SDDM (Qt6 QML 黑白金)
    participant Hypr as Hyprland + nuka-shell

    UEFI->>Limine: 加载 \EFI\limine\BOOTX64.EFI
    Note over Limine: 显示 NukaOS (linux) / NukaOS LTS / Snapshots 子菜单
    Limine->>Kernel: 传入 quiet splash loglevel=3 rd.udev.log_priority=3 vt.global_cursor_default=0
    Kernel->>Initrd: Early KMS 立即加载 xe 模块保持原生高分分辨率
    Initrd->>Initrd: 若有 LUKS2，由 Plymouth 黑金界面优雅提示解锁密码
    Note over Initrd: 播放 60fps 银丝带描边 -> 香槟金扫光动画
    Initrd->>SDDM: systemd-plymouth-quit-wait 交接 DRM，保留最后一帧平滑过渡
    SDDM->>Hypr: PAM 登录认证成功，拉起 hyprland-session.target 与顶栏入场动画
```

### 5.2 `mkinitcpio` 与 Limine 快照回滚精确实现

#### `/etc/mkinitcpio.conf`（由硬件 Profile 动态注入早期 KMS 模块，以下以 Intel Xe 为例；AMD Ryzen 7 H 255 替换为 `MODULES=(amdgpu)`）

```bash
# 早期 KMS：确保从 UEFI 到 Plymouth 零分辨率跳变与黑屏闪烁
MODULES=(xe)
BINARIES=()
FILES=()
# 严格遵守 systemd initramfs 顺序；无加密安装时移除 sd-encrypt
HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole plymouth block sd-encrypt filesystems fsck sd-btrfs-overlayfs)
COMPRESSION="zstd"
COMPRESSION_OPTIONS=(-3)
```

> **关键避坑**：`systemd` hook 下**必须**使用 `limine-mkinitcpio-hook` 提供的 **`sd-btrfs-overlayfs`**，绝不可混用 udev 版 `btrfs-overlayfs`。

#### `/etc/default/limine` 与 `/boot/limine.conf` 关键配置

```ini
# /etc/default/limine (供 limine-mkinitcpio-hook & limine-snapper-sync 共享)
ESP_PATH="/boot"
TARGET_OS_NAME="NukaOS"
MAX_SNAPSHOT_ENTRIES=8
LIMIT_USAGE_PERCENT=85
ROOT_SNAPSHOTS_PATH="/@snapshots"
BOOT_ORDER="*, *lts, *fallback, Snapshots"
```

```ini
# /boot/limine.conf (外观片段由 nuka-theme sync-system 维护)
timeout: 3
interface_branding: NukaOS
interface_branding_colour: 3
wallpaper: boot():/limine/nuka-bg-1920x1080.png
wallpaper_style: stretched
term_palette: 08080a;d96b6b;7fb88a;d4af37;8a9bb8;b08ab8;7ab0b8;ededef
term_palette_bright: 2e2e36;e88585;98cc9f;f7e5a8;a3b4cf;c8a3cf;96c8cf;ffffff
term_background: 9008080a
term_foreground: f2f2f4
term_foreground_bright: d4af37

/NukaOS
    comment: machine-id=<MACHINE_ID>
    //linux
        protocol: linux
        path: boot():/vmlinuz-linux
        module_path: boot():/initramfs-linux.img
        cmdline: rd.luks.name=<LUKS_UUID>=cryptroot root=/dev/mapper/cryptroot rw rootflags=subvol=@ quiet splash loglevel=3 rd.udev.log_priority=3 vt.global_cursor_default=0
    //linux-lts
        protocol: linux
        path: boot():/vmlinuz-linux-lts
        module_path: boot():/initramfs-linux-lts.img
        cmdline: ...
    //Snapshots
```

#### 「3 秒防炸机回滚」完整恢复闭环
1. **进只读快照验证**：系统升级或 AI 修改炸机 → 重启在 Limine 菜单选择 `Snapshots` 下 3 分钟前的自动快照 → `sd-btrfs-overlayfs` 在内存中自动叠一层可写 `tmpfs` Overlay，直接完整进入 Hyprland 桌面（此时数据可看、工具可用、不会写脏旧快照）。
2. **一键转正回滚**：确认快照状态健康后，在 `nuka-settings → 系统与快照` 点击「恢复此快照」或终端运行 `sudo limine-snapper-restore`（底层由 `limine-snapper-sync` 将损坏的 `@` 归档为 `@_backup_<timestamp>`、把所选快照克隆为新的可写 `@` 子卷并同步 `/boot` 内核映像）→ 重启即满血恢复，且 `/home` 和 `/var/log` 零数据丢失！

### 5.3 System Branding 持久化防覆盖（`packages/nuka-branding`）

- 放置不可覆盖模板到 `/usr/share/nuka/branding/{os-release,lsb-release,issue}`；
- 安装 Pacman Hook `/usr/share/libalpm/hooks/99-nuka-branding.hook`：
  ```ini
  [Trigger]
  Operation = Install
  Operation = Upgrade
  Type = Package
  Target = filesystem
  Target = lsb-release
  Target = nuka-branding

  [Action]
  Description = Preserving NukaOS system identity and branding...
  When = PostTransaction
  Exec = /usr/lib/nuka/apply-branding.sh
  ```
- `/usr/lib/nuka/apply-branding.sh` 将 `/etc/os-release` 原子覆写为：
  ```ini
  NAME="NukaOS"
  PRETTY_NAME="NukaOS"
  ID=nukaos
  ID_LIKE=arch
  BUILD_ID=rolling
  ANSI_COLOR="38;2;212;175;55"
  HOME_URL="https://github.com/kry4r/NukaOS"
  LOGO=nukaos
  ```

---

## 6. Layer 1.5–4 — Hyprland 桌面、外壳、搜索、终端与输入法

### 6.1 Hyprland 模块化配置与硬件注入（`dotfiles/hypr/`）

拒绝单体千行 `hyprland.conf`，按职责拆分并严格区分「系统骨架 / 自动生成 / 用户覆写」：

```text
~/.config/hypr/
├── hyprland.conf               # 仅做有序 source，保持 <30 行
├── conf.d/
│   ├── 00-env.conf             # Wayland/IME/Qt/GTK/Cursor 环境变量
│   ├── 10-monitors.conf        # 由 nuka-settings 显示页维护
│   ├── 20-input.conf           # 键鼠/触控板手势/自然滚动
│   ├── 30-looknfeel.conf       # 渐变边框引用 colors.conf、圆角、毛玻璃、贝塞尔动效
│   ├── 40-keybinds.conf        # 统一快捷键分层（Super 主导，不抢终端 Ctrl/Alt）
│   ├── 50-rules.conf           # 浮窗规则（nuka-settings/hyprpolkitagent/Fcitx5/画中画）
│   └── 60-autostart.conf       # 拉起 systemd --user graphical-session + nuka-shell + elephant + fcitx5
├── generated/
│   ├── colors.conf             # 由 nuka-theme 全自动生成（含 $gold_grad / $surface_border）
│   └── hardware.conf           # 由硬件 Profile 注入（Intel Xe 默认简洁；P1+ NVIDIA 注入专有 env）
└── user-overrides.conf         # 用户自由追加，位于最后一行，升级永不覆盖
```

- **核心视觉配置要点（`30-looknfeel.conf`）**：
  - 活跃窗口边框引用 `nuka-theme` 编译出的 120° 金属金渐变：`col.active_border = $nuka_gold_low $nuka_gold_mid $nuka_gold_high 120deg`
  - 非活跃窗口边框使用低透明象牙白渐变边缘：`col.inactive_border = rgba(ededef24) rgba(2e2e3633) 135deg`
  - 开启 Wayland 显式同步与自适应刷新率（`misc:vrr = 2` 仅全屏应用启用 VRR，避免桌面静置掉帧闪烁）。

### 6.2 `nuka-shell`（Caelestia Quickshell 纯 QML 深度裁剪架构）

#### 裁剪与低侵入维护策略
采用 **「上游 Quickshell 配置树 + 独立 Nuka 模块插槽 + 外部 JSON 状态驱动」**，避免魔改大量上游内部 QML 导致无法跟进 Quickshell 新特性：
- **保留与强化**：
  - `modules/bar/`：左（Nuka 徽标菜单 + Hyprland Workspaces + 活跃窗口标题）、中（时钟/日程 + MPRIS 媒体胶囊）、右（**`ProxyCapsule.qml` 代理状态与模式速切胶囊** + 系统托盘 + 网络/蓝牙/音量/电池/键盘布局）。
  - `modules/controlcenter/`：轻量化高频控制抽屉（音量、亮度、Wi-Fi/蓝牙开关、代理节点快速切换、深/浅主题切换、底部「全部设置」按钮直达 `nuka-settings`）。
  - `modules/notifications/`、`modules/osd/`、`modules/lock/`（共享 SDDM 动效曲线与黑白渐变玻璃卡片）。
- **彻底剥离**：
  - 移除 Caelestia 内置应用启动器（彻底交由 `Walker + Elephant`）；
  - 移除 `matugen`/壁纸强制覆写全盘配色逻辑，改为单一监听 `~/.config/quickshell/nuka/theme/Palette.qml`（由 `nuka-theme` 驱动）；
  - 移除重度娱乐仪表盘与非必要壁纸浏览器，将常驻 RSS 控制在 `<120 MB`。
- **与 `nuka-settings` 的双向联动协议**：
  - `nuka-settings` 外观/顶栏页写入 `~/.config/nuka/shell-config.json`（模块显隐、位置、高度、圆角、毛玻璃透明度）；
  - `nuka-shell` 使用 Quickshell 原生 `FileView { path: ...; watchChanges: true }` 实时解析 JSON 更新 QML 属性，毫秒级无重启生效。
- **代理状态胶囊（`ProxyCapsule.qml`）实现逻辑**：
  - 通过轻量桥接工具 `nuka-proxy status --watch --json`（以 Quickshell `Process` 托管，消费 Mihomo UDS `/run/nuka-proxy/mihomo.sock` 的状态与每秒流量推送，不阻塞 QML 主线程）；
  - 金色高亮图标 = TUN 规则模式运行中；银白色 = 直连；红点 = 守护进程离线；
  - 点击胶囊弹出极简黑金浮层：一键切 `Rule / Global / Direct`、展示收藏的 Top 5 节点与实时延迟、底部按钮 `hyprctl dispatch exec "nuka-settings --tab proxy"` 直达完整分流页。
- **Polkit 认证代理**：
  - 使用 **`hyprpolkitagent`**（`systemctl --user enable hyprpolkitagent.service`），继承 `nuka-theme` 生成的 Qt6/Kvantum 黑白渐变+金色皮肤，由 Hyprland `50-rules.conf` 强制居中置顶 + 背景变暗（`dimaround`），安全可靠。

### 6.3 Walker + Elephant 独立全局搜索系统

#### 架构与自定义 Provider 实现
- **依赖包**：`walker-bin`、`elephant`、`elephant-desktopapplications`、`elephant-calc`、`elephant-clipboard`（接入 `cliphist`）、`elephant-symbols`（打包入自建 `[nuka]` 源，消除用户装机编译 AUR 耗时）。
- **后台运行**：`systemctl --user enable --now elephant.service`，Walker 由 Hyprland 快捷键 `Super + Space` 通过 Unix Socket 瞬时唤起（`<25ms` 首帧响应）。
- **两项 NukaOS 专属扩展（`shell/elephant-plugins/`）**：
  1. **全盘文件瞬时检索 Provider（`nuka-files`）**：
     - 实现 Elephant Protocol Buffers / Unix Socket 自定义 Provider（或 Lua/Go/Rust 轻量桥接插件），收到查询串 `q` 后直接向 `$XDG_RUNTIME_DIR/nuka/indexd.sock` 发起 `SearchRequest { query: q, limit: 30 }`；
     - 在 `<10ms` 内返回带路径、文件类型图标、修改时间的高亮条目；回车触发 `xdg-open`，`Ctrl+Enter` 触发 `nuka-files --reveal <path>` 定位所在目录！
  2. **系统快捷动作 Provider（`nuka-actions`，位于 `~/.config/elephant/menus/nuka.lua` 或原生插件）**：
     - 前缀路由：
       - `proxy: <keyword>` → 列出代理节点与模式切换（调用 `nuka-proxy switch`）
       - `snap: <desc>` → 调用 `nuka-guardd` 创建带描述的 Snapper 快照
       - `theme: dark | light` → 调用 `nuka-theme set-mode`
       - `power: quiet | balanced | performance` → 调用 `powerprofilesctl set`
  3. **中文拼音应用搜索**：利用 Elephant desktopapplications 别名/关键词索引或构建期脚本为常用应用 `.desktop` 补充拼音首字母索引缓存。

### 6.4 Ghostty + Zsh + Fastfetch + Fcitx5/Rime（雾凇拼音）

- **Ghostty（`dotfiles/ghostty/config`）**：
  - `theme = nuka`（引用 `nuka-theme` 生成的 `~/.config/ghostty/themes/nuka`）
  - `background-opacity = 0.90`、`background-blur-radius = 12`、`font-family = JetBrainsMono Nerd Font`、`font-family = Maple Mono NF CN`
  - 原生开启 Kitty Graphics Protocol 与 Wayland `text-input-v3`
- **Zsh `<50ms` 冷启动架构（`dotfiles/zsh/`）**：
  - 使用 **`antidote`** 静态打包模式（而非运行时解析插件脚本）：仅当 `~/.config/zsh/plugins.txt` 比 `~/.cache/zsh/plugins.zsh` 新时重新 `antidote bundle`，日常打开终端直接 `source` 单个编译后的静态脚本，配合 `zcompile` 与延迟 `compinit`（每 24 小时检查一次 dump），冷启动稳定在 `25~45ms`。
  - 预装插件：`zsh-users/zsh-autosuggestions`、`zdharma-continuum/fast-syntax-highlighting`、`Aloxaf/fzf-tab`。
  - 预装现代 Rust CLI：`starship`（黑金极简 Prompt）、`eza`、`bat`、`zoxide`、`fd`、`ripgrep`、`git-delta`、`atuin`（可选）。
- **Fastfetch 双模渲染包装器（`/usr/bin/nuka-fetch`）**：
  - 检测环境变量：若 `$TERM == *ghostty*` 或 `$KITTY_WINDOW_ID` 存在，调用 `fastfetch --logo-type kitty-direct --logo /usr/share/nuka/fastfetch/nuka-logo-256.png`；若处于 Linux TTY（`$TERM == linux`）或普通 SSH，自动切换 `--logo-type file --logo /usr/share/nuka/fastfetch/nuka-ascii.txt`。
- **Fcitx5 + Rime（雾凇拼音 `rime-ice`）原生 Wayland 零坑配置**：
  - 安装：`fcitx5`、`fcitx5-rime`、`fcitx5-configtool`、`rime-ice-git`（预编译入 `[nuka]` 源）。
  - 环境变量（`00-env.conf`）：**仅注入** `XMODIFIERS=@im=fcitx`、`SDL_IM_MODULE=fcitx`、`GLFW_IM_MODULE=fcitx`；**严格不设置** `GTK_IM_MODULE` 与 `QT_IM_MODULE`（遵循 Hyprland + Wayland `text-input-v3` 官方最佳实践，防止双输入或候选窗坐标漂移）。
  - 自动写入 `~/.config/{chromium,chrome,code,electron,electron32,electron34}-flags.conf`：
    ```text
    --ozone-platform-hint=auto
    --enable-wayland-ime
    --wayland-text-input-version=3
    ```
  - 默认预置 `nuka-gold` 黑白渐变+金色候选窗皮肤（由 `nuka-theme` 同步）。


---

## 7. Layer 5 — 高性能全局索引（`nuka-fswatchd` + `nuka-indexd`）与 GPUI 文件管理器（`nuka-files`）

### 7.1 双层权限隔离的文件索引引擎（解决 `fanotify` `CAP_SYS_ADMIN` 权限约束）

Linux 内核明确规定 `FAN_MARK_FILESYSTEM` 与 `FAN_MARK_MOUNT` 仅允许具备 `CAP_SYS_ADMIN` 能力的进程注册；将其直接放入普通用户进程会触发 `EPERM`。NukaOS 通过**极小审计面的双守护进程分离**兼顾「全盘零递归 watch 开销」与「严格多用户权限隔离」：

```mermaid
flowchart LR
    KERNEL["Linux Kernel VFS<br/>(fanotify FAN_REPORT_DFID_NAME)"] --> FSW["nuka-fswatchd (System Service)<br/>CAP_SYS_ADMIN + CAP_DAC_READ_SEARCH<br/>路径过滤 + SO_PEERCRED UID权限校验"]
    FSW -->|"UDS /run/nuka-fswatch/events.sock<br/>(仅推送该UID有读取权限的路径)"| IDXD["nuka-indexd (systemd --user)<br/>无特权 | 内存 Path Arena + Trigram 倒排索引<br/>+ redb 持久化快照"]
    INOTIFY["降级路径: notify/inotify ($HOME)<br/>(容器 / WSL2 / fswatchd离线时自动启用)"] -.Fallback.-> IDXD
    IDXD <-->|"UDS $XDG_RUNTIME_DIR/nuka/indexd.sock<br/>4B长度前缀 + MessagePack/JSON (<10ms)"| FILES["nuka-files (GPUI)"]
    IDXD <-->|"UDS indexd.sock"| ELEPH["Elephant nuka-files Provider (Walker)"]
```

#### ① `crates/nuka-fswatchd`（系统级只读观察者，代码量 `<600` 行）
- **使用 Crate**：`nix`（`fanotify` / `socket` / `SO_PEERCRED`）、`tokio`、`libc`、`nuka-core`。
- **systemd 沙箱加固（`system/systemd/nuka-fswatchd.service`）**：
  - `CapabilityBoundingSet=CAP_SYS_ADMIN CAP_DAC_READ_SEARCH`
  - `AmbientCapabilities=CAP_SYS_ADMIN CAP_DAC_READ_SEARCH`
  - `ProtectSystem=strict`、`PrivateNetwork=true`、`NoNewPrivileges=true`、`MemoryMax=64M`
- **执行逻辑**：
  1. 启动时解析 `/proc/self/mountinfo`，仅对真实本地持久化文件系统（`btrfs`/`ext4`/`xfs`/`vfat`/`ntfs3`）注册 `fanotify_init(FAN_CLASS_NOTIF | FAN_REPORT_DFID_NAME | FAN_NONBLOCK | FAN_CLOEXEC)` 与 `fanotify_mark(FAN_MARK_ADD | FAN_MARK_FILESYSTEM, FAN_CREATE | FAN_DELETE | FAN_MOVED_FROM | FAN_MOVED_TO | FAN_ATTRIB | FAN_ONDIR)`；
  2. 在内核事件进入用户态的第一时间过滤排除黑名单（`/.snapshots`、`/proc`、`/sys`、`/dev`、`/tmp`、`/var/cache`、`/run`、`*/.git/objects`、`*/target`、`*/node_modules`）；
  3. 仅解析目录文件句柄（`open_by_handle_at`）还原路径并打包轻量事件 `FsEvent { kind, path, new_path, is_dir }`，绝不读取任何文件内容；
  4. 客户端连入 `/run/nuka-fswatch/events.sock` 时，通过 `getsockopt(SO_PEERCRED)` 获取对端 `(uid, gid)`，只向该客户端转发其拥有父目录 `X`（搜索）和目标 `R` 权限的路径事件。

#### ② `crates/nuka-indexd`（用户级内存索引服务，对标 Windows Everything）
- **使用 Crate**：`ignore` / `jwalk`（并行初始化扫描）、`nucleo-matcher`（Helix/Zed 同源极速模糊匹配打分）、`redb`（纯 Rust 嵌入式零依赖持久化 KV）、`notify`（降级模式 `inotify`）、`tokio`、`rmp-serde`（MessagePack）。
- **核心数据结构与内存控制**：
  ```rust
  pub struct IndexState {
      /// 紧凑路径池：单节点仅存 parent_id + 文件名 CompactString，100万文件约占用 ~95 MB RAM
      nodes: Slab<FileNode>,
      /// (dev, ino) -> node_id 精确去重与快速移动更新
      inode_map: FxHashMap<(u64, u64), u32>,
      /// 小写文件名 3-gram 倒排索引（RoaringBitmap 压缩 Posting List，查询 <5ms）
      trigrams: FxHashMap<[u8; 3], RoaringBitmap>,
      /// 扩展名快速过滤表（如 ext:rs / ext:pdf）
      ext_index: FxHashMap<CompactString, RoaringBitmap>,
  }

  pub struct FileNode {
      pub parent: Option<u32>,
      pub name: CompactString,
      pub name_lower: CompactString,
      pub size: u64,
      pub mtime_sec: i64,
      pub flags: u8, // bit0: is_dir, bit1: is_hidden, bit2: is_symlink
  }
  ```
- **运行周期与代码逻辑**：
  1. **冷启动 / 热恢复**：若 `~/.cache/nuka/index.redb` 存在且版本一致，先在 `<150ms` 内反序列化立即可查，同时在后台低优先级线程池（`nice +10`）执行增量校对；首次启动并行 `jwalk` 扫描 `$HOME` 与挂载盘（默认忽略规则可由 `~/.config/nuka/index-ignore` 定制）。
  2. **事件合并防抖（Coalescing）**：从 `nuka-fswatchd`（或降级 `inotify`）消费事件流，在 `150ms` 窗口内对同路径连续 `Create -> Modify -> Delete` 合并去重，再以单一写锁原子更新 `IndexState`，每 5 分钟或收到 `SIGTERM` 时刷盘快照至 `redb`。
  3. **极速检索管线（`<10ms`）**：
     - 解析查询语法（支持 `ext:rs`、`dir:`、`/path/prefix`、`size:>10m`、`!exclude`）；
     - 长度 `>=3` 时先用 `trigrams` 做 `RoaringBitmap` 交集粗筛（通常将 100 万候选瞬间缩至 `<2,000` 条）；
     - 交给 `nucleo-matcher` 计算模糊匹配分 + 路径深度/最近修改时间加权，返回 Top-N（默认 100 条）。
  4. **UDS 查询协议**：监听 `$XDG_RUNTIME_DIR/nuka/indexd.sock`（`0600`），支持 `Search`、`Stats`、`ReindexPath`、`SubscribeDirUpdates` 四类请求。

---

### 7.2 共享组件库 `crates/nuka-ui`（Rust + GPUI）与 Wayland 冒烟门禁

#### 技术底座与 72 小时 Wayland 冒烟门禁（Phase 3.0 Go/No-Go Gate）
- **核心依赖**：锁定 Zed 官方独立发布的 `gpui` + `gpui_platform`（开启 `wayland` feature，底层 `wgpu`/`blade-graphics` 直连 Intel Xe Vulkan 驱动，借助 `vulkan-intel` 实现 120fps 渲染）+ `gpui-tokio`（桥接 Tokio 异步运行时）。
- **Phase 3.0 强制门禁（`crates/nuka-ui/examples/wayland_smoke.rs`）**：在进入 `nuka-settings` 和 `nuka-files` 业务编码前，必须在真实 Hyprland + Intel Xe / QEMU-VirGL 环境依次验证以下 4 项能力并落盘测试报告：
  1. **Fcitx5 中文输入法（`text-input-v3`）**：验证拼音预编辑串（Preedit）实时显示、候选窗跟随光标坐标、回车/空格上屏与退格正常；
  2. **HiDPI 分数缩放**：在 Hyprland `1.0x / 1.5x / 2.0x` 三档缩放下文字边缘锐利无模糊、鼠标命中坐标无偏移；
  3. **剪贴板与 URI 列表**：与 Ghostty/Firefox/Nautilus 互通 `text/plain;charset=utf-8` 与 `text/uri-list`（文件复制粘贴）；
  4. **跨窗口拖拽（Wayland `wl_data_device` DnD）**：从 `nuka-files` 拖文件到浏览器上传框或终端粘贴路径。
  - **兜底预案**：若 `gpui` 某版本在 `text/uri-list` 或 DnD 存在 Wayland 上游缺陷，在 `nuka-ui::platform` 封装条件桥接（使用 `wl-clipboard-rs` 补足剪贴板 MIME 类型），并在 `Cargo.lock` 锁定已验证的 `gpui` 修订版本，不盲目滚动升级。

#### `crates/nuka-ui` 核心模块与主题热重载机制
- **`NukaTheme` Global 状态**：应用启动时读取 `~/.config/nuka/gpui-theme.json` 注册为 `cx.set_global(NukaTheme)`；同时起一个后台 `notify` watcher 线程，当 `nuka-theme apply` 原子替换该 JSON 时，通过 GPUI `AsyncApp::update` 立即更新 Global 并调用 `cx.refresh_windows()`，全屏所有 `nuka-files` / `nuka-settings` 窗口零重启瞬间切换暗黑金 ↔ 雪白古铜金！
- **统一基础原语清单**：
  - 布局与表面：`GradientSurface`（135° 黑白灰阶渐变底纹 + 顶缘 1px 低透明象牙白高光）、`GoldFocusRing`（键盘聚焦 1px 香槟金发光框）、`SplitPane`（可拖拽比例双栏）、`SidebarNav`
  - 高性能数据：`VirtualList`（基于 GPUI `uniform_list` / 变高测量，10 万行稳定 120fps）、`DataTable`（多列排序与列宽拖拽）、`SparklineChart`（GPU Canvas 矢量折线图，供代理吞吐曲线与电源图表使用）
  - 表单与交互：`GoldButton`、`GoldSwitch`、`SearchInput`（内置 IME 组合态支持）、`SelectDropdown`、`TabStrip`（垂直/水平标签栏）、`ToastStack`、`ConfirmModal`
  - **全键盘无鼠标可达性**：所有交互组件统一实现 `Focusable` + 命名 GPUI `Action`（如 `NavigateUp/Down`、`FocusSearch`、`CloseTab`），支持 Vim 风格（`j/k/h/l`）与现代快捷键并行。

---

### 7.3 自研异步文件管理器 `crates/nuka-files`（对标 Arke）

#### 状态架构与异步线程模型

```text
GPUI UI Main Thread (120fps 纯渲染与交互，零磁盘/网络同步 IO)
  ├── WorkspaceState (Entity)
  │     ├── pinned_bookmarks: Vec<PathBuf>         # 置顶常用目录 & 可保存工作区
  │     ├── tabs: Vec<TabState>                    # Arc 风格垂直标签栏
  │     ├── active_tab: usize
  │     └── split_mode: Single | DualPane { left: Entity<PaneView>, right: Entity<PaneView>, ratio: f32 }
  ├── PaneView (Entity)
  │     ├── cwd: PathBuf & nav_history: (Vec<PathBuf>, Vec<PathBuf>)
  │     ├── entries: Arc<[DirEntryRow]>            # 不可变快照供 VirtualList 零拷贝渲染
  │     ├── sort_spec: SortField + Direction
  │     ├── selection: RoaringBitmap               # 支持 Shift/Ctrl 多选与批量操作
  │     ├── load_cancel: CancellationToken         # 切目录立即取消上次未完成扫描
  │     └── quick_search: Option<IndexQueryState>  # 直连 nuka-indexd UDS 实时流式返回
  ├── PreviewPanel (Entity)                        # 右侧按需开关：代码高亮(syntect)/图片/PDF首页/压缩包目录
  └── TransferManager (Entity)                     # 底部胶囊：复制/移动/删除队列、实时速率、冲突策略、取消

Tokio Background Worker Pool (由 gpui-tokio 托管)
  ├── DirLoaderWorker      # tokio::fs::read_dir 分批 500 条流式推回 UI，打开 10 万文件目录首帧 <30ms
  ├── ThumbnailWorker      # 独立有界并发(4线程) + 磁盘 LRU 缓存(~/.cache/nuka/thumbs/)，解码图像/PDF/视频帧
  ├── FileOpWorker         # 复制(reflink 优先：Btrfs ioctl FICLONE 瞬时零拷贝！)/移动/回收站(trash crate)
  ├── IndexdClient         # 长连接复用 UDS indexd.sock + 订阅当前目录增量变更自动局部刷新
  └── UdisksMonitor        # zbus 监听 org.freedesktop.UDisks2，自动发现/挂载/安全弹出 U 盘与移动硬盘
```

> **Btrfs 原生超级特性**：`FileOpWorker` 在同一 Btrfs 卷内复制大文件时优先尝试 `ioctl(FICLONE)`（Copy-on-Write Reflink），10GB 镜像同盘复制瞬间完成且不占额外磁盘空间；跨卷或非 Btrfs 自动回退 `copy_file_range` 分块流式拷贝并汇报字节进度。
> **界面基准**：严格对齐上游 `Koimsurai/Arke`（Rust + GPUI，已提供 Linux Wayland 预览）的紧凑布局骨架与交互手感，移除割裂的彩色/发灰磨砂玻璃底壳，全面换肤为 NukaOS 哑光曜石黑 ↔ 霜瓷白 + 克制拉丝香槟金视觉体系。

---

### 7.4 内置本地优先 Rust 统一邮箱工作台 `crates/nuka-mail`（对标 `OmniMail-APP`）

借鉴 `OmniMail-APP` 的「100% 本地优先、零云端账号、本土与极客邮局零痛点接入、5 步 `PrivacyGuard` 隐私边界」工程哲学，以 **纯 Rust + GPUI (`nuka-ui`)** 原生构建 NukaOS 内置邮件工作台（无 Electron / WebView / Go 运行时膨胀）：

#### ① 核心 Crate 技术栈与本地加密存储
- **协议与同步引擎**：
  - `async-imap` + `tokio-rustls` + 自定义 **RFC2971 `ID` 握手扩展**（彻底解决网易 `163/126` `Unsafe Login` 拦截）；
  - 双连接读写分离（`workConn` 拉取与操作 + `idleConn` 24 分钟周期 `IDLE` 实时推送与瞬断短退避自愈，彻底适配 QQ 邮箱长连接）；
  - `lettre`（异步 SMTP 发件队列 + 30 秒防误发延迟撤回 + 断网指数退避重发 + 严格保证 `BCC` 仅走信封不写 MIME 头）；
  - `mail-parser` + `encoding_rs`（完整兼容裸 `GB18030`、`EUC-KR`、RFC2047 混合编码邮件头与 `.ics` 日程回执解析）；
  - **代理原生联动**：所有 IMAP/SMTP/OAuth2/AI 网关流量无缝兼容 `nuka-proxy`（Mihomo TUN 及局部 SOCKS5/HTTP）。
- **本地多空间隔离存储（`~/.local/share/nuka-mail/profiles/<profile_id>/`）**：
  - `mail.db`：**`rusqlite`（SQLite WAL + FTS5 全文倒排索引）**，毫秒级全文检索、标签、联系人与 30 天 Dry-Run 收件规则引擎；
  - `blobs/*.eml.zst`：**Zstd 压缩内容寻址（CAS）** 原始邮件与按需下载的 LRU 附件缓存；
  - **凭据保险箱**：通过 `oo7`（D-Bus `org.freedesktop.secrets` / GNOME Keyring / KWallet）加密存储 IMAP 授权码、OAuth2 Refresh Token 与 BYOK AI Key，并支持按本地空间开启 **Argon2id 独立 PIN 锁**，绝不明文落盘。

#### ② 开箱即用的 18+ 邮箱矩阵与 DNS MX 自动识别
- **极客与社区**：**Linux.do 社区邮箱**（内置预设 + `DNS → TLS → IMAP → SMTP` 四阶段实时握手诊断）、通用标准 IMAP/SMTP（Mailcow / Stalwart / Postfix+Dovecot，输入域名经 `hickory-resolver` 查 MX 自动推断服务器）；
- **国内与国际个人邮局**：Gmail（PKCE OAuth2 + 应用专用密码 + `All Mail` 去重）、Outlook/Hotmail（PKCE OAuth2）、QQ/Foxmail（`IDLE` 自愈 + `GB18030`）、网易 `163/126`（`RFC2971 ID`）、iCloud、Yahoo、Yandex、Naver（`EUC-KR`）；
- **企业邮箱**：腾讯企业邮、阿里企业邮、网易灵犀企业邮、飞书邮箱、263 企业邮、Zoho Workplace；
- **可插拔 AI Agent 邮箱适配槽**：支持只读内存态隔离挂载智能体专属邮箱（参考 Meta Muse / WorkBuddy，切空间/锁屏即销毁会话内存）。

#### ③ 安全渲染、5 步 `PrivacyGuard` 与 `nuka-mcp` 联动
- **安全阅读沙箱**：`ammonia` HTML 白名单净化 + CSS 规则剥离，默认拦截外链追踪像素并支持单封可逆放行；本地解析 `Authentication-Results` 展示 `SPF / DKIM / DMARC` 对齐安全横幅与外链域名二次确认；
- **5 步 `PrivacyGuard`（BYOK 多模型 + 保真翻译）**：
  1. 硬拦截验证码、登录安全码、银行账单与财务敏感邮件；
  2. 仅提取可见纯文本与可选主题，绝不上传邮件头与任何附件；
  3. 出站云端前对手机号、证件号、卡号与密钥串执行本地正则脱敏；
  4. 默认关闭后台自动摘要，全部 AI 动作由用户显式触发；
  5. AI 拟稿仅回填草稿编辑器，**严禁自动发送**。
- **`nuka-mcp` 邮件工具扩展**：新增受 `PrivacyGuard` 保护的只读检索 `nuka_mail_search` / `nuka_mail_get_thread` 与草稿创建 `nuka_mail_create_draft`（禁止暴露发送接口，人工在 `nuka-mail` 窗口终审发送）。
- **UI 规格**：共享 `nuka-ui`（GPUI）哑光曜石黑 ↔ 霜瓷白设计令牌，高分屏紧凑三栏布局（左：空间/账号与文件夹窄栏；中：统一收件箱紧凑会话列表 + 香槟金未读点；右：纯净正文阅读/写信区与按需展开的翻译/AI 助手抽屉），零多余灰色小字。

---

## 8. Layer 7 — 原生系统设置中心（`nuka-settings`）与系统级代理（`nuka-proxy` + `mihomo`）

### 8.1 `crates/nuka-settings` 模块化架构与系统后端绑定

`nuka-settings` 通过统一 `SettingsModule` trait 解耦全部系统设置域，左侧为固定 220px 黑白渐变导航栏（支持 `Ctrl+K` 全局搜设置项），右侧为即时生效的详情面板：

```rust
pub trait SettingsModule: Send + Sync + 'static {
    fn id(&self) -> &'static str;
    fn title(&self) -> &'static str;
    fn search_keywords(&self) -> &'static [&'static str];
    fn render_view(&self, cx: &mut App) -> AnyView;
}
```

| 设置页 | 精确底层接口 / Crate | 核心功能与代码逻辑要点 |
| :--- | :--- | :--- |
| **网络与蓝牙** | `zbus` → `org.freedesktop.NetworkManager` & `org.bluez` | 异步监听设备信号（Wi-Fi 列表、信号强度、连接/忘记密码、隐藏网络、代理免干扰校验；蓝牙扫描/配对/信任/电量显示） |
| **声音** | `pipewire`（或封装 `wpctl` + `pw-dump` 流式监控） | 默认输入/输出切换、单应用独立音量滑块（Sink-Inputs）、声道均衡、静音开关、实时麦克风电平条 |
| **显示与多屏** | Hyprland IPC Socket（`j/monitors` JSON 查询 + 写 `~/.config/hypr/conf.d/10-monitors.conf`） | 可视化拖拽多显示器相对坐标（带磁吸边缘对齐算法）、分辨率/刷新率/VRR/HiDPI 缩放（`1.0/1.25/1.5/2.0`）修改后带 **15 秒倒计时确认弹窗**，超时无确认自动回滚上一份配置防黑屏！ |
| **电源与能效** | `zbus` → `org.freedesktop.UPower` & `net.hadess.PowerProfiles` | 电池健康度/充放电功率瓦数曲线；统一通过 `power-profiles-daemon` 联动 Intel `intel_pstate` 与 AMD `amd_pstate_epp`（Ryzen 7 H 255）一键切 `power-saver / balanced / performance`；合盖行为与息屏/锁屏延迟（写 `hypridle.conf`） |
| **外观与顶栏** | `nuka-theme` 库直接调用 + 写 `~/.config/nuka/shell-config.json` | 暗底金 ↔ 亮底金切换、圆角/毛玻璃透明度/字体滑块实时预览、壁纸切换、Caelestia Bar 模块勾选与排序、一键同步系统登录/引导主题（调用 `nuka-guardd`） |
| **系统与快照** | `nuka-guardd` D-Bus（`org.nukaos.Guard1`） | 展示 Snapper 快照时间轴（含 `snap-pac` 与 `nuka-ai` 语义描述标签）、查看快照文件差异（`snapper status`）、一键创建基线快照、标记「下次重启回滚至此快照」 |
| **代理与智能分流** | `nuka-proxy` 库 + Mihomo UDS `/run/nuka-proxy/mihomo.sock` | **一等公民完整可视化分流工作台**：支持用户自定义规则（`DOMAIN`/`DOMAIN-SUFFIX`/`DOMAIN-KEYWORD`/`IP-CIDR`/`PROCESS-NAME`）及 **AI Harness 预设分流组**（`AI-Claude` / `AI-Codex` / `AI-Gemini` / `AI-Copilot` / `AI-CN-Direct` + 自定义 Harness），支持每个 Harness 手动绑定独立代理节点或直连（详见 8.2 节） |
| **AI Harness 监控与切换** | `crates/nuka-ai-hub`（抽取 `cc-switch` 核心探测、无代理本地日志 Token/成本统计与配置热切逻辑） | **原生 GPUI 系统页（零 WebView）**：① 一键探测本机已安装 AI Harness（Claude Code / Codex / Gemini CLI / OpenCode / Copilot）并识别官方账号 OAuth 登录态或 API Key 中转态；② 无代理增量解析本地会话日志（`~/.claude/projects`、`~/.codex/sessions`、`~/.gemini/tmp`）按模型单价实时统计 Token 消耗与 USD/CNY 费用；③ 一键切换自定义配置 Profile（保留官方账号登录态）并联动 `nuka-proxy` 对应 Harness 节点组 |

---

### 8.2 系统级代理子系统（`nuka-proxy` + `mihomo`）深度工程实现

#### ① 最小权限加固的 `system/systemd/nuka-mihomo.service`

通过专用系统用户 `nuka-proxy` + 4 项精确 Linux Capabilities，实现**免 Root 运行、免弹密码框、完整支持 TUN 与进程名分流**：

```ini
[Unit]
Description=NukaOS Mihomo System Proxy Core (TUN + UDS)
After=network-online.target systemd-resolved.service NetworkManager.service
Wants=network-online.target

[Service]
Type=simple
User=nuka-proxy
Group=nuka-proxy
UMask=0007
RuntimeDirectory=nuka-proxy
RuntimeDirectoryMode=0750
StateDirectory=nuka-proxy
StateDirectoryMode=0750
ConfigurationDirectory=nuka/proxy
ConfigurationDirectoryMode=0750

# 4项精确最小能力：TUN建卡与路由(NET_ADMIN) + 低端口DNS/代理绑定(NET_BIND_SERVICE)
# + ICMP/原始套接字(NET_RAW) + 读取他用户/proc/<pid>/fd用于进程名分流(DAC_READ_SEARCH)
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_DAC_READ_SEARCH
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_DAC_READ_SEARCH

# 沙箱加固（注意：进程名分流要求 ProcSubset=all 且不隔离网络命名空间）
NoNewPrivileges=true
ProtectHome=true
ProtectSystem=strict
ReadWritePaths=/var/lib/nuka-proxy /run/nuka-proxy /etc/nuka/proxy
PrivateTmp=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK

ExecStartPre=/usr/bin/mihomo -t -d /var/lib/nuka-proxy -f /etc/nuka/proxy/runtime.yaml
ExecStart=/usr/bin/mihomo -d /var/lib/nuka-proxy -f /etc/nuka/proxy/runtime.yaml
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
```

> **关键安全保障**：Mihomo 的 `external-controller-unix` 会跳过 HTTP Secret 验证，因此强制禁用 TCP 公网监听（仅绑定 `/run/nuka-proxy/mihomo.sock`），并通过 `RuntimeDirectoryMode=0750` + `UMask=0007` 确保内核创建出的 Socket 原生即为 `0660`（无竞态窗口），仅 `nuka-proxy` 用户组成员（安装器已自动将主力用户加入该组）可操控代理内核；同时通过 `system/sysctl/90-nuka-base.conf` 预置 `net.ipv4.ip_forward=1` 与宽松反向路径过滤 `net.ipv4.conf.all.rp_filter=2`，配合 `ProtectKernelTunables=true` 做到最小权限。

#### ② TUN + DNS + `nftables` + Docker / Tailscale 零冲突网络拓扑

这是 Linux 桌面代理最核心的稳定性底座，`nuka-proxy` 编译生成的 `/etc/nuka/proxy/runtime.yaml` 强制固化以下网络基线：

```yaml
mixed-port: 7890
allow-lan: false
mode: rule
log-level: warning
unified-delay: true
tcp-concurrent: true
find-process-mode: strict
external-controller-unix: /run/nuka-proxy/mihomo.sock

dns:
  enable: true
  listen: 127.0.0.1:1053
  ipv6: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - "+.lan"
    - "+.local"
    - "+.localhost"
    - "time.*.com"
    - "ntp.*.com"
    - "+.tailscale.com"
    - "+.ts.net"
    - "geosite:private"
    - "geosite:cn"
  default-nameserver: [223.5.5.5, 119.29.29.29]
  nameserver: [https://dns.alidns.com/dns-query, https://doh.pub/dns-query]
  proxy-server-nameserver: [https://dns.alidns.com/dns-query]
  nameserver-policy:
    "geosite:geolocation-!cn": [https://1.1.1.1/dns-query, https://dns.google/dns-query]

tun:
  enable: true
  device: nuka-tun0
  stack: mixed
  auto-route: true
  auto-redirect: true
  auto-detect-interface: true
  strict-route: true
  dns-hijack:
    - any:53
    - tcp://any:53
  # 核心防冲突：彻底排除 Docker/Podman 网桥、Tailscale、RFC1918 内网与组播段
  route-exclude-address:
    - 192.168.0.0/16
    - 10.0.0.0/8
    - 172.16.0.0/12
    - 100.64.0.0/10
    - fc00::/7
```

配套 `system/nftables/50-nuka-proxy.nft` 显式放行 `iifname "nuka-tun0"` 与 `oifname "nuka-tun0"` 转发，避免系统防火墙阻断 TUN 虚拟网卡回包；同时保持 `systemd-resolved` 正常运行（通过 `dns-hijack: any:53` 透明接管出站 DNS，**绝不强行篡改或锁死 `/etc/resolv.conf`**，从而彻底消除与 NetworkManager 切 Wi-Fi 时的 DNS 争抢问题）。

#### ③ `crates/nuka-proxy` 规则编译器与无断流热重载逻辑

```rust
// crates/nuka-proxy/src/model.rs — 声明式代理配置（~/.config/nuka/proxy.toml & /etc/nuka/proxy/policy.toml）
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ProxyPolicyConfig {
    pub tun_enabled: bool,
    pub mode: ProxyMode,                        // Rule | Global | Direct
    pub subscriptions: Vec<SubscriptionSpec>,   // 名称、URL、更新周期、节点正则过滤、禁用标志
    pub templates: Vec<RuleTemplateBinding>,    // 内置高质规则集 -> 目标策略组映射
    pub quick_rules: Vec<QuickRule>,            // 用户一键添加的最高优先级规则
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct QuickRule {
    pub id: String,
    pub enabled: bool,
    pub match_type: MatchType, // DomainSuffix | DomainKeyword | IpCidr | ProcessName
    pub pattern: String,       // 例: "api.anthropic.com" 或 "cursor"
    pub target_policy: String, // "DIRECT" | "REJECT" | "Proxy-JP" | "Proxy-Auto"
    pub comment: Option<String>,
}
```

**编译与热重载 6 步事务逻辑**：
1. **拉取与清洗订阅**：`reqwest` 拉取各订阅 YAML/Base64，过滤非法/广告节点，对重名节点追加来源前缀去重，并保留本地缓存（离线时无缝沿用上次成功缓存）。
2. **分层规则合并（优先级由高到低）**：
   1. 用户 `quick_rules`（最高优先级：自定义域名、关键词、IP/CIDR、**进程名**）
   2. 预置可视化分流模板（`AI 服务`、`GitHub/开发生态`、`国际流媒体`、`海外学术/文档`、`广告拦截`、`国内直连` — 底层引用预置或定期更新的 Mihomo `mrs` 二进制规则集，加载耗时 `<5ms`、内存极低）
   3. `GEOIP,LAN,DIRECT` → `GEOIP,CN,DIRECT` → `MATCH,Proxy-Auto` 兜底。
3. **预检校验**：先写入 `/etc/nuka/proxy/runtime.yaml.staging`，执行 `mihomo -t -d /var/lib/nuka-proxy -f /etc/nuka/proxy/runtime.yaml.staging` 做完整语法与规则校验；校验失败直接拒绝并把精确行号错误返回给 `nuka-settings` 或 `nuka-mcp`！
4. **原子切换 + 热重载**：`rename` 覆盖 `runtime.yaml` → 通过 Unix Socket `/run/nuka-proxy/mihomo.sock` 发送 `PUT http://localhost/configs?force=true`（Body: `{"path":"/etc/nuka/proxy/runtime.yaml"}`），Mihomo 原地热加载策略树，**避免重启 systemd 服务导致 TUN 设备重建断网**。
5. **健康探针与自动回滚**：重载后 `500ms` 内调用 `GET /version` 与 `GET /proxies` 校验存活；若异常立即还原 `runtime.yaml.bak` 并再次 `PUT /configs?force=true` 恢复联网。
6. **可视化代理页实时交互（`nuka-settings --tab proxy`）**：
   - **分组延迟并发测速**：使用 Tokio `FuturesUnordered` 并发调用 UDS `GET /proxies/{name}/delay?timeout=3000&url=https://www.gstatic.com/generate_204`，按黑金延迟色标渲染（`<100ms` 翠绿 / `100-250ms` 香槟金 / `>250ms` 暗红）；
   - **实时吞吐与连接表**：通过 UDS WebSocket 订阅 `/traffic`（驱动 `nuka-ui::SparklineChart` 60 秒上下行曲线）和 `/connections`（展示每个连接的进程名、目标域名、命中规则、当前节点，支持**点击某条连接一键加「走代理 / 走直连」快捷规则**）；
   - **进程分流选择器**：扫描 `/proc/[0-9]*/comm` 去重列出当前活跃 GUI/CLI 进程，一点即生成 `PROCESS-NAME,<proc>,<group>` 规则。

---

## 9. Layer 8 — AI-Native 控制面（`nuka-guardd`、`nuka-mcp`、`AGENTS.md` 与 `nuka-oobe`）

### 9.1 单一审计面特权守护进程 `crates/nuka-guardd`

为彻底解决“AI 与 GUI 既要能改系统，又绝不能用危险无密码 `sudo`、更不能把系统改瘫”的工程难题，所有 root 级操作收敛到 **`nuka-guardd`**（`systemd` 系统服务，通过 `zbus` 注册 System D-Bus 服务 `org.nukaos.Guard1`）：

#### 精确暴露的白名单 D-Bus 方法（绝不提供 raw shell）

| D-Bus 方法 | Polkit 策略 | 强制前置快照 | 核心行为与防呆校验 |
| :--- | :--- | :-: | :--- |
| `SnapshotCreate(actor, reason)` | `yes`（`wheel` 组免密） | — | 创建带 `userdata="important=yes,actor=..."` 的 Snapper 快照 + 触发 `limine-snapper-sync` |
| `SnapshotList()` / `SnapshotDiff(id_a, id_b)` | `yes`（只读） | — | 返回结构化 JSON 快照清单与变更文件列表 |
| `SnapshotScheduleRestore(id)` | `auth_admin_keep` | — | 校验目标快照完整性并调用 `limine-snapper-restore` |
| `SyncSystemTheme(bundle_path)` | `auth_admin_keep` | 是 | 校验 bundle 内文件仅包含允许的 SDDM/Limine 配置键与静态图像，原子同步 `/usr/share/sddm/themes/nuka` 与 `/boot/limine.conf` 外观段 |
| `ApplyProxyRuntime(staging_path)` | `yes`（`nuka-proxy` 组） | 否（自动保留 `.bak`） | 调用 `mihomo -t` 校验 → 原子落盘 `/etc/nuka/proxy/runtime.yaml` → 通知 UDS 热重载 |
| `ServiceAction(unit, action)` | `auth_admin_keep`（白名单服务组 `yes`） | 仅写变更前 | 仅允许操作白名单前缀/列表内的服务（`nuka-*`、`NetworkManager`、`bluetooth`、`power-profiles-daemon`、`sddm`、`limine-snapper-sync`） |
| `PkgInstall(pkgs)` / `PkgRemove(pkgs)` | `auth_admin_keep` | 是（由事务锁+`snap-pac`双保险） | 校验包名正则 `^[a-z0-9@._+-]+$`，禁止移除核心保护元包（`linux`/`limine`/`btrfs-progs`/`nuka-branding`） |

#### 两阶段事务管线与审计日志逻辑
1. 任何写请求进入 `nuka-guardd`，先尝试获取全局排他文件锁 `/run/nuka-guard/tx.lock`（超时 15 秒返回 `NukaError::BusyLock`，防止 AI 与用户同时跑 `pacman` 锁死数据库）；
2. 读取调用方 D-Bus Peer UID 与进程命令行，通过 `org.freedesktop.PolicyKit1.Authority.CheckAuthorization` 校验权限；
3. 自动触发前置 Snapper 快照并执行 `limine-snapper-sync`（若快照失败，立即返回 `SnapshotGuardAborted` 拒绝后续变更！）；
4. 执行目标白名单动作，失败时自动恢复备份配置；
5. 追加写入一行不可由普通用户修改的 JSONL 到 `/var/log/nuka/ai-audit.jsonl`（权限 `0640 root:wheel`）：
   ```json
   {"ts":"2026-12-18T09:12:04+08:00","tx_id":"tx_9a3f1c","actor":"nuka-mcp:claude-code","uid":1000,"action":"ApplyProxyRuntime","pre_snapshot":42,"diff_summary":"+1 rule: PROCESS-NAME,cursor,Proxy-JP","status":"ok","duration_ms":312}
   ```

### 9.2 系统级 MCP Server：`crates/nuka-mcp`（基于官方 `rmcp` Rust SDK）

- **使用 Crate**：`rmcp = { version = "3", features = ["server", "macros", "transport-io"] }`、`schemars`、`tokio`、`serde_json`、`zbus`、`nuka-core`、`nuka-theme`、`nuka-proxy`。
- **Stdio 协议隔离铁律**：MCP JSON-RPC 独占 `stdout`，`tracing_subscriber` **强制输出至 `stderr` 与 `~/.local/state/nuka/nuka-mcp.log`**，任何代码路径严禁调用 `println!`。
- **Write-Guard 统一拦截器**：每个写类 `#[tool]` 方法均包装在 `execute_guarded_write(req, dry_run)` 中：
  - 支持所有写工具传入 `dry_run: bool`（先返回精确配置 Diff 供 AI 或用户确认）；
  - 用户态写操作（如修改 Hyprland 配置、Theme Token）先做 Schema/语法预检 + 自动备份至 `~/.local/state/nuka/backups/<ts>/`，重载失败自动回滚；
  - 系统态写操作直走 `nuka-guardd` D-Bus 触发 Snapper 快照护栏。

#### 完整 18 个 MCP Tools & Resources 清单

| 分类 | Tool / Resource 名称 | 权限级别 | 核心入参 & 行为 |
| :--- | :--- | :---: | :--- |
| **Resource** | `nuka://agents-guide` | 只读 | 返回 `/etc/nuka/AGENTS.md` 全量系统契约文档 |
| **Resource** | `nuka://system/state` | 只读 | 返回当前主题模式、Hyprland 显示器、代理模式与最新快照号 |
| **主题与桌面** | `nuka_theme_get` | 只读 | 返回合并后的生效 Token、模式与对比度报告 |
| **主题与桌面** | `nuka_theme_patch` | 用户写 | 局部覆写 `theme-overrides.toml`（支持 `mode`/`panel_opacity`/`radius_md`/色值、`dry_run`）→ 编译校验 → 10 端热重载 |
| **主题与桌面** | `nuka_hypr_inspect` | 只读 | 通过 Hyprland IPC 返回 `monitors` / `workspaces` / `clients` / `options` JSON |
| **主题与桌面** | `nuka_hypr_patch_and_reload` | 用户写 | 仅允许修改 `~/.config/hypr/user-overrides.conf` 托管区块 → `hyprctl reload` → 校验 `hyprctl configerrors` 非空则自动回滚 |
| **主题与桌面** | `nuka_shell_configure` | 用户写 | 校验并更新 `~/.config/nuka/shell-config.json`（顶栏模块显隐/位置/毛玻璃），Quickshell 自动热更新 |
| **代理与分流** | `nuka_proxy_status` | 只读 | 返回 TUN 开关、当前模式、各策略组选中节点、连接数与当前吞吐 |
| **代理与分流** | `nuka_proxy_add_rule` | 受控写 | 入参 `{match_type, pattern, target_policy, comment, dry_run}` → 编译 `mihomo -t` 校验 → UDS 热重载 |
| **代理与分流** | `nuka_proxy_remove_rule` | 受控写 | 按 `rule_id` 删除快捷规则并热重载 |
| **代理与分流** | `nuka_proxy_switch_node` | 受控写 | 调用 UDS `PUT /proxies/{group}` 切换策略组节点，支持切 `Rule/Global/Direct` |
| **代理与分流** | `nuka_proxy_test_latency` | 只读 | 并发测速指定策略组并返回延迟排序表 |
| **文件检索** | `nuka_files_search` | 只读 | 直连 `nuka-indexd` UDS，供 AI 毫秒级定位本机文件（无需慢速 `find`） |
| **排障与服务** | `nuka_logs_tail` | 只读 | 受限调用 `journalctl -u <unit> -n <lines> --no-pager -o short-iso`（默认上限 200 行） |
| **排障与服务** | `nuka_service_manage` | 高危写 | 经 `nuka-guardd` 查询/重启白名单服务 |
| **包管理** | `nuka_pkg_search` / `nuka_pkg_install` | 只读 / 高危写 | 搜索官方+`[nuka]` 源；安装经 `nuka-guardd` + Polkit + 前置快照执行 |
| **快照护栏** | `nuka_snapshot_create` / `list` / `diff` | 受控写 / 只读 | 经 `nuka-guardd` 创建语义快照、列举历史与对比两次快照文件差异 |

### 9.3 `/etc/nuka/AGENTS.md` 与 CLI Agent 自动注册

- `/etc/nuka/AGENTS.md` 固化：系统目录映射表、哪些配置必须通过 `nuka-mcp` / `nuka-theme` / `nuka-proxy` 修改（严禁手改 `generated/*` 文件）、系统恢复与快照命令速查。
- `packages/nuka-dotfiles` 在 `/etc/skel` 中为 Claude Code（`~/.claude.json`）、Codex（`~/.codex/config.toml`）、Gemini CLI（`~/.gemini/settings.json`）、OpenCode 预置 `nuka-mcp` 服务器注册模板（均指向 `/usr/bin/nuka-mcp` stdio），并提供懒加载启动包装脚本（仅首次调用对应 CLI 时按需检查安装/认证，不拖慢装机与终端启动）。

### 9.4 `crates/nuka-oobe`（首次进入桌面引导）
- 由 Hyprland `60-autostart.conf` 检测 `~/.local/state/nuka/oobe.pending` 存在时拉起（基于 `nuka-ui` GPUI 全屏黑金模态向导）；
- 4 步轻量化收尾：`Wi-Fi 快速连接` → `导入代理订阅与开启 TUN（可选跳过）` → `深/浅模式与缩放微调` → `AI CLI Agent 登录与 nuka-mcp 自检`；
- 完成后删除 `oobe.pending` 并写入 `oobe.completed`，永不重复打扰。

---

## 10. 硬件适配规格（通用底座 + 正交动态硬件能力探测）

### 10.1 为什么不做「按机型/CPU 世代穷举静态 Profile」？

为每一代 CPU 或显卡组合维护独立静态 Profile 文件会在后续扩展（Arrow Lake、Strix Point、Ryzen 7 H 255、Arc Battlemage、混合双显本、不同无线网卡）时引发**组合爆炸与持续维护泥潭**。NukaOS 采用类似 CachyOS `chwd` 与上游 Linux 内核 modalias 的**「通用固件底座 + 4 维正交能力动态合成」**（实现于 `crates/nuka-core/src/hardware.rs` 的 `resolve_hardware_plan`）：

| 正交维度 | 运行期实时探测来源 | 动态合成规则（零机型硬编码，任意组合自动生效） |
| :--- | :--- | :--- |
| **0. 通用底座** | 所有 x86_64 机器无条件安装 | `linux`, `linux-lts`（双内核安全网）, `linux-firmware`（覆盖 Intel/AMD 核显及 Intel/MediaTek/Realtek 无线网卡）, `sof-firmware`, `alsa-ucm-conf`, `mesa`, `lib32-mesa`, `iwd`, `networkmanager`, `bluez`, `bluez-utils`, `power-profiles-daemon`（互斥禁用 `tlp` / `tuned-ppd` / `amdvlk`） |
| **1. CPU 厂商维** | `/proc/cpuinfo` `vendor_id` | • `GenuineIntel` → `intel-ucode` + `thermald`（服务）<br/>• `AuthenticAMD` → `amd-ucode` + 内核参数 `amd_pstate=active`（**自动排除 `thermald`**）<br/>• 未知厂商 → 双微码兜底 |
| **2. GPU 驱动维（支持任意多卡）** | 遍历 `/sys/class/drm/card*/device/{vendor,device,driver}` | • **Intel (`0x8086`)** → `vulkan-intel`, `lib32-vulkan-intel`, `intel-media-driver`；早期 KMS **直接读取 Live 内核已绑定的驱动名**（Lunar/Panther Lake 自动得 `xe`，旧代自动得 `i915`，零 PCI ID 枚举！）<br/>• **AMD (`0x1002`)** → `vulkan-radeon`, `lib32-vulkan-radeon`, `libva-utils`（新版 `mesa` 已内建 VA-API AV1/HEVC/H.264 硬解），早期 KMS 自动得 `amdgpu`（完整覆盖 **Ryzen 7 H 255 / Radeon 780M** 及后续任意 RDNA 代际）<br/>• **NVIDIA (`0x10de`)** → `linux{,-lts}-headers`, `nvidia-open-dkms`, `nvidia-utils`, `lib32-nvidia-utils`, `egl-wayland`，注入 `nvidia_drm.modeset=1 nvidia_drm.fbdev=1`、`nvidia-{suspend,hibernate,resume}` 及 Hyprland env（若同时检测到 Intel/AMD 核显自动标记 `NUKA_HYBRID_GPU=1` 走核显优先输出）<br/>• **VirtIO (`0x1af4`)** → `vulkan-virtio` + `MODULES=(virtio_gpu)` |
| **3. 形态与虚拟化维** | `/sys/class/power_supply/BAT*` & DMI hypervisor | • 检测到电池（笔记本）→ 自动注入 `mem_sleep_default=s2idle` 与触控板/合盖策略<br/>• 检测到虚拟机 → 自动安装并启用 `qemu-guest-agent`、`spice-vdagent` |
| **4. 可选 Quirk 覆写** | `hardware/quirks.toml`（仅极少数面板/主板补丁） | 仅针对个别真机面板兼容问题提供 UI/安装期可选开关（例如 `amd-edp-psr-flicker` 注入 `amdgpu.dcdebugmask=0x10`、`intel-xe-psr-flicker` 注入 `xe.enable_psr=0`，默认均不开启以保续航） |

> **典型主力验证平台说明**：
> - **Intel Lunar Lake (200V) / Panther Lake (300)**：自动命中 `intel-ucode` + `xe` Early KMS + `vulkan-intel` + `intel-media-driver` + `sof-firmware` + `thermald` + `s2idle`。
> - **AMD Ryzen 7 H 255 系列（Hawk Point Refresh / Zen 4 + Radeon 780M）**：自动命中 `amd-ucode` + `amdgpu` Early KMS + `vulkan-radeon` + Mesa VA-API + `amd_pstate=active`（自动排除 `thermald`）；硬件默认屏蔽 XDNA NPU 故不强依赖 `amdxdna`；通用 `linux-firmware` 自动覆盖同系常见 MediaTek MT7922/7925、Realtek 与 Intel 无线网卡。
> - **Windows 双系统链式引导**：`nuka-install-core` 的 `PartitionMode::ReuseEfiAndFreeSpace` 在挂载现有 ESP 后自动探测 `\EFI\Microsoft\Boot\bootmgfw.efi`，并在 `/boot/limine.conf` 自动生成 `/Windows` 链式引导条目（`protocol: efi_chainload`）。

---

## 11. 分阶段工程实施 Runbook（Phase 0 → Phase 4 精细拆解）

为确保持续可运行、可验收、无长周期“黑盒开发”，整体工程按 **5 个里程碑、26 个原子步骤** 严格推进（Phase 3 拆分为 **Wave 3A** 与 **Wave 3B** 降低交付风险）：

### Phase 0：仓库奠基、视觉母版、单源主题与 CI/自建源跑通

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 0.1** 初始化 Monorepo 与 `nuka-core` | 无 | `cargo`, `rust-toolchain.toml`, `serde`, `schemars`, `thiserror`, `dirs` | 创建根 `Cargo.toml`（workspace）、`AGENTS.md`、`crates/nuka-core/`（实现 `NukaPaths`、`IpcEnvelope`、`NukaError` 及配置分层解析）；初始化 Git 仓库 | `cargo check --workspace` 与 `cargo test -p nuka-core` 零警告通过 |
| **Step 0.2** 品牌矢量母版与资产派生管线 | 无 | `resvg` / `rsvg-convert`, Python `Pillow` | 将 `assets/logo/nuka-logo.png` 矢量化为 `assets/logo/nuka-logo.svg`；编写 `assets/logo/derive-assets.py` 一键派生图标/Limine 背景/Plymouth 48 帧/Fastfetch PNG & ASCII | 运行 `python assets/logo/derive-assets.py --check` 产出全部尺寸文件且校验非空与透明度正确 |
| **Step 0.3** `theme/tokens.toml` 与 `nuka-theme` 初版 | Step 0.1 | `toml`, `minijinja`, `csscolorparser`, `sha2`, `tempfile`, `clap` | 编写 `theme/tokens.toml`、`theme/templates/*`、`crates/nuka-theme/`（实现 `ThemeTarget` trait、暗/亮合并、WCAG AA 校验、原子写入与哈希去重） | `cargo run -p nuka-theme -- validate` 返回 `PASS`；`nuka-theme apply --output-root /tmp/test-theme` 完整产出全部 10 端配置文件且二次运行跳过重写 |
| **Step 0.4** PKGBUILD 骨架、GPG 签名源与 GHA CI | Step 0.1–0.3 | GitHub Actions, `archlinux:base-devel`, `gpg`, `repo-add`, `rclone`(R2) | 编写 `packages/{nuka-keyring,nuka-branding,nuka-cli-suite}/PKGBUILD`、`branding/os-release/99-nuka-branding.hook`、`.github/workflows/{ci-rust.yml,build-repo.yml}` | Push 触发 `build-repo.yml`，成功在 R2/Pages 发布签名版 `nuka.db.tar.zst` 与首批包，容器内 `pacman -Sy` 校验签名通过 |
| **Step 0.5** 最小可启动 `archiso` 流水线 | Step 0.4 | `archiso` (`mkarchiso`), `qemu-system-x86_64`, `edk2-ovmf` | 编写 `iso/{profiledef.sh,pacman.conf,packages.x86_64,airootfs/...}` 与 `.github/workflows/build-iso.yml`（拉取 `[nuka]` 源并打入 `nuka-branding` + `nuka-keyring`） | CI 产出 `NukaOS-x86_64.iso`；本地 QEMU+OVMF 启动至 TTY，`cat /etc/os-release` 输出 `ID=nukaos` 且 `pacman -Sl nuka` 正常列出包 |

---

### Phase 1：确定性装机引擎、TUI 安装器与全链路开机快照闭环

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 1.1** `nuka-install-core` 10 阶段引擎 | Step 0.1 | `serde`, `schemars`, `tokio::process`, `sgdisk`, `cryptsetup`, `btrfs-progs`, `pacstrap` | 实现 `crates/nuka-install-core/`：`InstallPlan`、实时 `/proc/cpuinfo` & `sysfs` DRM 能力探测（调用 `nuka-core::resolve_hardware_plan`）、Stage 1–10 幂等编排器与 `--dry-run` 模式 | `cargo test -p nuka-install-core` 覆盖全部 10 阶段命令计划生成、跨平台硬件合成与防误选 Live 盘单元测试 |
| **Step 1.2** `nuka-installer` 黑金键盘 TUI | Step 1.1 | `ratatui`, `crossterm` | 实现 `crates/nuka-installer/`：7 步纯键盘黑金状态机、磁盘二次确认弹窗、Plan JSON 预览与异步实时安装日志流；打入 `iso/packages.x86_64` 与 `tty1` 自动拉起脚本 | QEMU 启动 ISO 后全键盘走通 7 步界面并可切换 `--dry-run` 预览完整分区/子卷方案 |
| **Step 1.3** Limine + Btrfs + Snapper + `sd-btrfs-overlayfs` 闭环 | Step 1.1 | `limine`, `limine-mkinitcpio-hook`, `limine-snapper-sync`, `snapper`, `snap-pac` | 打包 AUR 工具入 `[nuka]` 源；固化 2 GiB ESP `/boot`、`systemd` initramfs + `sd-btrfs-overlayfs`、5 子卷布局、基线快照与 `/etc/default/limine` | QEMU 真实装机后重启：Limine 显示主内核 + LTS + `Snapshots` 菜单；执行 `pacman -S sl` 后自动新增前后快照并同步到 Limine |
| **Step 1.4** Plymouth + SDDM + Fastfetch 品牌视觉闭环 | Step 0.2, 1.3 | `plymouth`, `sddm`, `qt6-declarative`, `fastfetch` | 实现 `branding/plymouth/nuka-gold.*`、`branding/sddm/Main.qml`、`branding/fastfetch/` 与 `packages/nuka-boot-themes/PKGBUILD` | QEMU 完整开机录屏确认：`Limine(黑金) → Plymouth(无闪烁银金动画) → SDDM(黑白金玻璃卡片)` 全链路零报错；选旧快照启动后运行 `limine-snapper-restore` 3 秒无损回滚 |

---

### Phase 2：Hyprland 桌面外壳、搜索、终端、输入法与系统级代理底座

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 2.1** 模块化 Hyprland 与 `hyprpolkitagent` | Step 0.3, 1.4 | `hyprland`, `hyprpolkitagent`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `hypridle` | 编写 `dotfiles/hypr/{hyprland.conf,conf.d/*}`、`generated/colors.conf` 链接与 `packages/nuka-dotfiles` | SDDM 登录后丝滑进入 Hyprland；`hyprctl configerrors` 为空；`pkexec true` 正常弹出黑金风格 Polkit 认证窗 |
| **Step 2.2** Caelestia Shell (`nuka-shell`) 裁剪与黑金化 | Step 2.1 | `quickshell`, `qt6-base`, `pipewire`, `wireplumber` | 编写 `shell/caelestia-nuka/`：剥离自带启动器与壁纸取色，接入 `Palette.qml` + `shell-config.json` `FileView` 热监听，实现 Bar / 控制中心 / 通知 / OSD / 锁屏与 `ProxyCapsule.qml`；打包 `nuka-shell` | 登录自动拉起顶栏且常驻内存 `<120 MB`；修改 `shell-config.json` 毫秒级热更新；`nuka-theme set-mode light/dark` 顶栏瞬时变色 |
| **Step 2.3** Walker + Elephant 独立全局搜索 | Step 2.1 | `walker-bin`, `elephant`, `cliphist` | 将 Walker/Elephant 打包入 `[nuka]` 源；编写 `dotfiles/walker/style.css` 黑白金皮肤与 `shell/elephant-plugins/nuka-actions`（实现 `theme:` / `power:` / `snap:` / `proxy:` 路由） | `Super + Space` `<25ms` 唤起黑金启动器；输入 `theme: light` 即刻切换全桌面亮色模式；剪贴板与计算器可用 |
| **Step 2.4** Ghostty + Zsh + Fcitx5/Rime + GTK/Qt 统一主题 | Step 0.3, 2.1 | `ghostty`, `zsh`, `antidote`, `starship`, `fcitx5`, `fcitx5-rime`, `rime-ice-git`, `adw-gtk-theme`, `kvantum`, `qt6ct` | 编写 `dotfiles/{ghostty,zsh,fcitx5,gtk-qt}` 与 Ozone flags 注入脚本 | `time zsh -i -c exit` 冷启动 `<50ms`；Ghostty 内 `nuka-fetch` 渲染高清金黑 Logo；在 Ghostty / Firefox / Electron 应用中 Fcitx5 雾凇拼音正常上屏且候选窗位置精准 |
| **Step 2.5** `nuka-proxy` 核心引擎与 `nuka-mihomo.service` | Step 0.1, 2.2 | `mihomo`, `nftables`, `reqwest`, `serde_yaml`, `hyper-util`(UDS) | 实现 `crates/nuka-proxy/`（订阅清洗、模板规则编译、`mihomo -t` 预检、UDS 热重载与失败回滚）、`system/systemd/nuka-mihomo.service` 与 `system/nftables/50-nuka-proxy.nft` | 重启开机无需手动操作，`curl` 终端、`pacman` 与浏览器自动走 TUN 智能分流；Docker 容器出网与本地 `192.168.x.x` 局域网无冲突；顶栏 `ProxyCapsule` 正确显示并可一键切模式与节点 |

---

### Phase 3：Rust + GPUI 原生应用生态（双波次交付）

#### Wave 3A：GPUI 冒烟门禁、`nuka-ui` 底座与 `nuka-settings`（含一等代理分流页）

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 3.0** 72 小时 GPUI Wayland 冒烟门禁 | Step 2.4 | `gpui`, `gpui_platform` (`wayland`), `vulkan-intel`, `wl-clipboard-rs` | 编写 `crates/nuka-ui/examples/wayland_smoke.rs`，逐项实测 Fcitx5 `text-input-v3`、HiDPI `1.5x/2x`、`text/uri-list` 剪贴板与跨窗口 DnD，锁定 `Cargo.lock` 与兜底桥接策略 | 4 项冒烟测试在 Hyprland 真机/VM 全部通过并记录基线报告（门禁通过方可进入 3.1） |
| **Step 3.1** `crates/nuka-ui` 共享组件库 | Step 3.0 | `gpui`, `gpui-tokio`, `notify` | 实现 `NukaTheme` Global 与 `gpui-theme.json` 热监听、全套黑白渐变+金色原语（`GradientSurface`/`GoldFocusRing`/`VirtualList`/`SplitPane`/`SparklineChart`/表单/弹窗/键盘焦点路由） | 运行 `nuka-ui` Storybook 示例程序，10 万行 `VirtualList` 滚动 `>=120fps`，执行 `nuka-theme set-mode light` 窗口零重启瞬间切换 |
| **Step 3.2** `nuka-settings` 核心框架与硬件设置页 | Step 3.1 | `zbus` (NM/BlueZ/UPower/PPD), Hyprland IPC, PipeWire | 实现 `crates/nuka-settings/` 主框架（`SettingsModule` trait + `Ctrl+K` 搜索）及声音/显示（含 15s 自动回滚）/网络蓝牙/电源/外观顶栏/快照 6 个页面 | 完整替代 `pavucontrol`/`nm-connection-editor`/`blueman`/`nwg-displays`，每项修改实时生效且异常断连不崩溃 |
| **Step 3.3** `nuka-settings` 一等公民「代理与简易分流」页 | Step 2.5, 3.2 | `nuka-proxy`, `tokio-tungstenite` (UDS WS) | 实现订阅管理、可视化规则模板下拉绑定、`/proc` 进程选择器与快捷规则一键添加、分组并发测速（黑金色标）、实时吞吐折线图与活跃连接表（点连接一键加分流规则） | 在 UI 添加某域名/进程规则后 `<1s` 完成校验与 UDS 热重载且不断流，活跃连接表实时可见命中新规则 |

#### Wave 3B：全局实时索引（`nuka-fswatchd` + `nuka-indexd`）与 `nuka-files`

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 3.4** `nuka-fswatchd` + `nuka-indexd` 实时索引 | Step 0.1 | `nix`(fanotify/SO_PEERCRED), `jwalk`, `roaring`, `nucleo-matcher`, `redb`, `notify` | 实现 `crates/nuka-fswatchd/`（最小权系统监听与 UID 权限过滤）、`crates/nuka-indexd/`（紧凑 Path Arena + 3-gram 倒排 + `redb` 持久化 + `inotify` 降级）及对应 systemd units | 在 50 万+ 文件测试盘上：`nuka-indexd` 内存 `<120 MB`、新建/重命名文件 `<300ms` 可搜、CLI 压测 P99 响应 `<10ms`；权限隔离测试确认普通用户搜不到 `/root` 路径 |
| **Step 3.5** `nuka-files` 异步文件管理器（对标 Arke） | Step 3.1, 3.4 | `nuka-ui`, `tokio`, `zbus`(udisks2), `trash`, `syntect`, `image` | 实现 `crates/nuka-files/`：Arc 垂直标签栏、双栏模式、分片流式加载（防大目录卡顿）、Btrfs `FICLONE` Reflink 零拷贝复制、缩略图磁盘 LRU、`udisks2` 挂载弹出、代码/图片/压缩包预览与 `indexd` 瞬时全局搜索 | 打开 10 万文件目录首帧 `<30ms` 且滚动零掉帧；Btrfs 同盘复制 5GB 文件 `<100ms`；回收站、拖拽、右键脚本全正常 |
| **Step 3.6** 启动器接入 `nuka-indexd` 与 `nuka-oobe` | Step 2.3, 3.4, 3.1 | `rofi-wayland` / Elephant, `nuka-ui` | 编写极简无灰字全局文件检索插件直连 `indexd.sock`（支持 `Ctrl+Enter` 调用 `nuka-files --reveal`）；实现 `crates/nuka-oobe/` 4 步首启引导；打包 `nuka-gui-suite` | 在桌面按 `Super+Space` 毫秒级秒搜全盘文件并回车定位；新用户首次进入 Hyprland 自动弹出 `nuka-oobe` 且完成后不再弹出 |
| **Step 3.7** `nuka-mail` 本地优先 Rust 统一邮箱（对标 `OmniMail-APP`） | Step 3.1, 2.5 | `nuka-ui`, `async-imap`, `lettre`, `mail-parser`, `encoding_rs`, `rusqlite`(FTS5), `oo7`, `ammonia`, `hickory-resolver` | 先出高分三栏视觉设计稿 → 实现 `crates/nuka-mail/`：18+ 邮局预设（含 Linux.do 4 阶段诊断、网易 `RFC2971 ID`、QQ `IDLE` 自愈与 `GB18030`）、SQLite WAL + FTS5 + Zstd CAS 存储、`oo7` 凭据库、DMARC/外链防护、5 步 `PrivacyGuard` 翻译与 BYOK AI、以及 `nuka-mcp` 只读/草稿工具 | 本地多账号同时接入（含 163/QQ/Gmail/Linux.do）零明文凭据；10 万封本地邮件 FTS5 检索 `<20ms`；验证码邮件自动被 `PrivacyGuard` 拦截不外发；`nuka-theme` 暗/亮无缝跟随 |

---

### Phase 4：AI-Native 安全控制面与 Intel 真机 v0.1.0 发布

| 步骤 | 前置依赖 | 使用工具 / 包 / Crate | 涉及文件与核心实现逻辑 | 可执行验收标准 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 4.1** `nuka-guardd` 特权守护进程与 Polkit 护栏 | Step 1.3, 2.5 | `zbus`, `polkit`, `snapper`, `fs2`(文件锁) | 实现 `crates/nuka-guardd/`（System D-Bus `org.nukaos.Guard1`、全局事务锁 `/run/nuka-guard/tx.lock`、白名单原语、自动前置 Snapper 快照 + `limine-snapper-sync`、审计日志 `/var/log/nuka/ai-audit.jsonl`）与 `system/polkit/*` | 非授权用户/非法包名/越权路径均被拒绝；合法写操作前必现新 Snapper 快照且审计日志完整记录；并发写请求正确互斥不破坏数据库 |
| **Step 4.2** `nuka-mcp`（官方 `rmcp` SDK）与 `AGENTS.md` | Step 4.1, 3.3, 3.4 | `rmcp` (`server`,`macros`,`transport-io`), `schemars` | 实现 `crates/nuka-mcp/` 全部 18 个 Tools/Resources、Write-Guard（`dry_run` + 自动备份/回滚 + 调 `nuka-guardd`）、完善 `/etc/nuka/AGENTS.md` 与主流 CLI Agent 自动注册配置 | 通过 MCP Inspector 与真实 Claude Code / Codex 客户端联调：发出自然语言指令「调低顶栏透明度并把 `api.anthropic.com` 分流到日本节点」，自动打快照 → 校验 → 零重启热生效 → 审计落盘 |
| **Step 4.3** `nuka-meta` 元包整合与全栈 CI 回归 | Step 4.1, 4.2 | `makepkg`, `mkarchiso`, QEMU/KVM | 完成 `packages/nuka-meta/PKGBUILD`、打包全部自定义软件入 `[nuka]` 源，跑通完整 `build-repo.yml → build-iso.yml` 全链路 | 在干净 QEMU 虚拟机中从零 ISO 全键盘装机 → 走通开机动画、OOBE、代理、文件管理器、设置中心、AI MCP 全流程零手动修补 |
| **Step 4.4** Intel Lunar Lake / Panther Lake 真机实测 | Step 4.3 | P0 真机设备（Core Ultra 200V / 300） | 真机 U 盘安装实测：`xe` 核显 Vulkan/VA-API 硬件解码、SOF/CS42L43 扬声器与麦克风、Wi-Fi 7 (`BE200/BE201`) 漫游、高分屏 `1.5x/2x` 缩放、`s2idle` 休眠唤醒耗电、`thermald` 温控与双内核切换 | 硬件 Checklist 100% 绿灯；人为破坏系统配置后重启经 Limine 3 秒进入快照并 `limine-snapper-restore` 无损还原 |
| **Step 4.5** 发布 NukaOS `v0.1.0` & 冻结双系统/多硬件回归 | Step 4.4 | GitHub Releases, `sha256sum`, `gpg` | 打 `v0.1.0` Tag 发布正式 ISO + SHA256 + GPG 签名；校验 `resolve_hardware_plan` 对 Intel / AMD R7 H 255 / NVIDIA 混显 / `ReuseEfiAndFreeSpace` 双系统的回归测试全绿 | Release 页面资产齐全可公开验证；纯 Arch（Intel/AMD 均可）机器配置 `[nuka]` 源后执行 `pacman -S nuka-meta` 亦可平滑切换 |

---

## 12. 质量保障、自动化测试矩阵与故障应急手册

### 12.1 四层自动化测试金字塔

1. **L1 静态与单元测试（Windows / WSL2 / GHA PR 秒级门禁）**：
   - `cargo fmt --check` + `cargo clippy --workspace --all-targets -- -D warnings`
   - `nuka-core` JSON Schema 快照测试、`nuka-theme` WCAG 对比度与 10 端模板渲染黄金快照测试（`insta`）、`nuka-proxy` 规则优先级合并与非法 YAML 拒绝测试、`nuka-install-core` 10 阶段 `--dry-run` 计划断言、`nuka-indexd` 百万虚拟路径内存与检索延迟基准测试（`criterion`）。
2. **L2 隔离系统集成测试（Arch 容器 / `systemd-nspawn`）**：
   - `nuka-mihomo` 语法预检与 UDS 热重载回滚测试；
   - `nuka-guardd` 白名单越权拦截、并发文件锁冲突、审计日志格式校验；
   - `nuka-mcp` 基于 `stdio` 的全 18 工具端到端协议回归（断言 `stdout` 零杂散日志）。
3. **L3 全链路装机与快照回滚测试（QEMU + OVMF + KVM）**：
   - 使用自动化串口/期待脚本驱动 ISO 在虚拟 NVMe 磁盘完成 LUKS2 + Btrfs + Limine 安装 → 重启断言 `ID=nukaos`、所有 `nuka-*` systemd 服务 `active (running)`、Limine 菜单包含 `Snapshots` → 故意破坏 `/etc/fstab` 后通过快照启动并验证恢复。
4. **L4 图形与真机回归（Hyprland + Intel Lunar Lake / Panther Lake）**：
   - GPUI Wayland 4 项冒烟集（IME / HiDPI / Clipboard / DnD）；
   - 真机硬件 Checklist（`xe` Vulkan/VA-API、SOF 音频、Wi-Fi 7、`s2idle` 过夜掉电、蓝牙音频、外接双屏热插拔）。

### 12.2 典型灾难故障与恢复对照表

| 故障现象 | 根因定位方向 | NukaOS 标准化恢复路径 |
| :--- | :--- | :--- |
| **升级内核后音频失声 / Wi-Fi 7 断连 / 黑屏** | 上游滚动 `linux` 内核回归 | 重启在 **Limine 菜单选 `NukaOS (linux-lts)`** 立即进桌面正常办公，等待上游内核修复 |
| **AI 或手改 `/etc` / 驱动配置导致系统无法进桌面** | 错误系统配置或损坏的软件包升级 | 重启 → **Limine `Snapshots`** 选数分钟前的 `nuka-ai` 或 `snap-pac` 快照 → `sd-btrfs-overlayfs` 3 秒进只读桌面确认完好 → 执行 `sudo limine-snapper-restore` 转正重启（`/home` 与 `/var/log` 零损失） |
| **修改代理分流规则导致全机断网** | 订阅节点全挂或路由规则误配 | ① `nuka-proxy` 预检失败已自动拦截并回滚 `runtime.yaml.bak`；② 若节点失效，点击顶栏 `ProxyCapsule` 切 `Direct`，或终端执行 `nuka-proxy mode direct` / `sudo systemctl stop nuka-mihomo` 秒恢复直连 |
| **多屏配置错位/刷新率超限导致黑屏** | Hyprland `10-monitors.conf` 写入错误模式 | `nuka-settings` 15 秒无确认自动还原上一份 `10-monitors.conf` 并 `hyprctl reload` |
| **AMD R7 H 255 高刷 eDP 屏幕偶发微闪或掉帧** | 部分笔记本面板与 `amdgpu` PSR（Panel Self Refresh）兼容性问题 | 在 `/boot/limine.conf` 内核参数临时或通过 `nuka-settings` 硬件开关追加 `amdgpu.dcdebugmask=0x10` 禁用 PSR 后重启验证 |
| **ESP `/boot` 分区空间告急（>85%）** | 过多历史快照镜像未清理 | `limine-snapper-sync` 已配置 `LIMIT_USAGE_PERCENT=85` 自动裁剪最旧非重要快照；手动可执行 `sudo snapper -c root cleanup number && sudo limine-snapper-sync` |
| **`nuka-fswatchd` 不可用或索引内存飙升** | 容器/WSL2 环境或误索引海量构建缓存目录 | 自动降级为 `$HOME` `inotify` 模式；`nuka-indexd` 内置 `MemoryMax=512M` systemd 硬限与 `~/.config/nuka/index-ignore` 自动排除 `target/`、`node_modules/`、`.cache/` |
