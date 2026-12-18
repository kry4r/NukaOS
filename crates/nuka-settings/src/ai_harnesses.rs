use std::path::PathBuf;

use nuka_ai_hub::{
    AuthState, HarnessKind, HarnessProfile, ModelPrice, PricingCatalog, ProfileStore,
    collect_usage, scan_harnesses, switch_profile,
};
use nuka_core::{NukaError, NukaResult};
use nuka_ui::{format_cny, format_tokens, format_usd};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::proxy_page::ProxySettingsService;

/// Combined per-harness row rendered inside `nuka-settings -> AI Harnesses`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct AiHarnessRow {
    pub kind: HarnessKind,
    pub id: String,
    pub label: String,
    pub installed: bool,
    pub auth: AuthState,
    pub active_model: Option<String>,
    pub active_base_url: Option<String>,
    pub active_profile_id: Option<String>,
    pub available_profiles: Vec<HarnessProfile>,
    pub proxy_group: String,
    pub pinned_proxy_node: Option<String>,
    pub total_tokens: u64,
    pub tokens_display: String,
    pub cost_usd: f64,
    pub cost_cny: f64,
    pub cost_display: String,
}

/// Complete view model for `nuka-settings -> AI Harnesses`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct AiHarnessesPageState {
    pub window_days: u32,
    pub installed_count: usize,
    pub total_harnesses: usize,
    pub total_tokens: u64,
    pub total_tokens_display: String,
    pub total_cost_usd: f64,
    pub total_cost_cny: f64,
    pub total_cost_display: String,
    pub harnesses: Vec<AiHarnessRow>,
    pub pricing_models: Vec<ModelPrice>,
}

/// Native Settings controller orchestrating AI Harness probe, token/cost telemetry,
/// profile editing/switching, and direct `nuka-proxy` harness node binding.
#[derive(Debug, Clone)]
pub struct AiHarnessesService {
    home_dir: PathBuf,
    proxy: ProxySettingsService,
}

impl AiHarnessesService {
    #[must_use]
    pub fn new(home_dir: impl Into<PathBuf>, proxy: ProxySettingsService) -> Self {
        Self {
            home_dir: home_dir.into(),
            proxy,
        }
    }

    #[must_use]
    pub fn profiles_path(&self) -> PathBuf {
        self.home_dir.join(".config/nuka/ai-profiles.toml")
    }

    #[must_use]
    pub fn pricing_path(&self) -> PathBuf {
        self.home_dir.join(".config/nuka/model-pricing.toml")
    }

    /// One-click scan + local usage aggregation + proxy group linkage.
    pub fn scan_and_summarize(&self, window_days: u32) -> NukaResult<AiHarnessesPageState> {
        let probed = scan_harnesses(&self.home_dir);
        let catalog = PricingCatalog::load_with_override(Some(&self.pricing_path()));
        let usage = collect_usage(&self.home_dir, &catalog, window_days);
        let store = ProfileStore::load(&self.profiles_path())?;
        let policy = self.proxy.load_policy().unwrap_or_default();

        let mut rows = Vec::with_capacity(probed.len());
        let mut installed_count = 0usize;

        for report in probed {
            if report.installed {
                installed_count += 1;
            }
            let u = usage.harnesses.iter().find(|h| h.kind == report.kind);
            let total_tokens = u.map_or(0, |x| x.tokens.total_tokens());
            let cost_usd = u.map_or(0.0, |x| x.cost_usd);
            let cost_cny = u.map_or(0.0, |x| x.cost_cny);

            let available_profiles: Vec<HarnessProfile> = store
                .profiles
                .iter()
                .filter(|p| p.harness == report.kind)
                .cloned()
                .collect();
            let active_profile_id = store.active_profiles.get(&report.id).cloned();
            let pinned_proxy_node = policy
                .harness_routes
                .iter()
                .find(|r| r.id == report.id || r.group_name == report.proxy_group)
                .and_then(|r| r.preferred_node.clone());

            rows.push(AiHarnessRow {
                kind: report.kind,
                id: report.id,
                label: report.label,
                installed: report.installed,
                auth: report.auth,
                active_model: report.active_model,
                active_base_url: report.active_base_url,
                active_profile_id,
                available_profiles,
                proxy_group: report.proxy_group,
                pinned_proxy_node,
                total_tokens,
                tokens_display: format_tokens(total_tokens),
                cost_usd,
                cost_cny,
                cost_display: format!("{} · {}", format_usd(cost_usd), format_cny(cost_cny)),
            });
        }

        let total_tokens = usage.total_tokens.total_tokens();
        Ok(AiHarnessesPageState {
            window_days: usage.window_days,
            installed_count,
            total_harnesses: rows.len(),
            total_tokens,
            total_tokens_display: format_tokens(total_tokens),
            total_cost_usd: usage.total_cost_usd,
            total_cost_cny: usage.total_cost_cny,
            total_cost_display: format!(
                "{} · {}",
                format_usd(usage.total_cost_usd),
                format_cny(usage.total_cost_cny)
            ),
            harnesses: rows,
            pricing_models: catalog.models,
        })
    }

    /// Save or update a profile from the embedded Settings Profile Editor.
    pub fn save_profile(&self, profile: HarnessProfile) -> NukaResult<()> {
        let mut store = ProfileStore::load(&self.profiles_path())?;
        store.upsert(profile);
        store.save(&self.profiles_path())
    }

    pub fn delete_profile(&self, harness: HarnessKind, profile_id: &str) -> NukaResult<()> {
        let mut store = ProfileStore::load(&self.profiles_path())?;
        let before = store.profiles.len();
        store
            .profiles
            .retain(|p| !(p.harness == harness && p.id == profile_id));
        if store.profiles.len() == before {
            return Err(NukaError::NotFound(format!("profile '{profile_id}'")));
        }
        store.save(&self.profiles_path())
    }

    /// Switch active profile for a harness AND automatically sync its bound `nuka-proxy` node.
    pub fn activate_profile(
        &self,
        harness: HarnessKind,
        profile_id: &str,
        sync_proxy_live: bool,
    ) -> NukaResult<String> {
        let mut store = ProfileStore::load(&self.profiles_path())?;
        let profile = store
            .find(harness, profile_id)
            .cloned()
            .ok_or_else(|| NukaError::NotFound(format!("profile '{profile_id}'")))?;
        let written_path = switch_profile(&self.home_dir, &profile)?;
        store
            .active_profiles
            .insert(harness.id().to_owned(), profile.id.clone());
        store.save(&self.profiles_path())?;

        if let Some(node) = &profile.proxy_node {
            let _ = self
                .proxy
                .pin_harness_node(harness.id(), node, sync_proxy_live);
        }
        Ok(written_path)
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;
    use std::fs;

    use tempfile::tempdir;

    use super::*;

    #[test]
    fn activates_profile_and_syncs_bound_proxy_node_in_one_action() {
        let dir = tempdir().expect("tempdir");
        fs::write(
            dir.path().join(".claude.json"),
            r#"{"oauthAccount":{"emailAddress":"dev@nukaos.dev"}}"#,
        )
        .expect("oauth");

        let proxy = ProxySettingsService::new(
            dir.path().join("policy.toml"),
            dir.path().join("mihomo.sock"),
        );
        let svc = AiHarnessesService::new(dir.path(), proxy.clone());

        svc.save_profile(HarnessProfile {
            id: "relay-cn".into(),
            label: "CN DeepSeek Relay".into(),
            harness: HarnessKind::ClaudeCode,
            use_account_login: false,
            base_url: Some("https://api.deepseek.com/anthropic".into()),
            api_key: Some("sk-test-relay-123456".into()),
            model: Some("deepseek-chat".into()),
            proxy_node: Some("DIRECT".into()),
            extra_env: BTreeMap::new(),
        })
        .expect("save profile");

        svc.activate_profile(HarnessKind::ClaudeCode, "relay-cn", false)
            .expect("activate");

        let state = svc.scan_and_summarize(7).expect("summarize");
        let claude = state
            .harnesses
            .iter()
            .find(|h| h.kind == HarnessKind::ClaudeCode)
            .expect("claude");
        assert_eq!(claude.active_profile_id.as_deref(), Some("relay-cn"));
        assert_eq!(claude.pinned_proxy_node.as_deref(), Some("DIRECT"));
    }
}
