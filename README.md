# NukaOS

> 基于 Arch Linux 的极客主力开发机操作系统 — **黑白灰阶渐变（Obsidian ↔ Alabaster）+ 金属香槟金**视觉体系、Limine + Btrfs 快照 3 秒防炸机、Rust + GPUI 原生生态、系统级 Mihomo TUN 智能分流与 AI-Native MCP 安全控制面。

- 完整工程架构与 26 步实施 Runbook：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- AI 协作与开发契约：[AGENTS.md](AGENTS.md)

## 当前阶段（Phase 0 奠基基线）

- `crates/nuka-core`：跨平台路径规范、配置分层解析、UDS 长度前缀帧协议、硬件 Profile Schema、审计日志与 JSON Schema 导出
- `crates/nuka-theme`：单源 `theme/tokens.toml` 编译器、WCAG AA 对比度自动校验、10 端模板渲染（`minijinja`）、SHA-256 幂等跳过与原子写入
- `assets/logo/`：精确矢量母版 `nuka-logo.svg` 与多介质资产派生脚本 `derive-assets.py`
- `profiles/`：声明式硬件 Profile（`intel-xe.toml`、`amd-rdna.toml`、`vm-qemu.toml`、`nvidia-open.toml`）
- `packages/`、`branding/`、`iso/`、`.github/workflows/`：自建 `[nuka]` GPG 签名源 PKGBUILD 骨架、`archiso` Profile 与自动化 CI 流水线

## 本地开发快速验证

```bash
cargo fmt --check
cargo clippy --workspace --all-targets
cargo test --workspace
cargo run -p nuka-theme -- validate --tokens theme/tokens.toml
cargo run -p nuka-theme -- apply --tokens theme/tokens.toml --templates theme/templates --output-root target/theme-preview --no-reload
python assets/logo/derive-assets.py --check
```
