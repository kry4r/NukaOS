//! NukaOS v3.0 Declarative System Plugin Engine.
//!
//! Provides a complete, JSON-Schema-backed `plugin.toml` manifest contract,
//! capability risk classification, multi-root plugin discovery, live registry
//! compilation for Quickshell / Hyprland / `nuka-mcp`, and plugin scaffolding.

pub mod manifest;
pub mod registry;
pub mod scaffold;

pub use manifest::{
    BackendKind, BackendSpec, ConfigFieldKind, ConfigFieldSpec, KeybindSpec, McpToolSpec,
    MountSlot, MountSpec, PLUGIN_SCHEMA_VERSION, PluginCapabilities, PluginCategory,
    PluginManifest, PluginMeta,
};
pub use registry::{
    CompileReport, CompiledMcpPluginTool, CompiledMount, CompiledPluginRegistry, DiscoveredPlugin,
    PluginOrigin, PluginRegistry, PluginsStateConfig,
};
pub use scaffold::{ScaffoldTemplate, scaffold_plugin};

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use tempfile::tempdir;

    #[test]
    fn scaffolds_validates_and_compiles_plugin_lifecycle() {
        let root = tempdir().expect("tempdir");
        let user_plugins = root.path().join("user-plugins");
        let created = scaffold_plugin(
            &user_plugins,
            "my-status-card",
            "My Status Card",
            ScaffoldTemplate::BarPanel,
        )
        .expect("scaffold plugin");
        assert!(created.join("plugin.toml").is_file());
        assert!(created.join("ui/Panel.qml").is_file());

        let reg = PluginRegistry {
            system_dir: root.path().join("sys-plugins"),
            user_dir: user_plugins,
            workspace_dir: None,
            state_file: root.path().join("cfg/plugins.toml"),
            plugin_config_dir: root.path().join("cfg/plugins"),
            compiled_registry_path: root.path().join("cfg/plugins-registry.json"),
            compiled_keybinds_lua: root.path().join("hypr/plugins-keybinds.lua"),
            compiled_mcp_tools_path: root.path().join("cfg/plugins-mcp-tools.json"),
        };

        let listed = reg.list().expect("list plugins");
        assert_eq!(listed.len(), 1);
        assert!(listed[0].enabled);

        let report = reg.compile().expect("compile");
        assert_eq!(report.enabled_plugins, 1);
        assert_eq!(report.compiled_mounts, 1);
        assert!(report.registry_path.is_file());

        let disabled = reg.set_enabled("my-status-card", false).expect("disable");
        assert_eq!(disabled.enabled_plugins, 0);
        assert_eq!(disabled.compiled_mounts, 0);

        let raw_json = fs::read_to_string(&report.registry_path).expect("read compiled json");
        let parsed: CompiledPluginRegistry = serde_json::from_str(&raw_json).expect("parse json");
        assert_eq!(parsed.enabled_ids.len(), 0);
    }

    #[test]
    fn rejects_path_traversal_in_mount_entry() {
        let manifest: PluginManifest = toml::from_str(
            r#"
schema_version = 1
[plugin]
id = "bad-plugin"
name = "Bad"
version = "1.0.0"
author = "test"
category = "panel"
[[mounts]]
slot = "panel.popover"
entry = "../escape.qml"
"#,
        )
        .expect("parse toml");
        let err = manifest.validate(None).unwrap_err();
        assert!(err.to_string().contains("safe relative path"));
    }
}
