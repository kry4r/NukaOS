use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_yaml_ng::{Mapping, Value};

use crate::compiler::{ProxyNode, compile_from_active_yaml, compile_runtime_yaml};
use crate::model::{LocalYamlProfile, ProxyPolicyConfig};

const AD_FILTERS: &[&str] = &[
    "剩余流量",
    "套餐到期",
    "到期时间",
    "官网",
    "最新网址",
    "距离下次重置",
    "expire",
    "traffic",
    "reset",
];

/// Non-secret summary of a parsed proxy node (safe for UI cards & MCP responses).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyNodeSummary {
    pub name: String,
    pub proxy_type: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub dialer_proxy: Option<String>,
    pub source_profile: String,
}

/// Summary of a Clash YAML `proxy-groups:` entry for offline/pre-reload UI rendering.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct YamlGroupSummary {
    pub name: String,
    pub group_type: String,
    pub proxies: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub now: Option<String>,
}

/// Result of parsing a Clash / Clash Verge / Mihomo YAML file.
#[derive(Debug, Clone)]
pub struct ParsedClashYaml {
    pub nodes: Vec<ProxyNode>,
    pub groups: Vec<YamlGroupSummary>,
    pub rules: Vec<String>,
    pub has_providers: bool,
    pub skipped_ad_nodes: usize,
    pub protocols: BTreeMap<String, usize>,
    pub dialer_proxy_count: usize,
}

/// JSON summary returned after importing a Clash YAML profile or subscription into NukaOS.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ClashImportSummary {
    pub profile: LocalYamlProfile,
    pub imported_nodes: usize,
    pub group_count: usize,
    pub rule_count: usize,
    pub skipped_ad_nodes: usize,
    pub dialer_proxy_count: usize,
    pub protocols: BTreeMap<String, usize>,
    pub sample_nodes: Vec<String>,
    pub groups: Vec<String>,
}

/// Auto-detected Clash / Mihomo YAML profile discovered on the local machine.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DetectedClashProfile {
    pub client: String,
    pub file_name: String,
    pub path: PathBuf,
    pub node_count: usize,
    pub group_count: usize,
    pub protocols: Vec<String>,
    pub has_rules: bool,
    pub has_dialer_proxy: bool,
    pub modified_epoch_secs: u64,
}

/// Parse any Clash / Clash Meta / Clash Verge / Mihomo YAML document (flow-style or block-style).
#[allow(clippy::too_many_lines)]
pub fn parse_clash_yaml_str(source_name: &str, raw_yaml: &str) -> NukaResult<ParsedClashYaml> {
    let cleaned = raw_yaml.strip_prefix('\u{feff}').unwrap_or(raw_yaml);
    let doc: Value = serde_yaml_ng::from_str(cleaned).map_err(|e| {
        NukaError::ValidationFailed(format!("invalid Clash YAML '{source_name}': {e}"))
    })?;
    let Some(root) = doc.as_mapping() else {
        return Err(NukaError::ValidationFailed(format!(
            "Clash YAML '{source_name}' root must be a mapping"
        )));
    };

    let has_providers = root
        .get(Value::String("proxy-providers".into()))
        .and_then(Value::as_mapping)
        .is_some_and(|m| !m.is_empty());

    let proxies_seq = root
        .get(Value::String("proxies".into()))
        .and_then(Value::as_sequence);

    if proxies_seq.is_none() && !has_providers {
        return Err(NukaError::ValidationFailed(format!(
            "Clash YAML '{source_name}' has neither 'proxies:' nor 'proxy-providers:'"
        )));
    }

    let mut nodes = Vec::new();
    let mut skipped_ad_nodes = 0usize;
    let mut protocols: BTreeMap<String, usize> = BTreeMap::new();
    let mut dialer_proxy_count = 0usize;
    let mut seen_names = HashSet::new();

    if let Some(seq) = proxies_seq {
        for entry in seq {
            let Some(map) = entry.as_mapping() else {
                continue;
            };
            let Some(raw_name) = yaml_str(map, "name") else {
                continue;
            };
            let Some(proxy_type) = yaml_str(map, "type") else {
                continue;
            };
            let Some(server) = yaml_str(map, "server") else {
                continue;
            };
            let port = yaml_u16(map, "port").unwrap_or(0);
            if raw_name.trim().is_empty() || server.trim().is_empty() || port == 0 {
                continue;
            }
            if is_ad_node(&raw_name) {
                skipped_ad_nodes += 1;
                continue;
            }
            let clean_name = sanitize_node_name(&raw_name, source_name, &mut seen_names);
            let mut cloned = map.clone();
            cloned.insert(
                Value::String("name".into()),
                Value::String(clean_name.clone()),
            );
            let dialer = yaml_str(&cloned, "dialer-proxy");
            if dialer.is_some() {
                dialer_proxy_count += 1;
            }
            let ptype = proxy_type.to_ascii_lowercase();
            let raw_yaml_entry = serialize_mapping_lossless(&cloned)?;
            *protocols.entry(ptype.clone()).or_insert(0) += 1;
            nodes.push(ProxyNode {
                name: clean_name,
                proxy_type: ptype,
                server,
                port,
                extra_yaml_lines: Vec::new(),
                raw_yaml_entry: Some(raw_yaml_entry),
                dialer_proxy: dialer,
            });
        }
    }

    // Parse native `proxy-groups:` intact from the YAML
    let mut groups = Vec::new();
    if let Some(g_seq) = root
        .get(Value::String("proxy-groups".into()))
        .and_then(Value::as_sequence)
    {
        for entry in g_seq {
            let Some(map) = entry.as_mapping() else {
                continue;
            };
            let Some(name) = yaml_str(map, "name") else {
                continue;
            };
            let group_type = yaml_str(map, "type").unwrap_or_else(|| "select".into());
            let proxies: Vec<String> = map
                .get(Value::String("proxies".into()))
                .and_then(Value::as_sequence)
                .map(|seq| {
                    seq.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let now = proxies.first().cloned();
            groups.push(YamlGroupSummary {
                name,
                group_type,
                proxies,
                now,
            });
        }
    }

    // Extract native `rules:` intact from the YAML
    let rules: Vec<String> = root
        .get(Value::String("rules".into()))
        .and_then(Value::as_sequence)
        .map(|seq| {
            seq.iter()
                .filter_map(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();

    Ok(ParsedClashYaml {
        nodes,
        groups,
        rules,
        has_providers,
        skipped_ad_nodes,
        protocols,
        dialer_proxy_count,
    })
}

/// Resolve a stored profile's path cleanly against `policy_path`'s directory without doubling prefixes.
#[must_use]
pub fn resolve_profile_yaml_path(policy_path: &Path, stored_path: &str) -> PathBuf {
    let raw_path = PathBuf::from(stored_path);
    if raw_path.is_absolute() {
        return raw_path;
    }
    let policy_dir = policy_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    let candidate = policy_dir.join(&raw_path);
    if candidate.is_file() {
        candidate
    } else if raw_path.is_file() {
        raw_path
    } else {
        candidate
    }
}

/// Import a local Clash / Mihomo YAML file into `<policy_dir>/imported/` and activate it in `policy.toml`.
pub fn import_clash_yaml_file(
    policy_path: &Path,
    source_yaml: &Path,
    alias: Option<&str>,
    _import_rules: bool,
) -> NukaResult<ClashImportSummary> {
    if !source_yaml.is_file() {
        return Err(NukaError::NotFound(format!(
            "Clash YAML file '{}' does not exist",
            source_yaml.display()
        )));
    }
    let raw = fs::read_to_string(source_yaml)?;
    let display_name = alias
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
        .or_else(|| {
            source_yaml
                .file_stem()
                .map(|s| s.to_string_lossy().into_owned())
        })
        .unwrap_or_else(|| "clash-profile".into());

    save_imported_yaml(
        policy_path,
        &display_name,
        &raw,
        Some(source_yaml.display().to_string()),
        None,
    )
}

/// Fetch a remote Clash / Mihomo YAML subscription over HTTPS/HTTP and save/activate it locally.
pub fn import_clash_subscription_url(
    policy_path: &Path,
    name: &str,
    url: &str,
) -> NukaResult<ClashImportSummary> {
    let trimmed_url = url.trim();
    if !(trimmed_url.starts_with("https://") || trimmed_url.starts_with("http://")) {
        return Err(NukaError::ValidationFailed(
            "subscription URL must start with https:// or http://".into(),
        ));
    }
    let display_name = {
        let t = name.trim();
        if t.is_empty() { "Subscription" } else { t }
    };

    let output = Command::new("curl")
        .args([
            "-fsSL",
            "--max-time",
            "20",
            "-A",
            "clash-verge/v2.0.0",
            trimmed_url,
        ])
        .output()
        .map_err(|e| NukaError::Io(format!("invoke curl for subscription: {e}")))?;
    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr).trim().to_owned();
        return Err(NukaError::Io(format!(
            "failed to download subscription '{trimmed_url}': {stderr}"
        )));
    }
    let raw = String::from_utf8(output.stdout).map_err(|e| {
        NukaError::ValidationFailed(format!(
            "subscription response is not valid UTF-8 YAML: {e}"
        ))
    })?;
    save_imported_yaml(
        policy_path,
        display_name,
        &raw,
        Some(trimmed_url.to_owned()),
        Some(trimmed_url.to_owned()),
    )
}

/// Re-download and update an existing subscription-backed profile by ID.
pub fn refresh_subscription_profile(
    policy_path: &Path,
    profile_id: &str,
) -> NukaResult<ClashImportSummary> {
    let policy = ProxyPolicyConfig::load(policy_path)?;
    let profile = policy
        .local_profiles
        .iter()
        .find(|p| p.id == profile_id)
        .ok_or_else(|| NukaError::NotFound(format!("profile '{profile_id}' not found")))?;
    let url = profile.subscription_url.as_deref().ok_or_else(|| {
        NukaError::ValidationFailed(format!(
            "profile '{}' is a local file import with no subscription URL",
            profile.name
        ))
    })?;
    import_clash_subscription_url(policy_path, &profile.name, url)
}

fn save_imported_yaml(
    policy_path: &Path,
    display_name: &str,
    raw: &str,
    source_hint: Option<String>,
    subscription_url: Option<String>,
) -> NukaResult<ClashImportSummary> {
    let sanitized_yaml = strip_emojis_from_clash_yaml(raw)?;
    let parsed = parse_clash_yaml_str(display_name, &sanitized_yaml)?;
    if parsed.nodes.is_empty() && !parsed.has_providers {
        return Err(NukaError::ValidationFailed(format!(
            "Clash YAML '{display_name}' contains 0 valid proxy nodes and no proxy-providers"
        )));
    }

    let id = slugify_id(display_name);
    let policy_dir = policy_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    let imported_dir = policy_dir.join("imported");
    fs::create_dir_all(&imported_dir)?;
    let rel_path = format!("imported/{id}.yaml");
    let stored_path = policy_dir.join(&rel_path);
    fs::write(&stored_path, sanitized_yaml.as_bytes())?;

    let mut policy = if policy_path.exists() {
        ProxyPolicyConfig::load(policy_path)?
    } else {
        ProxyPolicyConfig::default()
    };

    let now_epoch = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    let protocols_vec: Vec<String> = parsed.protocols.keys().cloned().collect();
    let profile = LocalYamlProfile {
        id: id.clone(),
        name: display_name.to_owned(),
        path: rel_path,
        enabled: true,
        node_count: parsed.nodes.len(),
        group_count: parsed.groups.len(),
        rule_count: parsed.rules.len(),
        protocols: protocols_vec,
        source_hint,
        subscription_url,
        updated_at_epoch: now_epoch,
    };

    policy.local_profiles.retain(|p| p.id != id);
    policy.local_profiles.push(profile.clone());
    policy.active_profile_id = Some(id);
    policy.save(policy_path)?;

    let sample_nodes: Vec<String> = parsed
        .nodes
        .iter()
        .take(8)
        .map(|n| n.name.clone())
        .collect();
    let groups: Vec<String> = parsed.groups.iter().map(|g| g.name.clone()).collect();
    Ok(ClashImportSummary {
        profile,
        imported_nodes: parsed.nodes.len(),
        group_count: parsed.groups.len(),
        rule_count: parsed.rules.len(),
        skipped_ad_nodes: parsed.skipped_ad_nodes,
        dialer_proxy_count: parsed.dialer_proxy_count,
        protocols: parsed.protocols,
        sample_nodes,
        groups,
    })
}

/// Inspect the active Clash YAML profile (groups, nodes, rules) for offline/pre-reload UI views.
pub fn inspect_active_profile(
    policy: &ProxyPolicyConfig,
    policy_path: &Path,
) -> NukaResult<Option<ParsedClashYaml>> {
    let Some(active) = policy.active_profile() else {
        return Ok(None);
    };
    let resolved = resolve_profile_yaml_path(policy_path, &active.path);
    let Ok(raw) = fs::read_to_string(&resolved) else {
        return Ok(None);
    };
    Ok(Some(parse_clash_yaml_str(&active.name, &raw)?))
}

/// Load proxy nodes from the active profile (or all enabled profiles when inspecting nodes).
pub fn load_nodes_from_policy(
    policy: &ProxyPolicyConfig,
    policy_path: &Path,
) -> NukaResult<(Vec<ProxyNode>, Vec<ProxyNodeSummary>)> {
    let mut nodes = Vec::new();
    let mut summaries = Vec::new();

    if let Some(active) = policy.active_profile() {
        let resolved = resolve_profile_yaml_path(policy_path, &active.path);
        if let Ok(raw_yaml) = fs::read_to_string(&resolved)
            && let Ok(parsed) = parse_clash_yaml_str(&active.name, &raw_yaml)
        {
            for node in parsed.nodes {
                summaries.push(ProxyNodeSummary {
                    name: node.name.clone(),
                    proxy_type: node.proxy_type.clone(),
                    dialer_proxy: node.dialer_proxy.clone(),
                    source_profile: active.name.clone(),
                });
                nodes.push(node);
            }
        }
    }

    for chain in &policy.chains {
        if chain.enabled {
            summaries.push(ProxyNodeSummary {
                name: chain.name.clone(),
                proxy_type: format!("chain:{}", chain.exit_type),
                dialer_proxy: Some(chain.entry_proxy.clone()),
                source_profile: "Proxy Chain".into(),
            });
        }
    }

    Ok((nodes, summaries))
}

/// Compile `policy` together with the active Clash YAML profile losslessly into Mihomo `runtime.yaml`.
pub fn compile_policy_with_profiles(
    policy: &ProxyPolicyConfig,
    policy_path: &Path,
    extra_nodes: &[ProxyNode],
) -> NukaResult<String> {
    if let Some(active) = policy.active_profile() {
        let resolved = resolve_profile_yaml_path(policy_path, &active.path);
        if let Ok(raw_yaml) = fs::read_to_string(&resolved) {
            return compile_from_active_yaml(policy, &raw_yaml, extra_nodes);
        }
    }
    compile_runtime_yaml(policy, extra_nodes)
}

/// Discover active local Clash / Clash Verge / Mihomo YAML profiles on Linux and Windows.
#[must_use]
pub fn detect_local_clash_profiles(home_dir: &Path) -> Vec<DetectedClashProfile> {
    #[cfg_attr(not(windows), allow(unused_mut))]
    let mut scan_roots: Vec<(&'static str, PathBuf)> = vec![
        (
            "Clash Verge Rev",
            home_dir.join(".local/share/io.github.clash-verge-rev.clash-verge-rev/profiles"),
        ),
        ("Clash Verge", home_dir.join(".config/clash-verge/profiles")),
        (
            "Mihomo Party",
            home_dir.join(".config/mihomo-party/profiles"),
        ),
        (
            "Clash Nyanpasu",
            home_dir.join(".config/clash-nyanpasu/profiles"),
        ),
        (
            "FlClash",
            home_dir.join(".local/share/com.follow.clash/profiles"),
        ),
        ("Clash", home_dir.join(".config/clash/profiles")),
        ("Clash", home_dir.join(".config/clash")),
        ("Mihomo", home_dir.join(".config/mihomo/profiles")),
        ("Mihomo", home_dir.join(".config/mihomo")),
    ];

    #[cfg(windows)]
    {
        let roaming = home_dir.join("AppData/Roaming");
        scan_roots.insert(
            0,
            (
                "Clash Verge Rev",
                roaming.join("io.github.clash-verge-rev.clash-verge-rev/profiles"),
            ),
        );
        scan_roots.push(("Clash Verge", roaming.join("clash-verge/profiles")));
        scan_roots.push(("Mihomo Party", roaming.join("mihomo-party/profiles")));
        scan_roots.push(("Clash Nyanpasu", roaming.join("clash-nyanpasu/profiles")));
        scan_roots.push(("FlClash", roaming.join("com.follow.clash/profiles")));
    }

    let mut seen_paths = HashSet::new();
    let mut found = Vec::new();

    for (client, dir) in scan_roots {
        let Ok(entries) = fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_file() || !seen_paths.insert(path.clone()) {
                continue;
            }
            let ext = path
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("")
                .to_ascii_lowercase();
            if ext != "yaml" && ext != "yml" {
                continue;
            }
            let Ok(meta) = fs::metadata(&path) else {
                continue;
            };
            if meta.len() < 128 || meta.len() > 8 * 1024 * 1024 {
                continue;
            }
            let Ok(raw) = fs::read_to_string(&path) else {
                continue;
            };
            let file_name = path
                .file_name()
                .map_or_else(String::new, |n| n.to_string_lossy().into_owned());
            let Ok(parsed) = parse_clash_yaml_str(&file_name, &raw) else {
                continue;
            };
            if parsed.nodes.is_empty() && !parsed.has_providers {
                continue;
            }
            let modified_epoch_secs = meta
                .modified()
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .map_or(0, |d| d.as_secs());
            found.push(DetectedClashProfile {
                client: client.to_owned(),
                file_name,
                path,
                node_count: parsed.nodes.len(),
                group_count: parsed.groups.len(),
                protocols: parsed.protocols.keys().cloned().collect(),
                has_rules: !parsed.rules.is_empty(),
                has_dialer_proxy: parsed.dialer_proxy_count > 0,
                modified_epoch_secs,
            });
        }
    }

    found.sort_by(|a, b| {
        b.modified_epoch_secs
            .cmp(&a.modified_epoch_secs)
            .then_with(|| b.node_count.cmp(&a.node_count))
    });
    found
}

fn yaml_str(map: &Mapping, key: &str) -> Option<String> {
    match map.get(Value::String(key.into()))? {
        Value::String(s) => Some(s.clone()),
        Value::Number(n) => Some(n.to_string()),
        _ => None,
    }
}

fn yaml_u16(map: &Mapping, key: &str) -> Option<u16> {
    match map.get(Value::String(key.into()))? {
        Value::Number(n) => n.as_u64().and_then(|v| u16::try_from(v).ok()),
        Value::String(s) => s.trim().parse::<u16>().ok(),
        _ => None,
    }
}

fn is_ad_node(name: &str) -> bool {
    let lower = name.to_ascii_lowercase();
    AD_FILTERS
        .iter()
        .any(|kw| name.contains(kw) || lower.contains(&kw.to_ascii_lowercase()))
}

fn sanitize_node_name(raw: &str, source_name: &str, seen: &mut HashSet<String>) -> String {
    let base = raw.trim().replace(['\n', '\r', '"'], " ");
    if seen.insert(base.clone()) {
        return base;
    }
    let mut attempt = format!("{source_name}-{base}");
    let mut suffix = 2u32;
    while !seen.insert(attempt.clone()) {
        attempt = format!("{source_name}-{base}-{suffix}");
        suffix += 1;
    }
    attempt
}

fn serialize_mapping_lossless(map: &Mapping) -> NukaResult<String> {
    serde_yaml_ng::to_string(map)
        .map_err(|e| NukaError::Codec(format!("serialize Clash proxy entry: {e}")))
}

fn slugify_id(raw: &str) -> String {
    let mut slug: String = raw
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() {
                c.to_ascii_lowercase()
            } else {
                '-'
            }
        })
        .collect();
    while slug.contains("--") {
        slug = slug.replace("--", "-");
    }
    let trimmed = slug.trim_matches('-');
    if trimmed.is_empty() {
        "clash-profile".into()
    } else {
        trimmed.chars().take(48).collect()
    }
}

fn is_emoji_char(c: char) -> bool {
    matches!(
        c as u32,
        0x200D
            | 0x20E3
            | 0x231A..=0x231B
            | 0x23E9..=0x23FA
            | 0x25AA..=0x25FE
            | 0x2600..=0x27BF
            | 0x2B05..=0x2B55
            | 0xFE0E..=0xFE0F
            | 0x1F000..=0x1FAFF
            | 0xE0020..=0xE007F
    )
}

/// Remove emoji/symbol prefixes from a Clash node or group name and collapse extra spaces.
#[must_use]
pub fn strip_emoji_label(input: &str) -> String {
    let filtered: String = input.chars().filter(|&c| !is_emoji_char(c)).collect();
    let collapsed = filtered.split_whitespace().collect::<Vec<_>>().join(" ");
    if collapsed.is_empty() {
        input.trim().to_owned()
    } else {
        collapsed
    }
}

fn is_builtin_policy(name: &str) -> bool {
    matches!(
        name,
        "DIRECT" | "REJECT" | "REJECT-DROP" | "PASS" | "COMPATIBLE" | "GLOBAL"
    )
}

/// Strip emojis from all `proxies[].name` and `proxy-groups[].name` entries while rewriting every
/// internal reference (`dialer-proxy`, `proxy-groups[].proxies`, and `rules[]` target policies)
/// consistently without name collisions.
#[allow(clippy::too_many_lines)]
pub fn strip_emojis_from_clash_yaml(raw_yaml: &str) -> NukaResult<String> {
    let cleaned = raw_yaml.strip_prefix('\u{feff}').unwrap_or(raw_yaml);
    let mut doc: Value = serde_yaml_ng::from_str(cleaned)
        .map_err(|e| NukaError::ValidationFailed(format!("invalid Clash YAML: {e}")))?;
    let Some(root) = doc.as_mapping_mut() else {
        return Ok(cleaned.to_owned());
    };

    let mut existing_names: Vec<String> = Vec::new();
    for section in ["proxies", "proxy-groups"] {
        if let Some(seq) = root
            .get(Value::String(section.into()))
            .and_then(Value::as_sequence)
        {
            for entry in seq {
                if let Some(name) = entry.as_mapping().and_then(|m| yaml_str(m, "name")) {
                    existing_names.push(name);
                }
            }
        }
    }

    let mut used_targets: HashSet<String> = HashSet::new();
    let mut rename_map: BTreeMap<String, String> = BTreeMap::new();
    for raw_name in &existing_names {
        if rename_map.contains_key(raw_name) {
            continue;
        }
        let stripped = if is_builtin_policy(raw_name.trim()) {
            raw_name.trim().to_owned()
        } else {
            strip_emoji_label(raw_name)
        };
        let mut candidate = stripped.clone();
        let mut suffix = 2u32;
        while !used_targets.insert(candidate.clone()) {
            candidate = format!("{stripped} {suffix}");
            suffix += 1;
        }
        if candidate != *raw_name {
            rename_map.insert(raw_name.clone(), candidate);
        }
    }

    if rename_map.is_empty() {
        return Ok(cleaned.to_owned());
    }

    if let Some(seq) = root
        .get_mut(Value::String("proxies".into()))
        .and_then(Value::as_sequence_mut)
    {
        for entry in seq {
            let Some(map) = entry.as_mapping_mut() else {
                continue;
            };
            if let Some(name) = yaml_str(map, "name")
                && let Some(new_name) = rename_map.get(&name)
            {
                map.insert(
                    Value::String("name".into()),
                    Value::String(new_name.clone()),
                );
            }
            if let Some(dialer) = yaml_str(map, "dialer-proxy")
                && let Some(new_dialer) = rename_map.get(&dialer)
            {
                map.insert(
                    Value::String("dialer-proxy".into()),
                    Value::String(new_dialer.clone()),
                );
            }
        }
    }

    if let Some(seq) = root
        .get_mut(Value::String("proxy-groups".into()))
        .and_then(Value::as_sequence_mut)
    {
        for entry in seq {
            let Some(map) = entry.as_mapping_mut() else {
                continue;
            };
            if let Some(name) = yaml_str(map, "name")
                && let Some(new_name) = rename_map.get(&name)
            {
                map.insert(
                    Value::String("name".into()),
                    Value::String(new_name.clone()),
                );
            }
            if let Some(p_seq) = map
                .get_mut(Value::String("proxies".into()))
                .and_then(Value::as_sequence_mut)
            {
                for item in p_seq {
                    if let Some(s) = item.as_str()
                        && let Some(new_ref) = rename_map.get(s)
                    {
                        *item = Value::String(new_ref.clone());
                    }
                }
            }
        }
    }

    if let Some(seq) = root
        .get_mut(Value::String("rules".into()))
        .and_then(Value::as_sequence_mut)
    {
        for item in seq {
            let Some(rule) = item.as_str() else {
                continue;
            };
            let mut parts: Vec<String> = rule.split(',').map(str::to_owned).collect();
            let mut changed = false;
            for part in parts.iter_mut().skip(1) {
                let trimmed = part.trim();
                if let Some(new_ref) = rename_map.get(trimmed) {
                    *part = new_ref.clone();
                    changed = true;
                }
            }
            if changed {
                *item = Value::String(parts.join(","));
            }
        }
    }

    serde_yaml_ng::to_string(&doc)
        .map_err(|e| NukaError::Codec(format!("serialize sanitized Clash YAML: {e}")))
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn imports_flow_and_block_clash_yaml_losslessly_and_compiles_valid_yaml() {
        let dir = tempdir().expect("tempdir");
        let src_yaml = dir.path().join("verge-export.yaml");
        fs::write(
            &src_yaml,
            r#"
mixed-port: 7890
proxies:
  - { name: "剩余流量：90GB", type: ss, server: 1.1.1.1, port: 443, cipher: aes-128-gcm, password: x }
  - { name: "JP-VLESS-01", type: vless, server: jp.example.com, port: 443, uuid: "11111111-1111-1111-1111-111111111111", tls: true, reality-opts: { public-key: "pub123", short-id: "ab" } }
  - name: "US-HY2-02"
    type: hysteria2
    server: us.example.com
    port: 8443
    password: "secret"
    sni: "us.example.com"
  - name: "US-Residential-Hop"
    type: http
    server: 198.51.100.20
    port: 8080
    dialer-proxy: "JP-VLESS-01"
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "JP-VLESS-01"
      - "US-HY2-02"
      - "US-Residential-Hop"
      - DIRECT
  - name: "Media"
    type: select
    proxies:
      - "US-HY2-02"
      - "Proxy"
rules:
  - DOMAIN-SUFFIX,netflix.com,Media
  - DOMAIN,my-corp.internal,DIRECT
  - MATCH,Proxy
"#,
        )
        .expect("write src yaml");

        let policy_path = dir.path().join("policy.toml");
        let summary = import_clash_yaml_file(&policy_path, &src_yaml, Some("My Clash"), true)
            .expect("import clash yaml");

        assert_eq!(summary.imported_nodes, 3);
        assert_eq!(summary.group_count, 2);
        assert_eq!(summary.rule_count, 3);
        assert_eq!(summary.skipped_ad_nodes, 1);
        assert_eq!(summary.dialer_proxy_count, 1);
        assert_eq!(summary.profile.path, "imported/my-clash.yaml");
        assert_eq!(summary.protocols.get("vless"), Some(&1));
        assert_eq!(summary.protocols.get("hysteria2"), Some(&1));
        assert_eq!(summary.protocols.get("http"), Some(&1));

        let policy = ProxyPolicyConfig::load(&policy_path).expect("reload policy");
        assert_eq!(policy.active_profile_id.as_deref(), Some("my-clash"));
        let compiled =
            compile_policy_with_profiles(&policy, &policy_path, &[]).expect("compile runtime");
        assert!(compiled.contains("JP-VLESS-01"));
        assert!(compiled.contains("reality-opts:"));
        assert!(compiled.contains("US-HY2-02"));
        assert!(compiled.contains("dialer-proxy: JP-VLESS-01"));
        assert!(compiled.contains("DOMAIN-SUFFIX,netflix.com,Media"));
        assert!(compiled.contains("DOMAIN,my-corp.internal,DIRECT"));
        assert!(!compiled.contains("AI-Claude"));

        let reparsed: Value = serde_yaml_ng::from_str(&compiled).expect("valid compiled yaml");
        assert!(reparsed.get("proxies").is_some());
        assert!(reparsed.get("proxy-groups").is_some());
        assert!(reparsed.get("rules").is_some());
    }

    #[test]
    fn strips_emojis_across_nodes_groups_dialer_proxy_and_rules_on_import() {
        let dir = tempdir().expect("tempdir");
        let src_yaml = dir.path().join("emoji-verge.yaml");
        fs::write(
            &src_yaml,
            r#"
proxies:
  - name: "🇭🇰 HK-HY2"
    type: hysteria2
    server: hk.example.com
    port: 443
    password: "secret"
  - name: "🇺🇸 US-Hop"
    type: http
    server: 198.51.100.10
    port: 8080
    dialer-proxy: "🇭🇰 HK-HY2"
proxy-groups:
  - name: "🚀 节点选择"
    type: select
    proxies:
      - "⚡ 自动选择"
      - "🇭🇰 HK-HY2"
      - "🇺🇸 US-Hop"
      - DIRECT
  - name: "⚡ 自动选择"
    type: url-test
    proxies:
      - "🇭🇰 HK-HY2"
  - name: "🔒 国内服务"
    type: select
    proxies:
      - DIRECT
      - "🚀 节点选择"
  - name: "🐟 漏网之鱼"
    type: select
    proxies:
      - "🚀 节点选择"
      - DIRECT
rules:
  - GEOSITE,cn,🔒 国内服务
  - IP-CIDR,1.2.3.4/32,🚀 节点选择,no-resolve
  - MATCH,🐟 漏网之鱼
"#,
        )
        .expect("write emoji yaml");

        let policy_path = dir.path().join("policy.toml");
        let summary = import_clash_yaml_file(&policy_path, &src_yaml, Some("Emoji Clean"), true)
            .expect("import emoji yaml");

        assert_eq!(
            summary.groups,
            vec!["节点选择", "自动选择", "国内服务", "漏网之鱼"]
        );
        assert_eq!(summary.sample_nodes, vec!["HK-HY2", "US-Hop"]);

        let stored = fs::read_to_string(dir.path().join(&summary.profile.path)).expect("stored");
        assert!(!stored.contains('🚀'));
        assert!(!stored.contains('⚡'));
        assert!(!stored.contains('🔒'));
        assert!(!stored.contains('🐟'));
        assert!(!stored.contains("🇭🇰"));
        assert!(!stored.contains("🇺🇸"));
        assert!(stored.contains("dialer-proxy: HK-HY2"));
        assert!(stored.contains("GEOSITE,cn,国内服务"));
        assert!(stored.contains("IP-CIDR,1.2.3.4/32,节点选择,no-resolve"));
        assert!(stored.contains("MATCH,漏网之鱼"));
    }
}
