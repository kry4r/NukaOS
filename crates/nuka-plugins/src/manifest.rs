use std::collections::BTreeMap;
use std::path::{Component, Path};

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub const PLUGIN_SCHEMA_VERSION: u16 = 1;

/// Semantic category used for filtering and grouping in Settings -> Plugins and CLI.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum PluginCategory {
    Hud,
    Island,
    Dock,
    Panel,
    Monitor,
    Workflow,
    Capture,
    Wallpaper,
    Theme,
    Tool,
}

/// Extension slots exposed by the NukaOS system shell, Hyprland, Settings, and Rofi.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub enum MountSlot {
    #[serde(rename = "bar.left")]
    BarLeft,
    #[serde(rename = "bar.center")]
    BarCenter,
    #[serde(rename = "bar.right")]
    BarRight,
    #[serde(rename = "bar.island")]
    BarIsland,
    #[serde(rename = "dock.surface")]
    DockSurface,
    #[serde(rename = "panel.popover")]
    PanelPopover,
    #[serde(rename = "panel.drawer")]
    PanelDrawer,
    #[serde(rename = "desktop.widget")]
    DesktopWidget,
    #[serde(rename = "settings.tab")]
    SettingsTab,
    #[serde(rename = "rofi.action")]
    RofiAction,
}

impl MountSlot {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::BarLeft => "bar.left",
            Self::BarCenter => "bar.center",
            Self::BarRight => "bar.right",
            Self::BarIsland => "bar.island",
            Self::DockSurface => "dock.surface",
            Self::PanelPopover => "panel.popover",
            Self::PanelDrawer => "panel.drawer",
            Self::DesktopWidget => "desktop.widget",
            Self::SettingsTab => "settings.tab",
            Self::RofiAction => "rofi.action",
        }
    }
}

/// Declarative runtime backend model for plugin data feeds.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum BackendKind {
    /// Long-lived process writing newline-delimited JSON objects to stdout.
    ProcessStream,
    /// Periodic command polled every `interval_ms`, outputting a single JSON document.
    PollCommand,
    /// Unix Domain Socket streaming or request-response endpoint.
    UnixSocket,
    /// Lightweight local/remote HTTP JSON polling endpoint.
    HttpPoll,
    /// On-demand CLI invoked by UI user actions.
    CliBridge,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum ConfigFieldKind {
    Bool,
    Int,
    Float,
    String,
    Enum,
    StringList,
}

/// Core metadata section `[plugin]` in `plugin.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PluginMeta {
    /// Globally unique lowercase kebab-case identifier (e.g. `nuka-media-island`).
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub name_zh: Option<String>,
    pub version: String,
    pub author: String,
    #[serde(default)]
    pub license: Option<String>,
    #[serde(default)]
    pub description: Option<String>,
    pub category: PluginCategory,
    #[serde(default)]
    pub icon: Option<String>,
    #[serde(default)]
    pub official: bool,
    #[serde(default = "default_true")]
    pub enabled_by_default: bool,
    #[serde(default)]
    pub min_nuka_version: Option<String>,
    #[serde(default)]
    pub tags: Vec<String>,
}

/// Explicit least-privilege capability declaration `[capabilities]` aligned with `nuka-guardd` tiers.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[allow(clippy::struct_excessive_bools)]
pub struct PluginCapabilities {
    #[serde(default)]
    pub exec_commands: Vec<String>,
    #[serde(default)]
    pub network_read: bool,
    #[serde(default)]
    pub network_listen: bool,
    #[serde(default)]
    pub mpris_dbus: bool,
    #[serde(default)]
    pub hyprland_ipc: bool,
    #[serde(default)]
    pub proc_sys_read: bool,
    #[serde(default)]
    pub filesystem_read: Vec<String>,
    #[serde(default)]
    pub filesystem_write: Vec<String>,
    #[serde(default)]
    pub notifications: bool,
    #[serde(default)]
    pub sound_events: Vec<String>,
}

impl PluginCapabilities {
    /// Classify plugin permission risk tier (0 = read-only, 1 = user-mutate/network/exec, 2 = privileged).
    #[must_use]
    pub fn risk_tier(&self) -> u8 {
        if self
            .filesystem_write
            .iter()
            .any(|p| p.starts_with("/etc") || p.starts_with("/usr"))
        {
            return 2;
        }
        if !self.filesystem_write.is_empty()
            || self.network_listen
            || !self.exec_commands.is_empty()
        {
            return 1;
        }
        0
    }

    /// Concise badge list for Settings -> Plugins UI (zero verbose prose).
    #[must_use]
    pub fn badges(&self) -> Vec<&'static str> {
        let mut out = Vec::new();
        if self.hyprland_ipc {
            out.push("hypr-ipc");
        }
        if self.mpris_dbus {
            out.push("mpris");
        }
        if self.proc_sys_read {
            out.push("sysfs");
        }
        if self.network_read || self.network_listen {
            out.push("net");
        }
        if !self.exec_commands.is_empty() {
            out.push("exec");
        }
        if !self.filesystem_write.is_empty() {
            out.push("fs-write");
        }
        out
    }
}

/// Declarative UI / system surface mount point `[[mounts]]`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MountSpec {
    pub slot: MountSlot,
    /// Relative path inside the plugin directory (e.g. `ui/MediaIsland.qml` or `builtin:media-island`).
    pub entry: String,
    #[serde(default = "default_order")]
    pub order: i32,
    /// Optional panel toggle key used by bar pills, dock triggers, and keybinds (e.g. `kanban`).
    #[serde(default)]
    pub toggle_id: Option<String>,
    #[serde(default)]
    pub width: Option<u32>,
    #[serde(default)]
    pub height: Option<u32>,
    #[serde(default)]
    pub label: Option<String>,
    #[serde(default)]
    pub label_zh: Option<String>,
    #[serde(default)]
    pub icon: Option<String>,
}

/// Declarative data backend `[[backends]]`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct BackendSpec {
    pub id: String,
    pub kind: BackendKind,
    #[serde(default)]
    pub command: Vec<String>,
    #[serde(default)]
    pub interval_ms: Option<u64>,
    #[serde(default)]
    pub socket_path: Option<String>,
    #[serde(default = "default_true")]
    pub restart_on_exit: bool,
}

/// Declarative Hyprland keybinding `[[keybinds]]`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct KeybindSpec {
    /// Hyprland Lua key chord, e.g. `"SUPER + SHIFT + K"`.
    pub combo: String,
    /// Either `"toggle:<panel_id>"` (toggles Quickshell plugin panel via runtime IPC) or `"exec:<cmd>"`.
    pub action: String,
    #[serde(default)]
    pub label: Option<String>,
}

/// Declarative MCP tool bridge `[[mcp_tools]]` exposed dynamically by `nuka-mcp`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct McpToolSpec {
    pub name: String,
    pub description: String,
    pub command: Vec<String>,
    /// 0 = read-only (silent), 1 = user-mutate (approval-guarded).
    #[serde(default)]
    pub tier: u8,
}

/// Typed user-configurable field `[[config_schema]]`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ConfigFieldSpec {
    pub key: String,
    pub kind: ConfigFieldKind,
    pub label: String,
    #[serde(default)]
    pub label_zh: Option<String>,
    #[serde(default)]
    pub default: serde_json::Value,
    #[serde(default)]
    pub options: Vec<String>,
    #[serde(default)]
    pub min: Option<f64>,
    #[serde(default)]
    pub max: Option<f64>,
}

/// Root document of `plugin.toml`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PluginManifest {
    #[serde(default = "default_schema_version")]
    pub schema_version: u16,
    pub plugin: PluginMeta,
    #[serde(default)]
    pub capabilities: PluginCapabilities,
    #[serde(default)]
    pub mounts: Vec<MountSpec>,
    #[serde(default)]
    pub backends: Vec<BackendSpec>,
    #[serde(default)]
    pub keybinds: Vec<KeybindSpec>,
    #[serde(default)]
    pub mcp_tools: Vec<McpToolSpec>,
    #[serde(default)]
    pub config_schema: Vec<ConfigFieldSpec>,
    #[serde(default)]
    pub defaults: BTreeMap<String, serde_json::Value>,
}

impl PluginManifest {
    pub fn load_from_dir(dir: &Path) -> NukaResult<Self> {
        let manifest_path = dir.join("plugin.toml");
        if !manifest_path.is_file() {
            return Err(NukaError::ValidationFailed(format!(
                "missing plugin.toml in '{}'",
                dir.display()
            )));
        }
        let raw = std::fs::read_to_string(&manifest_path)?;
        let manifest: Self = toml::from_str(&raw).map_err(|e| {
            NukaError::ValidationFailed(format!("parse '{}': {e}", manifest_path.display()))
        })?;
        manifest.validate(Some(dir))?;
        Ok(manifest)
    }

    /// Validate manifest schema, identifiers, safety boundaries, and optional on-disk entries.
    pub fn validate(&self, plugin_dir: Option<&Path>) -> NukaResult<()> {
        if self.schema_version != PLUGIN_SCHEMA_VERSION {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported plugin schema_version {} (expected {PLUGIN_SCHEMA_VERSION})",
                self.schema_version
            )));
        }
        if !is_valid_plugin_id(&self.plugin.id) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid plugin id '{}': must be 3..48 chars of [a-z0-9-], starting/ending with alphanumeric",
                self.plugin.id
            )));
        }
        if self.plugin.name.trim().is_empty() {
            return Err(NukaError::ValidationFailed(
                "plugin.name cannot be empty".to_owned(),
            ));
        }
        if !is_semver_like(&self.plugin.version) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid plugin.version '{}' (expected MAJOR.MINOR.PATCH)",
                self.plugin.version
            )));
        }
        if self.mounts.is_empty()
            && self.backends.is_empty()
            && self.keybinds.is_empty()
            && self.mcp_tools.is_empty()
        {
            return Err(NukaError::ValidationFailed(format!(
                "plugin '{}' must declare at least one mount, backend, keybind, or mcp_tool",
                self.plugin.id
            )));
        }

        for mount in &self.mounts {
            validate_entry_path(&mount.entry, plugin_dir, &self.plugin.id)?;
        }

        for backend in &self.backends {
            if backend.id.trim().is_empty() {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' has backend with empty id",
                    self.plugin.id
                )));
            }
            if matches!(
                backend.kind,
                BackendKind::ProcessStream | BackendKind::PollCommand | BackendKind::CliBridge
            ) && backend.command.is_empty()
            {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' backend '{}' requires non-empty command",
                    self.plugin.id, backend.id
                )));
            }
        }

        for bind in &self.keybinds {
            if bind.combo.trim().is_empty() || bind.action.trim().is_empty() {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' has incomplete keybind declaration",
                    self.plugin.id
                )));
            }
            if !bind.action.starts_with("toggle:") && !bind.action.starts_with("exec:") {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' keybind action '{}' must start with 'toggle:' or 'exec:'",
                    self.plugin.id, bind.action
                )));
            }
        }

        for tool in &self.mcp_tools {
            if tool.name.trim().is_empty() || tool.command.is_empty() {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' has invalid mcp_tool declaration",
                    self.plugin.id
                )));
            }
            if tool.tier > 1 {
                return Err(NukaError::ValidationFailed(format!(
                    "plugin '{}' mcp_tool '{}' cannot exceed tier 1 (privileged ops must use nuka-guardd)",
                    self.plugin.id, tool.name
                )));
            }
        }

        Ok(())
    }
}

fn validate_entry_path(entry: &str, plugin_dir: Option<&Path>, plugin_id: &str) -> NukaResult<()> {
    let trimmed = entry.trim();
    if trimmed.is_empty() {
        return Err(NukaError::ValidationFailed(format!(
            "plugin '{plugin_id}' mount has empty entry"
        )));
    }
    if trimmed.starts_with("builtin:") {
        return Ok(());
    }
    let rel = Path::new(trimmed);
    if rel.is_absolute()
        || rel.components().any(|c| {
            matches!(
                c,
                Component::ParentDir | Component::RootDir | Component::Prefix(_)
            )
        })
    {
        return Err(NukaError::ValidationFailed(format!(
            "plugin '{plugin_id}' mount entry '{trimmed}' must be a safe relative path"
        )));
    }
    if let Some(dir) = plugin_dir {
        let full = dir.join(rel);
        if !full.exists() {
            return Err(NukaError::ValidationFailed(format!(
                "plugin '{plugin_id}' mount entry '{}' does not exist",
                full.display()
            )));
        }
    }
    Ok(())
}

fn is_valid_plugin_id(id: &str) -> bool {
    let bytes = id.as_bytes();
    if !(3..=48).contains(&bytes.len()) {
        return false;
    }
    let first = bytes[0];
    let last = bytes[bytes.len() - 1];
    if !first.is_ascii_lowercase() && !first.is_ascii_digit() {
        return false;
    }
    if !last.is_ascii_lowercase() && !last.is_ascii_digit() {
        return false;
    }
    bytes
        .iter()
        .all(|&b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
}

fn is_semver_like(v: &str) -> bool {
    let core = v.split('-').next().unwrap_or("");
    let mut parts = core.split('.');
    matches!(
        (parts.next(), parts.next(), parts.next(), parts.next()),
        (Some(a), Some(b), Some(c), None)
            if !a.is_empty()
                && !b.is_empty()
                && !c.is_empty()
                && a.bytes().all(|x| x.is_ascii_digit())
                && b.bytes().all(|x| x.is_ascii_digit())
                && c.bytes().all(|x| x.is_ascii_digit())
    )
}

const fn default_schema_version() -> u16 {
    PLUGIN_SCHEMA_VERSION
}

const fn default_true() -> bool {
    true
}

const fn default_order() -> i32 {
    50
}
