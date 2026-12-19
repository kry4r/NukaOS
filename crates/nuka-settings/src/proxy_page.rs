use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaResult};
use nuka_proxy::{
    ClashImportSummary, LiveProxyGroup, LocalYamlProfile, MihomoClient, ProxyChain, ProxyMode,
    ProxyNodeSummary, ProxyPolicyConfig, ProxyStatusSnapshot, QuickRule, SubscriptionSpec,
    UdsMihomoClient, compile_policy_with_profiles, import_clash_subscription_url,
    import_clash_yaml_file, inspect_active_profile, load_nodes_from_policy,
    refresh_subscription_profile,
};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Complete view model for `nuka-settings -> Proxy` (built-in Mihomo / Clash.Meta integration).
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
#[allow(clippy::struct_excessive_bools)]
pub struct ProxyPageState {
    pub policy_path: PathBuf,
    pub tun_enabled: bool,
    pub tun_stack: String,
    pub mode: ProxyMode,
    pub mixed_port: u16,
    pub allow_lan: bool,
    pub ipv6: bool,
    pub log_level: String,
    pub uds_path: String,
    pub connected: bool,
    pub version: String,
    pub active_group: String,
    pub active_node: String,
    pub latency_ms: u32,
    pub active_profile_id: Option<String>,
    pub subscriptions: Vec<SubscriptionSpec>,
    pub local_profiles: Vec<LocalYamlProfile>,
    pub groups: Vec<LiveProxyGroup>,
    pub node_delays: BTreeMap<String, u32>,
    pub node_types: BTreeMap<String, String>,
    pub available_nodes: Vec<ProxyNodeSummary>,
    pub chains: Vec<ProxyChain>,
    pub custom_rules: Vec<QuickRule>,
    pub yaml_rule_count: usize,
    pub tun_excludes: Vec<String>,
}

/// Stateful service powering the full `Proxy` native configuration page.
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
        let live_groups = client.live_groups().unwrap_or_default();
        let (_, available_nodes) =
            load_nodes_from_policy(&policy, &self.policy_path).unwrap_or_default();
        let active_yaml_info = inspect_active_profile(&policy, &self.policy_path)
            .ok()
            .flatten();

        let (groups, node_delays, node_types) =
            if live_groups.connected && !live_groups.groups.is_empty() {
                (
                    live_groups.groups,
                    live_groups.node_delays,
                    live_groups.node_types,
                )
            } else if let Some(ref parsed) = active_yaml_info {
                let mut ntypes = BTreeMap::new();
                for n in &parsed.nodes {
                    ntypes.insert(n.name.clone(), n.proxy_type.clone());
                }
                let gs = parsed
                    .groups
                    .iter()
                    .map(|g| LiveProxyGroup {
                        name: g.name.clone(),
                        group_type: g.group_type.clone(),
                        now: g.now.clone().unwrap_or_else(|| "DIRECT".into()),
                        all: g.proxies.clone(),
                    })
                    .collect();
                (gs, BTreeMap::new(), ntypes)
            } else {
                (Vec::new(), BTreeMap::new(), BTreeMap::new())
            };

        let yaml_rule_count = active_yaml_info.as_ref().map_or(0, |p| p.rules.len());

        Ok(ProxyPageState {
            policy_path: self.policy_path.clone(),
            tun_enabled: policy.tun_enabled,
            tun_stack: policy.tun_stack,
            mode: policy.mode,
            mixed_port: policy.mixed_port,
            allow_lan: policy.allow_lan,
            ipv6: policy.ipv6,
            log_level: policy.log_level,
            uds_path: self.uds_path.to_string_lossy().into_owned(),
            connected: live.connected,
            version: live.version,
            active_group: live.active_group,
            active_node: live.active_node,
            latency_ms: live.latency_ms,
            active_profile_id: policy.active_profile_id,
            subscriptions: policy.subscriptions,
            local_profiles: policy.local_profiles,
            groups,
            node_delays,
            node_types,
            available_nodes,
            chains: policy.chains,
            custom_rules: policy.quick_rules,
            yaml_rule_count,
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

    pub fn select_group_node(&self, group: &str, node: &str) -> NukaResult<()> {
        let client = UdsMihomoClient::new(&self.uds_path);
        client.select_proxy(group, node)
    }

    pub fn set_active_profile(&self, profile_id: &str) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        if !policy.local_profiles.iter().any(|p| p.id == profile_id) {
            return Err(NukaError::NotFound(format!("profile '{profile_id}'")));
        }
        policy.active_profile_id = Some(profile_id.to_owned());
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn upsert_subscription(&self, spec: SubscriptionSpec) -> NukaResult<ProxyPolicyConfig> {
        let mut policy = self.load_policy()?;
        policy.subscriptions.retain(|s| s.name != spec.name);
        policy.subscriptions.push(spec);
        policy.save(&self.policy_path)?;
        Ok(policy)
    }

    pub fn add_subscription_profile(
        &self,
        name: &str,
        url: &str,
    ) -> NukaResult<ClashImportSummary> {
        import_clash_subscription_url(&self.policy_path, name, url)
    }

    pub fn refresh_profile(&self, profile_id: &str) -> NukaResult<ClashImportSummary> {
        refresh_subscription_profile(&self.policy_path, profile_id)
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
    use std::fs;

    use nuka_proxy::MatchType;
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn manages_yaml_profiles_and_override_rules_end_to_end() {
        let dir = tempdir().expect("tempdir");
        let sample_yaml = dir.path().join("airport.yaml");
        fs::write(
            &sample_yaml,
            r#"
proxies:
  - name: "HK-IEPL-01"
    type: vless
    server: hk.example.com
    port: 443
    uuid: "11111111-1111-1111-1111-111111111111"
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "HK-IEPL-01"
      - DIRECT
rules:
  - DOMAIN-SUFFIX,github.com,Proxy
  - MATCH,Proxy
"#,
        )
        .expect("write sample yaml");

        let svc = ProxySettingsService::new(
            dir.path().join("policy.toml"),
            dir.path().join("mihomo.sock"),
        );

        let imported = svc
            .import_clash_yaml(&sample_yaml, Some("Airport"), false)
            .expect("import yaml");
        assert_eq!(imported.group_count, 1);

        svc.upsert_custom_rule(QuickRule {
            id: "r1".into(),
            enabled: true,
            match_type: MatchType::ProcessName,
            pattern: "cursor".into(),
            target_policy: "Proxy".into(),
            comment: None,
        })
        .expect("add rule");

        let snap = svc.snapshot().expect("snapshot");
        assert_eq!(snap.custom_rules.len(), 1);
        assert_eq!(snap.groups.len(), 1);
        assert_eq!(snap.groups[0].name, "Proxy");
        assert_eq!(snap.yaml_rule_count, 2);

        let yaml = svc.compile_preview().expect("compile preview");
        assert!(yaml.contains("PROCESS-NAME,cursor,Proxy"));
        assert!(yaml.contains("DOMAIN-SUFFIX,github.com,Proxy"));
        assert!(!yaml.contains("AI-Claude"));
    }
}
