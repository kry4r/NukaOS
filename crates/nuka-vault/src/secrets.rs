use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

/// Built-in vault namespace for `Nuka Mail` IMAP/SMTP & `OAuth2` credentials.
pub const NS_MAIL: &str = "nuka-mail";
/// Built-in vault namespace for `Nuka AI Hub` provider API keys.
pub const NS_AI_HUB: &str = "nuka-ai-hub";
/// Built-in vault namespace for user-defined custom secrets.
pub const NS_CUSTOM: &str = "nuka-custom";

/// Standard NukaOS Secret Service namespaces queried when listing all keys.
pub const KNOWN_NAMESPACES: &[&str] = &[NS_MAIL, NS_AI_HUB, NS_CUSTOM];

/// Safe secret metadata returned by `list` operations (NEVER contains raw secret values).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SecretMetadata {
    pub namespace: String,
    pub key: String,
    pub label: String,
    pub backend: String,
    pub updated_at_sec: u64,
}

/// Abstract secret storage backend (`org.freedesktop.secrets` or local `0600` fallback).
pub trait SecretBackend {
    fn backend_name(&self) -> &'static str;
    fn list(&self, namespace: Option<&str>) -> NukaResult<Vec<SecretMetadata>>;
    fn set(
        &self,
        namespace: &str,
        key: &str,
        label: &str,
        value: &str,
    ) -> NukaResult<SecretMetadata>;
    fn get(&self, namespace: &str, key: &str) -> NukaResult<String>;
    fn delete(&self, namespace: &str, key: &str) -> NukaResult<bool>;
}

/// Validate a namespace or key identifier to prevent injection or path traversal.
pub fn validate_identifier(kind: &str, raw: &str) -> NukaResult<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty()
        || trimmed.len() > 128
        || trimmed.starts_with('-')
        || trimmed.contains("..")
        || trimmed.contains('\n')
        || trimmed.contains('\r')
        || !trimmed.bytes().all(|b| {
            b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'@' | b':' | b'/')
        })
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid {kind} identifier '{raw}'"
        )));
    }
    Ok(trimmed.to_owned())
}

/// Default local fallback store path (`~/.local/state/nuka/vault-fallback.json`).
#[must_use]
pub fn default_fallback_store_path() -> PathBuf {
    NukaPaths::standard()
        .user_state_dir
        .join("vault-fallback.json")
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct StoredEntry {
    namespace: String,
    key: String,
    label: String,
    secret_value: String,
    updated_at_sec: u64,
}

#[derive(Debug, Default, Serialize, Deserialize)]
struct FallbackStoreFile {
    schema_version: u32,
    /// Map keyed by `"<namespace>\0<key>"` for deterministic ordering and strict namespace isolation.
    entries: BTreeMap<String, StoredEntry>,
}

/// Restricted-mode (`0600` on Unix) local JSON secret store used for headless/non-Linux fallback and testing.
#[derive(Debug, Clone)]
pub struct LocalFileBackend {
    path: PathBuf,
}

impl LocalFileBackend {
    #[must_use]
    pub const fn new(path: PathBuf) -> Self {
        Self { path }
    }

    #[must_use]
    pub fn path(&self) -> &Path {
        &self.path
    }

    fn load(&self) -> NukaResult<FallbackStoreFile> {
        if !self.path.is_file() {
            return Ok(FallbackStoreFile {
                schema_version: 1,
                entries: BTreeMap::new(),
            });
        }
        let raw = fs::read_to_string(&self.path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    fn save(&self, data: &FallbackStoreFile) -> NukaResult<()> {
        let parent = self
            .path
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."));
        let created_parent = !parent.exists();
        fs::create_dir_all(parent)?;
        if created_parent {
            restrict_dir_permissions(parent);
        }

        let bytes = serde_json::to_vec_pretty(data)?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        restrict_file_permissions(tmp.path());
        tmp.write_all(&bytes)?;
        tmp.as_file().sync_all()?;
        tmp.persist(&self.path)
            .map_err(|e| NukaError::Io(format!("persist local vault store: {}", e.error)))?;
        restrict_file_permissions(&self.path);
        Ok(())
    }

    fn entry_id(namespace: &str, key: &str) -> String {
        format!("{namespace}\u{0000}{key}")
    }
}

impl SecretBackend for LocalFileBackend {
    fn backend_name(&self) -> &'static str {
        "local-file-0600"
    }

    fn list(&self, namespace: Option<&str>) -> NukaResult<Vec<SecretMetadata>> {
        let filter_ns = match namespace {
            Some(ns) => Some(validate_identifier("namespace", ns)?),
            None => None,
        };
        let data = self.load()?;
        let mut out: Vec<SecretMetadata> = data
            .entries
            .values()
            .filter(|e| filter_ns.as_deref().is_none_or(|ns| e.namespace == ns))
            .map(|e| SecretMetadata {
                namespace: e.namespace.clone(),
                key: e.key.clone(),
                label: e.label.clone(),
                backend: self.backend_name().to_owned(),
                updated_at_sec: e.updated_at_sec,
            })
            .collect();
        out.sort_by(|a, b| {
            a.namespace
                .cmp(&b.namespace)
                .then_with(|| a.key.cmp(&b.key))
        });
        Ok(out)
    }

    fn set(
        &self,
        namespace: &str,
        key: &str,
        label: &str,
        value: &str,
    ) -> NukaResult<SecretMetadata> {
        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let lbl = if label.trim().is_empty() {
            format!("{ns}:{k}")
        } else {
            label.trim().to_owned()
        };
        if value.is_empty() {
            return Err(NukaError::ValidationFailed(
                "secret value cannot be empty".into(),
            ));
        }

        let _lock = VaultLockGuard::acquire(&self.path)?;
        let now = unix_now_sec();
        let mut data = self.load()?;
        data.schema_version = 1;
        data.entries.insert(
            Self::entry_id(&ns, &k),
            StoredEntry {
                namespace: ns.clone(),
                key: k.clone(),
                label: lbl.clone(),
                secret_value: value.to_owned(),
                updated_at_sec: now,
            },
        );
        self.save(&data)?;
        Ok(SecretMetadata {
            namespace: ns,
            key: k,
            label: lbl,
            backend: self.backend_name().to_owned(),
            updated_at_sec: now,
        })
    }

    fn get(&self, namespace: &str, key: &str) -> NukaResult<String> {
        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let data = self.load()?;
        data.entries
            .get(&Self::entry_id(&ns, &k))
            .map(|e| e.secret_value.clone())
            .ok_or_else(|| NukaError::NotFound(format!("secret '{ns}/{k}' not found")))
    }

    fn delete(&self, namespace: &str, key: &str) -> NukaResult<bool> {
        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let _lock = VaultLockGuard::acquire(&self.path)?;
        let mut data = self.load()?;
        let removed = data.entries.remove(&Self::entry_id(&ns, &k)).is_some();
        if removed {
            self.save(&data)?;
        }
        Ok(removed)
    }
}

/// Parse `secret-tool search --all service <ns>` output into [`SecretMetadata`] (never stores raw secrets).
#[must_use]
pub fn parse_secret_tool_search_output(raw: &str, default_ns: &str) -> Vec<SecretMetadata> {
    let mut items = Vec::new();
    let mut cur_ns = default_ns.to_owned();
    let mut cur_key: Option<String> = None;
    let mut cur_label = String::new();
    let mut cur_modified = 0u64;

    let flush = |items: &mut Vec<SecretMetadata>,
                 ns: &str,
                 key: &mut Option<String>,
                 label: &mut String,
                 modified: &mut u64| {
        if let Some(k) = key.take() {
            items.push(SecretMetadata {
                namespace: ns.to_owned(),
                key: k,
                label: if label.is_empty() {
                    format!("{ns}:secret")
                } else {
                    std::mem::take(label)
                },
                backend: "secret-service".to_owned(),
                updated_at_sec: *modified,
            });
        }
        label.clear();
        *modified = 0;
    };

    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with("[/org/freedesktop/secrets/") {
            flush(
                &mut items,
                &cur_ns,
                &mut cur_key,
                &mut cur_label,
                &mut cur_modified,
            );
            default_ns.clone_into(&mut cur_ns);
        } else if let Some(v) = trimmed.strip_prefix("label = ") {
            v.trim().clone_into(&mut cur_label);
        } else if let Some(v) = trimmed.strip_prefix("attribute.service = ") {
            v.trim().clone_into(&mut cur_ns);
        } else if let Some(v) = trimmed.strip_prefix("attribute.account = ") {
            cur_key = Some(v.trim().to_owned());
        } else if let Some(v) = trimmed.strip_prefix("modified = ") {
            cur_modified = parse_modified_timestamp(v.trim());
        }
    }
    flush(
        &mut items,
        &cur_ns,
        &mut cur_key,
        &mut cur_label,
        &mut cur_modified,
    );
    items
}

fn parse_modified_timestamp(raw: &str) -> u64 {
    if let Ok(ts) = raw.parse::<u64>() {
        return ts;
    }
    // Parse `YYYY-MM-DD HH:MM:SS` emitted by libsecret `secret-tool search`
    let Some((date_part, time_part)) = raw.split_once(' ').or_else(|| raw.split_once('T')) else {
        return 0;
    };
    let mut d = date_part.split('-');
    let mut t = time_part.trim_end_matches('Z').split(':');
    let (Ok(y), Ok(m), Ok(day), Ok(hh), Ok(mm), Ok(ss)) = (
        d.next().unwrap_or("").parse::<i64>(),
        d.next().unwrap_or("").parse::<i64>(),
        d.next().unwrap_or("").parse::<i64>(),
        t.next().unwrap_or("").parse::<i64>(),
        t.next().unwrap_or("").parse::<i64>(),
        t.next().unwrap_or("").parse::<i64>(),
    ) else {
        return 0;
    };
    if !(1970..=9999).contains(&y) || !(1..=12).contains(&m) || !(1..=31).contains(&day) {
        return 0;
    }
    // Howard Hinnant civil-from-days inverse (UTC)
    let adj_y = if m <= 2 { y - 1 } else { y };
    let era = adj_y.div_euclid(400);
    let yoe = adj_y - era * 400;
    let adj_m = if m > 2 { m - 3 } else { m + 9 };
    let doy = (153 * adj_m + 2) / 5 + day - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    let days = era * 146_097 + doe - 719_468;
    let secs = days * 86_400 + hh * 3600 + mm * 60 + ss;
    u64::try_from(secs).unwrap_or(0)
}

/// Linux `org.freedesktop.secrets` backend backed by `secret-tool`.
#[cfg(target_os = "linux")]
#[derive(Debug, Default, Clone, Copy)]
pub struct SecretToolBackend;

#[cfg(target_os = "linux")]
impl SecretToolBackend {
    /// Returns `true` when a session D-Bus is reachable and `org.freedesktop.secrets` answers cleanly.
    #[must_use]
    pub fn is_available() -> bool {
        use std::process::Command;

        let has_session_bus = std::env::var_os("DBUS_SESSION_BUS_ADDRESS").is_some()
            || std::env::var_os("XDG_RUNTIME_DIR")
                .is_some_and(|dir| Path::new(&dir).join("bus").exists());
        if !has_session_bus {
            return false;
        }
        Command::new("secret-tool")
            .args([
                "lookup",
                "service",
                "__nuka_vault_probe__",
                "account",
                "probe",
            ])
            .output()
            .is_ok_and(|out| {
                // Exit 0 (found) or exit 1 with empty stderr (not found) proves Secret Service is live;
                // missing `org.freedesktop.secrets` prints an error to stderr even with exit code 1.
                out.status.code().is_some_and(|c| c == 0 || c == 1)
                    && String::from_utf8_lossy(&out.stderr).trim().is_empty()
            })
    }
}

#[cfg(target_os = "linux")]
impl SecretBackend for SecretToolBackend {
    fn backend_name(&self) -> &'static str {
        "secret-service"
    }

    fn list(&self, namespace: Option<&str>) -> NukaResult<Vec<SecretMetadata>> {
        use std::process::Command;

        let namespaces: Vec<String> = if let Some(ns) = namespace {
            vec![validate_identifier("namespace", ns)?]
        } else {
            KNOWN_NAMESPACES.iter().map(|s| (*s).to_owned()).collect()
        };
        if let Some(mut via_dbus) = list_secret_service_metadata_dbus(&namespaces) {
            via_dbus.sort_by(|a, b| {
                a.namespace
                    .cmp(&b.namespace)
                    .then_with(|| a.key.cmp(&b.key))
            });
            return Ok(via_dbus);
        }
        let mut all = Vec::new();
        for ns in namespaces {
            // Merge stderr into stdout because `secret-tool search` writes item attributes to stderr.
            let out = Command::new("sh")
                .args([
                    "-c",
                    r#"secret-tool search --all service "$1" 2>&1"#,
                    "_",
                    &ns,
                ])
                .output()?;
            if out.status.success() {
                let text = String::from_utf8_lossy(&out.stdout);
                all.extend(parse_secret_tool_search_output(&text, &ns));
            }
        }
        all.sort_by(|a, b| {
            a.namespace
                .cmp(&b.namespace)
                .then_with(|| a.key.cmp(&b.key))
        });
        Ok(all)
    }

    fn set(
        &self,
        namespace: &str,
        key: &str,
        label: &str,
        value: &str,
    ) -> NukaResult<SecretMetadata> {
        use std::process::{Command, Stdio};

        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let lbl = if label.trim().is_empty() {
            format!("{ns}:{k}")
        } else {
            label.trim().to_owned()
        };
        if value.is_empty() {
            return Err(NukaError::ValidationFailed(
                "secret value cannot be empty".into(),
            ));
        }

        let label_flag = format!("--label={lbl}");
        let mut child = Command::new("secret-tool")
            .args(["store", &label_flag, "--", "service", &ns, "account", &k])
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .spawn()?;
        if let Some(mut stdin) = child.stdin.take()
            && let Err(err) = stdin.write_all(value.as_bytes())
            && err.kind() != std::io::ErrorKind::BrokenPipe
        {
            drop(stdin);
            let _ = child.kill();
            let _ = child.wait();
            return Err(err.into());
        }
        let out = child.wait_with_output()?;
        if !out.status.success() {
            let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
            return Err(NukaError::Io(format!("secret-tool store failed: {stderr}")));
        }
        Ok(SecretMetadata {
            namespace: ns,
            key: k,
            label: lbl,
            backend: self.backend_name().to_owned(),
            updated_at_sec: unix_now_sec(),
        })
    }

    fn get(&self, namespace: &str, key: &str) -> NukaResult<String> {
        use std::process::Command;

        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let out = Command::new("secret-tool")
            .args(["lookup", "service", &ns, "account", &k])
            .output()?;
        if !out.status.success() {
            return Err(NukaError::NotFound(format!("secret '{ns}/{k}' not found")));
        }
        let raw = String::from_utf8_lossy(&out.stdout)
            .trim_end_matches(['\r', '\n'])
            .to_owned();
        if raw.is_empty() {
            return Err(NukaError::NotFound(format!("secret '{ns}/{k}' not found")));
        }
        Ok(raw)
    }

    fn delete(&self, namespace: &str, key: &str) -> NukaResult<bool> {
        use std::process::Command;

        let ns = validate_identifier("namespace", namespace)?;
        let k = validate_identifier("key", key)?;
        let existed = self.get(&ns, &k).is_ok();
        let out = Command::new("secret-tool")
            .args(["clear", "service", &ns, "account", &k])
            .output()?;
        if !out.status.success() {
            return Err(NukaError::Io("secret-tool clear failed".into()));
        }
        Ok(existed)
    }
}

/// High-level Vault client auto-selecting `org.freedesktop.secrets` or the local `0600` store.
pub struct VaultClient {
    backend: Box<dyn SecretBackend + Send + Sync>,
}

impl VaultClient {
    /// Discover the best available backend on the current host.
    #[must_use]
    pub fn discover() -> Self {
        #[cfg(target_os = "linux")]
        {
            if SecretToolBackend::is_available() {
                return Self {
                    backend: Box::new(SecretToolBackend),
                };
            }
        }
        Self::local(default_fallback_store_path())
    }

    /// Construct a client explicitly backed by the restricted-mode `0600` local fallback file.
    #[must_use]
    pub fn local(path: PathBuf) -> Self {
        Self {
            backend: Box::new(LocalFileBackend::new(path)),
        }
    }

    #[must_use]
    pub fn backend_name(&self) -> &'static str {
        self.backend.backend_name()
    }

    /// List secret metadata only (NEVER returns raw secret values).
    pub fn list(&self, namespace: Option<&str>) -> NukaResult<Vec<SecretMetadata>> {
        self.backend.list(namespace)
    }

    pub fn set(
        &self,
        namespace: &str,
        key: &str,
        label: &str,
        value: &str,
    ) -> NukaResult<SecretMetadata> {
        self.backend.set(namespace, key, label, value)
    }

    pub fn get(&self, namespace: &str, key: &str) -> NukaResult<String> {
        self.backend.get(namespace, key)
    }

    pub fn delete(&self, namespace: &str, key: &str) -> NukaResult<bool> {
        self.backend.delete(namespace, key)
    }
}

#[cfg(unix)]
fn restrict_file_permissions(path: &Path) {
    use std::os::unix::fs::PermissionsExt;
    let _ = fs::set_permissions(path, fs::Permissions::from_mode(0o600));
}

#[cfg(not(unix))]
fn restrict_file_permissions(_path: &Path) {}

#[cfg(unix)]
fn restrict_dir_permissions(path: &Path) {
    use std::os::unix::fs::PermissionsExt;
    let _ = fs::set_permissions(path, fs::Permissions::from_mode(0o700));
}

#[cfg(not(unix))]
fn restrict_dir_permissions(_path: &Path) {}

#[cfg(target_os = "linux")]
fn list_secret_service_metadata_dbus(namespaces: &[String]) -> Option<Vec<SecretMetadata>> {
    use std::process::Command;

    const SCRIPT: &str = r#"
import json, sys
from gi.repository import Gio, GLib

bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
out = []
for ns in sys.argv[1:]:
    res = bus.call_sync(
        "org.freedesktop.secrets",
        "/org/freedesktop/secrets",
        "org.freedesktop.Secret.Service",
        "SearchItems",
        GLib.Variant("(a{ss})", ({"service": ns},)),
        GLib.VariantType.new("(aoao)"),
        Gio.DBusCallFlags.NONE,
        3000,
        None,
    )
    unlocked, locked = res.unpack()
    for obj_path in list(unlocked) + list(locked):
        props_res = bus.call_sync(
            "org.freedesktop.secrets",
            obj_path,
            "org.freedesktop.DBus.Properties",
            "GetAll",
            GLib.Variant("(s)", ("org.freedesktop.Secret.Item",)),
            GLib.VariantType.new("(a{sv})"),
            Gio.DBusCallFlags.NONE,
            3000,
            None,
        )
        props = props_res.unpack()[0]
        attrs = props.get("Attributes") or {}
        account = str(attrs.get("account") or "").strip()
        if not account:
            continue
        service = str(attrs.get("service") or ns).strip() or ns
        label = str(props.get("Label") or "").strip() or f"{service}:{account}"
        modified = int(props.get("Modified") or 0)
        out.append({
            "namespace": service,
            "key": account,
            "label": label,
            "backend": "secret-service",
            "updated_at_sec": modified,
        })
print(json.dumps(out))
"#;

    let out = Command::new("python3")
        .arg("-c")
        .arg(SCRIPT)
        .args(namespaces)
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    serde_json::from_slice::<Vec<SecretMetadata>>(&out.stdout).ok()
}

struct VaultLockGuard {
    path: PathBuf,
}

impl VaultLockGuard {
    fn acquire(target: &Path) -> NukaResult<Self> {
        let parent = target
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."));
        fs::create_dir_all(parent)?;
        let file_name = target.file_name().map_or_else(
            || "vault.lock".into(),
            |n| format!("{}.lock", n.to_string_lossy()),
        );
        let lock_path = parent.join(file_name);
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(5);
        loop {
            match fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&lock_path)
            {
                Ok(_) => return Ok(Self { path: lock_path }),
                Err(err) if err.kind() == std::io::ErrorKind::AlreadyExists => {
                    if let Ok(meta) = fs::metadata(&lock_path)
                        && let Ok(modified) = meta.modified()
                        && modified.elapsed().is_ok_and(|age| age.as_secs() >= 30)
                    {
                        let _ = fs::remove_file(&lock_path);
                        continue;
                    }
                    if std::time::Instant::now() >= deadline {
                        return Err(NukaError::Io(format!(
                            "timed out waiting for vault lock {}",
                            lock_path.display()
                        )));
                    }
                    std::thread::sleep(std::time::Duration::from_millis(15));
                }
                Err(err) => return Err(err.into()),
            }
        }
    }
}

impl Drop for VaultLockGuard {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}

fn unix_now_sec() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn crud_isolates_namespaces_and_never_leaks_secrets_in_list_metadata() {
        let dir = tempdir().expect("tempdir");
        let vault = VaultClient::local(dir.path().join("vault-fallback.json"));

        let meta_ai = vault
            .set(
                NS_AI_HUB,
                "anthropic",
                "Anthropic API Key",
                "sk-ant-super-secret-42",
            )
            .expect("set ai");
        assert_eq!(meta_ai.namespace, NS_AI_HUB);
        assert_eq!(meta_ai.key, "anthropic");

        let _ = vault
            .set(
                NS_MAIL,
                "dev@nukaos.dev",
                "Mail IMAP Password",
                "imap-pass-999",
            )
            .expect("set mail");
        let _ = vault
            .set(
                NS_CUSTOM,
                "anthropic",
                "Custom Key Same Name",
                "custom-val-777",
            )
            .expect("set custom");

        // Namespace isolation: same key name in different namespaces returns distinct secrets
        assert_eq!(
            vault.get(NS_AI_HUB, "anthropic").expect("get ai"),
            "sk-ant-super-secret-42"
        );
        assert_eq!(
            vault.get(NS_CUSTOM, "anthropic").expect("get custom"),
            "custom-val-777"
        );

        // List metadata MUST NOT contain any raw secret strings
        let all_meta = vault.list(None).expect("list all");
        assert_eq!(all_meta.len(), 3);
        let serialized_meta = serde_json::to_string(&all_meta).expect("serialize metadata");
        assert!(!serialized_meta.contains("sk-ant-super-secret-42"));
        assert!(!serialized_meta.contains("imap-pass-999"));
        assert!(!serialized_meta.contains("custom-val-777"));

        let mail_only = vault.list(Some(NS_MAIL)).expect("list mail");
        assert_eq!(mail_only.len(), 1);
        assert_eq!(mail_only[0].key, "dev@nukaos.dev");

        // Delete removes only the targeted namespace entry
        assert!(vault.delete(NS_AI_HUB, "anthropic").expect("delete"));
        assert!(vault.get(NS_AI_HUB, "anthropic").is_err());
        assert_eq!(
            vault
                .get(NS_CUSTOM, "anthropic")
                .expect("custom still intact"),
            "custom-val-777"
        );
    }

    #[test]
    fn parses_secret_tool_search_output_without_retaining_secret_values() {
        let raw = concat!(
            "[/org/freedesktop/secrets/collection/login/42]\n",
            "label = Anthropic Key\n",
            "secret = sk-ant-do-not-retain\n",
            "modified = 1766000000\n",
            "attribute.service = nuka-ai-hub\n",
            "attribute.account = anthropic\n",
        );
        let parsed = parse_secret_tool_search_output(raw, NS_AI_HUB);
        assert_eq!(parsed.len(), 1);
        assert_eq!(parsed[0].namespace, NS_AI_HUB);
        assert_eq!(parsed[0].key, "anthropic");
        assert_eq!(parsed[0].label, "Anthropic Key");
        let encoded = serde_json::to_string(&parsed).expect("serialize");
        assert!(!encoded.contains("sk-ant-do-not-retain"));
    }
}
