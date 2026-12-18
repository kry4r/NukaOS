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

/// Supported high-priority custom rule matchers.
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

/// User-defined highest-priority routing rule.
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

/// Subscription provider definition.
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

/// Imported local Clash / Mihomo YAML profile persisted alongside `policy.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LocalYamlProfile {
    pub id: String,
    pub name: String,
    pub path: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    #[serde(default)]
    pub node_count: usize,
    #[serde(default)]
    pub protocols: Vec<String>,
    #[serde(default)]
    pub source_hint: Option<String>,
}

/// Built-in visual rule template group mapped to a target policy group.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RuleTemplateBinding {
    pub id: String,
    pub label: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    pub target_policy: String,
    #[serde(default)]
    pub rules: Vec<String>,
}

/// Dedicated per-AI-harness routing group allowing manual node selection & domain/process steering.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HarnessProxyRoute {
    pub id: String,
    pub label: String,
    pub group_name: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    /// Optional manually pinned node or policy (e.g., `"US-Clean-01"`, `"PROXY"`, `"DIRECT"`).
    #[serde(default)]
    pub preferred_node: Option<String>,
    /// Domains routed to this harness group (prefix `=` for exact `DOMAIN`, otherwise `DOMAIN-SUFFIX`).
    #[serde(default)]
    pub domains: Vec<String>,
    /// Optional domain keywords routed via `DOMAIN-KEYWORD`.
    #[serde(default)]
    pub domain_keywords: Vec<String>,
    /// Optional process names routed via `PROCESS-NAME`.
    #[serde(default)]
    pub process_names: Vec<String>,
}

impl HarnessProxyRoute {
    pub fn validate(&self) -> NukaResult<()> {
        validate_rule_token("harness id", &self.id)?;
        validate_rule_token("harness group_name", &self.group_name)?;
        if let Some(node) = &self.preferred_node {
            validate_rule_token("harness preferred_node", node)?;
        }
        for d in &self.domains {
            let clean = d.strip_prefix('=').unwrap_or(d);
            validate_rule_token("harness domain", clean)?;
        }
        for kw in &self.domain_keywords {
            validate_rule_token("harness domain_keyword", kw)?;
        }
        for proc_name in &self.process_names {
            validate_rule_token("harness process_name", proc_name)?;
        }
        Ok(())
    }

    /// Expand this harness route into ordered Mihomo rules pointing at `self.group_name`.
    #[must_use]
    pub fn to_mihomo_rules(&self) -> Vec<String> {
        let mut rules = Vec::new();
        let target = self.group_name.trim();
        for proc_name in &self.process_names {
            rules.push(format!("PROCESS-NAME,{},{target}", proc_name.trim()));
        }
        for domain in &self.domains {
            let trimmed = domain.trim();
            if let Some(exact) = trimmed.strip_prefix('=') {
                rules.push(format!("DOMAIN,{},{target}", exact.trim()));
            } else {
                rules.push(format!("DOMAIN-SUFFIX,{trimmed},{target}"));
            }
        }
        for kw in &self.domain_keywords {
            rules.push(format!("DOMAIN-KEYWORD,{},{target}", kw.trim()));
        }
        rules
    }
}

/// Multi-hop chained proxy definition compiling to a Mihomo `dialer-proxy` landing node.
///
/// Typical AI-Harness workflow: Hop 1 (`entry_proxy` = fast transit/airport node or group)
/// -> Hop 2 (`exit_server` = clean residential/static SOCKS5/HTTP/Trojan/SS exit IP).
/// Supports arbitrary N-hop chains by referencing another chain's `name` as `entry_proxy`
/// (cycle-checked during policy validation).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyChain {
    pub id: String,
    pub name: String,
    #[serde(default = "default_true")]
    pub enabled: bool,
    /// Hop 1 transit node, proxy group (e.g. `PROXY`, `AUTO`), or another `ProxyChain.name`.
    pub entry_proxy: String,
    /// Hop 2 protocol (`socks5`, `http`, `trojan`, `ss`, `vless`, `vmess`).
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
    /// Optional AI harness IDs (e.g. `["claude", "codex"]`) pinned to this chain by default.
    #[serde(default)]
    pub bind_harnesses: Vec<String>,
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

/// Declarative NukaOS proxy policy (`/etc/nuka/proxy/policy.toml` or `~/.config/nuka/proxy.toml`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyPolicyConfig {
    #[serde(default = "default_true")]
    pub tun_enabled: bool,
    #[serde(default = "default_mode")]
    pub mode: ProxyMode,
    #[serde(default = "default_mixed_port")]
    pub mixed_port: u16,
    #[serde(default = "default_uds_path")]
    pub uds_path: String,
    #[serde(default)]
    pub subscriptions: Vec<SubscriptionSpec>,
    #[serde(default)]
    pub local_profiles: Vec<LocalYamlProfile>,
    #[serde(default)]
    pub chains: Vec<ProxyChain>,
    #[serde(default = "default_harness_routes")]
    pub harness_routes: Vec<HarnessProxyRoute>,
    #[serde(default = "default_templates")]
    pub templates: Vec<RuleTemplateBinding>,
    #[serde(default)]
    pub quick_rules: Vec<QuickRule>,
}

impl Default for ProxyPolicyConfig {
    fn default() -> Self {
        Self {
            tun_enabled: true,
            mode: ProxyMode::Rule,
            mixed_port: default_mixed_port(),
            uds_path: default_uds_path(),
            subscriptions: Vec::new(),
            local_profiles: Vec::new(),
            chains: Vec::new(),
            harness_routes: default_harness_routes(),
            templates: default_templates(),
            quick_rules: Vec::new(),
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
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let body = toml::to_string_pretty(self)
            .map_err(|e| NukaError::ValidationFailed(format!("serialize proxy policy: {e}")))?;
        fs::write(path, body)?;
        Ok(())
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
        for rule in &self.quick_rules {
            if rule.id.trim().is_empty() {
                return Err(NukaError::ValidationFailed(
                    "quick rule id cannot be empty".into(),
                ));
            }
            let _ = rule.to_mihomo_rule()?;
        }
        for chain in &self.chains {
            chain.validate()?;
        }
        detect_chain_cycles(&self.chains)?;
        for harness in &self.harness_routes {
            harness.validate()?;
        }
        for tpl in &self.templates {
            validate_rule_token("template target_policy", &tpl.target_policy)?;
            for entry in &tpl.rules {
                validate_rule_token("template rule", entry)?;
            }
        }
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

fn default_uds_path() -> String {
    DEFAULT_UDS_PATH.to_owned()
}

fn default_harness_routes() -> Vec<HarnessProxyRoute> {
    vec![
        HarnessProxyRoute {
            id: "claude".into(),
            label: "Claude Code".into(),
            group_name: "AI-Claude".into(),
            enabled: true,
            preferred_node: None,
            domains: vec![
                "anthropic.com".into(),
                "claude.ai".into(),
                "claude.com".into(),
                "statsig.anthropic.com".into(),
            ],
            domain_keywords: Vec::new(),
            process_names: vec!["claude".into()],
        },
        HarnessProxyRoute {
            id: "codex".into(),
            label: "OpenAI Codex".into(),
            group_name: "AI-Codex".into(),
            enabled: true,
            preferred_node: None,
            domains: vec![
                "openai.com".into(),
                "chatgpt.com".into(),
                "oaistatic.com".into(),
                "oaiusercontent.com".into(),
            ],
            domain_keywords: Vec::new(),
            process_names: vec!["codex".into()],
        },
        HarnessProxyRoute {
            id: "gemini".into(),
            label: "Gemini CLI".into(),
            group_name: "AI-Gemini".into(),
            enabled: true,
            preferred_node: None,
            domains: vec![
                "=generativelanguage.googleapis.com".into(),
                "=cloudcode-pa.googleapis.com".into(),
                "ai.google.dev".into(),
                "aistudio.google.com".into(),
                "gemini.google.com".into(),
            ],
            domain_keywords: Vec::new(),
            process_names: vec!["gemini".into()],
        },
        HarnessProxyRoute {
            id: "copilot".into(),
            label: "GitHub Copilot".into(),
            group_name: "AI-Copilot".into(),
            enabled: true,
            preferred_node: None,
            domains: vec![
                "githubcopilot.com".into(),
                "=copilot-proxy.githubusercontent.com".into(),
            ],
            domain_keywords: Vec::new(),
            process_names: Vec::new(),
        },
        HarnessProxyRoute {
            id: "cn-models".into(),
            label: "CN Models (DeepSeek/GLM/Kimi)".into(),
            group_name: "AI-CN-Direct".into(),
            enabled: true,
            preferred_node: Some("DIRECT".into()),
            domains: vec![
                "deepseek.com".into(),
                "bigmodel.cn".into(),
                "moonshot.cn".into(),
                "dashscope.aliyuncs.com".into(),
                "volces.com".into(),
                "minimaxi.com".into(),
            ],
            domain_keywords: Vec::new(),
            process_names: Vec::new(),
        },
    ]
}

fn default_templates() -> Vec<RuleTemplateBinding> {
    vec![
        RuleTemplateBinding {
            id: "dev-ecosystem".into(),
            label: "Developer Ecosystem".into(),
            enabled: true,
            target_policy: "DEV".into(),
            rules: vec![
                "DOMAIN-SUFFIX:github.com".into(),
                "DOMAIN-SUFFIX:githubusercontent.com".into(),
                "DOMAIN-SUFFIX:crates.io".into(),
                "DOMAIN-SUFFIX:archlinux.org".into(),
            ],
        },
        RuleTemplateBinding {
            id: "cn-direct".into(),
            label: "China Direct".into(),
            enabled: true,
            target_policy: "DIRECT".into(),
            rules: vec![
                "DOMAIN-SUFFIX:cn".into(),
                "DOMAIN-SUFFIX:tuna.tsinghua.edu.cn".into(),
                "DOMAIN-SUFFIX:ustc.edu.cn".into(),
            ],
        },
    ]
}
