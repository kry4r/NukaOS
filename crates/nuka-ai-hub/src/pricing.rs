use std::fs;
use std::path::Path;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Per-million-token pricing in USD (aligned with `cc-switch` model pricing schema).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ModelPrice {
    pub model_prefix: String,
    pub display_name: String,
    pub input_per_m: f64,
    pub output_per_m: f64,
    pub cache_read_per_m: f64,
    pub cache_write_per_m: f64,
}

impl ModelPrice {
    #[must_use]
    #[allow(clippy::cast_precision_loss)]
    pub fn compute_usd(
        &self,
        input_tokens: u64,
        output_tokens: u64,
        cache_read_tokens: u64,
        cache_write_tokens: u64,
    ) -> f64 {
        let m = 1_000_000.0;
        (input_tokens as f64 / m) * self.input_per_m
            + (output_tokens as f64 / m) * self.output_per_m
            + (cache_read_tokens as f64 / m) * self.cache_read_per_m
            + (cache_write_tokens as f64 / m) * self.cache_write_per_m
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct PricingCatalog {
    pub usd_to_cny: f64,
    pub models: Vec<ModelPrice>,
}

impl Default for PricingCatalog {
    #[allow(clippy::too_many_lines)]
    fn default() -> Self {
        Self {
            usd_to_cny: 7.25,
            models: vec![
                ModelPrice {
                    model_prefix: "claude-opus-4".into(),
                    display_name: "Claude Opus 4".into(),
                    input_per_m: 15.0,
                    output_per_m: 75.0,
                    cache_read_per_m: 1.5,
                    cache_write_per_m: 18.75,
                },
                ModelPrice {
                    model_prefix: "claude-sonnet-4".into(),
                    display_name: "Claude Sonnet 4".into(),
                    input_per_m: 3.0,
                    output_per_m: 15.0,
                    cache_read_per_m: 0.3,
                    cache_write_per_m: 3.75,
                },
                ModelPrice {
                    model_prefix: "claude-haiku-4".into(),
                    display_name: "Claude Haiku 4".into(),
                    input_per_m: 0.8,
                    output_per_m: 4.0,
                    cache_read_per_m: 0.08,
                    cache_write_per_m: 1.0,
                },
                ModelPrice {
                    model_prefix: "gpt-5".into(),
                    display_name: "GPT-5 / Codex".into(),
                    input_per_m: 1.25,
                    output_per_m: 10.0,
                    cache_read_per_m: 0.125,
                    cache_write_per_m: 1.25,
                },
                ModelPrice {
                    model_prefix: "o3".into(),
                    display_name: "OpenAI o3".into(),
                    input_per_m: 2.0,
                    output_per_m: 8.0,
                    cache_read_per_m: 0.5,
                    cache_write_per_m: 2.0,
                },
                ModelPrice {
                    model_prefix: "o4-mini".into(),
                    display_name: "OpenAI o4-mini".into(),
                    input_per_m: 1.1,
                    output_per_m: 4.4,
                    cache_read_per_m: 0.275,
                    cache_write_per_m: 1.1,
                },
                ModelPrice {
                    model_prefix: "gemini-2.5-pro".into(),
                    display_name: "Gemini 2.5 Pro".into(),
                    input_per_m: 1.25,
                    output_per_m: 10.0,
                    cache_read_per_m: 0.31,
                    cache_write_per_m: 1.25,
                },
                ModelPrice {
                    model_prefix: "gemini-2.5-flash".into(),
                    display_name: "Gemini 2.5 Flash".into(),
                    input_per_m: 0.30,
                    output_per_m: 2.50,
                    cache_read_per_m: 0.075,
                    cache_write_per_m: 0.30,
                },
                ModelPrice {
                    model_prefix: "deepseek-reasoner".into(),
                    display_name: "DeepSeek R1".into(),
                    input_per_m: 0.55,
                    output_per_m: 2.19,
                    cache_read_per_m: 0.14,
                    cache_write_per_m: 0.55,
                },
                ModelPrice {
                    model_prefix: "deepseek".into(),
                    display_name: "DeepSeek V3".into(),
                    input_per_m: 0.27,
                    output_per_m: 1.10,
                    cache_read_per_m: 0.07,
                    cache_write_per_m: 0.27,
                },
                ModelPrice {
                    model_prefix: "glm-4".into(),
                    display_name: "GLM-4".into(),
                    input_per_m: 0.50,
                    output_per_m: 2.00,
                    cache_read_per_m: 0.10,
                    cache_write_per_m: 0.50,
                },
                ModelPrice {
                    model_prefix: "kimi".into(),
                    display_name: "Kimi K2".into(),
                    input_per_m: 0.60,
                    output_per_m: 2.50,
                    cache_read_per_m: 0.15,
                    cache_write_per_m: 0.60,
                },
            ],
        }
    }
}

#[derive(Debug, Deserialize)]
struct PricingOverride {
    usd_to_cny: Option<f64>,
    #[serde(default)]
    models: Vec<ModelPrice>,
}

impl PricingCatalog {
    /// Load default pricing table and merge optional user override `~/.config/nuka/model-pricing.toml`.
    #[must_use]
    pub fn load_with_override(override_path: Option<&Path>) -> Self {
        let mut base = Self::default();
        if let Some(path) = override_path
            && path.exists()
            && let Ok(raw) = fs::read_to_string(path)
            && let Ok(custom) = toml::from_str::<PricingOverride>(&raw)
        {
            if let Some(rate) = custom.usd_to_cny
                && rate.is_finite()
                && rate > 0.0
            {
                base.usd_to_cny = rate;
            }
            for entry in custom.models {
                base.models
                    .retain(|m| !m.model_prefix.eq_ignore_ascii_case(&entry.model_prefix));
                base.models.push(entry);
            }
        }
        base
    }

    /// Match a model ID using longest-prefix matching (case-insensitive, strips vendor prefixes like `anthropic/`).
    #[must_use]
    pub fn lookup(&self, model_id: &str) -> Option<&ModelPrice> {
        let normalized = model_id
            .trim()
            .to_ascii_lowercase()
            .rsplit('/')
            .next()
            .unwrap_or("")
            .to_owned();
        self.models
            .iter()
            .filter(|p| normalized.starts_with(&p.model_prefix.to_ascii_lowercase()))
            .max_by_key(|p| p.model_prefix.len())
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn loads_partial_override_without_requiring_usd_to_cny() {
        let dir = tempdir().expect("tempdir");
        let path = dir.path().join("model-pricing.toml");
        fs::write(
            &path,
            r#"
[[models]]
model_prefix = "CLAUDE-OPUS-4"
display_name = "Claude Opus 4 Custom"
input_per_m = 12.0
output_per_m = 60.0
cache_read_per_m = 1.2
cache_write_per_m = 15.0
"#,
        )
        .expect("write override");
        let cat = PricingCatalog::load_with_override(Some(&path));
        assert!((cat.usd_to_cny - 7.25).abs() < f64::EPSILON);
        let entry = cat.lookup("claude-opus-4-6").expect("lookup");
        assert_eq!(entry.display_name, "Claude Opus 4 Custom");
        assert_eq!(
            cat.models
                .iter()
                .filter(|m| m.model_prefix.eq_ignore_ascii_case("claude-opus-4"))
                .count(),
            1
        );
    }
}
