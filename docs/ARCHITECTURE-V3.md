# NukaOS v3.0 系统演进架构规格书（Plugins Ecosystem · Dynamic Island · Workstation Telemetry）

> **版本**：`v3.0 Evolution Spec`（承接 [docs/ARCHITECTURE.md](ARCHITECTURE.md) `v1.0` 与 [docs/ARCHITECTURE-V2.md](ARCHITECTURE-V2.md) `v2.0`）  
> **视觉与工程规范**：严格遵循 [AGENTS.md](../AGENTS.md) 第 2 节（`2560×1440` 高分紧凑密度、零冗余解释性灰色小字、纯色微磨砂浮层、中性高对比主控件 + 清新语义色 + 克制香槟金 `<= 5%` 点睛）

---

## 1. v3.0 十大演进总览

| # | 能力模块 | 实现载体 | 架构归属 | 关键交付物 |
| :-: | :--- | :--- | :---: | :--- |
| **1** | **原创系统声效体系** | Python 物理建模 DSP + `nuka-sound` | **Core OS** | `assets/sounds/generate_soundscape.py`（48kHz 立体声 21 组原创 D-Lydian × 钟表擒纵声效 + `soundscape-manifest.json`）+ Settings 音频页试听 |
| **2** | **系统级看板** | `crates/nuka-kanban` + `KanbanPanel.qml` | **First-Party Plugin** | 本地任务 + `gh`（GitHub Issue/PR/Review/通知）+ `glab`（GitLab Issue/MR/Review/To-Do）严格区分 `Local / GitHub / GitLab` 来源徽标 |
| **3** | **双极指针主题** | `assets/cursors/build_cursors.py` + `nuka-theme` | **Core OS** | 以 Overwatch 指针为原型构建 **`Nuka-Alabaster`（白指针·暗底）** 与 **`Nuka-Obsidian`（黑指针·亮底）** 完整 Xcursor（24/32/48/64）+ Hyprcursor，随深浅主题自动反转 |
| **4** | **轻量化服务器探针** | `probe/{agent.py,deploy.sh}` + `crates/nuka-probe` + `ServerProbePanel.qml` | **First-Party Plugin** | 参考 `cppla/ServerStatus` 的零依赖 Linux 探针（IPv4/v6、地区、累计流量、三网 TCP 延迟/丢包、CPU/MEM/DSK/Swap/连接数），支持仓库一键 `curl \| sudo bash` 自动部署 + **Cloudflare Tunnel（`cloudflared`）零公网端口 HTTPS 穿透**与 Push 推送模式 |
| **5** | **动态媒体中岛** | `crates/nuka-media` + `MediaIsland.qml` | **First-Party Plugin** | 顶栏居中无缝反向圆角（Concave Fillet）下拉中岛，MPRIS2 多源音乐/视频控制（封面、进度条、切源 `SOURCES`） |
| **6** | **原生 Rust 截图/录屏** | `crates/nuka-capture` + `nuka-shot-bar` | **Core OS** + HUD Plugin | 毫秒级启动纯 Rust Wayland 区域/窗口/全屏截图（OCR/标注/问 AI）+ 硬件加速 VAAPI/软编降级 MP4/WebM/GIF 录屏 + 顶栏 `REC` 胶囊 |
| **7** | **底部建筑感 Dock** | `NukaDock.qml` | **First-Party Plugin** | 46px 紧凑磨砂浮层 Dock、macOS 式平滑悬停微抬与邻域波浪缩放、香槟金焦点横条、核心应用与工具清晰分隔 |
| **8** | **统一桌面壁纸管理** | `crates/nuka-wallpaper` + `WallpaperPopover.qml` + `apps/nuka-wallpaper-gui` | **First-Party Plugin** + App | 6 张官方深/浅建筑壁纸库 + 顶栏 3×2 壁纸快切浮层（含双色绑定/随机切换）+ 三栏专业版 **`Wallpaper Studio`**（搜索/目录监听/实时微缩桌面预览/分屏指定/填充与过渡动效/轮播随机/锁屏联动） |
| **9** | **性能监控面板** | `crates/nuka-perf` + `PerfMonitorPanel.qml` | **First-Party Plugin** | 纯 Rust `/proc` + `/sys` + GPU 实时采集（CPU/RAM/GPU/NET 四象限渐变面积波形图 + Top 进程 + 调度器状态） |
| **10** | **系统级 Plugin 引擎** | `crates/nuka-plugins` (`nuka-plugin`) + `PluginsPage.qml` | **Core OS** | 完备 `plugin.toml` Schema v1（JSON Schema 导出）、能力权限分级、多目录发现、实时热编译至 Quickshell / Hyprland / MCP、脚手架生成器 |

---

## 2. 2560×1440 顶栏三段式人因排布架构

为了把 **看板 / 探针 / 壁纸 / 性能监控** 全部收口到 `28px` 顶部状态栏且绝不杂乱，顶栏右侧按**“实时数值频度 + 交互属性”**从内向外划分为三组，组间以 `1px × 12px` 建筑竖线分隔：

```text
[ Nuka | I II III IV V ]          [ ⏸ Midnight City ]          [ REC · Rule 38ms · 3/3 · 24% ] | [ 看板6 · 壁纸 ] | [ WiFi Vol Bat 19:42 · Bell · Theme ]
       左：空间导航                     中：动态媒体中岛                 右-A：实时数据胶囊组         右-B：工作台浮层组          右-C：不可漂移系统托盘
```

1. **Group A · 实时数据胶囊组**（`REC` 仅录屏时出现 · `Proxy 38ms` · `Probes 3/3` · `Perf 24%`）：全部带等宽实时数值，方便余光扫读；点击就地展开对应磨砂浮层。
2. **Group B · 工作台快捷浮层组**（`Kanban` 图标+微数字 · `Wallpaper` 图标）：统一 `24px` 节拍图标按钮，点击直接在顶栏下方展开 3 列看板或壁纸快切浮层（并可一键跳入完整 `Wallpaper Studio`）。
3. **Group C · 不可漂移系统托盘**（Control Center · Notification Bell · Theme Polarity Toggle）：永远锚定最右侧，确保肌肉记忆绝对稳定。
4. **底部 Dock 去重**：因为看板、探针、性能已收口到顶栏，底部 `NukaDock` 保持极度纯粹（核心应用 + 快捷截屏/壁纸 Studio），视觉零重复。

---

## 3. 系统级 Plugin 定义规范（`plugin.toml` Schema v1）

JSON Schema 真源：[plugins/schema/plugin.v1.schema.json](../plugins/schema/plugin.v1.schema.json)（可随时通过 `nuka-plugin schema` 导出）。

### 3.1 发现与编译链路
- **系统内置插件**：`/usr/share/nuka/plugins/<id>/plugin.toml`
- **用户自定义插件**：`~/.local/share/nuka/plugins/<id>/plugin.toml`（同名 ID 自动覆盖系统插件）
- **开关与排序状态**：`~/.config/nuka/plugins.toml`
- **编译产物**（`nuka-plugin compile` 原子生成，供桌面与 AI 实时监听）：
  1. `~/.config/nuka/plugins-registry.json` → `nuka-shell` (`FileView`) 零重启热挂载/卸载插槽；
  2. `~/.config/hypr/generated/plugins-keybinds.lua` → `hyprland.lua` 自动 `require` 注册插件快捷键；
  3. `~/.config/nuka/plugins-mcp-tools.json` → `nuka-mcp` 动态向 CLI Agent 暴露插件工具。

### 3.2 系统扩展插槽（`[[mounts]]`）
| 插槽 `slot` | 挂载位置 | 典型插件 |
| :--- | :--- | :--- |
| `bar.left` / `bar.center` / `bar.right` | 顶栏状态胶囊/触发按钮 | `nuka-proxy-hud`, `nuka-probes`, `nuka-perf`, `nuka-kanban`, `nuka-wallpaper`, `nuka-capture-hud` |
| `bar.island` | 顶栏居中反向圆角灵动中岛 | `nuka-media-island` |
| `dock.surface` | 底部建筑感 Dock 栏 | `nuka-dock` |
| `panel.popover` / `panel.drawer` | 顶栏下方磨砂浮层/抽屉 | `nuka-kanban`, `nuka-probes`, `nuka-perf`, `nuka-wallpaper`, `nuka-proxy-hud`, `nuka-ai-hud` |
| `desktop.widget` | 桌面层常驻小组件 | 用户自定义天气/时钟/股票卡片 |
| `settings.tab` | `Nuka Settings` 扩展配置页 | 第三方插件配置面板 |
| `rofi.action` | Rofi Actions 快捷指令 | `nuka-wallpaper` 等 |

### 3.3 快速开发一个新插件
```bash
nuka-plugin scaffold my-weather --name "Weather" --template bar-panel
nuka-plugin validate ~/.local/share/nuka/plugins/my-weather
nuka-plugin compile
```

---

## 4. Core OS vs. Plugin 重写与架构边界决策矩阵

> 回答核心工程问题：**哪些既有及新增组件应该用 Plugin 重写/承载，哪些必须留在 Core OS？**

### 4.1 已用 Plugin 承载或从旧实现重构为 First-Party Plugin 的组件（9 个）
| 插件 ID | 来源 | 为什么必须插件化 |
| :--- | :--- | :--- |
| **`nuka-proxy-hud`** | **重构自旧 `shell.qml` 硬编码** | 并非所有用户都用 Mihomo（部分用户用企业 VPN / WireGuard / 直连），抽离后可一键禁用释放顶栏空间与后台流 |
| **`nuka-ai-hud`** | **重构自旧 `nuka-ai-drawer` 强绑定** | 桌面 AI 入口属于可选工作流增强，插件化后可按需关闭或替换为第三方 Agent 抽屉 |
| **`nuka-media-island`** | v3.0 新增 | 纯 MPRIS2 消费端，极简工作流用户可按需开关 |
| **`nuka-dock`** | v3.0 新增 | 偏纯键盘平铺（Tiling）极客可一键关闭底部 Dock，零常驻开销 |
| **`nuka-kanban`** | v3.0 新增 | 开发者工作流组件（依赖 `gh`/`glab`），天然属于可插拔系统组件 |
| **`nuka-probes`** | v3.0 新增 | 运维/多机开发者专属组件，无远程服务器的用户可一键关闭停止轮询 |
| **`nuka-perf`** | v3.0 新增 | 实时高频采集组件，低功耗续航模式下可一键关闭节省唤醒 |
| **`nuka-wallpaper`** | v3.0 新增 | 顶栏壁纸快切浮层与 Studio 入口，易于扩展支持动态视频壁纸/在线图库插件 |
| **`nuka-capture-hud`** | v3.0 新增 | 顶栏 `REC` 状态指示与快捷键绑定通过插件声明，底层仍由原生 Rust `nuka-capture` 驱动 |

### 4.2 严禁插件化、必须保留在 Core OS 的组件
| 组件 | 保留在 Core OS 的工程铁律 |
| :--- | :--- |
| `nuka-guardd` / `nuka-polkit-agent` / `nuka-vault` | **安全信任根（TCB）**：涉及 root 提权、Snapper 事务锁、密钥环与 Polkit 鉴权，绝不允许插件绕过或替换 |
| `nuka-install-core` / `nuka-installer` / `nuka-boot-themes` | **启动与装机底座**：Live ISO、分区加密、Limine/Plymouth/SDDM 处于桌面会话之前 |
| `nuka-core` / `nuka-theme` / `nuka-plugins` | **系统微内核与契约真源**：主题 Token 编译、插件引擎本体与共享 Schema 是所有插件运行的地基 |
| `nuka-sound` + `assets/sounds/` + `assets/cursors/` | **基础感知资产层**：声效播放与双极指针属于底层主题/音频基础设施，由所有核心应用与插件共同调用 |
| `nuka-capture`（核心二进制） | **实时性能红线**：截图与 60fps 硬件录屏要求 `<5ms` 启动与直连 Hyprland Socket，核心二进制留在 Core OS，仅将 HUD/热键暴露为插件 |
| `nuka-shell` 核心宿主（顶栏底座/工作区/通知服务/OSD/Control Center） | **桌面宿主外壳**：提供 `org.freedesktop.Notifications` 单例服务与插件插槽容器 |
| `nuka-indexd` / `nuka-contextd` / `nuka-mcp` | **统一总线与 AI 宿主**：`nuka-mcp` 作为宿主动态加载 `plugins-mcp-tools.json`，自身保持核心稳定 |

### 4.3 后续可平滑演进为可选 Plugin 的既有组件（Phase 3.1 规划）
- `nuka-schedd` 调度器状态胶囊（`nuka-scheduler-hud`）：给不需要手动切 `sched_ext` 档位的用户提供隐藏选项；
- `nuka-cheatsheet` 快捷键速查浮层：改为声明式 `panel.overlay` 插件，自动聚合所有已启用插件的 `[[keybinds]]`。
