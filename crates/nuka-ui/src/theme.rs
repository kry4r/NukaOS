use std::fs;
use std::path::Path;

use nuka_core::{NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Exact color palette loaded from `~/.config/nuka/gpui-theme.json` compiled by `nuka-theme`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct NukaPalette {
    pub bg_start: String,
    pub bg_mid: String,
    pub bg_end: String,
    pub surface_0: String,
    pub surface_1: String,
    pub surface_2: String,
    pub edge_highlight: String,
    pub gold_primary: String,
    pub gold_low: String,
    pub gold_mid: String,
    pub gold_high: String,
    pub text_primary: String,
    pub text_secondary: String,
    pub text_muted: String,
    pub status_ok: String,
    pub status_warn: String,
    pub status_danger: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct NukaThemeMetrics {
    pub font_sans: String,
    pub font_mono: String,
    pub font_size_base: u16,
    pub radius_sm: u16,
    pub radius_md: u16,
    pub radius_lg: u16,
    pub panel_opacity: f32,
}

/// Shared runtime theme consumed by `nuka-settings`, `nuka-files`, `nuka-mail`, and `nuka-oobe`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct NukaTheme {
    pub mode: String,
    pub colors: NukaPalette,
    #[serde(alias = "meta")]
    pub metrics: NukaThemeMetrics,
}

impl Default for NukaTheme {
    fn default() -> Self {
        Self::obsidian_dark()
    }
}

impl NukaTheme {
    #[must_use]
    pub fn obsidian_dark() -> Self {
        Self {
            mode: "dark".into(),
            colors: NukaPalette {
                bg_start: "#08080A".into(),
                bg_mid: "#141418".into(),
                bg_end: "#24242C".into(),
                surface_0: "#0E0E13".into(),
                surface_1: "#15151C".into(),
                surface_2: "#1F1F28".into(),
                edge_highlight: "#2A2A34".into(),
                gold_primary: "#D4AF37".into(),
                gold_low: "#9A7412".into(),
                gold_mid: "#D4AF37".into(),
                gold_high: "#F1D882".into(),
                text_primary: "#F2F2F4".into(),
                text_secondary: "#C4C4D0".into(),
                text_muted: "#8A8A98".into(),
                status_ok: "#46AE6B".into(),
                status_warn: "#D8AE48".into(),
                status_danger: "#D96B6B".into(),
            },
            metrics: NukaThemeMetrics {
                font_sans: "Inter".into(),
                font_mono: "JetBrains Mono".into(),
                font_size_base: 12,
                radius_sm: 6,
                radius_md: 10,
                radius_lg: 12,
                panel_opacity: 0.95,
            },
        }
    }

    #[must_use]
    pub fn alabaster_light() -> Self {
        Self {
            mode: "light".into(),
            colors: NukaPalette {
                bg_start: "#F5F5F7".into(),
                bg_mid: "#E8E8EE".into(),
                bg_end: "#D6D6DF".into(),
                surface_0: "#FAFAFC".into(),
                surface_1: "#FFFFFF".into(),
                surface_2: "#EFEFF4".into(),
                edge_highlight: "#DCDCE4".into(),
                gold_primary: "#B38B1D".into(),
                gold_low: "#8E6C12".into(),
                gold_mid: "#B38B1D".into(),
                gold_high: "#D8B44A".into(),
                text_primary: "#121216".into(),
                text_secondary: "#3A3A46".into(),
                text_muted: "#626270".into(),
                status_ok: "#3B7A4B".into(),
                status_warn: "#A67C1E".into(),
                status_danger: "#B54545".into(),
            },
            metrics: NukaThemeMetrics {
                font_sans: "Inter".into(),
                font_mono: "JetBrains Mono".into(),
                font_size_base: 12,
                radius_sm: 6,
                radius_md: 10,
                radius_lg: 12,
                panel_opacity: 0.96,
            },
        }
    }

    /// Load active compiled GPUI theme JSON from disk, falling back cleanly to `obsidian_dark()`.
    pub fn load_from(path: &Path) -> NukaResult<Self> {
        if !path.exists() {
            return Ok(Self::obsidian_dark());
        }
        let raw = fs::read_to_string(path)?;
        let val: serde_json::Value = serde_json::from_str(&raw)?;
        let mode = val["mode"].as_str().unwrap_or("dark");
        let mut theme = if mode.eq_ignore_ascii_case("light") {
            Self::alabaster_light()
        } else {
            Self::obsidian_dark()
        };

        if let Some(c) = val.get("colors") {
            let pick = |key: &str, fallback: &str| {
                c.get(key)
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or(fallback)
                    .to_owned()
            };
            theme.colors.bg_start = pick("bg_start", &theme.colors.bg_start);
            theme.colors.bg_mid = pick("bg_mid", &theme.colors.bg_mid);
            theme.colors.bg_end = pick("bg_end", &theme.colors.bg_end);
            theme.colors.surface_0 = pick("surface_0", &theme.colors.surface_0);
            theme.colors.surface_1 = pick("surface_1", &theme.colors.surface_1);
            theme.colors.surface_2 = pick("surface_2", &theme.colors.surface_2);
            theme.colors.edge_highlight = pick("edge_highlight", &theme.colors.edge_highlight);
            theme.colors.gold_primary = pick("gold_primary", &theme.colors.gold_primary);
            theme.colors.gold_low = pick("gold_low", &theme.colors.gold_low);
            theme.colors.gold_mid = pick("gold_mid", &theme.colors.gold_mid);
            theme.colors.gold_high = pick("gold_high", &theme.colors.gold_high);
            theme.colors.text_primary = pick("text_primary", &theme.colors.text_primary);
            theme.colors.text_secondary = pick("text_secondary", &theme.colors.text_secondary);
            theme.colors.text_muted = pick("text_muted", &theme.colors.text_muted);
            theme.colors.status_ok = pick("status_ok", &theme.colors.status_ok);
            theme.colors.status_warn = pick("status_warn", &theme.colors.status_warn);
            theme.colors.status_danger = pick("status_danger", &theme.colors.status_danger);
        }
        if let Some(m) = val.get("metrics").or_else(|| val.get("meta")) {
            if let Some(v) = m.get("font_sans").and_then(serde_json::Value::as_str) {
                v.clone_into(&mut theme.metrics.font_sans);
            }
            if let Some(v) = m.get("font_mono").and_then(serde_json::Value::as_str) {
                v.clone_into(&mut theme.metrics.font_mono);
            }
            if let Some(v) = m
                .get("font_size_base")
                .and_then(serde_json::Value::as_u64)
                .and_then(|n| u16::try_from(n).ok())
            {
                theme.metrics.font_size_base = v;
            }
            if let Some(v) = m
                .get("radius_sm")
                .and_then(serde_json::Value::as_u64)
                .and_then(|n| u16::try_from(n).ok())
            {
                theme.metrics.radius_sm = v;
            }
            if let Some(v) = m
                .get("radius_md")
                .and_then(serde_json::Value::as_u64)
                .and_then(|n| u16::try_from(n).ok())
            {
                theme.metrics.radius_md = v;
            }
            if let Some(v) = m
                .get("radius_lg")
                .and_then(serde_json::Value::as_u64)
                .and_then(|n| u16::try_from(n).ok())
            {
                theme.metrics.radius_lg = v;
            }
            if let Some(v) = m.get("panel_opacity").and_then(serde_json::Value::as_f64) {
                #[allow(clippy::cast_possible_truncation)]
                {
                    theme.metrics.panel_opacity = v as f32;
                }
            }
        }
        Ok(theme)
    }

    #[must_use]
    pub fn load_default_user() -> Self {
        let path = NukaPaths::standard()
            .user_config_dir
            .join("gpui-theme.json");
        Self::load_from(&path).unwrap_or_else(|_| Self::obsidian_dark())
    }

    #[must_use]
    pub fn is_dark(&self) -> bool {
        !self.mode.eq_ignore_ascii_case("light")
    }
}
