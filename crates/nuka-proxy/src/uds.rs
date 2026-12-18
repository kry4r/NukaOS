use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaResult};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::model::{DEFAULT_UDS_PATH, ProxyMode};

/// Compact single node entry for Quickshell `ProxyPopup.qml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProxyNodeStatus {
    pub name: String,
    pub delay: u32,
}

/// Live proxy status JSON contract consumed by `shell/caelestia-nuka/shell.qml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProxyStatusSnapshot {
    pub connected: bool,
    pub mode: String,
    pub active_node: String,
    pub latency_ms: u32,
    pub nodes: Vec<ProxyNodeStatus>,
    #[serde(default)]
    pub groups: BTreeMap<String, String>,
    #[serde(default)]
    pub version: String,
}

impl ProxyStatusSnapshot {
    #[must_use]
    pub fn offline() -> Self {
        Self {
            connected: false,
            mode: "Offline".into(),
            active_node: String::new(),
            latency_ms: 0,
            nodes: Vec::new(),
            groups: BTreeMap::new(),
            version: String::new(),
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

#[cfg(unix)]
mod unix_impl {
    use std::io::{Read, Write};
    use std::os::unix::net::UnixStream;
    use std::path::Path;
    use std::time::Duration;

    use nuka_core::{NukaError, NukaResult};
    use serde_json::{Value, json};

    use super::{MihomoClient, ProxyNodeStatus, ProxyStatusSnapshot, UdsMihomoClient};
    use crate::model::ProxyMode;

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
    ) -> NukaResult<(u16, String)> {
        let mut stream = UnixStream::connect(socket_path).map_err(|e| {
            NukaError::Io(format!(
                "connect Mihomo UDS '{}': {e}",
                socket_path.display()
            ))
        })?;
        stream.set_read_timeout(Some(Duration::from_secs(3)))?;
        stream.set_write_timeout(Some(Duration::from_secs(3)))?;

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
        let text = String::from_utf8_lossy(&raw).into_owned();
        let Some((headers, rest)) = text.split_once("\r\n\r\n") else {
            return Err(NukaError::Io(
                "malformed HTTP response from Mihomo UDS".into(),
            ));
        };
        let status_code = headers
            .lines()
            .next()
            .and_then(|l| l.split_whitespace().nth(1))
            .and_then(|code| code.parse::<u16>().ok())
            .unwrap_or(500);

        let decoded_body = if headers
            .to_ascii_lowercase()
            .contains("transfer-encoding: chunked")
        {
            decode_chunked(rest)
        } else {
            rest.to_owned()
        };
        Ok((status_code, decoded_body))
    }

    fn decode_chunked(input: &str) -> String {
        let mut out = String::new();
        let mut cur = input;
        while let Some((len_hex, rest)) = cur.split_once("\r\n") {
            let Ok(len) = usize::from_str_radix(len_hex.trim(), 16) else {
                break;
            };
            if len == 0 || rest.len() < len {
                break;
            }
            out.push_str(&rest[..len]);
            cur = rest[len..].strip_prefix("\r\n").unwrap_or(&rest[len..]);
        }
        out
    }

    impl MihomoClient for UdsMihomoClient {
        fn version(&self) -> NukaResult<String> {
            let (code, body) = uds_http(&self.socket_path, "GET", "/version", None)?;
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
            let (_, cfg_body) = uds_http(&self.socket_path, "GET", "/configs", None)?;
            let cfg_val: Value = serde_json::from_str(&cfg_body).unwrap_or(Value::Null);
            let mode = cfg_val["mode"]
                .as_str()
                .and_then(|m| ProxyMode::parse_loose(m).ok())
                .map_or_else(|| "Rule".to_owned(), |m| m.display_label().to_owned());

            let (_, proxies_body) = uds_http(&self.socket_path, "GET", "/proxies", None)?;
            let proxies_val: Value = serde_json::from_str(&proxies_body).unwrap_or(Value::Null);
            let group = &proxies_val["proxies"]["PROXY"];
            let active_node = group["now"].as_str().unwrap_or("DIRECT").to_owned();

            let mut nodes = Vec::new();
            let mut active_delay = 0u32;
            if let Some(all) = group["all"].as_array() {
                for entry in all.iter().take(8) {
                    if let Some(name) = entry.as_str() {
                        let delay = proxies_val["proxies"][name]["history"]
                            .as_array()
                            .and_then(|hist| hist.last())
                            .and_then(|h| h["delay"].as_u64())
                            .and_then(|d| u32::try_from(d).ok())
                            .unwrap_or(0);
                        if name == active_node {
                            active_delay = delay;
                        }
                        nodes.push(ProxyNodeStatus {
                            name: name.to_owned(),
                            delay,
                        });
                    }
                }
            }

            let mut groups = std::collections::BTreeMap::new();
            for group_name in [
                "PROXY",
                "AI-Claude",
                "AI-Codex",
                "AI-Gemini",
                "AI-Copilot",
                "AI-CN-Direct",
            ] {
                if let Some(now) = proxies_val["proxies"][group_name]["now"].as_str() {
                    groups.insert(group_name.to_owned(), now.to_owned());
                }
            }

            Ok(ProxyStatusSnapshot {
                connected: true,
                mode,
                active_node,
                latency_ms: active_delay,
                nodes,
                groups,
                version,
            })
        }

        fn set_mode(&self, mode: ProxyMode) -> NukaResult<()> {
            let body = json!({ "mode": mode.as_str() }).to_string();
            let (code, resp) = uds_http(&self.socket_path, "PATCH", "/configs", Some(&body))?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo PATCH /configs failed ({code}): {resp}"
                )));
            }
            Ok(())
        }

        fn select_proxy(&self, group: &str, node: &str) -> NukaResult<()> {
            let path = format!("/proxies/{}", percent_encode_segment(group));
            let body = json!({ "name": node }).to_string();
            let (code, resp) = uds_http(&self.socket_path, "PUT", &path, Some(&body))?;
            if code >= 400 {
                return Err(NukaError::DaemonUnavailable(format!(
                    "mihomo PUT {path} failed ({code}): {resp}"
                )));
            }
            Ok(())
        }

        fn reload_config(&self, runtime_yaml: &Path) -> NukaResult<()> {
            let body = json!({ "path": runtime_yaml.display().to_string() }).to_string();
            let (code, resp) =
                uds_http(&self.socket_path, "PUT", "/configs?force=true", Some(&body))?;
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
impl MihomoClient for UdsMihomoClient {
    fn version(&self) -> NukaResult<String> {
        Err(NukaError::DaemonUnavailable(format!(
            "Mihomo UDS '{}' is only available on Linux",
            self.socket_path.display()
        )))
    }

    fn status(&self) -> NukaResult<ProxyStatusSnapshot> {
        Ok(ProxyStatusSnapshot::offline())
    }

    fn set_mode(&self, _mode: ProxyMode) -> NukaResult<()> {
        Err(NukaError::DaemonUnavailable(
            "Mihomo UDS mode switch requires Linux".into(),
        ))
    }

    fn select_proxy(&self, _group: &str, _node: &str) -> NukaResult<()> {
        Err(NukaError::DaemonUnavailable(
            "Mihomo UDS proxy switch requires Linux".into(),
        ))
    }

    fn reload_config(&self, _runtime_yaml: &Path) -> NukaResult<()> {
        let _ = (Value::Null, json!({}));
        Err(NukaError::DaemonUnavailable(
            "Mihomo UDS hot reload requires Linux".into(),
        ))
    }
}
