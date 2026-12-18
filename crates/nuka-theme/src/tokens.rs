use std::path::Path;

use csscolorparser::Color;
use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum ThemeMode {
    Dark,
    Light,
}

impl ThemeMode {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Dark => "dark",
            Self::Light => "light",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ThemeMeta {
    pub name: String,
    pub font_sans: String,
    pub font_mono: String,
    pub font_size_base: u16,
    pub radius_sm: u16,
    pub radius_md: u16,
    pub radius_lg: u16,
    pub blur_radius: u16,
    pub panel_opacity: f32,
    pub anim_duration_ms: u16,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ModePalette {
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
    pub surface_grad: String,
    pub gold_grad: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ThemeModes {
    pub dark: ModePalette,
    pub light: ModePalette,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ThemeTokens {
    pub schema_version: u16,
    pub active_mode: ThemeMode,
    pub meta: ThemeMeta,
    pub modes: ThemeModes,
}

impl ThemeTokens {
    /// Load base tokens TOML and recursively merge an optional user override TOML layer.
    pub fn load_with_overrides(
        base_path: impl AsRef<Path>,
        override_path: Option<&Path>,
    ) -> NukaResult<Self> {
        let base_raw = std::fs::read_to_string(base_path.as_ref())?;
        let mut merged: toml::Value = toml::from_str(&base_raw)?;

        if let Some(ovr_path) = override_path
            && ovr_path.exists()
        {
            let ovr_raw = std::fs::read_to_string(ovr_path)?;
            let ovr_val: toml::Value = toml::from_str(&ovr_raw)?;
            merge_toml_value(&mut merged, ovr_val);
        }

        let tokens: Self = merged
            .try_into()
            .map_err(|e: toml::de::Error| NukaError::ValidationFailed(e.to_string()))?;
        tokens.validate_structure()?;
        Ok(tokens)
    }

    pub fn validate_structure(&self) -> NukaResult<()> {
        if self.schema_version != 1 {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported theme tokens schema_version: {}",
                self.schema_version
            )));
        }
        if !(0.2..=1.0).contains(&self.meta.panel_opacity) {
            return Err(NukaError::ValidationFailed(format!(
                "meta.panel_opacity {} must be within [0.2, 1.0]",
                self.meta.panel_opacity
            )));
        }
        self.modes.dark.validate_colors("modes.dark")?;
        self.modes.light.validate_colors("modes.light")?;
        Ok(())
    }

    #[must_use]
    pub const fn palette(&self, mode: ThemeMode) -> &ModePalette {
        match mode {
            ThemeMode::Dark => &self.modes.dark,
            ThemeMode::Light => &self.modes.light,
        }
    }

    #[must_use]
    pub const fn active_palette(&self) -> &ModePalette {
        self.palette(self.active_mode)
    }
}

impl ModePalette {
    pub fn validate_colors(&self, scope: &str) -> NukaResult<()> {
        let fields = [
            ("bg_start", &self.bg_start),
            ("bg_mid", &self.bg_mid),
            ("bg_end", &self.bg_end),
            ("surface_0", &self.surface_0),
            ("surface_1", &self.surface_1),
            ("surface_2", &self.surface_2),
            ("edge_highlight", &self.edge_highlight),
            ("gold_primary", &self.gold_primary),
            ("gold_low", &self.gold_low),
            ("gold_mid", &self.gold_mid),
            ("gold_high", &self.gold_high),
            ("text_primary", &self.text_primary),
            ("text_secondary", &self.text_secondary),
            ("text_muted", &self.text_muted),
            ("status_ok", &self.status_ok),
            ("status_warn", &self.status_warn),
            ("status_danger", &self.status_danger),
        ];
        for (name, hex) in fields {
            parse_hex_color(hex).map_err(|e| {
                NukaError::ValidationFailed(format!("{scope}.{name} ('{hex}'): {e}"))
            })?;
        }
        Ok(())
    }
}

/// Recursively merge TOML tables so user overrides only need to specify changed keys.
pub fn merge_toml_value(base: &mut toml::Value, overlay: toml::Value) {
    match (base, overlay) {
        (toml::Value::Table(base_map), toml::Value::Table(ovr_map)) => {
            for (k, v) in ovr_map {
                match base_map.get_mut(&k) {
                    Some(existing) => merge_toml_value(existing, v),
                    None => {
                        base_map.insert(k, v);
                    }
                }
            }
        }
        (slot, replacement) => *slot = replacement,
    }
}

pub fn parse_hex_color(raw: &str) -> NukaResult<Color> {
    raw.parse::<Color>()
        .map_err(|e| NukaError::ValidationFailed(format!("invalid CSS color '{raw}': {e}")))
}

/// Convert CSS color to Hyprland `rgba(rrggbbaa)` syntax with explicit alpha byte.
pub fn to_hypr_rgba(raw: &str, alpha: u8) -> NukaResult<String> {
    let [r, g, b, _] = parse_hex_color(raw)?.to_rgba8();
    Ok(format!("rgba({r:02x}{g:02x}{b:02x}{alpha:02x})"))
}

/// Convert CSS color to bare 6-char lowercase hex (`rrggbb`) used by Limine `term_palette`.
pub fn to_bare_hex(raw: &str) -> NukaResult<String> {
    let [r, g, b, _] = parse_hex_color(raw)?.to_rgba8();
    Ok(format!("{r:02x}{g:02x}{b:02x}"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use tempfile::tempdir;

    #[test]
    fn merges_partial_override_without_clobbering_sibling_keys() {
        let dir = tempdir().unwrap();
        let base = dir.path().join("tokens.toml");
        let ovr = dir.path().join("overrides.toml");

        let repo_tokens = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("theme")
            .join("tokens.toml");
        fs::copy(&repo_tokens, &base).unwrap();
        fs::write(
            &ovr,
            r##"
active_mode = "light"
[meta]
panel_opacity = 0.92
[modes.light]
gold_primary = "#8F6A10"
"##,
        )
        .unwrap();

        let merged = ThemeTokens::load_with_overrides(&base, Some(&ovr)).unwrap();
        assert_eq!(merged.active_mode, ThemeMode::Light);
        assert!((merged.meta.panel_opacity - 0.92).abs() < f32::EPSILON);
        assert_eq!(merged.meta.radius_md, 10);
        assert_eq!(merged.modes.light.gold_primary, "#8F6A10");
        assert_eq!(merged.modes.light.bg_start, "#F5F5F7");
    }
}
