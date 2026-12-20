# NukaOS — AI Collaboration, UI Design & Engineering Contract (`AGENTS.md`)

> 本文件同时作为 **NukaOS Monorepo 开发规范** 与 **目标系统 `/etc/nuka/AGENTS.md` 契约母版**，供所有 CLI Agent（Claude Code / Codex / Gemini CLI / OpenCode）与人类开发者共同遵守。

## 1. 项目定位与架构真源

- **系统规格真源**：
  - [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)（`v1.0` 基础底座与特权分层）
  - [docs/ARCHITECTURE-V2.md](docs/ARCHITECTURE-V2.md)（`v2.0` AI-Native ACP + 统一液态磨砂 HUD + 动态调度）
  - [docs/ARCHITECTURE-V3.md](docs/ARCHITECTURE-V3.md)（`v3.0` 系统级 Plugin 生态、动态中岛、Dock、看板、探针、性能监控、原生 Rust 录屏截图、双极指针与原创声效）
- **视觉基调**：**纯色建筑感微磨砂黑白灰阶（Obsidian ↔ Alabaster）+ 清新语义色 + 极度克制的香槟金点睛**
- **硬件适配策略（正交动态探测，不按型号穷举静态 Profile）**：
  - 通用底座（`linux`/`linux-lts`/`linux-firmware`/`sof-firmware`/`mesa`/`power-profiles-daemon`）+ 运行期由 `nuka-core::hardware::resolve_hardware_plan` 按 **CPU Vendor / 实时 `sysfs` DRM 驱动（`xe`/`i915`/`amdgpu`/`virtio_gpu`/`nvidia`）/ 电池形态 / VM** 正交组合，天然兼容 Intel Lunar Lake & Panther Lake、AMD Ryzen 7 H 255 及后续任意新硬件与双卡混合机型；极少数特殊面板/主板补丁收敛到 `hardware/quirks.toml`。

## 2. UI 设计哲学与开发规范（从历史审美打磨提炼的铁律）

> 以下规范直接提炼自 NukaOS 全链路实战打磨共识，**所有图形页面、Quickshell HUD、系统浮层与原生插件均须无条件遵守**。

### 2.1 色彩克制法则（拒绝“全金土气”，清爽耐看优先）
1. **黑白灰阶为骨架**：暗色采用哑光曜石黑（`#0B0B10` / `#101016` / `#17171F`），亮色采用温润雪花白（`#F7F6F3` / `#FFFFFF` / `#EAE8E1`）。
2. **禁止大面积全金堆砌**：主要按钮、开关、滑块、滚动条、普通选中态优先使用**高对比中性色**（暗底用象牙白 `#EAEAF0` / 亮底用深墨黑 `#18181F`）或**清新语义色**，避免满屏金色显得俗气。
3. **语义色分层**：
   - **Sage Green（鼠尾草绿）** `#46AE6B` / `#2E8550`：代理连通、MCP 运行中、在线探针、健康/完成态；
   - **Cool Slate Blue（冷岩蓝）** `#5B8DEF` / `#3B6BC4`：AI 就绪、蓝牙/网络、GitHub/信息类激活态；
   - **Warm Amber / Copper（琥珀铜）** `#D98245` / `#B86327`：GitLab、中等负载、注意事项；
   - **Muted Crimson（克制绯红）** `#D95B5B` / `#B54545`：严重错误、录制中 REC 指示、危险操作；
   - **Champagne Gold（香槟金）** `#D4AF37`（暗底）/ `#9C7614`（亮底）：**仅用于品牌微点睛**（选中边框 `1px`、当前工作区微描边、本地原生标识、关键焦点提示），全屏视觉占比严格控制在 **<= 5%**。

### 2.2 零冗余解释性灰色小字（Zero Redundant Gray Subtitles）
1. **严格禁止**在页面标题、分区标题、开关行、卡片项、插件行或按钮下方添加解释性灰色小字段落（如“开启后将自动同步系统配置…”、“点击此处可切换…”）。
2. 控件名与标签本身必须做到**自解释**（如 `Welcome` 就是 `Welcome`，不需要“欢迎检测与环境预检”）。
3. 辅助次级文字仅允许展示**高信息熵实时数据**（延迟 `38ms`、温度 `54°C`、路径、版本号、仓库 `#142` / `!88`、快捷键、时间）。

### 2.3 2560×1440 高分紧凑密度与响应式布局
1. **拒绝低分辨率“大屏笨重感”**：所有界面默认面向 `2560×1440` 高分屏设计紧凑专业工作站密度，不滥用巨大卡片和浪费空间的留白，并严格支持窗口/分辨率自适应缩放。
2. **标准紧凑尺寸基线**：
   - 顶栏高度 `28px`，底部 Dock 高度 `44–46px`，窗口标题栏 `32–34px`；
   - 列表与设置行高 `34–40px`，面板圆角 `10–14px`，控件圆角 `6–8px`；
   - 字阶：主标题 `15–18px`、卡片标题 `12–13px`、正文/选项 `11.5–12px`、等宽数据/徽章 `10–11px`、分区小标题 `10–11px`（uppercase/微字距）。
3. **无多余外框与截断**：浮层窗体使用解析式软阴影 `NukaSdfShadow` + `1px` 蚀刻内边线，杜绝外层额外灰黑矩形框、杜绝中段突兀横向截断。

### 2.4 纯色建筑感微磨砂材质与双极性 1:1 联动
1. **统一材质**：所有系统级浮层（Top Bar、Media Island、Dock、Control Center、Notification、OSD、Kanban、Probes、Perf、Approval、Shot Bar、Quick Look）统一使用 `NukaGlassSurface.qml`（纯色微磨砂底 + 极细陶瓷噪点 + `1px` 蚀刻边线 + `1px` 顶缘细线），**拒绝浮夸玻璃反光、彩虹渐变或与主题割裂的毛玻璃**。
2. **深浅双色严格同步**：切换 `dark` ↔ `light` 时，顶栏、中岛、Dock、所有浮层、原生应用、Rofi、Fcitx5、默认壁纸、SDDM 及双极指针（`Nuka-Alabaster` 白指针 ↔ `Nuka-Obsidian` 黑指针）必须 100% 同步反转，亮色模式底色必须干净偏白。

### 2.5 扁平建筑图标、双语支持与 Logo 分场景铁律
1. **立体 3D Logo 仅限开机链**（Limine / Plymouth / SDDM）；桌面顶栏、Dock、Fastfetch、设置、文件、邮件、通知、插件等全部采用 **扁平极简、均匀线宽（~1.75–2px）建筑感 SVG 图标**，拒绝浮夸立体渐变图标。
2. 禁止在窗口左侧/顶部堆砌无意义的超大装饰 Logo 区块，界面保持纯粹高效。
3. 所有面向用户的桌面界面与设置项必须原生支持 **中英文双语（`en` / `zh`）** 实时切换，且无硬编码假数据（所有列表/状态必须实时探测本机环境并优雅离线降级）。

### 2.6 “生图 → 写代码 → 真实渲染对照”闭环铁律
- 凡涉及图形化界面（`installer-gui`、`branding/sddm`、`shell/caelestia-nuka`、`plugins/*`、`apps/*`），必须先生成高保真视觉设计稿（归档于 `docs/design/<module>/`），再照图编写 QML 代码。
- 每次修改 QML 后，必须通过离屏渲染脚本（使用 `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software`）输出深/浅双色真实渲染图并达到 **Zero QML warnings**，逐页肉眼对照设计稿精修至视觉一致后，方可提交。

## 3. Monorepo 工程开发铁律

1. **Workspace 依赖边界**：
   - `crates/nuka-core` 严禁引入任何 GUI、D-Bus 或 Linux 平台独占依赖，确保在 Windows / macOS / Linux 下均可 `cargo test`。
   - 所有新增系统守护进程、监控采集器、录屏截图工具、插件引擎均优先用 **纯 Rust** 实现，严守 `unsafe_code = "forbid"`、`warnings = "deny"` 与 `clippy::all = "deny"`，严格控制常驻内存。
   - 无 GUI 的 CLI/Daemon（`nuka-cli-suite`）与 GUI 套件（`nuka-gui-suite`）、外壳（`nuka-shell`）、官方插件包（`nuka-plugins`）清晰分层。
2. **禁止手改自动生成文件**：
   - `~/.config/hypr/generated/*`（含 `colors.lua`、`plugins-keybinds.lua`）、`~/.config/quickshell/nuka/theme/Palette.qml`、`~/.config/nuka/gpui-theme.json`、`~/.config/nuka/plugins-registry.json` 全部由 `nuka-theme` / `nuka-plugin compile` 编译生成。
   - `/etc/nuka/proxy/runtime.yaml` 由 `nuka-proxy` 编译生成，严禁绕过 `mihomo -t` 预检直接覆写。
3. **跨平台构建约定**：
   - 日常在 Windows（`D:\Softwares\codes\NukaOS`）编辑代码并运行 `cargo fmt --check`、`cargo clippy --workspace --all-targets`、`cargo test --workspace`。
   - `packages/*/PKGBUILD`、`iso/`、`branding/os-release/*.sh`、`tools/*` 统一使用 **LF 换行符**（通过 `.gitattributes` 强制约束）。
4. **插件边界约定（Core OS vs. First-Party Plugins）**：
   - 引导、安全提权（`nuka-guardd`/`nuka-polkit-agent`）、主题编译（`nuka-theme`）、声效/指针底层、基础上下文索引、高性能原生截屏录屏二进制（`nuka-capture`）及插件引擎本体（`nuka-plugins`）保留在 **Core OS**；
   - 可选/可组合的系统级 HUD、中岛、Dock、看板、服务器探针、性能面板、壁纸管理、代理 HUD 等统一通过 `plugin.toml`（Schema v1）以 **First-Party Plugin** 形态挂载到 `nuka-shell` 与 `nuka-settings`。

## 4. 目标系统运行期 AI 安全操作契约（`/etc/nuka/AGENTS.md`）

1. **优先使用结构化工具**：所有主题、Hyprland、代理分流、插件管理、看板、探针、性能采集、文件检索、日志查询优先通过 `nuka-mcp` 工具完成，并尽量先传 `dry_run: true` 查看 Diff。
2. **特权写操作护栏**：
   - 修改 `/etc`、安装卸载包、同步 SDDM/Limine 主题或重启系统服务，必须经 `nuka-guardd`（D-Bus `org.nukaos.Guard1`）执行，系统会自动加锁 `/run/nuka-guard/tx.lock`、创建 Snapper 前置快照、同步 Limine 引导项并记录 `/var/log/nuka/ai-audit.jsonl`。
   - 严禁配置无密码全权 `sudo` 或绕过快照护栏直接删改系统文件。
3. **关键路径速查**：
   - 用户配置根：`~/.config/nuka/`
   - 系统配置根：`/etc/nuka/`
   - 系统默认模板：`/usr/share/nuka/defaults/`
   - 系统插件与用户插件：`/usr/share/nuka/plugins/` & `~/.local/share/nuka/plugins/`
   - 代理运行时配置：`/etc/nuka/proxy/runtime.yaml`（控制面 UDS：`/run/nuka-proxy/mihomo.sock`）
   - 索引查询端点：`$XDG_RUNTIME_DIR/nuka/indexd.sock`
   - 审计日志：`/var/log/nuka/ai-audit.jsonl`
4. **验证与热重载命令**：
   - 主题校验与全端热重载：`nuka-theme validate && nuka-theme apply`
   - 插件校验与热编译：`nuka-plugin validate && nuka-plugin compile`
   - Hyprland 语法检查：`hyprctl configerrors`
   - 快照清单与一键转正回滚：`limine-snapper-list` / `sudo limine-snapper-restore`
