use std::collections::{BTreeMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_yaml_ng::{Mapping, Value};

use crate::compiler::{ProxyNode, compile_runtime_yaml};
use crate::model::{LocalYamlProfile, MatchType, ProxyPolicyConfig, QuickRule};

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

const BUILTIN_GROUPS: &[&str] = &[
    "PROXY",
    "AUTO",
    "DEV",
    "DIRECT",
    "REJECT",
    "AI-Claude",
    "AI-Codex",
    "AI-Gemini",
    "AI-Copilot",
    "AI-CN-Direct",
];

/// Non-secret summary of a parsed proxy node (safe for UI dropdowns & MCP responses).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyNodeSummary {
    pub name: String,
    pub proxy_type: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub dialer_proxy: Option<String>,
    pub source_profile: String,
}

/// Result of parsing a Clash / Clash Verge / Mihomo YAML file.
#[derive(Debug, Clone)]
pub struct ParsedClashYaml {
    pub nodes: Vec<ProxyNode>,
    pub skipped_ad_nodes: usize,
    pub protocols: BTreeMap<String, usize>,
    pub imported_rules: Vec<QuickRule>,
    pub dialer_proxy_count: usize,
}

/// JSON summary returned after importing a local Clash YAML profile into NukaOS policy.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ClashImportSummary {
    pub profile: LocalYamlProfile,
    pub imported_nodes: usize,
    pub skipped_ad_nodes: usize,
    pub dialer_proxy_count: usize,
    pub protocols: BTreeMap<String, usize>,
    pub imported_rules: usize,
    pub sample_nodes: Vec<String>,
}

/// Auto-detected Clash / Mihomo YAML profile discovered on the local machine.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DetectedClashProfile {
    pub client: String,
    pub file_name: String,
    pub path: PathBuf,
    pub node_count: usize,
    pub protocols: Vec<String>,
    pub has_rules: bool,
    pub has_dialer_proxy: bool,
    pub modified_epoch_secs: u64,
}

/// Parse any Clash / Clash Meta / Clash Verge / Mihomo YAML document (flow-style or block-style).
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

    let Some(proxies_seq) = root
        .get(Value::String("proxies".into()))
        .and_then(Value::as_sequence)
    else {
        return Err(NukaError::ValidationFailed(format!(
            "Clash YAML '{source_name}' has no 'proxies:' list"
        )));
    };

    let mut parsed_maps: Vec<(String, String, String, u16, Option<String>, Mapping)> = Vec::new();
    let mut skipped_ad_nodes = 0usize;
    let mut seen_names = HashSet::new();

    for entry in proxies_seq {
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
        parsed_maps.push((
            clean_name,
            proxy_type.to_ascii_lowercase(),
            server,
            port,
            dialer,
            cloned,
        ));
    }

    let valid_proxy_names: HashSet<String> =
        parsed_maps.iter().map(|(name, ..)| name.clone()).collect();
    let mut nodes = Vec::with_capacity(parsed_maps.len());
    let mut protocols: BTreeMap<String, usize> = BTreeMap::new();
    let mut dialer_proxy_count = 0usize;

    for (name, proxy_type, server, port, mut dialer, mut map) in parsed_maps {
        if let Some(ref upstream) = dialer {
            dialer_proxy_count += 1;
            let known_upstream =
                valid_proxy_names.contains(upstream) || BUILTIN_GROUPS.contains(&upstream.as_str());
            if !known_upstream {
                map.insert(
                    Value::String("dialer-proxy".into()),
                    Value::String("PROXY".into()),
                );
                dialer = Some("PROXY".into());
            }
        }
        let raw_yaml_entry = serialize_mapping_lossless(&map)?;
        *protocols.entry(proxy_type.clone()).or_insert(0) += 1;
        nodes.push(ProxyNode {
            name,
            proxy_type,
            server,
            port,
            extra_yaml_lines: Vec::new(),
            raw_yaml_entry: Some(raw_yaml_entry),
            dialer_proxy: dialer,
        });
    }

    let imported_rules = extract_rules(root, source_name);

    Ok(ParsedClashYaml {
        nodes,
        skipped_ad_nodes,
        protocols,
        imported_rules,
        dialer_proxy_count,
    })
}

/// Import a local Clash / Mihomo YAML file into `<policy_dir>/imported/` and register it in `policy.toml`.
pub fn import_clash_yaml_file(
    policy_path: &Path,
    source_yaml: &Path,
    alias: Option<&str>,
    import_rules: bool,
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
        .unwrap_or_else(|| "clash-import".into());

    let parsed = parse_clash_yaml_str(&display_name, &raw)?;
    if parsed.nodes.is_empty() {
        return Err(NukaError::ValidationFailed(format!(
            "Clash YAML '{}' contains 0 valid proxy nodes after filtering",
            source_yaml.display()
        )));
    }

    let id = slugify_id(&display_name);
    let policy_dir = policy_path.parent().unwrap_or_else(|| Path::new("."));
    let imported_dir = policy_dir.join("imported");
    fs::create_dir_all(&imported_dir)?;
    let stored_path = imported_dir.join(format!("{id}.yaml"));
    fs::write(&stored_path, raw.as_bytes())?;

    let mut policy = if policy_path.exists() {
        ProxyPolicyConfig::load(policy_path)?
    } else {
        ProxyPolicyConfig::default()
    };

    let protocols_vec: Vec<String> = parsed.protocols.keys().cloned().collect();
    let rel_or_abs = stored_path.display().to_string();
    let profile = LocalYamlProfile {
        id: id.clone(),
        name: display_name,
        path: rel_or_abs,
        enabled: true,
        node_count: parsed.nodes.len(),
        protocols: protocols_vec,
        source_hint: Some(source_yaml.display().to_string()),
    };

    policy.local_profiles.retain(|p| p.id != id);
    policy.local_profiles.push(profile.clone());

    let mut imported_rules_count = 0usize;
    if import_rules {
        let mut existing: HashSet<String> = policy
            .quick_rules
            .iter()
            .map(|r| format!("{:?}:{}", r.match_type, r.pattern.to_ascii_lowercase()))
            .collect();
        for rule in parsed.imported_rules {
            let key = format!(
                "{:?}:{}",
                rule.match_type,
                rule.pattern.to_ascii_lowercase()
            );
            if existing.insert(key) {
                policy.quick_rules.push(rule);
                imported_rules_count += 1;
            }
        }
    }

    policy.save(policy_path)?;

    let sample_nodes: Vec<String> = parsed
        .nodes
        .iter()
        .take(8)
        .map(|n| n.name.clone())
        .collect();
    Ok(ClashImportSummary {
        profile,
        imported_nodes: parsed.nodes.len(),
        skipped_ad_nodes: parsed.skipped_ad_nodes,
        dialer_proxy_count: parsed.dialer_proxy_count,
        protocols: parsed.protocols,
        imported_rules: imported_rules_count,
        sample_nodes,
    })
}

/// Load & deduplicate all sanitized proxy nodes from enabled `[[local_profiles]]` in `policy`.
pub fn load_nodes_from_policy(
    policy: &ProxyPolicyConfig,
    policy_path: &Path,
) -> NukaResult<(Vec<ProxyNode>, Vec<ProxyNodeSummary>)> {
    let policy_dir = policy_path.parent().unwrap_or_else(|| Path::new("."));
    let mut nodes = Vec::new();
    let mut summaries = Vec::new();
    let mut seen_names = HashSet::new();

    for profile in &policy.local_profiles {
        if !profile.enabled {
            continue;
        }
        let raw_path = PathBuf::from(&profile.path);
        let resolved = if raw_path.is_absolute() {
            raw_path
        } else {
            policy_dir.join(raw_path)
        };
        let Ok(raw_yaml) = fs::read_to_string(&resolved) else {
            continue;
        };
        let Ok(parsed) = parse_clash_yaml_str(&profile.name, &raw_yaml) else {
            continue;
        };
        for mut node in parsed.nodes {
            let unique = sanitize_node_name(&node.name, &profile.id, &mut seen_names);
            if unique != node.name {
                node.name.clone_from(&unique);
                if let Some(ref raw) = node.raw_yaml_entry
                    && let Ok(mut map) = serde_yaml_ng::from_str::<Mapping>(raw)
                {
                    map.insert(Value::String("name".into()), Value::String(unique));
                    if let Ok(updated) = serialize_mapping_lossless(&map) {
                        node.raw_yaml_entry = Some(updated);
                    }
                }
            }
            summaries.push(ProxyNodeSummary {
                name: node.name.clone(),
                proxy_type: node.proxy_type.clone(),
                dialer_proxy: node.dialer_proxy.clone(),
                source_profile: profile.name.clone(),
            });
            nodes.push(node);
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

/// Compile `policy` together with all enabled `[[local_profiles]]` YAML nodes into Mihomo `runtime.yaml`.
pub fn compile_policy_with_profiles(
    policy: &ProxyPolicyConfig,
    policy_path: &Path,
    extra_nodes: &[ProxyNode],
) -> NukaResult<String> {
    let (mut nodes, _) = load_nodes_from_policy(policy, policy_path)?;
    nodes.extend(extra_nodes.iter().cloned());
    compile_runtime_yaml(policy, &nodes)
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
            if meta.len() < 256 || meta.len() > 8 * 1024 * 1024 {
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
            if parsed.nodes.is_empty() {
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
                protocols: parsed.protocols.keys().cloned().collect(),
                has_rules: !parsed.imported_rules.is_empty(),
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

fn extract_rules(root: &Mapping, source_name: &str) -> Vec<QuickRule> {
    let Some(rules_seq) = root
        .get(Value::String("rules".into()))
        .and_then(Value::as_sequence)
    else {
        return Vec::new();
    };
    let mut out = Vec::new();
    let slug = slugify_id(source_name);
    for (idx, item) in rules_seq.iter().enumerate() {
        let Some(raw) = item.as_str() else {
            continue;
        };
        let parts: Vec<&str> = raw.split(',').map(str::trim).collect();
        if parts.len() < 3 {
            continue;
        }
        let match_type = match parts[0].to_ascii_uppercase().as_str() {
            "DOMAIN" => MatchType::Domain,
            "DOMAIN-SUFFIX" => MatchType::DomainSuffix,
            "DOMAIN-KEYWORD" => MatchType::DomainKeyword,
            "IP-CIDR" => MatchType::IpCidr,
            "PROCESS-NAME" => MatchType::ProcessName,
            _ => continue,
        };
        let pattern = parts[1];
        if pattern.is_empty() || pattern.contains('\n') || pattern.contains('\r') {
            continue;
        }
        let target_raw = parts[2];
        let target_policy = normalize_rule_target(target_raw);
        out.push(QuickRule {
            id: format!("imp-{slug}-{}", idx + 1),
            enabled: true,
            match_type,
            pattern: pattern.to_owned(),
            target_policy,
            comment: Some(format!("Imported from {source_name}")),
        });
        if out.len() >= 120 {
            break;
        }
    }
    out
}

fn normalize_rule_target(raw: &str) -> String {
    let upper = raw.trim().to_ascii_uppercase();
    if upper == "DIRECT" || upper.contains("直连") || upper.contains("国内") {
        "DIRECT".into()
    } else if upper == "REJECT" || upper.contains("广告") || upper.contains("拦截") {
        "REJECT".into()
    } else if BUILTIN_GROUPS.contains(&raw.trim()) {
        raw.trim().to_owned()
    } else {
        "PROXY".into()
    }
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
    dialer-proxy: "Legacy-Group-Name"
rules:
  - DOMAIN-SUFFIX,anthropic.com,PROXY
  - DOMAIN,my-corp.internal,DIRECT
"#,
        )
        .expect("write src yaml");

        let policy_path = dir.path().join("policy.toml");
        let summary = import_clash_yaml_file(&policy_path, &src_yaml, Some("My Clash"), true)
            .expect("import clash yaml");

        assert_eq!(summary.imported_nodes, 3);
        assert_eq!(summary.skipped_ad_nodes, 1);
        assert_eq!(summary.dialer_proxy_count, 1);
        assert_eq!(summary.imported_rules, 2);
        assert_eq!(summary.protocols.get("vless"), Some(&1));
        assert_eq!(summary.protocols.get("hysteria2"), Some(&1));
        assert_eq!(summary.protocols.get("http"), Some(&1));

        let policy = ProxyPolicyConfig::load(&policy_path).expect("reload policy");
        let compiled =
            compile_policy_with_profiles(&policy, &policy_path, &[]).expect("compile runtime");
        assert!(compiled.contains("JP-VLESS-01"));
        assert!(compiled.contains("reality-opts:"));
        assert!(compiled.contains("US-HY2-02"));
        assert!(compiled.contains("dialer-proxy: PROXY"));
        assert!(compiled.contains("DOMAIN,my-corp.internal,DIRECT"));

        // Compiled runtime.yaml MUST be 100% valid YAML!
        let reparsed: Value = serde_yaml_ng::from_str(&compiled).expect("valid compiled yaml");
        assert!(reparsed.get("proxies").is_some());
        assert!(reparsed.get("proxy-groups").is_some());
        assert!(reparsed.get("rules").is_some());
    }
}
