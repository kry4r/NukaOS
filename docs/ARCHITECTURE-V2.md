# NukaOS v2.0 系统工程架构设计规格书（AI-Native ACP + Orca Edition）

> **版本**：`v2.0 Architecture Spec`（已定稿并进入实施；承接 [docs/ARCHITECTURE.md](ARCHITECTURE.md) `v1.0` 已落地基座）  
> **定位**：以 **标准 ACP（Agent Client Protocol）轻浮层** 为原生系统 AI 通道、并无侵入兼容 **Orca（随时独立更新）** 的个人 AI-Native Arch Linux 工作站操作系统  
> **视觉与交互基调**：**哑光黑/白灰阶（Obsidian ↔ Alabaster）+ 克制金属香槟金（`#D4AF37` / `#9C7614`）+ 液态磨砂玻璃浮层**，零冗余灰色小字  
> **轻量化红线**：Live ISO 保持 `<= 1.35 GiB`，桌面空载内存保持 `<= 1.15 GiB`，所有新增系统后台服务总常驻内存控制在 `<= 45 MiB`

---

## 1. 演进总纲与 AI 接入决策（ACP 原生通道 + Orca 随时更新）

### 1.1 为什么最终锁定「标准 ACP 轻浮层 + Orca 无侵入兼容」

1. **操作系统不自研 Agent 推理 Harness**：所有推理循环交由上游最强个人 Agent（**OpenCode** `opencode acp`、**Goose** `goose acp`、**Gemini CLI** `gemini --acp`、**Claude Code** `claude-agent-acp`、**Codex** `codex-acp`）或 **Orca** 执行。
2. **原生系统 AI 入口优先走标准 ACP（JSON-RPC 2.0 over stdio）**：
   - **原生液态玻璃快问浮层（`nuka-ai-drawer`）** 仅 ~250 行 Qt6/QML，秒开秒关（<80ms）、100% 统一黑/白金美学，任何支持 ACP 的个人 Agent（优先推荐开源轻量的 **OpenCode / Goose** 或已装的 **Gemini/Claude/Codex**）即插即用；
   - ACP 原生支持 `session/request_permission` 回调，与 **第 2 点 AI Polkit 审批浮层** 1:1 天然契合；
   - **永不因上游客户端升级而失效**：不强依赖 Orca 未公开的内部接口或易碎 CSS Hook。
3. **Orca 作为独立重度工作台无侵入兼容 & 随时更新**：
   - 不在 ISO 中固化旧版 Orca，让 Orca 始终通过其官方更新通道随时保持最新；
   - 提供 `nuka-ai-hub register-mcp` 自动把 `nuka-mcp` 注册到 Orca / Claude / Codex / OpenCode，并在 `nuka-ai-drawer`、故障自愈通知与截屏浮条保留一键 **「在 Orca 中展开」**（Hyprland `special:orca` 快捷抽屉），与 ACP 通道共享同一套 `nuka-contextd` 上下文总线与 `nuka-guardd` 审批护栏。
4. **条件式并行指纹审批（`fprintd`）**：
   - 仅当检测到真实指纹硬件且用户已录入指纹时才启用；在 `nuka-approval-ui` 与 `hyprlock` 中采用**密码输入与指纹触摸并行监听**，彻底避免合盖外接显示器或无指纹设备时 `sudo`/Polkit 阻塞等待超时；无指纹硬件时 UI 自动隐藏。

---

### 1.2 v2.0 系统全景架构与数据流拓扑

```mermaid
flowchart TB
    subgraph UI["Layer A: 统一视觉与交互外壳（零出戏 · 液态磨砂玻璃）"]
        QS["nuka-shell (Quickshell 统一进程)<br/>28px 顶栏 · Control Center · 通知中心 · 底部胶囊 OSD"]
        APPR["nuka-approval-ui (统一审批浮层)<br/>AI MCP/Guard 二次确认 + 系统级 Polkit 提权弹窗"]
        QL["nuka-quicklook (空格快速预览)<br/>图片 / PDF / Markdown / 代码 / 音视频"]
        SHOT["nuka-shot (智能截图工具)<br/>Satty 标注 · OCR 识字 · 框选问 Orca"]
        APPS["原生应用家族<br/>Nuka Settings(含 Vault) · Nuka Files · Nuka Mail · Zen Browser"]
        ROFI["Rofi-Wayland 液态磨砂启动器 + Super+K 快捷键浮层"]
    end

    subgraph AI["Layer B: Orca-First AI 中枢"]
        ORCA["Orca Desktop / Orca Bot (配 Nuka 黑/白金皮肤)<br/>Hyprland special:orca 悬浮抽屉 + 多 Agent 编排"]
        BRIDGE["nuka-orca-bridge (轻量事件投递桥)<br/>封装截屏/日志/邮件/文件上下文 -> Orca 会话或 Bot"]
        MCP["nuka-mcp (Rust stdio/UDS MCP Server)<br/>只读直通 · 写操作强制触发审批令牌"]
        ORCA <-->|"MCP 工具调用"| MCP
        BRIDGE -->|"CLI / 本地会话 API / Bot 通道"| ORCA
    end

    subgraph DAEMONS["Layer C: 轻量常驻 Rust 神经底座（总 RAM <= 45 MiB）"]
        CTX["1. nuka-contextd (~12 MiB)<br/>文件变更 · Mail FTS5 · 剪贴板 · Hyprland 活跃窗口"]
        GUARD["2. nuka-guardd (~6 MiB, root)<br/>三级权限分级 · 审批等待 · 事务锁 · Snapper 快照 · 审计"]
        HEAL["3. nuka-heald (~6 MiB)<br/>journalctl 报错 · systemd-coredump · Pacman 失败监听"]
        SCHED["8. nuka-schedd (~5 MiB)<br/>Hyprland IPC · AC/电池 · 本地 LLM -> 功耗/sched-ext"]
        VAULT["7. Secret Service (oo7 / gnome-keyring)<br/>org.freedesktop.secrets 托管邮箱/SSH/GPG/API Key"]
        SOUND["5. nuka-sound + nuka-theme<br/>全链路热重载 + 物理合成克制声效"]
    end

    SHOT -->|"框选图片 + OCR"| BRIDGE
    HEAL -->|"脱敏故障包 -> 通知卡片"| QS
    QS -->|"点击交给 Orca 诊断"| BRIDGE
    APPS -->|"右键/摘要任务"| BRIDGE

    MCP -->|"只读 UDS 查询"| CTX
    MCP -->|"Tier 1/2 写操作请求"| GUARD
    GUARD -->|"弹窗请求用户批准"| APPR
    APPR -->|"批准令牌 / 拒绝"| GUARD
    QS <-->|"MCP 开关 / Orca 状态 / 代理 / OSD"| MCP
    QS <-->|"读取当前调度策略"| SCHED
```

---

### 1.3 新增/升级组件清单与资源预算

| 编号 | 模块 | 语言/形态 | 运行权限 | 常驻内存目标 | 既有基础 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **M1** | `crates/nuka-contextd` | Rust 守护进程（升级自 `nuka-indexd`） | `systemd --user` | `<= 14 MiB` | `crates/nuka-indexd` + `crates/nuka-mail` |
| **M2** | `crates/nuka-guardd` + `apps/nuka-approval-ui` | Rust D-Bus 服务 + Qt6/QML 审批浮层 | `root`（guardd）+ 用户会话（浮层） | `<= 6 MiB`（浮层按需拉起） | `crates/nuka-guardd` 事务锁与快照 |
| **M3** | `crates/nuka-heald` + `crates/nuka-orca-bridge` | Rust 守护进程 + 轻量投递器 | `systemd --user`（读 `systemd-journal` 组） | `<= 8 MiB` | 新建 |
| **M4** | `shell/caelestia-nuka`（升级版） | Quickshell QML 单进程（合并通知+OSD+控制中心） | `systemd --user` | 净增 `<= 8 MiB`（**移除 `swaync` 净省 ~25 MiB**） | 现有 Quickshell 顶栏与 Popup |
| **M5** | `nuka-theme` 扩展 + `assets/sounds/` + `nuka-sound` | Rust 编译器 + 7 个 `.ogg` 合成音效 + `pw-play` 包装 | CLI / 按需播放 | `0 MiB` 常驻 | 现有 28 目标 `nuka-theme` |
| **M6** | `apps/nuka-quicklook` + `tools/nuka-shot` | Qt6/QML 预览窗 + 截屏/OCR/问 Orca 浮条 | 按需触发 | `0 MiB` 常驻 | `nuka-files-gui` + `grim`/`slurp`/`satty` |
| **M7** | `crates/nuka-vault` + Settings Vault 页 | Rust `zbus` Secret Service 客户端 + QML 页面 | `systemd --user`（Secret Service） | `<= 6 MiB` | 现有 `nuka-settings-gui` / `nuka-mail` |
| **M8** | `crates/nuka-schedd` | Rust 守护进程（Hyprland IPC + UPower + `scx`） | `systemd --user` + `nuka-guardd` 切调度器 | `<= 5 MiB` | `power-profiles-daemon` |

> **内存账本结论**：移除 `swaync`（~25 MiB）与 `hyprpolkitagent`（~18 MiB）后，整套 v2.0 底座上线后的**净增常驻内存接近 `0 ~ +10 MiB`**，严格守住轻量化红线。

---

## 2. 模块一：本地上下文总线（`nuka-contextd`）

### 2.1 设计目标与演进路线
将现有 [crates/nuka-indexd](file:///D:/Softwares/codes/NukaOS/crates/nuka-indexd/src/lib.rs) 从单纯的文件路径 trigram 索引器，平滑升级为统一的 **`nuka-contextd`（本地上下文总线）**，向 `Nuka Files`、`Rofi` 和 **`nuka-mcp`（Orca）** 提供毫秒级、结构化、可审计的本机实时上下文。

### 2.2 四大事件采集器与存储架构

1. **文件变更采集器（File Watcher）**：
   - 复用现有 trigram 内存索引（保留 `nuka-files` 亚毫秒搜索体验）；
   - 通过 `inotify`（支持后续接入 `nuka-fswatchd` `fanotify`）监听 `$HOME` 下的代码/文档目录，严格忽略 `.git`、`target`、`node_modules`、`.cache`、`.snapshots`。
2. **邮件索引采集器（Mail FTS5）**：
   - 监听 `~/.local/share/nuka-mail/` 内容寻址 `.eml` / 元数据变更，增量同步发件人、主题、摘要、时间、标签与 DMARC 信任状态进入 SQLite FTS5 表（不重复存附件二进制）。
3. **剪贴板历史采集器（Clipboard Ring）**：
   - 订阅 `wl-paste --watch` 事件，保留最近 500 条文本与图片摘要（带来源窗口 `app_class` 与时间戳），单条上限 32 KiB 防止大剪贴板撑爆数据库。
4. **Hyprland 活跃窗口与工作区追踪器（Window Context）**：
   - 长连接 `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock`；
   - 实时维护内存环形缓冲（最近 50 次焦点切换：`address`、`class`、`title`、`workspace`、`pid`、`cwd`、`fullscreen`、`focused_since`）。

### 2.3 存储与隐私防泄密红线

- **存储位置**：`$XDG_RUNTIME_DIR/nuka/contextd.sock`（权限 `0600`）+ `~/.local/state/nuka/context.db`（SQLite `WAL` 模式 + FTS5，设置 30 天滚动清理与 `50 MiB` 硬上限）。
- **隐私采集黑名单（默认内置，可在 Settings 配置）**：
  - 匹配窗口 `class`/`title` 包含 `keepassxc`、`1password`、`bitwarden`、`nuka-approval`、`nuka-vault`、`Private Browsing`、`InPrivate`、`Polkit` 时：**自动暂停剪贴板记录与窗口标题归档**；
  - 剪贴板文本若命中 OTP 验证码正则、SSH 私钥头（`BEGIN OPENSSH PRIVATE KEY`）、Bearer Token、API Key 前缀（`sk-`、`ghp_`、`AKIA`），自动标记 `redacted=true` 不入库，防止敏感凭据被误送进 AI 上下文。

### 2.4 通过 `nuka-mcp` 向 Orca 暴露的上下文工具

| MCP 工具名 | 风险级别 | 返回结构 | 典型场景 |
| :--- | :---: | :--- | :--- |
| `context_snapshot` | `Tier 0` | 当前活跃窗口、工作区、最近 5 条剪贴板摘要、最近修改的 10 个文件、未读邮件数 | Orca 开场一键理解“用户此刻正在做什么” |
| `context_search` | `Tier 0` | 跨 `files`/`mail`/`clipboard`/`windows` 四域联合 FTS5/Trigram 检索结果 | “帮我找刚才复制的那段报错和昨天 Linux.do 发的那封邮件” |
| `context_clipboard_recent` | `Tier 0` | 最近 N 条脱敏剪贴板条目（支持按时间/来源应用过滤） | 快捷处理刚复制的日志/链接 |
| `context_window_history` | `Tier 0` | 最近活跃窗口与终端工作目录（`cwd`）轨迹 | 故障排障时自动定位用户当前项目目录 |

---

## 3. 模块二：AI 专属 Polkit 权限审批层（Human-in-the-Loop）

### 3.1 风险分级矩阵（全链路硬约束）

所有经由 `nuka-mcp`（Orca 调用）或系统特权接口发起的操作，统一由 **`nuka-guardd`** 按三级策略裁决：

| 级别 | 名称 | 包含操作 | 审批策略 | 快照与审计 |
| :---: | :--- | :--- | :--- | :--- |
| **Tier 0** | `ReadOnly` | 文件检索、读日志、读上下文、查询代理/硬件/主题状态、创建仅本地邮件草稿 | **静默放行** | 轻量记录调用元数据 |
| **Tier 1** | `UserMutate` | 删除/覆写用户文件、**发送外部邮件**、修改 `~/.config/` 下应用配置、修改代理规则、读取 Vault 明文凭据 | **弹出原生黑/白金审批卡片**（展示目标对象、Diff/收件人摘要、倒计时防卡死） | 全量写入 `ai-audit.jsonl`（含审批结果） |
| **Tier 2** | `Privileged` | 修改 `/etc`、安装/卸载/升级 Pacman 包、启停系统 `systemd` 服务、同步 SDDM/Limine、切换 `sched-ext` 调度器 | **弹出审批卡片（高危金红警戒态）+ 可选密码/指纹二次确认** | 强制加全局锁 `/run/nuka-guard/tx.lock` + **先建 Snapper 前置快照**再执行 + 同步 Limine + 审计 |

### 3.2 审批与执行时序（防绕过闭环）

```mermaid
sequenceDiagram
    autonumber
    participant Orca as Orca / Orca Bot
    participant MCP as nuka-mcp
    participant Guard as nuka-guardd (root)
    participant UI as nuka-approval-ui (液态玻璃浮层)
    participant Audit as /var/log/nuka/ai-audit.jsonl

    Orca->>MCP: tool_call("mail_send" / "system_patch" / "file_delete")
    MCP->>MCP: 校验 dry_run 与参数 Schema，生成结构化 Diff / 摘要
    MCP->>Guard: RequestApproval(tier, caller_pid, action_id, summary, diff)
    Guard->>UI: 通过会话 D-Bus 弹出液态磨砂审批卡片 + 播放 approval-prompt.ogg
    Note over UI: 用户检视操作来源(Orca)、受影响路径/收件人、Diff 预览
    alt 用户点击「允许本次」
        UI-->>Guard: Approve(request_id, one_time_nonce)
        opt Tier 2 特权写操作
            Guard->>Guard: 获取 tx.lock + 创建 Snapper 前置快照
        end
        Guard->>Guard: 按白名单执行操作 + 验证结果
        Guard->>Audit: 写入单行 JSON（actor, tier, approved=true, snapshot_id, outcome）
        Guard-->>MCP: ExecutionSuccess(snapshot_id, result)
        MCP-->>Orca: 返回结构化结果
    else 用户点击「拒绝」或 60s 超时
        UI-->>Guard: Deny(request_id, reason)
        Guard->>Audit: 写入单行 JSON（approved=false, reason）
        Guard-->>MCP: Error(PERMISSION_DENIED)
        MCP-->>Orca: 明确告知用户拒绝了该操作
    end
```

### 3.3 统一系统级 Polkit Agent（消灭默认灰框）
- `nuka-approval-ui` 同时注册为 Wayland 桌面会话的 **`org.freedesktop.PolicyKit1.AuthenticationAgent`**（由轻量 Rust/Python-Qt6 进程托管，替代 `hyprpolkitagent`）：
  - 当 `pkexec` / `localectl` / `timedatectl` / `nuka-guardd` 触发系统级密码/指纹认证时，弹出同一套 **Obsidian ↔ Alabaster 液态磨砂玻璃认证卡**；
  - 接入 `fprintd`（若硬件支持指纹，在密码框下方显示柔和金色指纹状态环，支持触摸即通过）。

---

## 4. 模块三：系统级故障自愈（`nuka-heald`）+ Orca 无缝对接与定制皮肤

### 4.1 故障感知守护进程（`crates/nuka-heald`）
轻量常驻 Rust 守护进程，订阅三类高信噪比系统故障源：
1. **Systemd 日志流**：订阅 `journalctl -p err..emerg -f -o json`，内置常见无害噪声过滤表（如 VMware 无 3D 警告、偶发网络断连），仅对服务崩溃（`Failed with result`）、驱动报错、OOM Killer、文件系统异常触发事件；
2. **Core Dump 捕获**：监听 `/var/lib/systemd/coredump/` 新增转储文件，自动提取崩溃二进制名、信号、精简堆栈摘要（`coredumpctl info`）；
3. **Pacman / ALPM 事务失败 Hook**：通过 `/usr/share/libalpm/hooks/98-nuka-heal-check.hook` 检测升级冲突、`pacnew` 遗留、钩子失败或启动镜像生成异常。

**防风暴与脱敏机制**：
- 同类故障（按 `unit + error_fingerprint` 哈希）`60s` 内合并计数，绝不轰炸桌面；
- 打包故障诊断包（`~/.local/state/nuka/incidents/<id>.json`）前自动脱敏主机私有 IP、代理密码、Token、邮箱地址。

### 4.2 一键交接 Orca 自愈闭环（`crates/nuka-orca-bridge`）

```mermaid
flowchart LR
    ERR["故障捕获 (nuka-heald)<br/>coredump / journalctl / pacman"] --> NOTIF["统一通知中心弹窗<br/>展示故障单元与一行根因摘要"]
    NOTIF -->|"点击「交给 Orca 诊断」"| BRIDGE["nuka-orca-bridge<br/>打包脱敏日志 + 近期 pacman + 硬件方案"]
    BRIDGE -->|"唤起/投递"| ORCA["Orca 悬浮抽屉 (special:orca)<br/>或专属 Nuka-Doctor Bot 会话"]
    ORCA -->|"调用 nuka-mcp 深入查日志/配置"| MCP["nuka-mcp (Tier 0 只读)"]
    ORCA -->|"提出修复命令/配置补丁"| APPR["nuka-approval-ui + nuka-guardd<br/>用户审批 + Snapper 快照 + 执行验证"]
```

- **Orca 交互接入模式（统一抽象在 `nuka-orca-bridge`）**：
  - **模式 1（默认 · 悬浮抽屉）**：Hyprland 配置 `special:orca` 悬浮工作区（`Super + A` 秒拉出/收起），投递任务时自动切出 Orca 并创建带结构化 Prompt + 附件（截屏 PNG / 故障 JSON）的新会话或发往用户指定的 **Orca Bot**；
  - **模式 2（静默 Bot 通道）**：用户可在 `Nuka Settings -> AI Harnesses -> Orca` 绑定专属 Bot ID（如 `nuka-doctor` / `nuka-assistant`），后台事件直接派发给该 Bot 处理并在完成时经系统通知 + `ai-done.ogg` 提示；
  - **未安装/离线优雅降级**：若用户尚未安装 Orca，弹窗给出清晰引导（查看原始诊断包 / 在 Ghostty 打开诊断摘要 / 前往安装 Orca），不崩溃、不报错。

### 4.3 Orca 专属 NukaOS 主题皮肤（`nuka-theme` 扩展）
- 在 `crates/nuka-theme` 新增 `orca-theme` 目标（模板 `theme/templates/orca-theme.css.j2` / `orca-theme.json.j2`），自动编译生成与当前 `Obsidian Dark` / `Alabaster Light` 严格 1:1 对应的颜色令牌（哑光底色、香槟金主色、`JetBrainsMono Nerd Font` 代码块字体、圆角与分割线）；
- 通过 Orca 支持的自定义主题/样式配置路径加载，并在 `nuka-theme apply --toggle` 时同步刷新，确保 Orca 窗口与 `Nuka Settings` / `Nuka Files` / `Nuka Mail` 宛如同一套原生应用。

---

## 5. 模块四：消灭出戏的系统组件 — 统一 Quickshell 液态玻璃控制中心 & HUD

### 5.1 架构收拢：四合一统一视觉体系
将现有碎片化的系统覆盖层统一收口到 **Quickshell（`shell/caelestia-nuka`）+ `nuka-approval-ui`**，**彻底移除 `swaync` 与默认 `hyprpolkitagent`**：

1. **统一 Control Center（控制中心）**：
   - 保持 28px 顶栏右侧点击展开（液态磨砂玻璃卡片，支持深/浅双色与中英文）；
   - **产品化 NukaOS 核心特色区**（顶部 2×2 快捷磁贴，零灰色解释小字）：
     - **`Mihomo TUN`**：开关 + 当前模式（`Rule` / `Global` / `Direct`）一键切；
     - **`Nuka MCP`**：系统 MCP 控制面开关（一键开启/暂停对外暴露，安全感拉满）；
     - **`Orca AI`**：连接状态指示 + 一键呼出 `special:orca` 抽屉；
     - **`调度策略`**：显示 `nuka-schedd` 当前档位（`Auto` / `Perf` / `Quiet`）与一键切换；
   - **基础控制区**：Wi-Fi、蓝牙、音量滑块、屏幕亮度滑块、深/浅主题切换、勿扰模式（DND）。
2. **统一通知中心 & 液态玻璃 Toast（内建 `org.freedesktop.Notifications`）**：
   - 使用 Quickshell 原生 `Quickshell.Services.Notifications` 接管桌面通知协议；
   - 右上角滑入极简磨砂玻璃通知卡（左侧 `3px` 语义色竖条：常规香槟金 / 成功柔和绿 / 故障深红），支持直接交互按钮（如「交给 Orca 诊断」「复制 OCR 文本」「打开截图」）；
   - 顶栏右侧通知铃铛可展开历史通知抽屉与一键清空。
3. **统一底部胶囊 OSD 浮层**：
   - 按硬件键调节 **音量 / 静音 / 屏幕亮度 / 切换代理模式 / 切换主题 / 切换性能档** 时，屏幕底部居中弹出宽 `220px` 高 `42px` 的液态磨砂胶囊（扁平矢量图标 + 平滑香槟金进度条 + 数值，`1.4s` 自动淡出）。
4. **视觉验收门禁（遵守 `AGENTS.md` 铁律）**：
   - 编写 QML 前必须先生成 Control Center、通知中心、底部 OSD、AI 审批浮层的深/浅双色高保真设计稿（归档于 `docs/design/v2-hud/`），落地后逐一离屏渲染对照至零 QML 警告。

---

## 6. 模块五：全链路动态主题 + Boot-to-Desktop 零白字 + 原创系统声效

### 6.1 全链路动态主题扩展（从 28 个目标升级至全工作流）
在 [crates/nuka-theme/src/compiler.rs](file:///D:/Softwares/codes/NukaOS/crates/nuka-theme/src/compiler.rs) 基础上补齐最后 4 块拼图：
- **Zed Editor**：生成 `~/.config/zed/themes/nuka-obsidian-alabaster.json`（随 `nuka-theme` 同步深/浅激活模式）；
- **VS Code / Cursor**：生成并写入 `workbench.colorCustomizations` / 轻量主题扩展，自动随系统深浅切换；
- **Neovim**：生成 `~/.config/nvim/lua/nuka_palette.lua`（可被 `init.lua` 直接 `require`）；
- **Orca**：生成 `orca-theme` 配色令牌，随系统深/浅同步刷新。

### 6.2 Boot-to-Desktop 彻底零白字无缝衔接
1. **Limine 静默内核参数**（升级 `crates/nuka-install-core/src/config_gen.rs`）：
   - 默认参数注入：`quiet splash loglevel=3 rd.systemd.show_status=auto rd.udev.log_level=3 vt.global_cursor_default=0 fbcon=nodefer`；
   - Early KMS 驱动（`xe` / `i915` / `amdgpu` / `nvidia`）在 `initramfs` 最早期接管帧缓冲，保证从 Limine 黑金菜单 → Plymouth 48 帧黑金旋转 Logo → SDDM 黑/白金登录界面全程**零滚动白字、零左上角闪烁光标、零黑屏闪断**。
2. **SDDM 与 Hyprlock 主题联动**：
   - `nuka-theme sync-system`（经 `nuka-guardd`）将当前深/浅极性同步到 `/usr/share/sddm/themes/nuka/theme.conf.user`（登录屏背景壁纸与 3D Logo 随用户当前极性保持一致，不再亮色桌面配暗色登录屏）。

### 6.3 原创克制系统声效体系（Soundscape）
- **创作方式**：在仓库编写确定性 Python DSP 物理建模合成脚本 `assets/sounds/generate_soundscape.py`（纯数学正弦/谐波衰减 + 温和低通滤波 + 柔和立体声微混响，零第三方版权风险，输出 `48kHz` Ogg Opus/Vorbis，整套体积 `< 260 KiB`）。
- **美学定调**：参考精密机械表阻尼 + 温润哑光木琴/玻璃泛音——**短促、低频不刺耳、绝无廉价蜂鸣**：

| 音效文件 | 触发事件 | 声学设计 | 时长 | 音量权重 |
| :--- | :--- | :--- | :---: | :---: |
| `workspace-switch.ogg` | Hyprland 切换工作区 | 极轻低通空气脉冲 + 柔和木质微叩 | `45 ms` | `-16 dB` |
| `screenshot-shutter.ogg` | 截屏完成 | 两段清脆阻尼机械微快门 | `95 ms` | `-10 dB` |
| `ai-done.ogg` | Orca 诊断/长任务完成 | 温润大九度香槟双音泛音和弦（A4 → E5） | `260 ms` | `-12 dB` |
| `mail-arrive.ogg` | `Nuka Mail` 收到新邮件 | 克制单音磨砂玻璃轻叩（D5 柔衰减） | `180 ms` | `-12 dB` |
| `approval-prompt.ogg` | AI/Polkit 审批浮层弹出 | 双连低频琥珀脉冲（提醒但不惊吓） | `210 ms` | `-10 dB` |
| `notify-soft.ogg` | 普通系统通知 | 极柔和单音气泡泛音 | `120 ms` | `-14 dB` |
| `error-low.ogg` | `nuka-heald` 捕获严重报错 | 沉稳低频下行双音（F3 → C3） | `220 ms` | `-10 dB` |

- **播放引擎**：轻量 CLI `nuka-sound <event>`（读取 `~/.config/nuka/audio-soundscape.json` 检查全局开关、DND 状态与独立音效音量，通过 `pw-play` 异步无阻塞播放），并在 `Nuka Settings -> Audio` 增加「系统交互音效」开关、音量条与点击试听。

---

## 7. 模块六：系统级 Quick Look 与智能截图（OCR + 框选问 Orca）

### 7.1 系统级 Quick Look（`apps/nuka-quicklook`）
- **交互**：
  - 在 `Nuka Files` 选中任意文件按 **`Space`**，秒开居中悬浮液态磨砂预览窗；再按 `Space` 或 `Esc` 秒关；按方向键直接切换上/下一个文件预览；
  - 命令行独立可用：`nuka-quicklook <filepath>`（Rofi 文件模式也可直调）。
- **原生渲染能力（轻量化不引重型依赖）**：
  - **图片**（PNG/JPG/WebP/SVG/GIF）：原生 Qt6 GPU/软件平滑缩放 + 像素尺寸/色深底栏；
  - **代码 & 配置**（`.rs`/`.py`/`.qml`/`.lua`/`.toml`/`.json`/`.yaml` 等）：复用 `Nuka Files` 语法高亮引擎 + 等宽 `JetBrainsMono Nerd Font`；
  - **Markdown**：富文本排版渲染 + 一键复制纯文本；
  - **PDF**：基于 `poppler`（`pdftoppm` / QtPdf）逐页快速预览；
  - **音视频**：基于 Qt6 Multimedia / `ffprobe` 轻量预览波形或首帧/播放控制；
  - 顶栏右侧提供快捷按钮：**用默认应用打开** / **复制路径** / **交给 Orca 分析**。

### 7.2 智能截图工具（`tools/nuka-shot`）
统一整合现有 `grim` + `slurp` + `satty`，新增轻量悬浮液态玻璃动作条与双直达快捷键：
- **`Super + Shift + S`（区域截图）**：框选后在选区下方弹出 4 按钮极简磨砂浮条：
  1. **复制**（`wl-copy` + `screenshot-shutter.ogg`）
  2. **标注**（打开 `satty` 涂鸦/马赛克打码并保存至 `~/Pictures/Screenshots/`）
  3. **OCR 识字**（调用 `tesseract -l chi_sim+eng` 识别中英文直接写入剪贴板并弹通知）
  4. **问 Orca**（自动同时附带原图 + OCR 文本 + 当前窗口元数据，经 `nuka-orca-bridge` 直接送入 Orca 抽屉/Bot！）
- **`Super + Shift + O`（极速 OCR）**：跳过浮条，框选后直接中英文识别进剪贴板；
- **`Super + Shift + A`（极速框选问 Orca）**：框选后直接拉起 `special:orca` 悬浮窗并附带截图等待用户输入问题（或一键默认「解释/翻译/排查图中内容」）。

---

## 8. 模块七：统一密钥与凭证管理（Secret Service + Vault 前端）

### 8.1 底层 Secret Service 托管方案
- 启用标准 D-Bus **`org.freedesktop.secrets`**（优先选用轻量 Rust 原生 `oo7-daemon` 或 Arch 官方 `gnome-keyring` + `pam_gnome_keyring`，随 SDDM 登录密码自动解锁默认 `login` 密钥环，免每次输入主密码）。
- 新建统一 Rust 客户端库 **`crates/nuka-vault`**（封装 `zbus` 调用 Secret Service + `ssh-keygen` / `gpg` 只读状态探测），彻底消灭明文本地配置文件存放敏感凭据：
  - **`Nuka Mail` 迁移**：IMAP/SMTP 密码与 OAuth2 Refresh Token 全部迁入 Secret Service（`service=nuka-mail`, `account=<email>`）；
  - **`Nuka AI Hub` 迁移**：各家 AI Provider API Key / 中转站密钥集中托管（`service=nuka-ai-hub`, `provider=<id>`），切换 Profile 时安全按需注入；
  - **SSH & GPG 统一纳管**：自动扫描 `~/.ssh/*.pub` 与 `gpg --list-secret-keys`，支持在 UI 中一键生成 Ed25519 SSH Key、复制公钥、查看指纹与 `ssh-agent` 加载状态。

### 8.2 `Nuka Settings -> 密钥与凭证 (Vault)` 原生页面
- 新增侧边栏入口（扁平锁盾图标，零灰色小字），采用清爽分组结构：
  - **AI API 密钥**（按提供商分组，默认掩码显示，点击复制/编辑/轮换，支持一键同步给 Orca / CLI 环境变量）；
  - **邮箱账户凭证**（只读状态关联 `Nuka Mail`，支持快速更新授权码/吊销）；
  - **SSH & GPG 密钥**（一键复制公钥、`+ 生成 Ed25519 密钥`、查看 `ssh-agent` 状态）；
  - 每次向 AI 暴露或导出明文密钥均强制走 **Tier 1 审批确认**，默认绝不将明文密钥泄露给 `nuka-contextd`。

---

## 9. 模块八：基于 Hyprland IPC 的动态调度（`nuka-schedd`）+ P0 系统调优

### 9.1 `crates/nuka-schedd` 事件驱动状态机
常驻轻量 Rust 守护进程（`< 5 MiB`），同时监听三个低开销信号源：
1. **Hyprland IPC `socket2`**（`activewindowv2`、`fullscreen`、`windowtitlev2`）；
2. **UPower D-Bus / `/sys/class/power_supply/`**（AC 插电 vs 电池供电 & 电量阈值）；
3. **本地推理进程轻量探测**（周期 3s 扫描 `/proc` 匹配 `ollama`、`llama-server`、`vllm`、`koboldcpp`、`comfyui`）。

### 9.2 声明式策略文件（`~/.config/nuka/scheduler.toml`）

```toml
schema_version = 1
enabled = true
debounce_ms = 800  # 防止快速 Alt+Tab 切窗引起抖动

[[profiles]]
name = "gaming-render"
priority = 100
match_fullscreen = true
match_classes = ["steam_app_*", "gamescope", "blender", "obs", "godot*"]
power_profile = "performance"
sched_ext = "scx_lavd"          # 仅在内核支持 sched-ext 且已装 scx-scheds 时生效，否则优雅降级 EEVDF
gpu_perf = "high"               # amdgpu power_dpm_force_performance_level / Intel boost
hypr_blur = false               # 游戏全屏关闭多余模糊降延迟

[[profiles]]
name = "local-llm"
priority = 90
match_processes = ["ollama", "llama-server", "vllm"]
power_profile = "performance"
sched_ext = "scx_bpfland"       # 保证本地推理满载时桌面交互仍顺滑
swappiness = 1                  # 极力避免模型权重被换出至 ZRAM 引发卡顿

[[profiles]]
name = "battery-focus"
priority = 50
on_battery = true
match_classes = ["zen*", "obsidian", "libreoffice*", "nuka-mail", "nuka-files"]
power_profile = "power-saver"
sched_ext = "default"           # 交回内核 EEVDF 省电
refresh_rate_cap = 60           # 高刷笔记本拔电自动降至 60Hz（插电立即恢复）
```

> **特权边界**：切换 `power-profiles-daemon` 通过用户 D-Bus 完成；涉及内核态切换 `scx_lavd` / `vm.swappiness` / GPU 性能档的受限操作，统一经 **`nuka-guardd` 白名单动作** 执行（无需给 `nuka-schedd` 任何 root 权限！）。

### 9.3 顺带吸收的 P0 系统调优与 CachyOS v3 / ZRAM 底座
- `/etc/sysctl.d/99-nuka-workstation.conf`：`vm.swappiness=150`、`vm.page-cluster=0`、`vm.watermark_boost_factor=0`、`vm.watermark_scale_factor=125`（专为 `zstd` ZRAM 优化）、`vm.vfs_cache_pressure=50`、`vm.dirty_background_ratio=5`、`vm.dirty_ratio=10`、`net.core.default_qdisc=fq_pie`、`net.ipv4.tcp_congestion_control=bbr`、`fs.inotify.max_user_watches=524288`；
- `/etc/systemd/zram-generator.conf`：`zram-size = min(ram * 0.50, 16384)`、`compression-algorithm = zstd`、`swap-priority = 100`；
- Pacman 自动维护 Hooks：`90-nuka-paccache.hook`（仅保留最近 2 版缓存）+ `95-nuka-font-icon-cache.hook`；
- `Super + K` 液态玻璃快捷键速查浮层（动态解析 `hyprland.lua` + `user-overrides.lua`）。

---

## 10. Intel Lunar Lake / Panther Lake 深度 Linux 适配与避坑矩阵

| 子系统 | Lunar Lake (Core Ultra 200V) / Panther Lake (Core Ultra 300) 架构特征与实机痛点 | NukaOS 正交解法（不按机型写死 Profile） |
| :--- | :--- | :--- |
| **指令集与软件源** | 两者均**无完整 AVX-512**（仅支持 `x86-64-v3`），装 `v4` 会直接 `SIGILL` 崩溃 | `nuka-core::hardware::CpuIsaLevel` 严格封顶 **`x86-64-v3`**，仅接入 `[cachyos-v3]` + `[cachyos]`（永不启用 `v4`），VM 保持保守 Arch 官方基线 |
| **内核与核显 (`drm/xe`)** | Xe2（LNL）早期有 stolen-memory DPT 静默冻机；Xe3（PTL）在 6.17 默认启用、6.18 补齐 SoC Power Slider | 物理机主内核默认启用 **`linux-cachyos`**（最新上游 Xe/DRM/BORE/`sched_ext` 补丁），Limine 始终保留 **`//linux`** 与 **`//linux-lts`**（6.18 LTS）双兜底项；`hardware/quirks.toml` 预置可选 `intel-xe-psr-flicker` / `intel-xe-dc-safe` |
| **异构调度 (`sched_ext`)** | LNL 为 4P + 4 LP-E（无超线程、LP-E 独立低功耗岛）；PTL 为 P + E + LP-E 三层异构 | 预装 `scx-scheds` + `scx-tools` + `scx_loader`，由 `nuka-schedd` 按场景零重启热切：插电开发/编译 `scx_bpfland`、全屏游戏/渲染 `scx_lavd --performance`、拔电移动办公 `scx_lavd --powersave`，并支持 `nuka-schedd override eevdf` / Settings 一键秒退回原生 **EEVDF + Intel Thread Director/HFI** |
| **热管理 (`thermald`)** | LNL/PTL 部分 OEM BIOS DPTF 表在 `thermald --adaptive` 下触发 `-274°C` 误判导致 PL1 锁死 400 MHz | 探测到现代 Intel `xe` 平台时**默认不自动启用 `thermald`**（改由硬件 HWP + `power-profiles-daemon` + 6.18+ SoC Power Slider 接管）；旧 `i915` 平台继续自动启用，同时保留 `intel-thermald-force` 可选 quirk |
| **深度休眠 (`s2idle` / S0ix)** | LNL 长时间进入 PC10 深度休眠唤醒后偶发 20–30 秒 400 MHz LFM 黏滞 | 随 `nuka-system-services` 部署 `/usr/lib/systemd/system-sleep/90-nuka-intel-resume.sh`，唤醒后自动向 `power-profiles-daemon` 重同步 EPP / Power Slider（不禁用 C-state、零续航损失） |
| **音频 (SOF + SoundWire)** | LNL/PTL 笔记本扬声器多采用挂在 ACPI SoundWire 总线上的 Cirrus 智能功放（CS35L56 / CS42L43），PCI 扫描不到 | 探测到 Intel 笔记本（`cpu_vendor=Intel && has_battery`）自动打包 `linux-firmware-cirrus` + `linux-firmware-intel` + `sof-firmware` + `alsa-ucm-conf` |
| **NPU (`intel_vpu`) 与摄像头 (IPU7)** | NPU `/dev/accel/accel0` 需要非 root 计算权限；IPU7 6.17+ 进主线但依赖闭源用户态 ISP | 安装阶段自动将主用户加入 `render` 组（免 root 使用 NPU / Vulkan 计算）；基础镜像保持精简不强绑闭源 IPU7 blobs，通过 PipeWire/libcamera 按需扩展 |
| **内存与防卡顿** | LNL 为封装内焊死 16/32GB LPDDR5X，不可后期加条 | 默认启用 `zram-generator`（`zstd`、`swap-priority=100`、`min(ram*0.5, 16GiB)`）+ `vm.swappiness=150` + `vm.page-cluster=0`；不强绑 `ananicy-cpp` 避免与 `scx` 冲突引发微卡顿 |

---

## 11. 已装机系统的四层 OTA 与底层热更新架构（`nuka-update`）

系统安装到真机后，日常演进不需要重装 ISO，通过 **签名 Pacman 仓库（`[nuka]` + `[cachyos-v3]` + Arch）+ `nuka-update` 事务热更新引擎 + Snapper/Limine 快照护栏** 分四层处理：

| 更新层级 | 涉及软件包 | 是否需要重启 | `nuka-update` 自动化机制 |
| :--- | :--- | :--- | :--- |
| **Tier A · 用户空间与桌面层** | `nuka-gui-suite`、`nuka-shell`、`nuka-cli-suite`、`nuka-branding`、`nuka-boot-themes` | **0 秒免重启热更新** | `pacman -Syu` 更新二进制与 QML → `nuka-theme apply` 重编 31 个配置 → 自动热重载 Hyprland、Quickshell HUD、Fcitx5、壁纸与用户态守护进程 |
| **Tier B · 用户 Dotfiles 模板层** | `nuka-dotfiles`（`/usr/share/nuka/defaults/dotfiles` → `~/.config/`） | **免重启（不覆盖用户私改）** | `nuka-update sync-dotfiles` 维护 `~/.local/state/nuka/dotfiles-manifest.json` 三方哈希清单：未手改文件自动快进更新；用户私改文件绝不覆写，旁路生成 `.nuka-new` 供 Diff；`user-overrides.*` 永久跳过 |
| **Tier C · 系统服务与内核策略层** | `nuka-system-services`（`sysctl`、`zram`、`nftables`、`scx_loader`、`nuka-guardd`、`nuka-mihomo`） | **95% 免重启热生效** | `sysctl --system` + `systemctl daemon-reload` + `try-restart` 受控服务；`scx-scheds` 升级后直接经 `scxctl` 热替换 BPF 调度器 |
| **Tier D · 底层核心库 / 内核 / 固件** | `systemd` / `glibc` / `mesa`；`linux-cachyos` / `linux-lts` / `linux-firmware-*` / `limine` | **分级重启**：核心库用 `systemctl soft-reboot`（~3 秒热重载用户态）；新内核/固件需完整重启（或 `kexec`） | `snap-pac` + `limine-snapper-sync` 在升级前后自动落盘 Btrfs 只读快照并同步 Limine 菜单；新内核若在 LNL/PTL 异常，开机直接选 `//linux-lts` 或 `//Snapshots` 5 秒回滚 |

> **发布流水线闭环**：后续只需要让 `.github/workflows/build-repo.yml` 为每次 `main` 提交自动递增 `pkgver`（例如 `0.2.0.<rev>.<sha>`）并将 `[nuka]` 仓库产物发布到固定 URL（如 GitHub Release `repo-x86_64` / GitHub Pages / Cloudflare R2 国内加速镜像），所有已装机笔记本只需一条 `nuka-update apply` 即可安全热更新。
