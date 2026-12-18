//! Single-source Design Token compiler for NukaOS.
//!
//! Compiles `theme/tokens.toml` (merged with optional user overrides) into all
//! 10 desktop/system targets with WCAG 2.1 contrast validation, SHA-256 hash
//! deduplication, atomic temp-file replacement, and live reload hooks.

pub mod compiler;
pub mod tokens;
pub mod wcag;

pub use compiler::{
    ApplyOptions, ApplyReport, CompiledArtifact, TargetApplyOutcome, ThemeCompiler,
};
pub use tokens::{ModePalette, ThemeMeta, ThemeMode, ThemeModes, ThemeTokens};
pub use wcag::{ContrastCheck, ContrastReport, contrast_ratio, validate_tokens_contrast};
