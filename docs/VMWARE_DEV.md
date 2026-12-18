# Windows 宿主机虚拟机开发与验机指南（VMware Workstation Pro 实操）

> **核心结论**：在 Windows 下开发与验证 NukaOS，**使用 VMware Workstation Pro 完全可行，且是 Windows 平台上综合体验最稳的虚拟机方案**（已免费开放个人与商业使用）。NukaOS 的动态硬件探测层（`nuka-core::hardware::resolve_hardware_plan`）已原生内置 VMware 识别，装机时自动安装 `open-vm-tools` + `vmwgfx` 早期 KMS + `vulkan-swrast`（Lavapipe Vulkan 软渲染兜底，确保 Phase 3 Rust+GPUI 应用在无硬件 Vulkan 透传的虚拟机中也能稳定渲染）。

---

## 1. Windows 虚拟机方案横向评估

| 维度 | **VMware Workstation Pro（推荐主用）** | QEMU + WHPX | Hyper-V | VirtualBox |
| :--- | :---: | :---: | :---: | :---: |
| **UEFI + NVMe 磁盘 + Limine/Btrfs/Snapper 闭环** | 极稳（原生 UEFI + 虚拟 NVMe，完美模拟真机 `/dev/nvme0n1p1`） | 可用（需配 OVMF，Windows WHPX 偶发时钟/中断抖动） | 一般（Gen2 UEFI 支持，但不支持 3D/Wayland 加速） | 较差（UEFI/Wayland 显示 Bug 多） |
| **Plymouth 动画 + SDDM Qt6 QML** | 原生丝滑（`vmwgfx` Early KMS） | 良好 | 无硬件加速 | 偶发黑屏 |
| **Hyprland Wayland 桌面** | **可用**（开启 3D 加速 + `vmwgfx` + 自动注入 `WLR_NO_HARDWARE_CURSORS=1`） | 可用（需软件渲染） | 极卡（仅 fbdev/llvmpipe） | 经常崩溃 |
| **Rust + GPUI (`wgpu`/Vulkan)** | **功能可测**（`vmwgfx` 不提供硬件 Vulkan，NukaOS 自动装 `vulkan-swrast` Lavapipe 走 CPU Vulkan 渲染，布局/主题/IME/逻辑可全测，但不代表 120fps 真机帧率） | 同左（Windows 上无 KVM Venus 透传，同样走 Lavapipe） | 仅软件渲染 | 不推荐 |
| **开发流体验（快照/剪贴板/共享目录/SSH）** | 极佳（VMware 秒级快照 + Btrfs Snapper 双保险 + HGFS/SSH） | 全靠 CLI 参数 | 需额外配置增强会话 | 一般 |

**推荐的三层混合开发工作流（效率最高）**：
1. **Windows 宿主机（秒级迭代）**：日常写 Rust / QML / Dotfiles / PKGBUILD，本地秒跑 `cargo fmt`、`cargo clippy`、`cargo test`、`nuka-theme apply`、`nuka-installer --dry-run`。
2. **VMware Workstation Pro（全链路功能验机）**：验证 Phase 1–4 全部真实 Linux 闭环（ISO 引导、`nuka-installer` 真实分区/LUKS2/Btrfs、Limine + Snapper 3 秒回滚、Plymouth、SDDM、Hyprland + Quickshell + Walker + Fcitx5、Mihomo TUN + `nftables`、`nuka-fswatchd`/`nuka-indexd`、`nuka-guardd`/`nuka-mcp`、以及 `nuka-settings`/`nuka-files` 功能与主题热重载）。
3. **真机 U 盘实测（性能与硬件终验）**：在 Intel Lunar/Panther Lake 或 AMD Ryzen 7 H 255 真机上验证 120fps 硬件 Vulkan GPUI、SOF 音频、Wi-Fi 7、`s2idle` 续航与高分屏缩放。

---

## 2. VMware Workstation Pro 最佳虚拟机配置

### 2.1 新建虚拟机参数
1. **向导类型**：自定义（Custom），硬件兼容性选最新 Workstation 17.x。
2. **操作系统**：`Linux` → `Other Linux 6.x kernel 64-bit`。
3. **固件类型（关键！）**：务必选择 **UEFI**，并**取消勾选 Secure Boot**（关闭安全启动以便直接加载未签名测试内核与 Limine）。
4. **硬件配额**：
   - **CPU**：4–8 核（勾选 *Virtualize Intel VT-x/EPT or AMD-V/RVI*，方便在虚拟机内测嵌套虚拟化/容器）
   - **内存**：8 GiB 以上（验证 GPUI + 编译推荐 12–16 GiB）
   - **磁盘**：**NVMe**，容量 **`>= 64 GiB`**（推荐 80 GiB，预留 Btrfs 快照与 `pacstrap` 空间）
   - **网络**：NAT（验证 Mihomo TUN 代理与宿主互访最省心）或 Bridged
   - **显示器**：勾选 **Accelerate 3D graphics（加速 3D 图形）**，显存分配 **2 GB–4 GB**，分辨率按需开高分缩放。
5. **加载镜像**：CD/DVD 挂载从 GitHub Actions `Build NukaOS Live ISO (archiso)` 下载的 `nukaos-*.iso`。

### 2.2 推荐 `.vmx` 调优参数（关闭虚拟机后追加到 `.vmx` 末尾）

```ini
firmware = "efi"
uefi.secureBoot.enabled = "FALSE"
mks.gl.allowBlacklistedDrivers = "TRUE"
mouse.vusb.enable = "TRUE"
keyboard.vusb.enable = "TRUE"
```

---

## 3. 在 VMware 中验证 Phase 1 完整装机与快照回滚

1. **下载最新 ISO**：
   ```powershell
   gh run download --name nukaos-iso-x86_64 --dir D:\Softwares\codes\NukaOS\out
   ```
2. **启动 VMware 虚拟机**：自动经 `systemd-boot` 进入 NukaOS Live 环境并在 `tty1` 展示黑金 ASCII Logo 与 **`nuka-installer`** 键盘 TUI。
3. **检查硬件自动识别（第 2 步 Hardware）**：
   - 确认自动识别 `Hypervisor: Vmware`、`GPU: Vmware (0x15ad, driver=vmwgfx)`；
   - 确认动态合成的计划已自动包含 `open-vm-tools`、`vulkan-swrast`、`MODULES=(vmwgfx)`、`vmtoolsd` 服务与 `WLR_NO_HARDWARE_CURSORS=1`。
4. **跑通真实装机（10 阶段）**：
   - 选择 `/dev/nvme0n1`（默认 2 GiB ESP + 5 个扁平 Btrfs 子卷，可选开启 LUKS2）；
   - 输入盘符名 `nvme0n1` 完成防误删二次确认 → 预览 `InstallPlan` JSON → 回车执行；
   - Live ISO 内已预嵌离线 `/opt/nuka-repo`，`pacstrap` 自动拉取官方源 + 全部 NukaOS 自建包。
5. **重启验收开机闭环**：
   - 弹出 ISO 并重启 → 依次看到 **Limine 黑金菜单（含 `NukaOS` / `linux-lts` / `Snapshots`）→ Plymouth 48 帧银金扫光动画（含 LUKS2 金色解锁提示）→ SDDM 黑白金 Qt6 QML 登录卡片**。
   - 登录后在终端运行 `nuka-fetch` 与 `cat /etc/os-release` 确认 NukaOS 身份烙印。

---

## 4. VMware 与 Windows 宿主机热开发联调技巧

为了不必每次改几行 Rust 代码都重打整张 1.3 GB ISO，在 VMware 装好一次 NukaOS 底座后，日常开发推荐采用 **SSH + 增量同步热迭代**：

1. **在 VMware 客户机中开启 SSH**：
   ```bash
   sudo systemctl enable --now sshd
   ip -4 addr show  # 记录 NAT 网段 IP（如 192.168.x.128）
   ```
2. **开启 VMware 共享文件夹（HGFS）或使用 `rsync`/VSCode Remote-SSH**：
   - 在 VMware 虚拟机设置 → Options → Shared Folders 挂载 `D:\Softwares\codes\NukaOS` 为 `NukaOS`；
   - 在客户机挂载：
     ```bash
     sudo mkdir -p /mnt/hgfs
     sudo vmhgfs-fuse .host:/NukaOS /mnt/hgfs -o allow_other
     ```
   - 直接在客户机内对修改的 crate 执行 `cargo build` 或 `makepkg -si`，几秒即可在真实 Wayland/Hyprland/systemd 环境下实测效果；
   - 每次重大里程碑收官时，再由 GitHub Actions `build-iso.yml` 打出干净全量 ISO 做从零装机回归验证。

### VMware 常见现象排障
- **UEFI 引导 Live ISO 黑屏**：VMware Workstation 在 UEFI + 开启「加速 3D 图形」模式下，Linux `vmwgfx` 早期 KMS 交接容易触发黑屏。**解法**：① 在引导菜单选第 2 项 `NukaOS Live / Installer (Safe Graphics / VMware nomodeset)`；② 或先在 VMware **显示器设置里取消勾选「加速 3D 图形」**完成装机，装好进系统后再重新开启。
- **Hyprland 帧率偏低 / 动画掉帧**：因虚拟机缺乏宿主机原生 Vulkan 硬件直通，调试期间可在 `~/.config/hypr/user-overrides.conf` 临时加 `animations { enabled = false }` 与 `decoration { blur { enabled = false } }`，流畅度立升。
- **GPUI 报找不到 Vulkan 设备**：确认已安装 `vulkan-icd-loader` + `vulkan-swrast`（NukaOS 动态探测已默认装入），并通过 `vulkaninfo --summary` 确认 `llvmpipe` 可用。
