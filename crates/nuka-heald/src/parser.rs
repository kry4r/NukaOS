use std::collections::BTreeMap;

use clap::ValueEnum;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use sha2::{Digest, Sha256};

const BENIGN_NOISE_PATTERNS: &[&str] = &[
    "vmwgfx",
    "vmware svga",
    "3d acceleration disabled",
    "connectivity check failed",
    "nm-dispatcher: req",
];

/// Source collector that produced a system incident.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema, ValueEnum,
)]
#[serde(rename_all = "lowercase")]
pub enum IncidentSource {
    #[default]
    Journal,
    Coredump,
    Pacman,
}

/// Syslog / incident severity level.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum IncidentSeverity {
    Emergency,
    Alert,
    Critical,
    Error,
}

impl IncidentSeverity {
    #[must_use]
    pub const fn from_syslog_priority(priority: u8) -> Self {
        match priority {
            0 => Self::Emergency,
            1 => Self::Alert,
            2 => Self::Critical,
            _ => Self::Error,
        }
    }
}

/// Unsanitized raw incident parsed from journald, systemd-coredump, or ALPM hooks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RawIncidentEvent {
    pub source: IncidentSource,
    pub severity: IncidentSeverity,
    pub unit: String,
    pub message: String,
    pub timestamp_sec: Option<u64>,
    pub metadata: BTreeMap<String, String>,
}

/// Returns `true` for known harmless noise lines that should not alert the user.
#[must_use]
pub fn is_benign_noise(unit: &str, message: &str) -> bool {
    let hay = format!("{unit} {message}").to_ascii_lowercase();
    BENIGN_NOISE_PATTERNS.iter().any(|pat| hay.contains(pat))
}

/// Compute a stable 16-hex-char fingerprint for `(unit, message)` after stripping volatile
/// numeric tokens (PIDs, timestamps, hex memory addresses) so repeat errors deduplicate cleanly.
#[must_use]
pub fn compute_fingerprint(unit: &str, message: &str) -> String {
    let normalized_unit = unit.trim().to_ascii_lowercase();
    let mut norm = String::with_capacity(message.len());
    let mut prev_was_num = false;

    for token in message.split_whitespace() {
        let lower = token.to_ascii_lowercase();
        let trimmed = lower.trim_matches(|c: char| !c.is_ascii_alphanumeric() && c != '_');
        let is_hex_addr = trimmed.starts_with("0x")
            && trimmed.len() > 2
            && trimmed[2..].bytes().all(|b| b.is_ascii_hexdigit());
        let is_pure_digits = !trimmed.is_empty() && trimmed.bytes().all(|b| b.is_ascii_digit());
        let is_pid_kv = trimmed.starts_with("pid=") || trimmed.starts_with("pid:");

        if is_hex_addr || is_pure_digits || is_pid_kv {
            if !prev_was_num {
                norm.push_str("# ");
                prev_was_num = true;
            }
        } else if !trimmed.is_empty() {
            norm.push_str(trimmed);
            norm.push(' ');
            prev_was_num = false;
        }
    }

    let mut hasher = Sha256::new();
    hasher.update(normalized_unit.as_bytes());
    hasher.update(b"\0");
    hasher.update(norm.trim().as_bytes());
    let hex = format!("{:x}", hasher.finalize());
    hex[..16].to_owned()
}

/// Parse a single JSON line emitted by `journalctl -o json` into a [`RawIncidentEvent`].
///
/// Automatically promotes `systemd-coredump` records to [`IncidentSource::Coredump`]
/// and filters out non-error priorities (`> 3`) as well as known benign noise.
#[must_use]
pub fn parse_journalctl_json_line(line: &str) -> Option<RawIncidentEvent> {
    let val: Value = serde_json::from_str(line.trim()).ok()?;
    let message = extract_journal_field(&val, "MESSAGE")?;
    if message.trim().is_empty() {
        return None;
    }

    let priority = extract_journal_field(&val, "PRIORITY")
        .and_then(|p| p.parse::<u8>().ok())
        .unwrap_or(3);

    let unit = extract_journal_field(&val, "_SYSTEMD_UNIT")
        .or_else(|| extract_journal_field(&val, "UNIT"))
        .or_else(|| extract_journal_field(&val, "SYSLOG_IDENTIFIER"))
        .or_else(|| extract_journal_field(&val, "_COMM"))
        .unwrap_or_else(|| "kernel".to_owned());

    let is_coredump = unit.contains("coredump")
        || val.get("COREDUMP_EXE").is_some()
        || val.get("COREDUMP_SIGNAL_NAME").is_some();

    if !is_coredump && priority > 3 {
        return None;
    }
    if is_benign_noise(&unit, &message) {
        return None;
    }

    let source = if is_coredump {
        IncidentSource::Coredump
    } else if unit.contains("pacman") || unit.contains("alpm") {
        IncidentSource::Pacman
    } else {
        IncidentSource::Journal
    };

    let timestamp_sec = extract_journal_field(&val, "__REALTIME_TIMESTAMP")
        .and_then(|us| us.parse::<u64>().ok())
        .map(|us| us / 1_000_000);

    let mut metadata = BTreeMap::new();
    for (src_key, dst_key) in [
        ("_PID", "pid"),
        ("_COMM", "comm"),
        ("COREDUMP_EXE", "exe"),
        ("COREDUMP_SIGNAL_NAME", "signal"),
    ] {
        if let Some(v) = extract_journal_field(&val, src_key) {
            metadata.insert(dst_key.to_owned(), v);
        }
    }

    Some(RawIncidentEvent {
        source,
        severity: IncidentSeverity::from_syslog_priority(priority),
        unit,
        message,
        timestamp_sec,
        metadata,
    })
}

/// Construct a structured `systemd-coredump` incident event.
#[must_use]
pub fn parse_coredump_event(unit: &str, message: &str) -> RawIncidentEvent {
    let mut metadata = BTreeMap::new();
    if let Some(sig) = message
        .split_whitespace()
        .find(|w| w.starts_with("SIG") && w.len() >= 5)
    {
        metadata.insert(
            "signal".to_owned(),
            sig.trim_matches(|c: char| !c.is_ascii_alphanumeric())
                .to_owned(),
        );
    }
    RawIncidentEvent {
        source: IncidentSource::Coredump,
        severity: IncidentSeverity::Critical,
        unit: unit.trim().to_owned(),
        message: message.to_owned(),
        timestamp_sec: None,
        metadata,
    }
}

/// Construct a structured Pacman / ALPM hook failure incident event.
#[must_use]
pub fn parse_pacman_hook_event(unit: &str, message: &str) -> RawIncidentEvent {
    let mut metadata = BTreeMap::new();
    let lower = message.to_ascii_lowercase();
    if lower.contains("pacnew") {
        metadata.insert("hook_kind".to_owned(), "pacnew".to_owned());
    } else if lower.contains("mkinitcpio") || lower.contains("initramfs") {
        metadata.insert("hook_kind".to_owned(), "initramfs".to_owned());
    } else {
        metadata.insert("hook_kind".to_owned(), "alpm_transaction".to_owned());
    }
    RawIncidentEvent {
        source: IncidentSource::Pacman,
        severity: IncidentSeverity::Error,
        unit: if unit.trim().is_empty() {
            "pacman-alpm".to_owned()
        } else {
            unit.trim().to_owned()
        },
        message: message.to_owned(),
        timestamp_sec: None,
        metadata,
    }
}

fn extract_journal_field(val: &Value, key: &str) -> Option<String> {
    let field = val.get(key)?;
    if let Some(s) = field.as_str() {
        return Some(s.to_owned());
    }
    if let Some(arr) = field.as_array() {
        let bytes: Vec<u8> = arr
            .iter()
            .filter_map(|n| n.as_u64().and_then(|v| u8::try_from(v).ok()))
            .collect();
        return Some(String::from_utf8_lossy(&bytes).into_owned());
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_journalctl_json_and_promotes_coredump_and_filters_noise() {
        let line = r#"{"_SYSTEMD_UNIT":"mihomo.service","PRIORITY":"3","MESSAGE":"Failed with result 'exit-code' pid=1432","__REALTIME_TIMESTAMP":"1766054400000000","_PID":"1432"}"#;
        let parsed = parse_journalctl_json_line(line).expect("journal incident");
        assert_eq!(parsed.source, IncidentSource::Journal);
        assert_eq!(parsed.severity, IncidentSeverity::Error);
        assert_eq!(parsed.unit, "mihomo.service");
        assert_eq!(parsed.timestamp_sec, Some(1_766_054_400));

        let coredump_line = r#"{"SYSLOG_IDENTIFIER":"systemd-coredump","PRIORITY":"2","MESSAGE":"Process 9912 (waybar) dumped core on SIGSEGV","COREDUMP_EXE":"/usr/bin/waybar","COREDUMP_SIGNAL_NAME":"SIGSEGV"}"#;
        let cd = parse_journalctl_json_line(coredump_line).expect("coredump");
        assert_eq!(cd.source, IncidentSource::Coredump);
        assert_eq!(cd.severity, IncidentSeverity::Critical);
        assert_eq!(
            cd.metadata.get("signal").map(String::as_str),
            Some("SIGSEGV")
        );

        let noise = r#"{"_SYSTEMD_UNIT":"kernel","PRIORITY":"3","MESSAGE":"vmwgfx: 3D acceleration disabled on host"}"#;
        assert!(parse_journalctl_json_line(noise).is_none());
    }

    #[test]
    fn fingerprint_normalizes_pids_and_hex_addresses() {
        let fp1 = compute_fingerprint(
            "mihomo.service",
            "Process 1234 crashed at 0x7fff12ab34cd pid=1234",
        );
        let fp2 = compute_fingerprint(
            "mihomo.service",
            "Process 9876 crashed at 0x55aa00112233 pid=9876",
        );
        let fp3 = compute_fingerprint("sddm.service", "Process 9876 crashed at 0x55aa00112233");
        assert_eq!(fp1, fp2);
        assert_ne!(fp1, fp3);
    }
}
