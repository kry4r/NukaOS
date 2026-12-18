# NukaOS — AI Collaboration & Engineering Contract (`AGENTS.md`)

> 本文件同时作为 **NukaOS Monorepo 开发规范** 与 **目标系统 `/etc/nuka/AGENTS.md` 契约母版**，供所有 CLI Agent（Claude Code / Codex / Gemini CLI / OpenCode）与人类开发者共同遵守。

## 1. 项目定位与架构真源

- **系统规格真源**：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)（`v1.0 Engineering Spec`）
- **视觉基调**：黑白灰阶渐变（Obsidian ↔ Alabaster Gradient）+ 克制金属香槟金（`#D4AF37` 暗底 / `#B38B1D` 亮底）
- **硬件适配策略（正交动态探测，不按型号穷举静态 Profile）**：
  - 通用底座（`linux`/`linux-lts`/`linux-firmware`/`sof-firmware`/`mesa`/`power-profiles-daemon`）+ 运行期由 `nuka-core::hardware::resolve_hardware_plan` 按 **CPU Vendor / 实时 `sysfs` DRM 驱动（`xe`/`i915`/`amdgpu`/`virtio_gpu`/`nvidia`）/ 电池形态 / VM** 正交组合，天然兼容 Intel Lunar Lake & Panther Lake、AMD Ryzen 7 H 255 及后续任意新硬件与双卡混合机型；极少数特殊面板/主板补丁收敛到 `hardware/quirks.toml`。

## 2. Monorepo 开发铁律

1. **Workspace 依赖边界**：
   - `crates/nuka-core` 严禁引入任何 GUI、D-Bus 或 Linux 平台独占依赖，确保在 Windows / macOS / Linux 下均可 `cargo test`。
   - 无 GUI 的 CLI/Daemon（`nuka-cli-suite`）与重型 GPUI 应用（`nuka-gui-suite`）严格解耦，避免单向污染编译时间。
2. **禁止手改自动生成文件**：
   - `~/.config/hypr/generated/*`、`~/.config/quickshell/nuka/theme/Palette.qml`、`~/.config/nuka/gpui-theme.json` 等全部由 `nuka-theme` 编译生成；调整视觉必须修改 `theme/tokens.toml`（仓库开发期）或 `~/.config/nuka/theme-overrides.toml`（运行期）。
   - `/etc/nuka/proxy/runtime.yaml` 由 `nuka-proxy` 编译生成，严禁绕过 `mihomo -t` 预检直接覆写。
3. **跨平台构建约定**：
   - 日常在 Windows（`D:\Softwares\codes\NukaOS`）编辑代码并运行 `cargo fmt --check`、`cargo clippy --workspace --all-targets`、`cargo test --workspace`。
   - `packages/*/PKGBUILD`、`iso/`、`branding/os-release/*.sh` 统一使用 **LF 换行符**（通过 `.gitattributes` 强制约束）。
4. **图形化页面“生图 → 写代码 → 真实渲染对照”闭环铁律**：
   - 凡涉及图形化界面（`installer-gui`、`branding/sddm`、`shell/caelestia-nuka`、`nuka-oobe`、`nuka-settings`、`nuka-files` 等），必须先生成高保真视觉设计稿（对标 Fedora Workstation / Libadwaita 精致感，归档于 `docs/design/<module>/`），再照图编写 QML/GPUI 代码。
   - 每次修改 QML 后，必须通过离屏渲染脚本（如 `installer-gui/render_preview.py`，使用 `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software`）输出真实渲染图，逐页与设计稿肉眼对照并迭代精修至视觉一致后，方可提交并打包 ISO。

## 3. 目标系统运行期 AI 安全操作契约（`/etc/nuka/AGENTS.md`）

1. **优先使用结构化工具**：所有主题、Hyprland、代理分流、文件检索、日志查询优先通过 `nuka-mcp` 工具完成，并尽量先传 `dry_run: true` 查看 Diff。
2. **特权写操作护栏**：
   - 修改 `/etc`、安装卸载包、同步 SDDM/Limine 主题或重启系统服务，必须经 `nuka-guardd`（D-Bus `org.nukaos.Guard1`）执行，系统会自动加锁 `/run/nuka-guard/tx.lock`、创建 Snapper 前置快照、同步 Limine 引导项并记录 `/var/log/nuka/ai-audit.jsonl`。
   - 严禁配置无密码全权 `sudo` 或绕过快照护栏直接删改系统文件。
3. **关键路径速查**：
   - 用户配置根：`~/.config/nuka/`
   - 系统配置根：`/etc/nuka/`
   - 系统默认模板：`/usr/share/nuka/defaults/`
   - 代理运行时配置：`/etc/nuka/proxy/runtime.yaml`（控制面 UDS：`/run/nuka-proxy/mihomo.sock`）
   - 索引查询端点：`$XDG_RUNTIME_DIR/nuka/indexd.sock`
   - 审计日志：`/var/log/nuka/ai-audit.jsonl`
4. **验证与热重载命令**：
   - 主题校验与全端热重载：`nuka-theme validate && nuka-theme apply`
   - Hyprland 语法检查：`hyprctl configerrors`
   - 快照清单与一键转正回滚：`limine-snapper-list` / `sudo limine-snapper-restore`
