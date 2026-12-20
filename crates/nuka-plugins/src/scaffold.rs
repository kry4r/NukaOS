use std::fs;
use std::path::{Path, PathBuf};

use clap::ValueEnum;
use nuka_core::{NukaError, NukaResult};

use crate::manifest::PluginManifest;

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum)]
pub enum ScaffoldTemplate {
    BarPanel,
    Island,
    Monitor,
    Tool,
}

/// Generate a complete, immediately valid NukaOS plugin directory following `AGENTS.md` UI rules.
pub fn scaffold_plugin(
    parent_dir: &Path,
    plugin_id: &str,
    display_name: &str,
    template: ScaffoldTemplate,
) -> NukaResult<PathBuf> {
    let target_dir = parent_dir.join(plugin_id);
    if target_dir.exists() {
        return Err(NukaError::ValidationFailed(format!(
            "target plugin directory '{}' already exists",
            target_dir.display()
        )));
    }
    fs::create_dir_all(target_dir.join("ui"))?;

    let (slot, category, qml_name) = match template {
        ScaffoldTemplate::BarPanel => ("panel.popover", "panel", "Panel.qml"),
        ScaffoldTemplate::Island => ("bar.island", "island", "Island.qml"),
        ScaffoldTemplate::Monitor => ("bar.right", "monitor", "Monitor.qml"),
        ScaffoldTemplate::Tool => ("rofi.action", "tool", "Tool.qml"),
    };

    let manifest_toml = format!(
        r#"schema_version = 1

[plugin]
id = "{plugin_id}"
name = "{display_name}"
version = "0.1.0"
author = "NukaOS User"
license = "MIT"
category = "{category}"
official = false
enabled_by_default = true
tags = ["custom"]

[capabilities]
notifications = true

[[mounts]]
slot = "{slot}"
entry = "ui/{qml_name}"
order = 60
toggle_id = "{plugin_id}"
width = 340
height = 240
label = "{display_name}"

[[config_schema]]
key = "refresh_ms"
kind = "int"
label = "Refresh (ms)"
label_zh = "刷新间隔 (ms)"
default = 2000
min = 500
max = 60000
"#
    );

    let qml_stub = format!(
        r##"import QtQuick
import QtQuick.Layouts

// NukaOS Plugin Component — {display_name}
// Follows AGENTS.md: 2560x1440 compact frosted-matte density, zero redundant gray subtitles.
Item {{
    id: root
    property bool isDark: true
    property string fontFamily: "Inter"
    property string monoFont: "JetBrains Mono"
    property color goldPrimary: isDark ? "#D4AF37" : "#9C7614"
    property color textPrimary: isDark ? "#F2F2F4" : "#121216"
    property color textMuted: isDark ? "#8A8A98" : "#575763"

    implicitWidth: 340
    implicitHeight: 160

    Rectangle {{
        anchors.fill: parent
        radius: 10
        color: root.isDark ? Qt.rgba(0.063, 0.063, 0.086, 0.88) : Qt.rgba(0.973, 0.969, 0.957, 0.90)
        border.width: 1
        border.color: root.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.08, 0.08, 0.12, 0.10)

        ColumnLayout {{
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {{
                Layout.fillWidth: true
                Text {{
                    text: "{display_name}"
                    color: root.textPrimary
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }}
                Item {{ Layout.fillWidth: true }}
                Rectangle {{
                    width: 6
                    height: 6
                    radius: 3
                    color: "#46AE6B"
                }}
            }}

            Item {{ Layout.fillHeight: true }}
        }}
    }}
}}
"##
    );

    fs::write(target_dir.join("plugin.toml"), manifest_toml)?;
    fs::write(target_dir.join("ui").join(qml_name), qml_stub)?;

    // Self-validate immediately so scaffolded output is guaranteed spec-compliant
    let _ = PluginManifest::load_from_dir(&target_dir)?;
    Ok(target_dir)
}
