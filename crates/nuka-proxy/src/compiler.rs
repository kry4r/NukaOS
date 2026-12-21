use std::collections::HashSet;
use std::fmt::Write as _;
use std::hash::BuildHasher;

use nuka_core::{NukaError, NukaResult};
use serde::{Deserialize, Serialize};
use serde_yaml_ng::{Mapping, Value};

use crate::model::{ProxyChain, ProxyPolicyConfig};

const AD_FILTERS: &[&str] = &[
    "剩余流量",
    "套餐到期",
    "到期时间",
    "官网",
    "最新网址",
    "expire",
    "traffic",
    "reset",
];

/// Route exclusions preventing TUN conflicts with LAN, Docker/Podman bridges, and Tailscale.
pub const MANDATORY_TUN_EXCLUDES: &[&str] = &[
    "192.168.0.0/16",
    "10.0.0.0/8",
    "172.16.0.0/12",
    "100.64.0.0/10",
    "fc00::/7",
];

/// A sanitized outbound proxy node ready for Mihomo `proxies:` emission.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProxyNode {
    pub name: String,
    pub proxy_type: String,
    pub server: String,
    pub port: u16,
    #[serde(default)]
    pub extra_yaml_lines: Vec<String>,
    /// Optional lossless YAML mapping (without leading `- `) imported from Clash/Mihomo YAML.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub raw_yaml_entry: Option<String>,
    /// Optional upstream `dialer-proxy` hop declared on an imported chained node.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub dialer_proxy: Option<String>,
}

/// Filter informational/ad pseudo-nodes and deterministically deduplicate names across subscriptions.
#[must_use]
pub fn sanitize_and_dedupe_nodes<S: BuildHasher>(
    source_name: &str,
    candidates: &[ProxyNode],
    extra_excludes: &[String],
    seen_names: &mut HashSet<String, S>,
) -> Vec<ProxyNode> {
    let mut out = Vec::new();
    for node in candidates {
        let lower = node.name.to_ascii_lowercase();
        let is_ad = AD_FILTERS
            .iter()
            .any(|kw| node.name.contains(kw) || lower.contains(&kw.to_ascii_lowercase()))
            || extra_excludes
                .iter()
                .any(|kw| !kw.is_empty() && lower.contains(&kw.to_ascii_lowercase()));
        if is_ad || node.name.trim().is_empty() || node.server.trim().is_empty() || node.port == 0 {
            continue;
        }

        let mut clean = node.clone();
        let base_name = node.name.trim().replace(['\n', '\r', '"'], " ");
        let unique_name = if seen_names.insert(base_name.clone()) {
            base_name
        } else {
            let mut attempt = format!("{source_name}-{base_name}");
            let mut suffix = 2u32;
            while !seen_names.insert(attempt.clone()) {
                attempt = format!("{source_name}-{base_name}-{suffix}");
                suffix += 1;
            }
            attempt
        };
        if unique_name != clean.name
            && let Some(raw) = &clean.raw_yaml_entry
            && let Ok(mut map) = serde_yaml_ng::from_str::<Mapping>(raw)
        {
            map.insert(
                Value::String("name".into()),
                Value::String(unique_name.clone()),
            );
            if let Ok(updated) = serde_yaml_ng::to_string(&map) {
                clean.raw_yaml_entry = Some(updated);
            }
        }
        clean.name = unique_name;
        out.push(clean);
    }
    out
}

/// Losslessly compile an active Clash / Mihomo YAML profile by overlaying NukaOS core runtime
/// settings (`external-controller-unix`, `mode`, `mixed-port`, `allow-lan`, `ipv6`, `tun`,
/// and any optional user `quick_rules` / `chains`) while keeping the YAML's own `proxies`,
/// `proxy-providers`, `proxy-groups`, `rule-providers`, `rules`, `dns`, `sniffer`, and `hosts` intact.
#[allow(clippy::too_many_lines)]
pub fn compile_from_active_yaml(
    policy: &ProxyPolicyConfig,
    active_yaml: &str,
    extra_nodes: &[ProxyNode],
) -> NukaResult<String> {
    policy.validate()?;

    let cleaned = active_yaml.strip_prefix('\u{feff}').unwrap_or(active_yaml);
    let mut doc: Value = serde_yaml_ng::from_str(cleaned)
        .map_err(|e| NukaError::ValidationFailed(format!("parse active Clash YAML: {e}")))?;
    let Some(root) = doc.as_mapping_mut() else {
        return Err(NukaError::ValidationFailed(
            "active Clash YAML root must be a YAML mapping".into(),
        ));
    };

    // 1. Core runtime knobs managed by Nuka Settings
    root.insert(
        Value::String("mixed-port".into()),
        Value::Number(policy.mixed_port.into()),
    );
    root.insert(
        Value::String("allow-lan".into()),
        Value::Bool(policy.allow_lan),
    );
    root.insert(Value::String("ipv6".into()), Value::Bool(policy.ipv6));
    root.insert(
        Value::String("mode".into()),
        Value::String(policy.mode.as_str().to_owned()),
    );
    root.insert(
        Value::String("log-level".into()),
        Value::String(policy.log_level.clone()),
    );
    root.insert(Value::String("unified-delay".into()), Value::Bool(true));
    root.insert(Value::String("tcp-concurrent".into()), Value::Bool(true));
    root.insert(
        Value::String("find-process-mode".into()),
        Value::String("strict".into()),
    );
    // Secure local UDS control plane only (remove any insecure TCP external-controller)
    root.remove(Value::String("external-controller".into()));
    root.insert(
        Value::String("external-controller-unix".into()),
        Value::String(policy.uds_path.clone()),
    );

    // 2. Preserve YAML's own `dns:` if present; ensure `dns.enable = true` when TUN is active
    let dns_key = Value::String("dns".into());
    if let Some(dns_map) = root.get_mut(&dns_key).and_then(Value::as_mapping_mut) {
        if policy.tun_enabled {
            dns_map.insert(Value::String("enable".into()), Value::Bool(true));
        }
    } else {
        root.insert(dns_key, default_dns_value(policy.ipv6));
    }

    // 3. Merge TUN configuration + mandatory LAN/Docker/Tailscale exclusions
    let tun_key = Value::String("tun".into());
    let mut tun_map = root
        .get(&tun_key)
        .and_then(Value::as_mapping)
        .cloned()
        .unwrap_or_default();
    tun_map.insert(
        Value::String("enable".into()),
        Value::Bool(policy.tun_enabled),
    );
    tun_map
        .entry(Value::String("device".into()))
        .or_insert_with(|| Value::String("nuka-tun0".into()));
    tun_map.insert(
        Value::String("stack".into()),
        Value::String(policy.tun_stack.clone()),
    );
    tun_map
        .entry(Value::String("mtu".into()))
        .or_insert_with(|| Value::Number(1500.into()));
    tun_map
        .entry(Value::String("gso".into()))
        .or_insert(Value::Bool(false));
    tun_map.insert(Value::String("auto-route".into()), Value::Bool(true));
    tun_map.insert(Value::String("auto-redirect".into()), Value::Bool(true));
    tun_map.insert(
        Value::String("auto-detect-interface".into()),
        Value::Bool(true),
    );
    tun_map.insert(Value::String("strict-route".into()), Value::Bool(true));
    tun_map
        .entry(Value::String("dns-hijack".into()))
        .or_insert_with(|| {
            Value::Sequence(vec![
                Value::String("any:53".into()),
                Value::String("tcp://any:53".into()),
            ])
        });
    let excl_key = Value::String("route-exclude-address".into());
    let mut excludes = tun_map
        .get(&excl_key)
        .and_then(Value::as_sequence)
        .cloned()
        .unwrap_or_default();
    for cidr in MANDATORY_TUN_EXCLUDES {
        let entry = Value::String((*cidr).to_owned());
        if !excludes.contains(&entry) {
            excludes.push(entry);
        }
    }
    tun_map.insert(excl_key, Value::Sequence(excludes));
    root.insert(tun_key, Value::Mapping(tun_map));

    // 4. Append any optional extra nodes or user-configured chains to `proxies:` without touching YAML entries
    let enabled_chains: Vec<&ProxyChain> = policy.chains.iter().filter(|c| c.enabled).collect();
    if !extra_nodes.is_empty() || !enabled_chains.is_empty() {
        let proxies_key = Value::String("proxies".into());
        let mut proxies_seq = root
            .get(&proxies_key)
            .and_then(Value::as_sequence)
            .cloned()
            .unwrap_or_default();
        let mut existing_names: HashSet<String> = proxies_seq
            .iter()
            .filter_map(|v| {
                v.as_mapping()
                    .and_then(|m| m.get(Value::String("name".into())))
                    .and_then(Value::as_str)
                    .map(str::to_owned)
            })
            .collect();
        for node in extra_nodes {
            if !existing_names.insert(node.name.clone()) {
                continue;
            }
            if let Some(raw) = &node.raw_yaml_entry
                && let Ok(val) = serde_yaml_ng::from_str::<Value>(raw)
            {
                proxies_seq.push(val);
            } else {
                proxies_seq.push(proxy_node_to_yaml(node));
            }
        }
        for chain in &enabled_chains {
            if existing_names.insert(chain.name.clone()) {
                proxies_seq.push(chain_to_yaml(chain));
            }
        }
        root.insert(proxies_key, Value::Sequence(proxies_seq));
    }

    // 5. Ensure at least one valid proxy-group if the YAML only supplied `proxies:` with no `proxy-groups:`
    let groups_key = Value::String("proxy-groups".into());
    if !root.contains_key(&groups_key) {
        let node_names: Vec<Value> = root
            .get(Value::String("proxies".into()))
            .and_then(Value::as_sequence)
            .map(|seq| {
                seq.iter()
                    .filter_map(|v| {
                        v.as_mapping()
                            .and_then(|m| m.get(Value::String("name".into())))
                            .and_then(Value::as_str)
                            .map(|s| Value::String(s.to_owned()))
                    })
                    .collect()
            })
            .unwrap_or_default();
        let mut group_proxies = vec![Value::String("DIRECT".into())];
        group_proxies.extend(node_names);
        let mut default_group = Mapping::new();
        default_group.insert(Value::String("name".into()), Value::String("PROXY".into()));
        default_group.insert(Value::String("type".into()), Value::String("select".into()));
        default_group.insert(
            Value::String("proxies".into()),
            Value::Sequence(group_proxies),
        );
        root.insert(
            groups_key,
            Value::Sequence(vec![Value::Mapping(default_group)]),
        );
    }

    // 6. Prepend persistent direct-bypass presets + user `quick_rules` before the YAML's own `rules:`
    let mut top_rules = policy.direct_presets.to_mihomo_rules()?;
    for rule in policy.quick_rules.iter().filter(|r| r.enabled) {
        top_rules.push(rule.to_mihomo_rule()?);
    }

    let rules_key = Value::String("rules".into());
    if !top_rules.is_empty() || !root.contains_key(&rules_key) {
        let existing_rules = root
            .get(&rules_key)
            .and_then(Value::as_sequence)
            .cloned()
            .unwrap_or_else(|| vec![Value::String("MATCH,PROXY".into())]);
        let mut merged = Vec::with_capacity(top_rules.len() + existing_rules.len());
        for rule in top_rules {
            merged.push(Value::String(rule));
        }
        merged.extend(existing_rules);
        root.insert(rules_key, Value::Sequence(merged));
    }

    let rendered = serde_yaml_ng::to_string(&doc)
        .map_err(|e| NukaError::Codec(format!("serialize compiled Mihomo runtime.yaml: {e}")))?;
    Ok(format!(
        "# Auto-generated by nuka-proxy from active Clash YAML — DO NOT EDIT MANUALLY\n{rendered}"
    ))
}

/// Compile standalone baseline Mihomo `runtime.yaml` when no Clash YAML profile is imported yet,
/// or from an explicit slice of `ProxyNode`s. Zero hardcoded AI groups.
pub fn compile_runtime_yaml(policy: &ProxyPolicyConfig, nodes: &[ProxyNode]) -> NukaResult<String> {
    policy.validate()?;

    let mut out = String::with_capacity(4096);
    writeln!(out, "# Auto-generated by nuka-proxy — DO NOT EDIT MANUALLY").ok();
    writeln!(out, "mixed-port: {}", policy.mixed_port).ok();
    writeln!(out, "allow-lan: {}", policy.allow_lan).ok();
    writeln!(out, "ipv6: {}", policy.ipv6).ok();
    writeln!(out, "mode: {}", policy.mode.as_str()).ok();
    writeln!(out, "log-level: {}", policy.log_level).ok();
    writeln!(out, "unified-delay: true").ok();
    writeln!(out, "tcp-concurrent: true").ok();
    writeln!(out, "find-process-mode: strict").ok();
    writeln!(out, "external-controller-unix: {}", policy.uds_path).ok();
    writeln!(out).ok();

    write_dns_section(&mut out, policy.ipv6);
    write_tun_section(&mut out, policy.tun_enabled, &policy.tun_stack);
    write_proxies_and_groups(&mut out, policy, nodes);
    write_rules_section(
        &mut out,
        policy,
        !nodes.is_empty() || !policy.chains.is_empty(),
    )?;

    Ok(out)
}

fn default_dns_value(ipv6: bool) -> Value {
    let mut s = String::new();
    write_dns_section(&mut s, ipv6);
    let full: Value = serde_yaml_ng::from_str(&s).unwrap_or(Value::Null);
    full.as_mapping()
        .and_then(|m| m.get(Value::String("dns".into())).cloned())
        .unwrap_or(Value::Null)
}

fn proxy_node_to_yaml(node: &ProxyNode) -> Value {
    let mut map = Mapping::new();
    map.insert(
        Value::String("name".into()),
        Value::String(node.name.clone()),
    );
    map.insert(
        Value::String("type".into()),
        Value::String(node.proxy_type.clone()),
    );
    map.insert(
        Value::String("server".into()),
        Value::String(node.server.clone()),
    );
    map.insert(
        Value::String("port".into()),
        Value::Number(node.port.into()),
    );
    if let Some(d) = &node.dialer_proxy {
        map.insert(
            Value::String("dialer-proxy".into()),
            Value::String(d.clone()),
        );
    }
    merge_extra_yaml_lines(&mut map, &node.extra_yaml_lines);
    Value::Mapping(map)
}

fn chain_to_yaml(chain: &ProxyChain) -> Value {
    let mut map = Mapping::new();
    map.insert(
        Value::String("name".into()),
        Value::String(chain.name.clone()),
    );
    map.insert(
        Value::String("type".into()),
        Value::String(chain.exit_type.trim().to_owned()),
    );
    map.insert(
        Value::String("server".into()),
        Value::String(chain.exit_server.trim().to_owned()),
    );
    map.insert(
        Value::String("port".into()),
        Value::Number(chain.exit_port.into()),
    );
    if let Some(u) = &chain.exit_username {
        map.insert(Value::String("username".into()), Value::String(u.clone()));
    }
    if let Some(p) = &chain.exit_password {
        map.insert(Value::String("password".into()), Value::String(p.clone()));
    }
    if let Some(c) = &chain.exit_cipher {
        map.insert(
            Value::String("cipher".into()),
            Value::String(c.trim().to_owned()),
        );
    }
    if chain.exit_tls {
        map.insert(Value::String("tls".into()), Value::Bool(true));
    }
    map.insert(Value::String("udp".into()), Value::Bool(chain.exit_udp));
    map.insert(
        Value::String("dialer-proxy".into()),
        Value::String(chain.entry_proxy.clone()),
    );
    merge_extra_yaml_lines(&mut map, &chain.extra_yaml_lines);
    Value::Mapping(map)
}

fn merge_extra_yaml_lines(map: &mut Mapping, lines: &[String]) {
    if lines.is_empty() {
        return;
    }
    let joined = lines
        .iter()
        .map(|l| l.trim())
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
        .collect::<Vec<_>>()
        .join("\n");
    if joined.is_empty() {
        return;
    }
    if let Ok(Value::Mapping(extra)) = serde_yaml_ng::from_str::<Value>(&joined) {
        for (k, v) in extra {
            if !matches!(k.as_str(), Some("name" | "type" | "server" | "port")) {
                map.insert(k, v);
            }
        }
    }
}

fn write_dns_section(out: &mut String, ipv6: bool) {
    writeln!(
        out,
        "dns:\n\
         \x20\x20enable: true\n\
         \x20\x20listen: 127.0.0.1:1053\n\
         \x20\x20ipv6: {ipv6}\n\
         \x20\x20enhanced-mode: fake-ip\n\
         \x20\x20fake-ip-range: 198.18.0.1/16\n\
         \x20\x20fake-ip-filter:\n\
         \x20\x20\x20\x20- \"+.lan\"\n\
         \x20\x20\x20\x20- \"+.local\"\n\
         \x20\x20\x20\x20- \"+.localhost\"\n\
         \x20\x20\x20\x20- \"time.*.com\"\n\
         \x20\x20\x20\x20- \"ntp.*.com\"\n\
         \x20\x20\x20\x20- \"+.tailscale.com\"\n\
         \x20\x20\x20\x20- \"+.ts.net\"\n\
         \x20\x20default-nameserver:\n\
         \x20\x20\x20\x20- 223.5.5.5\n\
         \x20\x20\x20\x20- 119.29.29.29\n\
         \x20\x20nameserver:\n\
         \x20\x20\x20\x20- https://dns.alidns.com/dns-query\n\
         \x20\x20\x20\x20- https://doh.pub/dns-query\n"
    )
    .ok();
}

fn write_tun_section(out: &mut String, tun_enabled: bool, tun_stack: &str) {
    writeln!(out, "tun:").ok();
    writeln!(out, "  enable: {tun_enabled}").ok();
    writeln!(out, "  device: nuka-tun0").ok();
    writeln!(out, "  stack: {tun_stack}").ok();
    writeln!(out, "  auto-route: true").ok();
    writeln!(out, "  auto-redirect: true").ok();
    writeln!(out, "  auto-detect-interface: true").ok();
    writeln!(out, "  strict-route: true").ok();
    writeln!(out, "  gso: false").ok();
    writeln!(out, "  dns-hijack:").ok();
    writeln!(out, "    - any:53").ok();
    writeln!(out, "    - tcp://any:53").ok();
    writeln!(out, "  route-exclude-address:").ok();
    for cidr in MANDATORY_TUN_EXCLUDES {
        writeln!(out, "    - {cidr}").ok();
    }
    writeln!(out).ok();
}

fn write_proxies_and_groups(out: &mut String, policy: &ProxyPolicyConfig, nodes: &[ProxyNode]) {
    let enabled_chains: Vec<&ProxyChain> = policy.chains.iter().filter(|c| c.enabled).collect();
    if nodes.is_empty() && enabled_chains.is_empty() {
        writeln!(out, "proxies: []").ok();
    } else {
        writeln!(out, "proxies:").ok();
        let mut emitted_names = HashSet::new();
        for node in nodes {
            if !emitted_names.insert(node.name.clone()) {
                continue;
            }
            if let Some(raw_yaml) = &node.raw_yaml_entry {
                write_lossless_proxy_entry(out, raw_yaml);
            } else {
                writeln!(out, "  - name: \"{}\"", escape_yaml_str(&node.name)).ok();
                writeln!(out, "    type: \"{}\"", escape_yaml_str(&node.proxy_type)).ok();
                writeln!(out, "    server: \"{}\"", escape_yaml_str(&node.server)).ok();
                writeln!(out, "    port: {}", node.port).ok();
                for line in &node.extra_yaml_lines {
                    writeln!(out, "    {}", line.trim()).ok();
                }
            }
        }
        for chain in &enabled_chains {
            if emitted_names.insert(chain.name.clone()) {
                write_chain_proxy_entry(out, chain);
            }
        }
    }
    writeln!(out).ok();

    let mut all_node_names: Vec<String> = enabled_chains.iter().map(|c| c.name.clone()).collect();
    all_node_names.extend(nodes.iter().map(|n| n.name.clone()));

    let auto_candidates: Vec<String> = nodes
        .iter()
        .filter(|n| n.dialer_proxy.is_none())
        .map(|n| n.name.clone())
        .collect();

    writeln!(out, "proxy-groups:").ok();
    if all_node_names.is_empty() {
        write_select_group(out, "PROXY", &["DIRECT"], &[]);
    } else {
        write_select_group(out, "PROXY", &["AUTO", "DIRECT"], &all_node_names);
        write_url_test_group(out, "AUTO", &auto_candidates);
    }
    writeln!(out).ok();
}

fn write_lossless_proxy_entry(out: &mut String, raw_yaml: &str) {
    let mut first = true;
    for line in raw_yaml.lines() {
        if line.trim().is_empty() || line.trim() == "---" {
            continue;
        }
        if first {
            writeln!(out, "  - {line}").ok();
            first = false;
        } else {
            writeln!(out, "    {line}").ok();
        }
    }
}

fn write_chain_proxy_entry(out: &mut String, chain: &ProxyChain) {
    writeln!(out, "  - name: \"{}\"", escape_yaml_str(&chain.name)).ok();
    writeln!(
        out,
        "    type: \"{}\"",
        escape_yaml_str(chain.exit_type.trim())
    )
    .ok();
    writeln!(
        out,
        "    server: \"{}\"",
        escape_yaml_str(chain.exit_server.trim())
    )
    .ok();
    writeln!(out, "    port: {}", chain.exit_port).ok();
    if let Some(user) = &chain.exit_username {
        writeln!(out, "    username: \"{}\"", escape_yaml_str(user)).ok();
    }
    if let Some(pass) = &chain.exit_password {
        writeln!(out, "    password: \"{}\"", escape_yaml_str(pass)).ok();
    }
    if let Some(cipher) = &chain.exit_cipher {
        writeln!(out, "    cipher: \"{}\"", escape_yaml_str(cipher.trim())).ok();
    }
    if chain.exit_tls {
        writeln!(out, "    tls: true").ok();
    }
    writeln!(out, "    udp: {}", chain.exit_udp).ok();
    writeln!(
        out,
        "    dialer-proxy: \"{}\"",
        escape_yaml_str(&chain.entry_proxy)
    )
    .ok();
    for line in &chain.extra_yaml_lines {
        writeln!(out, "    {}", line.trim()).ok();
    }
}

fn write_rules_section(
    out: &mut String,
    policy: &ProxyPolicyConfig,
    has_proxies: bool,
) -> NukaResult<()> {
    writeln!(out, "rules:").ok();

    for rule in policy.direct_presets.to_mihomo_rules()? {
        writeln!(out, "  - {rule}").ok();
    }

    for rule in &policy.quick_rules {
        if rule.enabled {
            let line = rule.to_mihomo_rule()?;
            writeln!(out, "  - {line}").ok();
        }
    }

    if has_proxies {
        writeln!(out, "  - MATCH,PROXY").ok();
    } else {
        writeln!(out, "  - MATCH,DIRECT").ok();
    }
    Ok(())
}

fn write_select_group(out: &mut String, name: &str, builtins: &[&str], nodes: &[String]) {
    writeln!(out, "  - name: \"{}\"", escape_yaml_str(name)).ok();
    writeln!(out, "    type: select").ok();
    writeln!(out, "    proxies:").ok();
    let mut written = HashSet::new();
    for b in builtins {
        if written.insert((*b).to_owned()) {
            writeln!(out, "      - {b}").ok();
        }
    }
    for n in nodes {
        if written.insert(n.clone()) {
            writeln!(out, "      - \"{}\"", escape_yaml_str(n)).ok();
        }
    }
}

fn write_url_test_group(out: &mut String, name: &str, nodes: &[String]) {
    writeln!(out, "  - name: \"{}\"", escape_yaml_str(name)).ok();
    writeln!(out, "    type: url-test").ok();
    writeln!(out, "    url: https://www.gstatic.com/generate_204").ok();
    writeln!(out, "    interval: 300").ok();
    writeln!(out, "    tolerance: 50").ok();
    writeln!(out, "    proxies:").ok();
    if nodes.is_empty() {
        writeln!(out, "      - DIRECT").ok();
    } else {
        for n in nodes {
            writeln!(out, "      - \"{}\"", escape_yaml_str(n)).ok();
        }
    }
}

fn escape_yaml_str(s: &str) -> String {
    s.replace('\\', "\\\\").replace('"', "\\\"")
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::{MatchType, QuickRule};

    #[test]
    fn sanitizes_ads_and_deduplicates_across_subscriptions() {
        let raw = vec![
            ProxyNode {
                name: "剩余流量：88GB".into(),
                proxy_type: "ss".into(),
                server: "1.1.1.1".into(),
                port: 443,
                extra_yaml_lines: vec![],
                raw_yaml_entry: None,
                dialer_proxy: None,
            },
            ProxyNode {
                name: "Tokyo-01".into(),
                proxy_type: "trojan".into(),
                server: "jp1.example.com".into(),
                port: 443,
                extra_yaml_lines: vec![],
                raw_yaml_entry: None,
                dialer_proxy: None,
            },
        ];
        let mut seen = HashSet::new();
        let first = sanitize_and_dedupe_nodes("subA", &raw, &[], &mut seen);
        let second = sanitize_and_dedupe_nodes("subB", &raw, &[], &mut seen);
        assert_eq!(first.len(), 1);
        assert_eq!(first[0].name, "Tokyo-01");
        assert_eq!(second.len(), 1);
        assert_eq!(second[0].name, "subB-Tokyo-01");
    }

    #[test]
    fn preserves_clash_yaml_groups_rules_and_dns_losslessly_with_zero_hardcoded_ai_groups() {
        let mut policy = ProxyPolicyConfig::default();
        policy.quick_rules.push(QuickRule {
            id: "r-corp".into(),
            enabled: true,
            match_type: MatchType::DomainSuffix,
            pattern: "corp.internal".into(),
            target_policy: "DIRECT".into(),
            comment: None,
        });

        let user_yaml = r#"
port: 7890
external-controller: 0.0.0.0:9090
dns:
  enable: false
  nameserver:
    - 1.1.1.1
proxies:
  - name: "HK-IEPL-01"
    type: vless
    server: hk.example.com
    port: 443
    uuid: "11111111-1111-1111-1111-111111111111"
    reality-opts:
      public-key: "pub123"
proxy-groups:
  - name: "MyProxy"
    type: select
    proxies:
      - "HK-IEPL-01"
      - DIRECT
  - name: "Streaming"
    type: select
    proxies:
      - "HK-IEPL-01"
rules:
  - DOMAIN-SUFFIX,netflix.com,Streaming
  - MATCH,MyProxy
"#;

        let compiled = compile_from_active_yaml(&policy, user_yaml, &[]).expect("compile yaml");
        assert!(compiled.contains("external-controller-unix: /run/nuka-proxy/mihomo.sock"));
        assert!(!compiled.contains("0.0.0.0:9090"));
        assert!(!compiled.contains("AI-Claude"));
        assert!(!compiled.contains("AI-Codex"));
        assert!(compiled.contains("MyProxy"));
        assert!(compiled.contains("Streaming"));
        assert!(compiled.contains("reality-opts:"));
        assert!(compiled.contains("172.16.0.0/12"));
        assert!(compiled.contains("100.64.0.0/10"));

        let corp_idx = compiled
            .find("DOMAIN-SUFFIX,corp.internal,DIRECT")
            .expect("override rule prepended");
        let netflix_idx = compiled
            .find("DOMAIN-SUFFIX,netflix.com,Streaming")
            .expect("yaml rule preserved");
        assert!(corp_idx < netflix_idx);

        // Issue #6: DirectBypassPresets prepend remote desktop P2P & intranet rules above subscription rules
        let mut preset_policy = policy.clone();
        preset_policy.direct_presets.remote_desktop_p2p = true;
        preset_policy
            .direct_presets
            .intranet_domain_suffixes
            .push("intra.company.cn".into());
        preset_policy
            .direct_presets
            .direct_process_names
            .push("my-custom-vpn".into());
        let with_presets =
            compile_from_active_yaml(&preset_policy, user_yaml, &[]).expect("compile presets");
        let uuyc_idx = with_presets
            .find("PROCESS-NAME,uuyc,DIRECT")
            .expect("uuyc direct");
        let sunshine_idx = with_presets
            .find("PROCESS-NAME,sunshine,DIRECT")
            .expect("sunshine direct");
        let rustdesk_idx = with_presets
            .find("PROCESS-NAME,rustdesk,DIRECT")
            .expect("rustdesk direct");
        let intra_idx = with_presets
            .find("DOMAIN-SUFFIX,intra.company.cn,DIRECT")
            .expect("intranet direct");
        let match_idx = with_presets.find("MATCH,MyProxy").expect("fallback match");
        assert!(uuyc_idx < match_idx);
        assert!(sunshine_idx < match_idx);
        assert!(rustdesk_idx < match_idx);
        assert!(intra_idx < match_idx);

        // Must parse back cleanly as valid YAML with TUN-required DNS enabled
        let doc: Value = serde_yaml_ng::from_str(&compiled).expect("valid yaml");
        assert_eq!(doc["dns"]["enable"].as_bool(), Some(true));
        assert_eq!(doc["tun"]["enable"].as_bool(), Some(true));
    }

    #[test]
    fn compiles_chained_dialer_proxy_and_rejects_cycles() {
        let mut policy = ProxyPolicyConfig::default();
        policy.chains.push(ProxyChain {
            id: "us-res".into(),
            name: "Chain-US-Clean".into(),
            enabled: true,
            entry_proxy: "HK-IEPL-01".into(),
            exit_type: "socks5".into(),
            exit_server: "198.51.100.42".into(),
            exit_port: 1080,
            exit_username: Some("uka".into()),
            exit_password: Some("s3cr3t".into()),
            exit_cipher: None,
            exit_tls: false,
            exit_udp: true,
            extra_yaml_lines: Vec::new(),
        });

        let yaml = compile_runtime_yaml(&policy, &[]).expect("compile chain");
        assert!(yaml.contains("dialer-proxy: \"HK-IEPL-01\""));
        assert!(!yaml.contains("AI-Claude"));

        // Cycle detection: A -> B -> A must fail validation
        let mut cyclic = ProxyPolicyConfig::default();
        cyclic.chains.push(ProxyChain {
            id: "c1".into(),
            name: "Hop-A".into(),
            enabled: true,
            entry_proxy: "Hop-B".into(),
            exit_type: "socks5".into(),
            exit_server: "1.1.1.1".into(),
            exit_port: 1080,
            exit_username: None,
            exit_password: None,
            exit_cipher: None,
            exit_tls: false,
            exit_udp: true,
            extra_yaml_lines: Vec::new(),
        });
        cyclic.chains.push(ProxyChain {
            id: "c2".into(),
            name: "Hop-B".into(),
            enabled: true,
            entry_proxy: "Hop-A".into(),
            exit_type: "socks5".into(),
            exit_server: "2.2.2.2".into(),
            exit_port: 1080,
            exit_username: None,
            exit_password: None,
            exit_cipher: None,
            exit_tls: false,
            exit_udp: true,
            extra_yaml_lines: Vec::new(),
        });
        let mut policy_with_extra = ProxyPolicyConfig::default();
        policy_with_extra.chains.push(ProxyChain {
            id: "c-extra".into(),
            name: "Exit-Extra".into(),
            enabled: true,
            entry_proxy: "HK-IEPL-01".into(),
            exit_type: "trojan".into(),
            exit_server: "1.2.3.4".into(),
            exit_port: 443,
            exit_username: None,
            exit_password: Some("pw".into()),
            exit_cipher: None,
            exit_tls: true,
            exit_udp: true,
            extra_yaml_lines: vec![
                "sni: exit.example.com".into(),
                "skip-cert-verify: false".into(),
            ],
        });
        let yaml_extra = compile_runtime_yaml(&policy_with_extra, &[]).expect("compile extra");
        assert!(yaml_extra.contains("gso: false"));
        assert!(yaml_extra.contains("sni: exit.example.com"));

        let err = compile_runtime_yaml(&cyclic, &[]).expect_err("must reject cyclic chain");
        assert!(err.to_string().contains("cyclic dialer-proxy"));
    }
}
