use std::fs;
use std::path::Path;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub const DEFAULT_UDS_PATH: &str = "/run/nuka-proxy/mihomo.sock";
pub const DEFAULT_RUNTIME_YAML: &str = "/etc/nuka/proxy/runtime.yaml";
pub const DEFAULT_WORK_DIR: &str = "/var/lib/nuka-proxy";

/// Operating routing mode for Mihomo.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum ProxyMode {
    Rule,
    Global,
    Direct,
}

impl ProxyMode {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Rule => "rule",
            Self::Global => "global",
            Self::Direct => "direct",
        }
    }

    #[must_use]
    pub const fn display_label(self) -> &'static str {
        match self {
            Self::Rule => "Rule",
            Self::Global => "Global",
            Self::Direct => "Direct",
        }
    }

    #[must_use]
    pub const fn next(self) -> Self {
        match self {
            Self::Rule => Self::Global,
            Self::Global => Self::Direct,
            Self::Direct => Self::Rule,
        }
    }

    pub fn parse_loose(raw: &str) -> NukaResult<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "rule" => Ok(Self::Rule),
            "global" => Ok(Self::Global),
            "direct" => Ok(Self::Direct),
            other => Err(NukaError::ValidationFailed(format!(
                "unsupported proxy mode '{other}' (expected rule, global, or direct)"
            ))),
        }
    }
}

/// Supported high-priority custom override rule matchers (prepended before the active YAML's `rules:`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum MatchType {
    Domain,
    DomainSuffix,
    DomainKeyword,
    IpCidr,
    ProcessName,
}

impl MatchType {
    #[must_use]
    pub const fn mihomo_token(self) -> &'static str {
        match self {
            Self::Domain => "DOMAIN",
            Self::DomainSuffix => "DOMAIN-SUFFIX",
            Self::DomainKeyword => "DOMAIN-KEYWORD",
            Self::IpCidr => "IP-CIDR",
            Self::ProcessName => "PROCESS-NAME",
        }
    }
}

/// Optional user-defined override rule prepended before the active Clash YAML's own `rules:`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct QuickRule {
    pub id: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    pub match_type: MatchType,
    pub pattern: String,
    pub target_policy: String,
    #[serde(default)]
    pub comment: Option<String>,
}

impl QuickRule {
    /// Format into a validated single-line Mihomo rule entry.
    pub fn to_mihomo_rule(&self) -> NukaResult<String> {
        validate_rule_token("pattern", &self.pattern)?;
        validate_rule_token("target_policy", &self.target_policy)?;

        let suffix = if self.match_type == MatchType::IpCidr {
            ",no-resolve"
        } else {
            ""
        };
        Ok(format!(
            "{},{},{}{suffix}",
            self.match_type.mihomo_token(),
            self.pattern.trim(),
            self.target_policy.trim()
        ))
    }
}

/// Remote Clash / Mihomo YAML subscription metadata.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SubscriptionSpec {
    pub name: String,
    pub url: String,
    #[serde(default = "default_interval_hours")]
    pub interval_hours: u32,
    #[serde(default)]
    pub exclude_keywords: Vec<String>,
    #[serde(default = "default_true")]
    pub enabled: bool,
}

/// Imported local or subscription-backed Clash / Mihomo YAML profile persisted alongside `policy.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LocalYamlProfile {
    pub id: String,
    pub name: String,
    /// Relative path under the policy directory (e.g. `imported/main.yaml`) or absolute path.
    pub path: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    #[serde(default)]
    pub node_count: usize,
    #[serde(default)]
    pub group_count: usize,
    #[serde(default)]
    pub rule_count: usize,
    #[serde(default)]
    pub protocols: Vec<String>,
    #[serde(default)]
    pub source_hint: Option<String>,
    #[serde(default)]
    pub subscription_url: Option<String>,
    #[serde(default)]
    pub updated_at_epoch: u64,
}

/// Optional multi-hop chained proxy definition compiling to a Mihomo `dialer-proxy` node.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyChain {
    pub id: String,
    pub name: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    /// Hop 1 transit node, proxy group, or another `ProxyChain.name`.
    pub entry_proxy: String,
    /// Hop 2 protocol (`socks5`, `http`, `trojan`, `ss`, `vless`, `vmess`, `hysteria2`).
    pub exit_type: String,
    pub exit_server: String,
    pub exit_port: u16,
    #[serde(default)]
    pub exit_username: Option<String>,
    #[serde(default)]
    pub exit_password: Option<String>,
    #[serde(default)]
    pub exit_cipher: Option<String>,
    #[serde(default)]
    pub exit_tls: bool,
    #[serde(default = "default_true")]
    pub exit_udp: bool,
    #[serde(default)]
    pub extra_yaml_lines: Vec<String>,
}

impl ProxyChain {
    pub fn validate(&self) -> NukaResult<()> {
        validate_rule_token("chain id", &self.id)?;
        validate_rule_token("chain name", &self.name)?;
        validate_rule_token("chain entry_proxy", &self.entry_proxy)?;
        validate_rule_token("chain exit_server", &self.exit_server)?;
        if self.exit_port == 0 {
            return Err(NukaError::ValidationFailed(format!(
                "chain '{}' exit_port must be non-zero",
                self.id
            )));
        }
        let kind = self.exit_type.trim().to_ascii_lowercase();
        if !matches!(
            kind.as_str(),
            "socks5" | "http" | "trojan" | "ss" | "vless" | "vmess" | "hysteria2"
        ) {
            return Err(NukaError::ValidationFailed(format!(
                "chain '{}' unsupported exit_type '{}' (expected socks5/http/trojan/ss/vless/vmess/hysteria2)",
                self.id, self.exit_type
            )));
        }
        if self.entry_proxy.trim() == self.name.trim() {
            return Err(NukaError::ValidationFailed(format!(
                "chain '{}' cannot reference itself as entry_proxy",
                self.id
            )));
        }
        Ok(())
    }
}

/// Persistent direct-bypass presets injected ABOVE any imported Clash/Mihomo subscription rules
/// so remote desktop P2P tools and corporate intranet suffixes never break when subscriptions refresh.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
pub struct DirectBypassPresets {
    /// Route remote desktop & P2P streaming processes (`uuyc`, `uuyc_server`, `sunshine`, `rustdesk`,
    /// `moonlight`, `parsec`) directly without passing through Mihomo TUN proxy hops.
    #[serde(default)]
    pub remote_desktop_p2p: bool,
    /// Custom corporate/intranet `DOMAIN-SUFFIX` entries forced `DIRECT` (e.g. `corp.local`, `company.internal`).
    #[serde(default)]
    pub intranet_domain_suffixes: Vec<String>,
    /// Custom `PROCESS-NAME` entries forced `DIRECT`.
    #[serde(default)]
    pub direct_process_names: Vec<String>,
}

/// Built-in remote desktop & P2P processes excluded from proxy routing when `remote_desktop_p2p` is enabled.
pub const REMOTE_DESKTOP_P2P_PROCESSES: &[&str] = &[
    "uuyc",
    "uuyc_server",
    "uuyc-agent",
    "sunshine",
    "rustdesk",
    "moonlight",
    "parsec",
];

impl DirectBypassPresets {
    pub fn validate(&self) -> NukaResult<()> {
        for suffix in &self.intranet_domain_suffixes {
            validate_rule_token("intranet_domain_suffix", suffix)?;
        }
        for proc_name in &self.direct_process_names {
            validate_rule_token("direct_process_name", proc_name)?;
        }
        Ok(())
    }

    /// Expand enabled presets into validated single-line Mihomo `rules:` entries.
    pub fn to_mihomo_rules(&self) -> NukaResult<Vec<String>> {
        self.validate()?;
        let mut rules = Vec::new();
        let mut seen = std::collections::HashSet::new();
        if self.remote_desktop_p2p {
            for proc_name in REMOTE_DESKTOP_P2P_PROCESSES {
                let rule = format!("PROCESS-NAME,{proc_name},DIRECT");
                if seen.insert(rule.clone()) {
                    rules.push(rule);
                }
            }
        }
        for proc_name in &self.direct_process_names {
            let trimmed = proc_name.trim();
            let rule = format!("PROCESS-NAME,{trimmed},DIRECT");
            if seen.insert(rule.clone()) {
                rules.push(rule);
            }
        }
        for suffix in &self.intranet_domain_suffixes {
            let trimmed = suffix.trim().trim_start_matches('.');
            let rule = format!("DOMAIN-SUFFIX,{trimmed},DIRECT");
            if seen.insert(rule.clone()) {
                rules.push(rule);
            }
        }
        Ok(rules)
    }
}

/// Declarative NukaOS Mihomo core configuration (`/etc/nuka/proxy/policy.toml` or `~/.config/nuka/proxy.toml`).
///
/// Routing groups and rules follow the active Clash/Mihomo YAML profile directly with zero
/// hardcoded AI or vendor routing assumptions.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyPolicyConfig {
    #[serde(default = "default_true")]
    pub tun_enabled: bool,
    #[serde(default = "default_tun_stack")]
    pub tun_stack: String,
    #[serde(default = "default_mode")]
    pub mode: ProxyMode,
    #[serde(default = "default_mixed_port")]
    pub mixed_port: u16,
    #[serde(default)]
    pub allow_lan: bool,
    #[serde(default = "default_true")]
    pub ipv6: bool,
    #[serde(default = "default_log_level")]
    pub log_level: String,
    #[serde(default = "default_uds_path")]
    pub uds_path: String,
    /// ID of the currently active Clash/Mihomo YAML profile in `local_profiles`.
    #[serde(default)]
    pub active_profile_id: Option<String>,
    #[serde(default)]
    pub subscriptions: Vec<SubscriptionSpec>,
    #[serde(default)]
    pub local_profiles: Vec<LocalYamlProfile>,
    #[serde(default)]
    pub chains: Vec<ProxyChain>,
    /// Optional user override rules prepended above the active YAML's own `rules:`.
    #[serde(default)]
    pub quick_rules: Vec<QuickRule>,
    /// Persistent direct-bypass presets (remote desktop P2P + intranet domain suffixes + processes).
    #[serde(default)]
    pub direct_presets: DirectBypassPresets,
}

impl Default for ProxyPolicyConfig {
    fn default() -> Self {
        Self {
            tun_enabled: true,
            tun_stack: default_tun_stack(),
            mode: ProxyMode::Rule,
            mixed_port: default_mixed_port(),
            allow_lan: false,
            ipv6: true,
            log_level: default_log_level(),
            uds_path: default_uds_path(),
            active_profile_id: None,
            subscriptions: Vec::new(),
            local_profiles: Vec::new(),
            chains: Vec::new(),
            quick_rules: Vec::new(),
            direct_presets: DirectBypassPresets::default(),
        }
    }
}

impl ProxyPolicyConfig {
    pub fn load(path: &Path) -> NukaResult<Self> {
        let raw = fs::read_to_string(path)?;
        let cfg: Self = toml::from_str(&raw)?;
        cfg.validate()?;
        Ok(cfg)
    }

    pub fn save(&self, path: &Path) -> NukaResult<()> {
        self.validate()?;
        if let Some(parent) = path.parent()
            && !parent.as_os_str().is_empty()
        {
            fs::create_dir_all(parent)?;
        }
        let body = toml::to_string_pretty(self)
            .map_err(|e| NukaError::ValidationFailed(format!("serialize proxy policy: {e}")))?;
        fs::write(path, body)?;
        Ok(())
    }

    /// Resolve the active profile (matching `active_profile_id`, or falling back to the first enabled profile).
    #[must_use]
    pub fn active_profile(&self) -> Option<&LocalYamlProfile> {
        if let Some(id) = &self.active_profile_id
            && let Some(p) = self.local_profiles.iter().find(|p| &p.id == id)
        {
            return Some(p);
        }
        self.local_profiles
            .iter()
            .find(|p| p.enabled)
            .or_else(|| self.local_profiles.first())
    }

    pub fn validate(&self) -> NukaResult<()> {
        if self.mixed_port == 0 {
            return Err(NukaError::ValidationFailed(
                "mixed_port must be non-zero".into(),
            ));
        }
        if !self.uds_path.starts_with('/') {
            return Err(NukaError::ValidationFailed(format!(
                "uds_path must be an absolute Unix socket path, got '{}'",
                self.uds_path
            )));
        }
        let stack = self.tun_stack.trim().to_ascii_lowercase();
        if !matches!(stack.as_str(), "mixed" | "system" | "gvisor") {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported tun_stack '{}' (expected mixed, system, or gvisor)",
                self.tun_stack
            )));
        }
        let level = self.log_level.trim().to_ascii_lowercase();
        if !matches!(
            level.as_str(),
            "silent" | "error" | "warning" | "info" | "debug"
        ) {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported log_level '{}' (expected silent/error/warning/info/debug)",
                self.log_level
            )));
        }
        for rule in &self.quick_rules {
            if rule.id.trim().is_empty() {
                return Err(NukaError::ValidationFailed(
                    "quick rule id cannot be empty".into(),
                ));
            }
            let _ = rule.to_mihomo_rule()?;
        }
        self.direct_presets.validate()?;
        let mut seen_chain_ids = std::collections::HashSet::new();
        let mut seen_chain_names = std::collections::HashSet::new();
        for chain in &self.chains {
            chain.validate()?;
            if !seen_chain_ids.insert(chain.id.as_str()) {
                return Err(NukaError::ValidationFailed(format!(
                    "duplicate chain id '{}'",
                    chain.id
                )));
            }
            if !seen_chain_names.insert(chain.name.as_str()) {
                return Err(NukaError::ValidationFailed(format!(
                    "duplicate chain name '{}'",
                    chain.name
                )));
            }
        }
        detect_chain_cycles(&self.chains)?;
        Ok(())
    }
}

fn detect_chain_cycles(chains: &[ProxyChain]) -> NukaResult<()> {
    use std::collections::{HashMap, HashSet};

    let edges: HashMap<&str, &str> = chains
        .iter()
        .filter(|c| c.enabled)
        .map(|c| (c.name.as_str(), c.entry_proxy.as_str()))
        .collect();

    for &start in edges.keys() {
        let mut visited = HashSet::new();
        let mut cur = start;
        while let Some(&next) = edges.get(cur) {
            if !visited.insert(cur) {
                return Err(NukaError::ValidationFailed(format!(
                    "cyclic dialer-proxy chain detected involving '{start}'"
                )));
            }
            cur = next;
        }
    }
    Ok(())
}

fn validate_rule_token(field: &str, value: &str) -> NukaResult<()> {
    let trimmed = value.trim();
    if trimmed.is_empty() {
        return Err(NukaError::ValidationFailed(format!(
            "{field} cannot be empty"
        )));
    }
    if trimmed.contains('\n') || trimmed.contains('\r') || trimmed.contains(',') {
        return Err(NukaError::ValidationFailed(format!(
            "{field} contains forbidden characters (newlines or commas): '{trimmed}'"
        )));
    }
    Ok(())
}

const fn default_true() -> bool {
    true
}

const fn default_mode() -> ProxyMode {
    ProxyMode::Rule
}

const fn default_mixed_port() -> u16 {
    7890
}

const fn default_interval_hours() -> u32 {
    12
}

fn default_tun_stack() -> String {
    "mixed".to_owned()
}

fn default_log_level() -> String {
    "warning".to_owned()
}

fn default_uds_path() -> String {
    DEFAULT_UDS_PATH.to_owned()
}
