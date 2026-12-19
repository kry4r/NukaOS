use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use nuka_core::NukaResult;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
#[cfg(not(unix))]
use serde_json::Value;

use crate::model::{DEFAULT_UDS_PATH, ProxyMode};

/// Compact single node entry for UI cards and Quickshell `ProxyPopup.qml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyNodeStatus {
    pub name: String,
    pub delay: u32,
    #[serde(default)]
    pub proxy_type: String,
}

/// Live Clash / Mihomo proxy group reported by `GET /proxies`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LiveProxyGroup {
    pub name: String,
    pub group_type: String,
    pub now: String,
    pub all: Vec<String>,
}

/// Full live groups + node metadata snapshot from Mihomo `GET /proxies`.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
pub struct LiveGroupsSnapshot {
    pub connected: bool,
    pub mode: String,
    pub version: String,
    pub groups: Vec<LiveProxyGroup>,
    pub node_delays: BTreeMap<String, u32>,
    pub node_types: BTreeMap<String, String>,
}

/// Single live connection entry returned by Mihomo `GET /connections`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LiveConnection {
    pub id: String,
    pub host: String,
    pub network: String,
    pub rule: String,
    pub chains: Vec<String>,
    pub process: String,
    pub upload: u64,
    pub download: u64,
    pub start: String,
}

/// Live connections & traffic counter snapshot from Mihomo `GET /connections`.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
pub struct LiveConnectionsSnapshot {
    pub connected: bool,
    pub upload_total: u64,
    pub download_total: u64,
    pub memory: u64,
    pub connections: Vec<LiveConnection>,
}

/// Single live Mihomo rule returned by `GET /rules`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct LiveRuleEntry {
    pub rule_type: String,
    pub payload: String,
    pub proxy: String,
}

/// Live proxy status JSON contract consumed by `shell/caelestia-nuka/shell.qml` and `nuka-settings`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProxyStatusSnapshot {
    pub connected: bool,
    pub mode: String,
    pub active_group: String,
    pub active_node: String,
    pub latency_ms: u32,
    pub nodes: Vec<ProxyNodeStatus>,
    /// Map of every YAML proxy group name -> currently selected outbound node.
    #[serde(default)]
    pub groups: BTreeMap<String, String>,
    /// Ordered list of proxy group names as declared in the active YAML.
    #[serde(default)]
    pub group_order: Vec<String>,
    #[serde(default)]
    pub version: String,
    #[serde(default)]
    pub tun_enabled: Option<bool>,
}

impl ProxyStatusSnapshot {
    #[must_use]
    pub fn offline() -> Self {
        Self {
            connected: false,
            mode: "Offline".into(),
            active_group: String::new(),
            active_node: String::new(),
            latency_ms: 0,
            nodes: Vec::new(),
            groups: BTreeMap::new(),
            group_order: Vec::new(),
            version: String::new(),
            tun_enabled: None,
        }
    }
}

/// Trait abstracting Mihomo's UDS HTTP control plane for cross-platform tests and live Linux control.
pub trait MihomoClient {
    fn version(&self) -> NukaResult<String>;
    fn status(&self) -> NukaResult<ProxyStatusSnapshot>;
    fn set_mode(&self, mode: ProxyMode) -> NukaResult<()>;
    fn select_proxy(&self, group: &str, node: &str) -> NukaResult<()>;
    fn reload_config(&self, runtime_yaml: &Path) -> NukaResult<()>;
}

/// Unix Domain Socket HTTP/1.1 client for `/run/nuka-proxy/mihomo.sock`.
#[derive(Debug, Clone)]
pub struct UdsMihomoClient {
    socket_path: PathBuf,
}

impl UdsMihomoClient {
    #[must_use]
    pub fn new(socket_path: impl Into<PathBuf>) -> Self {
        Self {
            socket_path: socket_path.into(),
        }
    }

    #[must_use]
    pub fn default_system() -> Self {
        Self::new(DEFAULT_UDS_PATH)
    }

    #[must_use]
    pub fn socket_path(&self) -> &Path {
        &self.socket_path
    }
}

/// Decode HTTP/1.1 `Transfer-Encoding: chunked` on raw bytes BEFORE UTF-8 decoding
/// (prevents panics when a chunk splits a multi-byte UTF-8 character in Chinese/emoji node names).
#[must_use]
pub fn decode_chunked_bytes(input: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(input.len());
    let mut cur = input;
    while let Some(crlf_pos) = find_bytes(cur, b"\r\n") {
        let len_line = &cur[..crlf_pos];
        // Strip optional chunk extensions (`;ext=val`) per RFC 9112 §7.1.1
        let hex_part = len_line.split(|b| *b == b';').next().unwrap_or(len_line);
        let Ok(hex_str) = std::str::from_utf8(hex_part) else {
            break;
        };
        let Ok(len) = usize::from_str_radix(hex_str.trim(), 16) else {
            break;
        };
        let rest = &cur[crlf_pos + 2..];
        if len == 0 || rest.len() < len {
            break;
        }
        out.extend_from_slice(&rest[..len]);
        let after = &rest[len..];
        cur = after.strip_prefix(b"\r\n").unwrap_or(after);
    }
    out
}

fn find_bytes(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    if needle.is_empty() || haystack.len() < needle.len() {
        return None;
    }
    haystack.windows(needle.len()).position(|w| w == needle)
}

#[cfg(unix)]
mod unix_impl {
    use std::collections::{BTreeMap, HashSet};
    use std::io::{Read, Write};
    use std::os::unix::net::UnixStream;
    use std::path::Path;
    use std::time::Duration;

    use nuka_core::{NukaError, NukaResult};
    use serde_json::{Value, json};

    use super::{
        LiveConnection, LiveConnectionsSnapshot, LiveGroupsSnapshot, LiveProxyGroup, LiveRuleEntry,
        MihomoClient, ProxyNodeStatus, ProxyStatusSnapshot, UdsMihomoClient, decode_chunked_bytes,
        find_bytes,
    };
    use crate::model::ProxyMode;

    const GROUP_TYPES: &[&str] = &[
        "Selector",
        "URLTest",
        "Fallback",
        "LoadBalance",
        "Relay",
        "Smart",
    ];

    fn percent_encode_segment(input: &str) -> String {
        let mut out = String::with_capacity(input.len());
        for b in input.bytes() {
            if b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'~') {
                out.push(char::from(b));
            } else {
                use std::fmt::Write as _;
                let _ = write!(out, "%{b:02X}");
            }
        }
        out
    }

    fn uds_http(
        socket_path: &Path,
        method: &str,
        target: &str,
        body: Option<&str>,
        timeout_secs: u64,
    ) -> NukaResult<(u16, String)> {
        let mut stream = UnixStream::connect(socket_path).map_err(|e| {
            NukaError::Io(format!(
                "connect Mihomo UDS '{}': {e}",
                socket_path.display()
            ))
        })?;
        stream.set_read_timeout(Some(Duration::from_secs(timeout_secs)))?;
        stream.set_write_timeout(Some(Duration::from_secs(5)))?;

        let payload = body.unwrap_or("");
        let req = format!(
            "{method} {target} HTTP/1.1\r\n\
             Host: localhost\r\n\
             Content-Type: application/json\r\n\
             Content-Length: {}\r\n\
             Connection: close\r\n\r\n\
             {payload}",
            payload.len()
        );
        stream.write_all(req.as_bytes())?;
        stream.flush()?;

        let mut raw = Vec::new();
        stream.read_to_end(&mut raw)?;
        let Some(split_pos) = find_bytes(&raw, b"\r\n\r\n") else {
            return Err(NukaError::Io(
                "malformed HTTP response from Mihomo UDS".into(),
            ));
        };
        let headers = String::from_utf8_lossy(&raw[..split_pos]);
        let body_bytes = &raw[split_pos + 4..];

        let status_code = headers
            .lines()
            .next()
            .and_then(|l| l.split_whitespace().nth(1))
            .and_then(|code| code.parse::<u16>().ok())
            .unwrap_or(500);

        let decoded_bytes = if headers
            .to_ascii_lowercase()
            .contains("transfer-encoding: chunked")
        {
            decode_chunked_bytes(body_bytes)
        } else {
            body_bytes.to_vec()
        };
        let decoded_body = String::from_utf8_lossy(&decoded_bytes).into_owned();
        Ok((status_code, decoded_body))
    }

    fn extract_delay(entry: &Value) -> u32 {
        entry["history"]
            .as_array()
            .and_then(|hist| hist.last())
            .and_then(|h| h["delay"].as_u64())
            .and_then(|d| u32::try_from(d).ok())
            .unwrap_or(0)
    }

    fn extract_ordered_groups(proxies_obj: &serde_json::Map<String, Value>) -> Vec<LiveProxyGroup> {
        // Mihomo's `GLOBAL.all` preserves the exact declaration order of `proxy-groups:` from the YAML.
        let mut order: Vec<String> = Vec::new();
        let mut seen = HashSet::new();

        if let Some(global_all) = proxies_obj.get("GLOBAL").and_then(|g| g["all"].as_array()) {
            for item in global_all {
                if let Some(name) = item.as_str()
                    && let Some(entry) = proxies_obj.get(name)
                    && let Some(gtype) = entry["type"].as_str()
                    && GROUP_TYPES.contains(&gtype)
                    && seen.insert(name.to_owned())
                {
                    order.push(name.to_owned());
                }
            }
        }

        let mut extras: Vec<String> = proxies_obj
            .iter()
            .filter_map(|(name, entry)| {
                if name == "GLOBAL" {
                    return None;
                }
                let gtype = entry["type"].as_str()?;
                if GROUP_TYPES.contains(&gtype) && seen.insert(name.clone()) {
                    Some(name.clone())
                } else {
                    None
                }
            })
            .collect();
        extras.sort();
        order.extend(extras);

        order
            .into_iter()
            .filter_map(|name| {
                let entry = proxies_obj.get(&name)?;
                let group_type = entry["type"].as_str().unwrap_or("Selector").to_owned();
                let now = entry["now"].as_str().unwrap_or("DIRECT").to_owned();
                let all = entry["all"]
                    .as_array()
                    .map(|arr| {
                        arr.iter()
                            .filter_map(Value::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_default();
                Some(LiveProxyGroup {
                    name,
                    group_type,
                    now,
                    all,
                })
            })
            .collect()
    }

    impl UdsMihomoClient {
        /// Fetch all live YAML proxy groups, node types, and cached latencies from Mihomo.
        pub fn live_groups(&self) -> NukaResult<LiveGroupsSnapshot> {
            let version = self.version()?;
            let (cfg_code, cfg_body) = uds_http(&self.socket_path, "GET", "/configs", None, 3)?;
            if cfg_code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /configs failed ({cfg_code}): {cfg_body}"
                )));
            }
            let cfg_val: Value = serde_json::from_str(&cfg_body).unwrap_or(Value::Null);
            let mode = cfg_val["mode"]
                .as_str()
                .and_then(|m| ProxyMode::parse_loose(m).ok())
                .map_or_else(|| "Rule".to_owned(), |m| m.display_label().to_owned());

            let (px_code, proxies_body) = uds_http(&self.socket_path, "GET", "/proxies", None, 4)?;
            if px_code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /proxies failed ({px_code}): {proxies_body}"
                )));
            }
            let proxies_val: Value = serde_json::from_str(&proxies_body).unwrap_or(Value::Null);
            let Some(proxies_obj) = proxies_val["proxies"].as_object() else {
                return Ok(LiveGroupsSnapshot {
                    connected: true,
                    mode,
                    version,
                    ..Default::default()
                });
            };

            let groups = extract_ordered_groups(proxies_obj);
            let mut node_delays = BTreeMap::new();
            let mut node_types = BTreeMap::new();
            for (name, entry) in proxies_obj {
                node_delays.insert(name.clone(), extract_delay(entry));
                if let Some(t) = entry["type"].as_str() {
                    node_types.insert(name.clone(), t.to_owned());
                }
            }

            Ok(LiveGroupsSnapshot {
                connected: true,
                mode,
                version,
                groups,
                node_delays,
                node_types,
            })
        }

        /// Trigger live Mihomo concurrent delay test for all nodes in a proxy group.
        pub fn test_group_delay(
            &self,
            group: &str,
            test_url: &str,
            timeout_ms: u32,
        ) -> NukaResult<BTreeMap<String, u32>> {
            let path = format!(
                "/group/{}/delay?url={}&timeout={timeout_ms}",
                percent_encode_segment(group),
                percent_encode_segment(test_url)
            );
            let timeout_secs = u64::from(timeout_ms / 1000).saturating_add(5);
            let (code, body) = uds_http(&self.socket_path, "GET", &path, None, timeout_secs)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET {path} failed ({code}): {body}"
                )));
            }
            let val: Value = serde_json::from_str(&body).unwrap_or(Value::Null);
            let mut out = BTreeMap::new();
            if let Some(obj) = val.as_object() {
                for (k, v) in obj {
                    if let Some(ms) = v.as_u64().and_then(|d| u32::try_from(d).ok()) {
                        out.insert(k.clone(), ms);
                    }
                }
            }
            Ok(out)
        }

        /// Trigger live Mihomo delay test for a single proxy node.
        pub fn test_proxy_delay(
            &self,
            name: &str,
            test_url: &str,
            timeout_ms: u32,
        ) -> NukaResult<u32> {
            let path = format!(
                "/proxies/{}/delay?url={}&timeout={timeout_ms}",
                percent_encode_segment(name),
                percent_encode_segment(test_url)
            );
            let timeout_secs = u64::from(timeout_ms / 1000).saturating_add(4);
            let (code, body) = uds_http(&self.socket_path, "GET", &path, None, timeout_secs)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET {path} failed ({code}): {body}"
                )));
            }
            let val: Value = serde_json::from_str(&body).unwrap_or(Value::Null);
            Ok(val["delay"]
                .as_u64()
                .and_then(|d| u32::try_from(d).ok())
                .unwrap_or(0))
        }

        /// Query active Mihomo connections and cumulative traffic counters.
        pub fn connections(&self) -> NukaResult<LiveConnectionsSnapshot> {
            let (code, body) = uds_http(&self.socket_path, "GET", "/connections", None, 3)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /connections failed ({code}): {body}"
                )));
            }
            let val: Value = serde_json::from_str(&body).unwrap_or(Value::Null);
            let connections = val["connections"]
                .as_array()
                .map(|arr| {
                    arr.iter()
                        .map(|c| {
                            let meta = &c["metadata"];
                            let host = meta["host"]
                                .as_str()
                                .filter(|s| !s.is_empty())
                                .or_else(|| meta["destinationIP"].as_str())
                                .unwrap_or("unknown");
                            let port = meta["destinationPort"].as_str().unwrap_or("");
                            let host_port = if port.is_empty() {
                                host.to_owned()
                            } else {
                                format!("{host}:{port}")
                            };
                            let chains = c["chains"]
                                .as_array()
                                .map(|ch| {
                                    ch.iter()
                                        .filter_map(Value::as_str)
                                        .map(str::to_owned)
                                        .collect()
                                })
                                .unwrap_or_default();
                            LiveConnection {
                                id: c["id"].as_str().unwrap_or_default().to_owned(),
                                host: host_port,
                                network: meta["network"].as_str().unwrap_or("tcp").to_owned(),
                                rule: c["rule"].as_str().unwrap_or_default().to_owned(),
                                chains,
                                process: meta["process"].as_str().unwrap_or_default().to_owned(),
                                upload: c["upload"].as_u64().unwrap_or(0),
                                download: c["download"].as_u64().unwrap_or(0),
                                start: c["start"].as_str().unwrap_or_default().to_owned(),
                            }
                        })
                        .collect()
                })
                .unwrap_or_default();

            Ok(LiveConnectionsSnapshot {
                connected: true,
                upload_total: val["uploadTotal"].as_u64().unwrap_or(0),
                download_total: val["downloadTotal"].as_u64().unwrap_or(0),
                memory: val["memory"].as_u64().unwrap_or(0),
                connections,
            })
        }

        /// Close a single connection by ID or all connections when `id` is `None`.
        pub fn close_connections(&self, id: Option<&str>) -> NukaResult<()> {
            let path = id.map_or_else(
                || "/connections".to_owned(),
                |cid| format!("/connections/{}", percent_encode_segment(cid)),
            );
            let (code, body) = uds_http(&self.socket_path, "DELETE", &path, None, 3)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo DELETE {path} failed ({code}): {body}"
                )));
            }
            Ok(())
        }

        /// Query active Mihomo rules loaded from the active YAML.
        pub fn rules(&self) -> NukaResult<Vec<LiveRuleEntry>> {
            let (code, body) = uds_http(&self.socket_path, "GET", "/rules", None, 4)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /rules failed ({code}): {body}"
                )));
            }
            let val: Value = serde_json::from_str(&body).unwrap_or(Value::Null);
            Ok(val["rules"]
                .as_array()
                .map(|arr| {
                    arr.iter()
                        .map(|r| LiveRuleEntry {
                            rule_type: r["type"].as_str().unwrap_or_default().to_owned(),
                            payload: r["payload"].as_str().unwrap_or_default().to_owned(),
                            proxy: r["proxy"].as_str().unwrap_or_default().to_owned(),
                        })
                        .collect()
                })
                .unwrap_or_default())
        }

        /// Patch live Mihomo configuration (`mode`, `tun.enable`, `allow-lan`, `ipv6`, `mixed-port`).
        pub fn patch_config(&self, patch: &Value) -> NukaResult<()> {
            let body = patch.to_string();
            let (code, resp) = uds_http(&self.socket_path, "PATCH", "/configs", Some(&body), 4)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo PATCH /configs failed ({code}): {resp}"
                )));
            }
            Ok(())
        }

        /// Flush Mihomo's Fake-IP DNS cache.
        pub fn flush_fakeip(&self) -> NukaResult<()> {
            let (code, resp) = uds_http(&self.socket_path, "POST", "/cache/fakeip/flush", None, 3)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo POST /cache/fakeip/flush failed ({code}): {resp}"
                )));
            }
            Ok(())
        }
    }

    impl MihomoClient for UdsMihomoClient {
        fn version(&self) -> NukaResult<String> {
            let (code, body) = uds_http(&self.socket_path, "GET", "/version", None, 3)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /version failed ({code}): {body}"
                )));
            }
            let val: Value = serde_json::from_str(&body)
                .map_err(|e| NukaError::DaemonUnavailable(format!("parse /version json: {e}")))?;
            Ok(val["version"].as_str().unwrap_or("unknown").to_owned())
        }

        fn status(&self) -> NukaResult<ProxyStatusSnapshot> {
            let version = self.version()?;
            let (cfg_code, cfg_body) = uds_http(&self.socket_path, "GET", "/configs", None, 3)?;
            if cfg_code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /configs failed ({cfg_code}): {cfg_body}"
                )));
            }
            let cfg_val: Value = serde_json::from_str(&cfg_body).unwrap_or(Value::Null);
            let mode = cfg_val["mode"]
                .as_str()
                .and_then(|m| ProxyMode::parse_loose(m).ok())
                .map_or_else(|| "Rule".to_owned(), |m| m.display_label().to_owned());
            let tun_enabled = cfg_val["tun"]["enable"].as_bool();

            let (px_code, proxies_body) = uds_http(&self.socket_path, "GET", "/proxies", None, 4)?;
            if px_code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo GET /proxies failed ({px_code}): {proxies_body}"
                )));
            }
            let proxies_val: Value = serde_json::from_str(&proxies_body).unwrap_or(Value::Null);
            let Some(proxies_obj) = proxies_val["proxies"].as_object() else {
                return Ok(ProxyStatusSnapshot {
                    connected: true,
                    mode,
                    version,
                    tun_enabled,
                    ..ProxyStatusSnapshot::offline()
                });
            };

            let ordered_groups = extract_ordered_groups(proxies_obj);
            let primary_group = ordered_groups
                .iter()
                .find(|g| g.group_type == "Selector")
                .or_else(|| ordered_groups.first());

            let (active_group, active_node, nodes, active_delay) = if let Some(grp) = primary_group
            {
                let mut list = Vec::with_capacity(grp.all.len());
                let mut delay_for_active = 0u32;
                for name in &grp.all {
                    let entry = proxies_obj.get(name);
                    let delay = entry.map_or(0, extract_delay);
                    let proxy_type = entry
                        .and_then(|e| e["type"].as_str())
                        .unwrap_or("")
                        .to_owned();
                    if name == &grp.now {
                        delay_for_active = delay;
                    }
                    list.push(ProxyNodeStatus {
                        name: name.clone(),
                        delay,
                        proxy_type,
                    });
                }
                (grp.name.clone(), grp.now.clone(), list, delay_for_active)
            } else {
                (String::new(), "DIRECT".to_owned(), Vec::new(), 0)
            };

            let mut groups = BTreeMap::new();
            let mut group_order = Vec::with_capacity(ordered_groups.len());
            for g in &ordered_groups {
                group_order.push(g.name.clone());
                groups.insert(g.name.clone(), g.now.clone());
            }

            Ok(ProxyStatusSnapshot {
                connected: true,
                mode,
                active_group,
                active_node,
                latency_ms: active_delay,
                nodes,
                groups,
                group_order,
                version,
                tun_enabled,
            })
        }

        fn set_mode(&self, mode: ProxyMode) -> NukaResult<()> {
            self.patch_config(&json!({ "mode": mode.as_str() }))
        }

        fn select_proxy(&self, group: &str, node: &str) -> NukaResult<()> {
            let path = format!("/proxies/{}", percent_encode_segment(group));
            let body = json!({ "name": node }).to_string();
            let (code, resp) = uds_http(&self.socket_path, "PUT", &path, Some(&body), 3)?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo PUT {path} failed ({code}): {resp}"
                )));
            }
            Ok(())
        }

        fn reload_config(&self, runtime_yaml: &Path) -> NukaResult<()> {
            let body = json!({ "path": runtime_yaml.display().to_string() }).to_string();
            let (code, resp) = uds_http(
                &self.socket_path,
                "PUT",
                "/configs?force=true",
                Some(&body),
                5,
            )?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo hot reload failed ({code}): {resp}"
                )));
            }
            Ok(())
        }
    }
}

#[cfg(not(unix))]
impl UdsMihomoClient {
    pub fn live_groups(&self) -> NukaResult<LiveGroupsSnapshot> {
        Ok(LiveGroupsSnapshot::default())
    }

    pub fn test_group_delay(
        &self,
        _group: &str,
        _test_url: &str,
        _timeout_ms: u32,
    ) -> NukaResult<BTreeMap<String, u32>> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS delay test requires Linux".into(),
        ))
    }

    pub fn test_proxy_delay(
        &self,
        _name: &str,
        _test_url: &str,
        _timeout_ms: u32,
    ) -> NukaResult<u32> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS delay test requires Linux".into(),
        ))
    }

    pub fn connections(&self) -> NukaResult<LiveConnectionsSnapshot> {
        Ok(LiveConnectionsSnapshot::default())
    }

    pub fn close_connections(&self, _id: Option<&str>) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS connection control requires Linux".into(),
        ))
    }

    pub fn rules(&self) -> NukaResult<Vec<LiveRuleEntry>> {
        Ok(Vec::new())
    }

    pub fn patch_config(&self, _patch: &Value) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS config patch requires Linux".into(),
        ))
    }

    pub fn flush_fakeip(&self) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS cache flush requires Linux".into(),
        ))
    }
}

#[cfg(not(unix))]
impl MihomoClient for UdsMihomoClient {
    fn version(&self) -> NukaResult<String> {
        Err(nuka_core::NukaError::DaemonUnavailable(format!(
            "Mihomo UDS '{}' is only available on Linux",
            self.socket_path.display()
        )))
    }

    fn status(&self) -> NukaResult<ProxyStatusSnapshot> {
        Ok(ProxyStatusSnapshot::offline())
    }

    fn set_mode(&self, _mode: ProxyMode) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS mode switch requires Linux".into(),
        ))
    }

    fn select_proxy(&self, _group: &str, _node: &str) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS proxy switch requires Linux".into(),
        ))
    }

    fn reload_config(&self, _runtime_yaml: &Path) -> NukaResult<()> {
        Err(nuka_core::NukaError::DaemonUnavailable(
            "Mihomo UDS hot reload requires Linux".into(),
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_chunked_bytes_across_split_utf8_boundaries() {
        // Split a 3-byte Chinese char '港' (0xE6 0xB8 0xAF) across two HTTP chunks + chunk extension
        let mut payload = Vec::new();
        payload.extend_from_slice(b"2;ext=1\r\n");
        payload.extend_from_slice(&[0xE6, 0xB8]);
        payload.extend_from_slice(b"\r\n4\r\n");
        payload.extend_from_slice(&[0xAF, b'-', b'0', b'1']);
        payload.extend_from_slice(b"\r\n0\r\n\r\n");

        let decoded = decode_chunked_bytes(&payload);
        assert_eq!(String::from_utf8(decoded).expect("valid utf8"), "港-01");
    }
}
