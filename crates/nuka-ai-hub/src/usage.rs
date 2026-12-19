use std::collections::BTreeMap;
use std::fs;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::pricing::PricingCatalog;
use crate::probe::HarnessKind;

/// Aggregated token metrics.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TokenCounts {
    pub input_tokens: u64,
    pub output_tokens: u64,
    pub cache_read_tokens: u64,
    pub cache_write_tokens: u64,
    pub requests: u64,
}

impl TokenCounts {
    #[must_use]
    pub const fn total_tokens(&self) -> u64 {
        self.input_tokens
            .saturating_add(self.output_tokens)
            .saturating_add(self.cache_read_tokens)
            .saturating_add(self.cache_write_tokens)
    }

    pub fn add_assign(&mut self, other: &Self) {
        self.input_tokens = self.input_tokens.saturating_add(other.input_tokens);
        self.output_tokens = self.output_tokens.saturating_add(other.output_tokens);
        self.cache_read_tokens = self
            .cache_read_tokens
            .saturating_add(other.cache_read_tokens);
        self.cache_write_tokens = self
            .cache_write_tokens
            .saturating_add(other.cache_write_tokens);
        self.requests = self.requests.saturating_add(other.requests);
    }
}

/// Per-model usage & cost row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ModelUsageRow {
    pub model: String,
    pub tokens: TokenCounts,
    pub cost_usd: f64,
    pub cost_cny: f64,
}

/// Per-harness usage & cost summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct HarnessUsageSummary {
    pub kind: HarnessKind,
    pub id: String,
    pub label: String,
    pub files_scanned: u32,
    pub tokens: TokenCounts,
    pub cost_usd: f64,
    pub cost_cny: f64,
    pub models: Vec<ModelUsageRow>,
}

/// Complete multi-harness local session usage & cost report (zero-proxy local log parser).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct UsageReport {
    pub window_days: u32,
    pub total_tokens: TokenCounts,
    pub total_cost_usd: f64,
    pub total_cost_cny: f64,
    pub harnesses: Vec<HarnessUsageSummary>,
}

/// Scan local session logs for Claude Code, Codex, and Gemini CLI within the last `window_days`.
#[must_use]
pub fn collect_usage(home_dir: &Path, catalog: &PricingCatalog, window_days: u32) -> UsageReport {
    let cutoff = SystemTime::now()
        .checked_sub(Duration::from_secs(u64::from(window_days.max(1)) * 86_400))
        .unwrap_or(SystemTime::UNIX_EPOCH);

    let claude = scan_claude_usage(home_dir, catalog, cutoff);
    let codex = scan_codex_usage(home_dir, catalog, cutoff);
    let gemini = scan_gemini_usage(home_dir, catalog, cutoff);

    let harnesses = vec![claude, codex, gemini];
    let mut total_tokens = TokenCounts::default();
    let mut total_cost_usd = 0.0;
    for h in &harnesses {
        total_tokens.add_assign(&h.tokens);
        total_cost_usd += h.cost_usd;
    }

    UsageReport {
        window_days: window_days.max(1),
        total_tokens,
        total_cost_usd,
        total_cost_cny: total_cost_usd * catalog.usd_to_cny,
        harnesses,
    }
}

fn scan_claude_usage(
    home: &Path,
    catalog: &PricingCatalog,
    cutoff: SystemTime,
) -> HarnessUsageSummary {
    let root = home.join(".claude").join("projects");
    let mut files = Vec::new();
    collect_files_with_ext(&root, "jsonl", cutoff, &mut files);

    let mut per_model: BTreeMap<String, TokenCounts> = BTreeMap::new();
    for path in &files {
        let Ok(file) = fs::File::open(path) else {
            continue;
        };
        for line in BufReader::new(file).lines().map_while(Result::ok) {
            if !line.contains("\"usage\"") {
                continue;
            }
            let Ok(val) = serde_json::from_str::<Value>(&line) else {
                continue;
            };
            let Some(msg) = val.get("message") else {
                continue;
            };
            let Some(usage) = msg.get("usage") else {
                continue;
            };
            let model = msg
                .get("model")
                .and_then(Value::as_str)
                .unwrap_or("claude-sonnet-4")
                .to_owned();
            let entry = per_model.entry(model).or_default();
            entry.input_tokens = entry
                .input_tokens
                .saturating_add(usage["input_tokens"].as_u64().unwrap_or(0));
            entry.output_tokens = entry
                .output_tokens
                .saturating_add(usage["output_tokens"].as_u64().unwrap_or(0));
            entry.cache_read_tokens = entry
                .cache_read_tokens
                .saturating_add(usage["cache_read_input_tokens"].as_u64().unwrap_or(0));
            entry.cache_write_tokens = entry
                .cache_write_tokens
                .saturating_add(usage["cache_creation_input_tokens"].as_u64().unwrap_or(0));
            entry.requests = entry.requests.saturating_add(1);
        }
    }

    finalize_harness_summary(HarnessKind::ClaudeCode, files.len(), per_model, catalog)
}

fn scan_codex_usage(
    home: &Path,
    catalog: &PricingCatalog,
    cutoff: SystemTime,
) -> HarnessUsageSummary {
    let root = home.join(".codex").join("sessions");
    let mut files = Vec::new();
    collect_files_with_ext(&root, "jsonl", cutoff, &mut files);

    let mut per_model: BTreeMap<String, TokenCounts> = BTreeMap::new();
    for path in &files {
        let Ok(file) = fs::File::open(path) else {
            continue;
        };
        let mut current_model = "gpt-5".to_owned();
        for line in BufReader::new(file).lines().map_while(Result::ok) {
            let Ok(val) = serde_json::from_str::<Value>(&line) else {
                continue;
            };
            if let Some(m) = val
                .pointer("/payload/model")
                .or_else(|| val.get("model"))
                .and_then(Value::as_str)
            {
                m.clone_into(&mut current_model);
            }
            let usage_opt = val
                .pointer("/payload/info/last_token_usage")
                .or_else(|| val.pointer("/payload/usage"))
                .or_else(|| val.get("usage"));
            if let Some(usage) = usage_opt {
                let input = usage["input_tokens"].as_u64().unwrap_or(0);
                let cached = usage["cached_input_tokens"].as_u64().unwrap_or(0);
                let output = usage["output_tokens"].as_u64().unwrap_or(0);
                if input.saturating_add(output).saturating_add(cached) > 0 {
                    let entry = per_model.entry(current_model.clone()).or_default();
                    entry.input_tokens = entry
                        .input_tokens
                        .saturating_add(input.saturating_sub(cached));
                    entry.cache_read_tokens = entry.cache_read_tokens.saturating_add(cached);
                    entry.output_tokens = entry.output_tokens.saturating_add(output);
                    entry.requests = entry.requests.saturating_add(1);
                }
            }
        }
    }

    finalize_harness_summary(HarnessKind::Codex, files.len(), per_model, catalog)
}

fn scan_gemini_usage(
    home: &Path,
    catalog: &PricingCatalog,
    cutoff: SystemTime,
) -> HarnessUsageSummary {
    let root = home.join(".gemini").join("tmp");
    let mut files = Vec::new();
    collect_files_with_ext(&root, "json", cutoff, &mut files);

    let mut per_model: BTreeMap<String, TokenCounts> = BTreeMap::new();
    for path in &files {
        let Ok(raw) = fs::read_to_string(path) else {
            continue;
        };
        let Ok(val) = serde_json::from_str::<Value>(&raw) else {
            continue;
        };
        let Some(messages) = val.get("messages").and_then(Value::as_array) else {
            continue;
        };
        for msg in messages {
            let Some(tokens) = msg.get("tokens") else {
                continue;
            };
            let model = msg
                .get("model")
                .and_then(Value::as_str)
                .unwrap_or("gemini-2.5-pro")
                .to_owned();
            let input = tokens["input"].as_u64().unwrap_or(0);
            let output = tokens["output"]
                .as_u64()
                .unwrap_or(0)
                .saturating_add(tokens["thoughts"].as_u64().unwrap_or(0));
            let cached = tokens["cached"].as_u64().unwrap_or(0);
            if input.saturating_add(output).saturating_add(cached) > 0 {
                let entry = per_model.entry(model).or_default();
                entry.input_tokens = entry
                    .input_tokens
                    .saturating_add(input.saturating_sub(cached));
                entry.cache_read_tokens = entry.cache_read_tokens.saturating_add(cached);
                entry.output_tokens = entry.output_tokens.saturating_add(output);
                entry.requests = entry.requests.saturating_add(1);
            }
        }
    }

    finalize_harness_summary(HarnessKind::GeminiCli, files.len(), per_model, catalog)
}

fn finalize_harness_summary(
    kind: HarnessKind,
    files_scanned: usize,
    per_model: BTreeMap<String, TokenCounts>,
    catalog: &PricingCatalog,
) -> HarnessUsageSummary {
    let mut total = TokenCounts::default();
    let mut total_usd = 0.0;
    let mut models = Vec::new();

    for (model, counts) in per_model {
        let cost_usd = catalog.lookup(&model).map_or(0.0, |p| {
            p.compute_usd(
                counts.input_tokens,
                counts.output_tokens,
                counts.cache_read_tokens,
                counts.cache_write_tokens,
            )
        });
        total.add_assign(&counts);
        total_usd += cost_usd;
        models.push(ModelUsageRow {
            model,
            tokens: counts,
            cost_usd,
            cost_cny: cost_usd * catalog.usd_to_cny,
        });
    }

    HarnessUsageSummary {
        kind,
        id: kind.id().into(),
        label: kind.label().into(),
        files_scanned: u32::try_from(files_scanned).unwrap_or(u32::MAX),
        tokens: total,
        cost_usd: total_usd,
        cost_cny: total_usd * catalog.usd_to_cny,
        models,
    }
}

fn collect_files_with_ext(root: &Path, ext: &str, cutoff: SystemTime, out: &mut Vec<PathBuf>) {
    collect_files_with_ext_bounded(root, ext, cutoff, 0, out);
}

fn collect_files_with_ext_bounded(
    root: &Path,
    ext: &str,
    cutoff: SystemTime,
    depth: usize,
    out: &mut Vec<PathBuf>,
) {
    if depth >= 16 {
        return;
    }
    let Ok(entries) = fs::read_dir(root) else {
        return;
    };
    for entry in entries.flatten() {
        let Ok(ft) = entry.file_type() else {
            continue;
        };
        // Never follow symlinks when scanning session logs (prevents symlink cycles).
        if ft.is_symlink() {
            continue;
        }
        let path = entry.path();
        if ft.is_dir() {
            collect_files_with_ext_bounded(&path, ext, cutoff, depth + 1, out);
        } else if ft.is_file()
            && path.extension().and_then(|e| e.to_str()) == Some(ext)
            && let Ok(meta) = entry.metadata()
            && meta.modified().unwrap_or(SystemTime::UNIX_EPOCH) >= cutoff
        {
            out.push(path);
        }
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn computes_claude_and_gemini_session_tokens_and_usd_cost() {
        let dir = tempdir().expect("tempdir");
        let claude_proj = dir.path().join(".claude/projects/nuka");
        fs::create_dir_all(&claude_proj).expect("mkdir");
        fs::write(
            claude_proj.join("sess1.jsonl"),
            concat!(
                r#"{"message":{"model":"claude-sonnet-4-5-20250929","usage":{"input_tokens":100000,"output_tokens":20000,"cache_read_input_tokens":50000,"cache_creation_input_tokens":10000}}}"#,
                "\n"
            ),
        )
        .expect("write claude log");

        let gemini_dir = dir.path().join(".gemini/tmp/proj/chats");
        fs::create_dir_all(&gemini_dir).expect("mkdir gemini");
        fs::write(
            gemini_dir.join("chat1.json"),
            r#"{"messages":[{"model":"gemini-2.5-pro","tokens":{"input":200000,"output":10000,"cached":100000,"thoughts":0}}]}"#,
        )
        .expect("write gemini log");

        let catalog = PricingCatalog::default();
        let report = collect_usage(dir.path(), &catalog, 7);
        assert_eq!(report.total_tokens.requests, 2);
        assert!(report.total_cost_usd > 0.70 && report.total_cost_usd < 1.20);
        assert!(report.total_cost_cny > report.total_cost_usd);
    }
}
