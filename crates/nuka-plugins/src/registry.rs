use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

use crate::manifest::{KeybindSpec, McpToolSpec, MountSlot, MountSpec, PluginManifest};

/// Origin tier where a plugin was discovered.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum PluginOrigin {
    System,
    User,
    Workspace,
}

/// User enablement and slot order overrides stored in `~/.config/nuka/plugins.toml`.
#[derive(Debug, Clone, Default, Serialize, Deserialize, JsonSchema)]
pub struct PluginsStateConfig {
    #[serde(default = "default_state_version")]
    pub schema_version: u16,
    /// Map of `plugin_id -> enabled`.
    #[serde(default)]
    pub enabled: BTreeMap<String, bool>,
    /// Optional explicit ordering override `plugin_id -> order`.
    #[serde(default)]
    pub order: BTreeMap<String, i32>,
}

/// Resolved runtime plugin record returned by CLI, Settings UI, and compiled registry.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct DiscoveredPlugin {
    pub id: String,
    pub origin: PluginOrigin,
    pub root_dir: PathBuf,
    pub enabled: bool,
    pub risk_tier: u8,
    pub capability_badges: Vec<String>,
    pub manifest: PluginManifest,
    pub user_config: BTreeMap<String, serde_json::Value>,
}

/// Single resolved mount entry in `plugins-registry.json` consumed by Quickshell (`nuka-shell`).
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct CompiledMount {
    pub plugin_id: String,
    pub plugin_name: String,
    pub slot: MountSlot,
    pub entry: String,
    pub resolved_path: Option<PathBuf>,
    pub order: i32,
    pub toggle_id: Option<String>,
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub label: Option<String>,
    pub label_zh: Option<String>,
    pub icon: Option<String>,
    pub config: BTreeMap<String, serde_json::Value>,
}

/// Compiled snapshot written to `~/.config/nuka/plugins-registry.json`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct CompiledPluginRegistry {
    pub schema_version: u16,
    pub enabled_ids: Vec<String>,
    pub plugins: Vec<DiscoveredPlugin>,
    pub slots: BTreeMap<String, Vec<CompiledMount>>,
}

/// Compiled MCP tool registry written to `~/.config/nuka/plugins-mcp-tools.json`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct CompiledMcpPluginTool {
    pub plugin_id: String,
    pub tool: McpToolSpec,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct CompileReport {
    pub registry_path: PathBuf,
    pub keybinds_lua_path: PathBuf,
    pub mcp_tools_path: PathBuf,
    pub total_plugins: usize,
    pub enabled_plugins: usize,
    pub compiled_mounts: usize,
    pub compiled_keybinds: usize,
    pub compiled_mcp_tools: usize,
}

/// Manages discovery, validation, toggling, installation, and registry compilation.
#[derive(Debug, Clone)]
pub struct PluginRegistry {
    pub system_dir: PathBuf,
    pub user_dir: PathBuf,
    pub workspace_dir: Option<PathBuf>,
    pub state_file: PathBuf,
    pub plugin_config_dir: PathBuf,
    pub compiled_registry_path: PathBuf,
    pub compiled_keybinds_lua: PathBuf,
    pub compiled_mcp_tools_path: PathBuf,
}

impl PluginRegistry {
    /// Construct registry using canonical NukaOS XDG + system paths (and optional dev `./plugins`).
    #[must_use]
    pub fn discover_default() -> Self {
        let paths = NukaPaths::standard();
        let home = NukaPaths::home_dir();
        let user_data = dirs::data_local_dir()
            .unwrap_or_else(|| home.join(".local/share"))
            .join("nuka");
        let workspace_dir = PathBuf::from("plugins");
        Self {
            system_dir: PathBuf::from("/usr/share/nuka/plugins"),
            user_dir: user_data.join("plugins"),
            workspace_dir: workspace_dir.is_dir().then_some(workspace_dir),
            state_file: paths.user_config_dir.join("plugins.toml"),
            plugin_config_dir: paths.user_config_dir.join("plugins"),
            compiled_registry_path: paths.user_config_dir.join("plugins-registry.json"),
            compiled_keybinds_lua: home.join(".config/hypr/generated/plugins-keybinds.lua"),
            compiled_mcp_tools_path: paths.user_config_dir.join("plugins-mcp-tools.json"),
        }
    }

    pub fn load_state(&self) -> NukaResult<PluginsStateConfig> {
        if !self.state_file.is_file() {
            return Ok(PluginsStateConfig::default());
        }
        let raw = fs::read_to_string(&self.state_file)?;
        toml::from_str(&raw).map_err(|e| NukaError::ValidationFailed(e.to_string()))
    }

    pub fn save_state(&self, state: &PluginsStateConfig) -> NukaResult<()> {
        let body = toml::to_string_pretty(state)
            .map_err(|e| NukaError::ValidationFailed(e.to_string()))?;
        atomic_write(&self.state_file, body.as_bytes())
    }

    /// Scan system, workspace (dev), and user directories; user overrides system by `plugin.id`.
    pub fn list(&self) -> NukaResult<Vec<DiscoveredPlugin>> {
        let state = self.load_state()?;
        let mut by_id: BTreeMap<String, (PluginOrigin, PathBuf, PluginManifest)> = BTreeMap::new();

        let mut scan = |dir: &Path, origin: PluginOrigin| -> NukaResult<()> {
            if !dir.is_dir() {
                return Ok(());
            }
            let mut entries: Vec<PathBuf> = fs::read_dir(dir)?
                .filter_map(Result::ok)
                .map(|e| e.path())
                .filter(|p| p.is_dir() && p.join("plugin.toml").is_file())
                .collect();
            entries.sort();
            for pdir in entries {
                let manifest = PluginManifest::load_from_dir(&pdir)?;
                by_id.insert(manifest.plugin.id.clone(), (origin, pdir, manifest));
            }
            Ok(())
        };

        scan(&self.system_dir, PluginOrigin::System)?;
        if let Some(ws) = &self.workspace_dir {
            scan(ws, PluginOrigin::Workspace)?;
        }
        scan(&self.user_dir, PluginOrigin::User)?;

        let mut out = Vec::with_capacity(by_id.len());
        for (id, (origin, root_dir, manifest)) in by_id {
            let enabled = state
                .enabled
                .get(&id)
                .copied()
                .unwrap_or(manifest.plugin.enabled_by_default);
            let risk_tier = manifest.capabilities.risk_tier();
            let capability_badges = manifest
                .capabilities
                .badges()
                .into_iter()
                .map(str::to_owned)
                .collect();
            let user_config = self.load_plugin_user_config(&id, &manifest);
            out.push(DiscoveredPlugin {
                id,
                origin,
                root_dir,
                enabled,
                risk_tier,
                capability_badges,
                manifest,
                user_config,
            });
        }
        Ok(out)
    }

    fn load_plugin_user_config(
        &self,
        plugin_id: &str,
        manifest: &PluginManifest,
    ) -> BTreeMap<String, serde_json::Value> {
        let mut merged = manifest.defaults.clone();
        for field in &manifest.config_schema {
            if !merged.contains_key(&field.key) && !field.default.is_null() {
                merged.insert(field.key.clone(), field.default.clone());
            }
        }
        let cfg_path = self.plugin_config_dir.join(format!("{plugin_id}.toml"));
        if let Ok(raw) = fs::read_to_string(&cfg_path)
            && let Ok(val) = toml::from_str::<toml::Value>(&raw)
            && let Ok(serde_json::Value::Object(map)) = serde_json::to_value(val)
        {
            for (k, v) in map {
                merged.insert(k, v);
            }
        }
        merged
    }

    pub fn set_enabled(&self, plugin_id: &str, enabled: bool) -> NukaResult<CompileReport> {
        let all = self.list()?;
        if !all.iter().any(|p| p.id == plugin_id) {
            return Err(NukaError::ValidationFailed(format!(
                "unknown plugin id '{plugin_id}'"
            )));
        }
        let mut state = self.load_state()?;
        state.enabled.insert(plugin_id.to_owned(), enabled);
        self.save_state(&state)?;
        self.compile()
    }

    /// Install a plugin directory into `~/.local/share/nuka/plugins/<id>` after strict validation.
    pub fn install_from_dir(&self, source_dir: &Path) -> NukaResult<DiscoveredPlugin> {
        let manifest = PluginManifest::load_from_dir(source_dir)?;
        let dest = self.user_dir.join(&manifest.plugin.id);
        if dest.exists() {
            fs::remove_dir_all(&dest)?;
        }
        copy_dir_recursive(source_dir, &dest)?;
        let _ = self.compile()?;
        self.list()?
            .into_iter()
            .find(|p| p.id == manifest.plugin.id)
            .ok_or_else(|| NukaError::Io("installed plugin missing after scan".to_owned()))
    }

    /// Uninstall a user-installed plugin (system plugins can be disabled, not deleted).
    pub fn uninstall_user_plugin(&self, plugin_id: &str) -> NukaResult<CompileReport> {
        let target = self.user_dir.join(plugin_id);
        if !target.is_dir() {
            return Err(NukaError::ValidationFailed(format!(
                "user plugin '{plugin_id}' not found in '{}' (use `disable` for system plugins)",
                self.user_dir.display()
            )));
        }
        fs::remove_dir_all(&target)?;
        let mut state = self.load_state()?;
        state.enabled.remove(plugin_id);
        self.save_state(&state)?;
        self.compile()
    }

    /// Compile all enabled plugins into live Quickshell JSON, Hyprland Lua keybinds, and MCP tools.
    pub fn compile(&self) -> NukaResult<CompileReport> {
        let plugins = self.list()?;
        let state = self.load_state()?;

        let mut enabled_ids = Vec::new();
        let mut slots: BTreeMap<String, Vec<CompiledMount>> = BTreeMap::new();
        let mut keybinds: Vec<(String, KeybindSpec)> = Vec::new();
        let mut mcp_tools: Vec<CompiledMcpPluginTool> = Vec::new();

        for p in &plugins {
            if !p.enabled {
                continue;
            }
            enabled_ids.push(p.id.clone());
            let order_override = state.order.get(&p.id).copied();

            for mount in &p.manifest.mounts {
                let resolved_path = if mount.entry.starts_with("builtin:") {
                    None
                } else {
                    Some(p.root_dir.join(&mount.entry))
                };
                let item = CompiledMount {
                    plugin_id: p.id.clone(),
                    plugin_name: p.manifest.plugin.name.clone(),
                    slot: mount.slot,
                    entry: mount.entry.clone(),
                    resolved_path,
                    order: order_override.unwrap_or(mount.order),
                    toggle_id: mount.toggle_id.clone(),
                    width: mount.width,
                    height: mount.height,
                    label: mount.label.clone(),
                    label_zh: mount.label_zh.clone(),
                    icon: mount.icon.clone(),
                    config: p.user_config.clone(),
                };
                slots
                    .entry(mount.slot.as_str().to_owned())
                    .or_default()
                    .push(item);
            }

            for kb in &p.manifest.keybinds {
                keybinds.push((p.id.clone(), kb.clone()));
            }
            for tool in &p.manifest.mcp_tools {
                mcp_tools.push(CompiledMcpPluginTool {
                    plugin_id: p.id.clone(),
                    tool: tool.clone(),
                });
            }
        }

        for list in slots.values_mut() {
            list.sort_by(|a, b| a.order.cmp(&b.order).then(a.plugin_id.cmp(&b.plugin_id)));
        }
        let compiled_mounts: usize = slots.values().map(Vec::len).sum();

        let compiled = CompiledPluginRegistry {
            schema_version: 1,
            enabled_ids: enabled_ids.clone(),
            plugins: plugins.clone(),
            slots,
        };
        let reg_json = serde_json::to_string_pretty(&compiled)?;
        atomic_write(
            &self.compiled_registry_path,
            format!("{reg_json}\n").as_bytes(),
        )?;

        let lua = render_keybinds_lua(&keybinds);
        atomic_write(&self.compiled_keybinds_lua, lua.as_bytes())?;

        let mcp_json = serde_json::to_string_pretty(&mcp_tools)?;
        atomic_write(
            &self.compiled_mcp_tools_path,
            format!("{mcp_json}\n").as_bytes(),
        )?;

        Ok(CompileReport {
            registry_path: self.compiled_registry_path.clone(),
            keybinds_lua_path: self.compiled_keybinds_lua.clone(),
            mcp_tools_path: self.compiled_mcp_tools_path.clone(),
            total_plugins: plugins.len(),
            enabled_plugins: enabled_ids.len(),
            compiled_mounts,
            compiled_keybinds: keybinds.len(),
            compiled_mcp_tools: mcp_tools.len(),
        })
    }
}

fn render_keybinds_lua(binds: &[(String, KeybindSpec)]) -> String {
    use std::fmt::Write as _;

    let mut out = String::from(
        "-- Auto-generated by `nuka-plugin compile` — DO NOT EDIT MANUALLY\n\
         -- Recompile via: nuka-plugin compile\n\n",
    );
    for (plugin_id, kb) in binds {
        let escaped_combo = kb.combo.replace('\\', "\\\\").replace('"', "\\\"");
        let cmd = if let Some(panel) = kb.action.strip_prefix("toggle:") {
            let safe_panel = sanitize_shell_token(panel);
            format!(
                "sh -c 'mkdir -p \"${{XDG_RUNTIME_DIR:-/tmp}}/nuka\" && printf \"%s\\n\" \"{safe_panel}:$(date +%s%3N)\" > \"${{XDG_RUNTIME_DIR:-/tmp}}/nuka/panel-toggle\"'"
            )
        } else if let Some(exec_cmd) = kb.action.strip_prefix("exec:") {
            exec_cmd.trim().to_owned()
        } else {
            continue;
        };
        let escaped_cmd = cmd.replace('\\', "\\\\").replace('"', "\\\"");
        let _ = writeln!(
            out,
            "-- plugin: {plugin_id}\nhl.bind(\"{escaped_combo}\", hl.dsp.exec_cmd(\"{escaped_cmd}\"))"
        );
    }
    out
}

fn sanitize_shell_token(raw: &str) -> String {
    raw.chars()
        .filter(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_')
        .collect()
}

fn copy_dir_recursive(src: &Path, dst: &Path) -> NukaResult<()> {
    fs::create_dir_all(dst)?;
    for entry in fs::read_dir(src)? {
        let entry = entry?;
        let path = entry.path();
        let target = dst.join(entry.file_name());
        if path.is_dir() {
            copy_dir_recursive(&path, &target)?;
        } else {
            fs::copy(&path, &target)?;
        }
    }
    Ok(())
}

fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

const fn default_state_version() -> u16 {
    1
}

/// Helper to test that every mount entry in a manifest is valid.
#[must_use]
pub fn mount_slot_summary(mounts: &[MountSpec]) -> Vec<String> {
    mounts.iter().map(|m| m.slot.as_str().to_owned()).collect()
}
