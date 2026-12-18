use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaResult};
use nuka_proxy::{
    ClashImportSummary, HarnessProxyRoute, LocalYamlProfile, MihomoClient, ProxyChain, ProxyMode,
    ProxyNodeSummary, ProxyPolicyConfig, ProxyStatusSnapshot, QuickRule, SubscriptionSpec,
    UdsMihomoClient, compile_policy_with_profiles, import_clash_yaml_file, load_nodes_from_policy,
};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Complete view model for `nuka-settings -> Network & Proxy`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ProxyPageState {
    pub policy_path: PathBuf,
    pub tun_enabled: bool,
    pub mode: ProxyMode,
    pub mixed_port: u16,
    pub uds_path: String,
    pub connected: bool,
    pub active_node: String,
    pub latency_ms: u32,
    pub subscriptions: Vec<SubscriptionSpec>,
    pub local_profiles: Vec<LocalYamlProfile>,
    pub available_nodes: Vec<ProxyNodeSummary>,
    pub chains: Vec<ProxyChain>,
    pub harness_routes: Vec<HarnessProxyRoute>,
    pub custom_rules: Vec<QuickRule>,
    pub tun_excludes: Vec<String>,
}

/// Stateful service powering the full `Network & Proxy` native configuration page.
#[derive(Debug, Clone)]
pub struct ProxySettingsService {
    policy_path: PathBuf,
    uds_path: PathBuf,
}

impl ProxySettingsService {
    #[must_use]
    pub fn new(policy_path: impl Into<PathBuf>, uds_path: impl Into<PathBuf>) -> Self {
        Self {
            policy_path: policy_path.into(),
            uds_path: uds_path.into(),
        }
    }

    pub fn load_policy(&self) -> NukaResult<ProxyPolicyConfig> {
        if self.policy_path.exists() {
            ProxyPolicyConfig::load(&self.policy_path)
        } else {
            Ok(ProxyPolicyConfig::default())
        }
    }

    pub fn snapshot(&self) -> NukaResult<ProxyPageState> {
        let policy = self.load_policy()?;
        let client = UdsMihomoClient::new(&self.uds_path);
        let live = client
            .status()
            .unwrap_or_else(|_| ProxyStatusSnapshot::offline());
        let (_, available_nodes) =
            load_nodes_from_policy(&policy, &self.policy_path).unwrap_or_default();

        Ok(ProxyPageState {
            policy_path: self.policy_path.clone(),
            tun_enabled: policy.tun_enabled,
            mode: policy.mode,
            mixed_port: policy.mixed_port,
            uds_path: policy.uds_path,
            connected: live.connected,
            active_node: live.active_node,
            latency_ms: live.latency_ms,
            subscriptions: policy.subscriptions,
            local_profiles: policy.local_profiles,
            available_nodes,
            chains: policy.chains,
            harness_routes: policy.harness_routes,
            custom_rules: policy.quick_rules,
            tun_excludes: nuka_proxy::compiler::MANDATORY_TUN_EXCLUDES
                .iter()
                .map(|s| (*s).to_owned())
                .collect(),
        })
    }

    pub fn set_tun_enabled(&self, enabled: bool) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.tun_enabled = enabled;
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn set_mode(&self, mode: ProxyMode, apply_live: bool) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.mode = mode;
        policy.save(&self.policy_path)?;
        if apply_live {
            let client = UdsMihomoClient::new(&self.uds_path);
            let _ = client.set_mode(mode);
        }
        Ok(policy)
    }

    pub fn upsert_subscription(&self, spec: SubscriptionSpec) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.subscriptions.retain(|s| s.name != spec.name);
        policy.subscriptions.push(spec);
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn upsert_custom_rule(&self, rule: QuickRule) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.quick_rules.retain(|r| r.id != rule.id);
        policy.quick_rules.push(rule);
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn toggle_custom_rule(&self, id: &str, enabled: bool) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        let rule = policy
            .quick_rules
            .iter_mut()
            .find(|r| r.id == id)
            .ok_or_else(|| NukaError::NotFound(format!("custom rule '{id}'")))?;
        rule.enabled = enabled;
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn remove_custom_rule(&self, id: &str) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        let before = policy.quick_rules.len();
        policy.quick_rules.retain(|r| r.id != id);
        if policy.quick_rules.len() == before {
            return Err(NukaError::NotFound(format!("custom rule '{id}'")));
        }
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn upsert_chain(&self, chain: ProxyChain) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.chains.retain(|c| c.id != chain.id);
        policy.chains.push(chain);
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn remove_chain(&self, id: &str) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        let before = policy.chains.len();
        policy.chains.retain(|c| c.id != id);
        if policy.chains.len() == before {
            return Err(NukaError::NotFound(format!("chained proxy '{id}'")));
        }
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn upsert_harness_route(&self, route: HarnessProxyRoute) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.harness_routes.retain(|h| h.id != route.id);
        policy.harness_routes.push(route);
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn pin_harness_node(
        &self,
        harness_id: &str,
        node: &str,
        apply_live: bool,
    ) -> NukaResult<String> {
        let mut policy = self.load_policy()?;
        let route = policy
            .harness_routes
            .iter_mut()
            .find(|h| h.id == harness_id || h.group_name == harness_id)
            .ok_or_else(|| NukaError::NotFound(format!("harness route '{harness_id}'")))?;
        let group = route.group_name.clone();
        route.preferred_node = Some(node.to_owned());
        policy.save(&self.policy_path)?;
        if apply_live {
            let client = UdsMihomoClient::new(&self.uds_path);
            let _ = client.select_proxy(&group, node);
        }
        Ok(group)
    }

    pub fn import_clash_yaml(
        &self,
        source_yaml: &Path,
        alias: Option<&str>,
        import_rules: bool,
    ) -> NukaResult<ClashImportSummary> {
        import_clash_yaml_file(&self.policy_path, source_yaml, alias, import_rules)
    }

    pub fn compile_preview(&self) -> NukaResult<String> {
        let policy = self.load_policy()?;
        compile_policy_with_profiles(&policy, &self.policy_path, &[])
    }

    #[must_use]
    pub fn policy_path(&self) -> &Path {
        &self.policy_path
    }
}

#[cfg(test)]
mod tests {
    use nuka_proxy::MatchType;
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn manages_custom_rules_and_harness_node_pinning_end_to_end() {
        let dir = tempdir().expect("tempdir");
        let svc = ProxySettingsService::new(
            dir.path().join("policy.toml"),
            dir.path().join("mihomo.sock"),
        );

        svc.upsert_custom_rule(QuickRule {
            id: "r1".into(),
            enabled: true,
            match_type: MatchType::ProcessName,
            pattern: "cursor".into(),
            target_policy: "AI-Claude".into(),
            comment: None,
        })
        .expect("add rule");

        let group = svc
            .pin_harness_node("claude", "US-Clean-01", false)
            .expect("pin node");
        assert_eq!(group, "AI-Claude");

        let snap = svc.snapshot().expect("snapshot");
        assert_eq!(snap.custom_rules.len(), 1);
        let claude = snap
            .harness_routes
            .iter()
            .find(|h| h.id == "claude")
            .expect("claude route");
        assert_eq!(claude.preferred_node.as_deref(), Some("US-Clean-01"));

        let yaml = svc.compile_preview().expect("compile preview");
        assert!(yaml.contains("PROCESS-NAME,cursor,AI-Claude"));
    }
}
