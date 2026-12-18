use nuka_core::NukaResult;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::tokens::{ModePalette, ThemeMode, ThemeTokens, parse_hex_color};

/// Minimum WCAG 2.1 AA contrast for normal body text.
pub const WCAG_AA_TEXT: f64 = 4.5;

/// Minimum WCAG 2.1 AA contrast for large text, UI borders, and active indicators.
pub const WCAG_AA_UI: f64 = 3.0;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ContrastCheck {
    pub mode: ThemeMode,
    pub label: String,
    pub foreground: String,
    pub background: String,
    pub ratio: f64,
    pub minimum: f64,
    pub passed: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ContrastReport {
    pub checks: Vec<ContrastCheck>,
}

impl ContrastReport {
    #[must_use]
    pub fn all_passed(&self) -> bool {
        self.checks.iter().all(|c| c.passed)
    }

    #[must_use]
    pub fn failures(&self) -> Vec<&ContrastCheck> {
        self.checks.iter().filter(|c| !c.passed).collect()
    }
}

fn srgb_channel_to_linear(channel: f64) -> f64 {
    if channel <= 0.04045 {
        channel / 12.92
    } else {
        ((channel + 0.055) / 1.055).powf(2.4)
    }
}

fn relative_luminance(hex: &str) -> NukaResult<f64> {
    let c = parse_hex_color(hex)?;
    let r = srgb_channel_to_linear(f64::from(c.r));
    let g = srgb_channel_to_linear(f64::from(c.g));
    let b = srgb_channel_to_linear(f64::from(c.b));
    Ok(0.2126 * r + 0.7152 * g + 0.0722 * b)
}

/// Calculate WCAG 2.1 contrast ratio in `[1.0, 21.0]`.
pub fn contrast_ratio(fg: &str, bg: &str) -> NukaResult<f64> {
    let l1 = relative_luminance(fg)?;
    let l2 = relative_luminance(bg)?;
    let (hi, lo) = if l1 >= l2 { (l1, l2) } else { (l2, l1) };
    Ok((hi + 0.05) / (lo + 0.05))
}

fn check_mode(mode: ThemeMode, p: &ModePalette) -> NukaResult<Vec<ContrastCheck>> {
    let pairs = [
        (
            "text_primary on bg_start",
            &p.text_primary,
            &p.bg_start,
            WCAG_AA_TEXT,
        ),
        (
            "text_primary on surface_0",
            &p.text_primary,
            &p.surface_0,
            WCAG_AA_TEXT,
        ),
        (
            "text_primary on surface_1",
            &p.text_primary,
            &p.surface_1,
            WCAG_AA_TEXT,
        ),
        (
            "text_secondary on surface_0",
            &p.text_secondary,
            &p.surface_0,
            WCAG_AA_TEXT,
        ),
        (
            "text_muted on surface_0",
            &p.text_muted,
            &p.surface_0,
            WCAG_AA_TEXT,
        ),
        (
            "text_muted on surface_1",
            &p.text_muted,
            &p.surface_1,
            WCAG_AA_UI,
        ),
        (
            "gold_primary on bg_start",
            &p.gold_primary,
            &p.bg_start,
            WCAG_AA_UI,
        ),
        (
            "gold_primary on surface_1",
            &p.gold_primary,
            &p.surface_1,
            WCAG_AA_UI,
        ),
        (
            "status_ok on surface_0",
            &p.status_ok,
            &p.surface_0,
            WCAG_AA_UI,
        ),
        (
            "status_warn on surface_0",
            &p.status_warn,
            &p.surface_0,
            WCAG_AA_UI,
        ),
        (
            "status_danger on surface_0",
            &p.status_danger,
            &p.surface_0,
            WCAG_AA_UI,
        ),
    ];

    let mut out = Vec::with_capacity(pairs.len());
    for (label, fg, bg, min_ratio) in pairs {
        let ratio = contrast_ratio(fg, bg)?;
        out.push(ContrastCheck {
            mode,
            label: label.to_owned(),
            foreground: fg.clone(),
            background: bg.clone(),
            ratio: (ratio * 100.0).round() / 100.0,
            minimum: min_ratio,
            passed: ratio >= min_ratio,
        });
    }
    Ok(out)
}

/// Audit both Dark (Obsidian-White-Gold) and Light (Alabaster-Black-Gold) modes against WCAG 2.1 AA.
pub fn validate_tokens_contrast(tokens: &ThemeTokens) -> NukaResult<ContrastReport> {
    let mut checks = check_mode(ThemeMode::Dark, &tokens.modes.dark)?;
    checks.extend(check_mode(ThemeMode::Light, &tokens.modes.light)?);
    Ok(ContrastReport { checks })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::Path;

    #[test]
    fn canonical_tokens_pass_all_wcag_aa_checks() {
        let tokens_path = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("theme")
            .join("tokens.toml");
        let tokens = ThemeTokens::load_with_overrides(&tokens_path, None).unwrap();
        let report = validate_tokens_contrast(&tokens).unwrap();
        assert!(
            report.all_passed(),
            "WCAG failures: {:#?}",
            report.failures()
        );
    }

    #[test]
    fn detects_low_contrast_override() {
        let ratio = contrast_ratio("#333333", "#222222").unwrap();
        assert!(ratio < WCAG_AA_UI);
    }
}
