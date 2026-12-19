use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

/// Metadata for a discovered SSH public key in `~/.ssh/*.pub`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SshKeyInfo {
    pub name: String,
    pub public_key_path: PathBuf,
    pub private_key_exists: bool,
    pub key_type: String,
    pub comment: String,
    pub fingerprint: String,
}

/// Metadata for a secret GPG key reported by `gpg --list-secret-keys --with-colons`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct GpgKeyInfo {
    pub key_id: String,
    pub fingerprint: Option<String>,
    pub algorithm: String,
    pub key_length: Option<u32>,
    pub created_at: Option<String>,
    pub expires_at: Option<String>,
    pub uids: Vec<String>,
}

/// Default `~/.ssh` directory path.
#[must_use]
pub fn default_ssh_dir() -> PathBuf {
    NukaPaths::home_dir().join(".ssh")
}

/// Parse an OpenSSH public key line (`<key-type> <base64-blob> [comment...]`).
#[must_use]
pub fn parse_ssh_public_key_line(line: &str) -> Option<(String, String, String)> {
    let trimmed = line.trim();
    if trimmed.is_empty() || trimmed.starts_with('#') {
        return None;
    }
    let key_end = trimmed.find(char::is_whitespace)?;
    let key_type = &trimmed[..key_end];
    let after_key = trimmed[key_end..].trim_start();
    if after_key.is_empty() {
        return None;
    }
    let (blob, comment) = match after_key.find(char::is_whitespace) {
        Some(blob_end) => (
            &after_key[..blob_end],
            after_key[blob_end..].trim().to_owned(),
        ),
        None => (after_key, String::new()),
    };
    if key_type.is_empty() || blob.is_empty() {
        return None;
    }
    Some((key_type.to_owned(), blob.to_owned(), comment))
}

/// Compute the canonical OpenSSH `SHA256:<base64-no-pad>` fingerprint directly from a public key blob.
#[must_use]
pub fn compute_openssh_sha256_fingerprint(base64_blob: &str) -> Option<String> {
    let decoded = base64_decode(base64_blob)?;
    let digest = Sha256::digest(&decoded);
    Some(format!("SHA256:{}", base64_encode_no_pad(&digest)))
}

/// Scan `ssh_dir` for `*.pub` keys and extract key type, comment, private counterpart status,
/// and SHA-256 fingerprint (using `ssh-keygen -lf` when available, with pure-Rust fallback).
pub fn scan_ssh_dir(ssh_dir: &Path) -> NukaResult<Vec<SshKeyInfo>> {
    if !ssh_dir.is_dir() {
        return Ok(Vec::new());
    }
    let mut keys = Vec::new();
    for entry in fs::read_dir(ssh_dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.extension().and_then(|e| e.to_str()) != Some("pub") || !path.is_file() {
            continue;
        }
        let Ok(raw) = fs::read_to_string(&path) else {
            continue;
        };
        let Some(first_line) = raw
            .lines()
            .find(|l| !l.trim().is_empty() && !l.trim().starts_with('#'))
        else {
            continue;
        };
        let Some((key_type, blob, comment)) = parse_ssh_public_key_line(first_line) else {
            continue;
        };
        let name = path
            .file_stem()
            .map_or_else(String::new, |s| s.to_string_lossy().into_owned());
        let private_key_exists = ssh_dir.join(&name).is_file();
        let fingerprint = fingerprint_via_ssh_keygen(&path)
            .or_else(|| compute_openssh_sha256_fingerprint(&blob))
            .unwrap_or_else(|| "unknown".to_owned());

        keys.push(SshKeyInfo {
            name,
            public_key_path: path,
            private_key_exists,
            key_type,
            comment,
            fingerprint,
        });
    }
    keys.sort_by(|a, b| a.name.cmp(&b.name));
    Ok(keys)
}

/// Generate a new Ed25519 SSH key pair inside `ssh_dir` via `ssh-keygen`.
pub fn generate_ed25519_key(ssh_dir: &Path, name: &str, comment: &str) -> NukaResult<SshKeyInfo> {
    let clean_name = name.trim();
    if clean_name.is_empty()
        || clean_name.contains('/')
        || clean_name.contains('\\')
        || clean_name.contains("..")
        || !clean_name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.'))
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid SSH key name '{name}'"
        )));
    }
    fs::create_dir_all(ssh_dir)?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(ssh_dir, fs::Permissions::from_mode(0o700));
    }

    let priv_path = ssh_dir.join(clean_name);
    let pub_path = ssh_dir.join(format!("{clean_name}.pub"));
    if priv_path.exists() || pub_path.exists() {
        return Err(NukaError::ValidationFailed(format!(
            "SSH key '{}' already exists in {}",
            clean_name,
            ssh_dir.display()
        )));
    }

    let out = Command::new("ssh-keygen")
        .args(["-t", "ed25519", "-N", "", "-C", comment.trim(), "-f"])
        .arg(&priv_path)
        .output()
        .map_err(|e| NukaError::DaemonUnavailable(format!("spawn ssh-keygen: {e}")))?;

    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
        return Err(NukaError::Io(format!("ssh-keygen failed: {stderr}")));
    }

    let raw = fs::read_to_string(&pub_path)?;
    let (key_type, blob, parsed_comment) = parse_ssh_public_key_line(&raw).ok_or_else(|| {
        NukaError::Codec(format!(
            "unexpected public key output at {}",
            pub_path.display()
        ))
    })?;
    let fingerprint = fingerprint_via_ssh_keygen(&pub_path)
        .or_else(|| compute_openssh_sha256_fingerprint(&blob))
        .unwrap_or_else(|| "unknown".to_owned());

    Ok(SshKeyInfo {
        name: clean_name.to_owned(),
        public_key_path: pub_path,
        private_key_exists: priv_path.is_file(),
        key_type,
        comment: parsed_comment,
        fingerprint,
    })
}

/// Best-effort query of local GPG secret keys via `gpg --list-secret-keys --with-colons`.
#[must_use]
pub fn list_gpg_secret_keys() -> Vec<GpgKeyInfo> {
    let Ok(out) = Command::new("gpg")
        .args(["--batch", "--list-secret-keys", "--with-colons"])
        .output()
    else {
        return Vec::new();
    };
    if !out.status.success() {
        return Vec::new();
    }
    let raw = String::from_utf8_lossy(&out.stdout);
    parse_gpg_colons(&raw)
}

/// Parse `gpg --list-secret-keys --with-colons` colon-delimited output into [`GpgKeyInfo`] records.
#[must_use]
pub fn parse_gpg_colons(raw: &str) -> Vec<GpgKeyInfo> {
    let mut keys: Vec<GpgKeyInfo> = Vec::new();

    for line in raw.lines() {
        let fields: Vec<&str> = line.split(':').collect();
        if fields.is_empty() {
            continue;
        }
        match fields[0] {
            "sec" => {
                let key_length = fields.get(2).and_then(|s| s.parse::<u32>().ok());
                let alg_code = fields.get(3).copied().unwrap_or_default();
                let key_id = fields.get(4).copied().unwrap_or_default().to_owned();
                let created_at = fields
                    .get(5)
                    .copied()
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned);
                let expires_at = fields
                    .get(6)
                    .copied()
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned);
                keys.push(GpgKeyInfo {
                    key_id,
                    fingerprint: None,
                    algorithm: gpg_algorithm_name(alg_code).to_owned(),
                    key_length,
                    created_at,
                    expires_at,
                    uids: Vec::new(),
                });
            }
            "fpr" => {
                if let Some(last) = keys.last_mut()
                    && last.fingerprint.is_none()
                    && let Some(fpr) = fields.get(9).copied().filter(|s| !s.is_empty())
                {
                    last.fingerprint = Some(fpr.to_owned());
                }
            }
            "uid" => {
                if let Some(last) = keys.last_mut()
                    && let Some(uid) = fields.get(9).copied().filter(|s| !s.is_empty())
                {
                    last.uids.push(uid.to_owned());
                }
            }
            _ => {}
        }
    }

    keys
}

fn fingerprint_via_ssh_keygen(pub_path: &Path) -> Option<String> {
    let out = Command::new("ssh-keygen")
        .arg("-lf")
        .arg(pub_path)
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let stdout = String::from_utf8_lossy(&out.stdout);
    stdout.split_whitespace().nth(1).map(str::to_owned)
}

fn gpg_algorithm_name(code: &str) -> &'static str {
    match code {
        "1" => "RSA",
        "17" => "DSA",
        "18" => "ECDH",
        "19" => "ECDSA",
        "22" => "EdDSA",
        _ => "Unknown",
    }
}

fn base64_decode(input: &str) -> Option<Vec<u8>> {
    let cleaned: Vec<u8> = input.bytes().filter(|b| !b.is_ascii_whitespace()).collect();
    if cleaned.is_empty() || cleaned.len() % 4 != 0 {
        return None;
    }
    let mut out = Vec::with_capacity((cleaned.len() / 4) * 3);
    for chunk in cleaned.chunks_exact(4) {
        let v0 = b64_val(chunk[0])?;
        let v1 = b64_val(chunk[1])?;
        out.push((v0 << 2) | (v1 >> 4));
        if chunk[2] != b'=' {
            let v2 = b64_val(chunk[2])?;
            out.push((v1 << 4) | (v2 >> 2));
            if chunk[3] != b'=' {
                let v3 = b64_val(chunk[3])?;
                out.push((v2 << 6) | v3);
            }
        }
    }
    Some(out)
}

const fn b64_val(b: u8) -> Option<u8> {
    match b {
        b'A'..=b'Z' => Some(b - b'A'),
        b'a'..=b'z' => Some(b - b'a' + 26),
        b'0'..=b'9' => Some(b - b'0' + 52),
        b'+' => Some(62),
        b'/' => Some(63),
        _ => None,
    }
}

fn base64_encode_no_pad(bytes: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    let mut i = 0;
    while i < bytes.len() {
        let b0 = bytes[i];
        let b1 = bytes.get(i + 1).copied().unwrap_or(0);
        let b2 = bytes.get(i + 2).copied().unwrap_or(0);
        let n = (u32::from(b0) << 16) | (u32::from(b1) << 8) | u32::from(b2);
        out.push(TABLE[((n >> 18) & 0x3F) as usize] as char);
        out.push(TABLE[((n >> 12) & 0x3F) as usize] as char);
        if i + 1 < bytes.len() {
            out.push(TABLE[((n >> 6) & 0x3F) as usize] as char);
        }
        if i + 2 < bytes.len() {
            out.push(TABLE[(n & 0x3F) as usize] as char);
        }
        i += 3;
    }
    out
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn parses_ssh_public_keys_and_computes_sha256_fingerprint() {
        let dir = tempdir().expect("tempdir");
        let ssh_dir = dir.path().join(".ssh");
        fs::create_dir_all(&ssh_dir).expect("mkdir ssh");

        // Valid RFC 4253/OpenSSH Ed25519 test public key blob (zeroed 32-byte pubkey)
        let sample_pub = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA dev@nukaos.dev\n";
        fs::write(ssh_dir.join("id_ed25519.pub"), sample_pub).expect("write pub");
        fs::write(ssh_dir.join("id_ed25519"), "PRIVATE KEY PLACEHOLDER").expect("write priv");

        let scanned = scan_ssh_dir(&ssh_dir).expect("scan ssh");
        assert_eq!(scanned.len(), 1);
        assert_eq!(scanned[0].name, "id_ed25519");
        assert_eq!(scanned[0].key_type, "ssh-ed25519");
        assert_eq!(scanned[0].comment, "dev@nukaos.dev");
        assert!(scanned[0].private_key_exists);
        assert!(scanned[0].fingerprint.starts_with("SHA256:"));

        let pure_fp = compute_openssh_sha256_fingerprint(
            "AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
        )
        .expect("pure rust fp");
        assert_eq!(scanned[0].fingerprint, pure_fp);
    }

    #[test]
    fn parses_gpg_colon_output() {
        let sample = concat!(
            "sec:u:256:22:AABBCCDDEEFF0011:1734500000:::-:::scESC::::::23::0:\n",
            "fpr:::::::::0123456789ABCDEF0123456789ABCDEF01234567:\n",
            "uid:u::::1734500000::HASH::Nuka Dev <dev@nukaos.dev>::::::::::0:\n"
        );
        let keys = parse_gpg_colons(sample);
        assert_eq!(keys.len(), 1);
        assert_eq!(keys[0].key_id, "AABBCCDDEEFF0011");
        assert_eq!(keys[0].algorithm, "EdDSA");
        assert_eq!(keys[0].key_length, Some(256));
        assert_eq!(
            keys[0].fingerprint.as_deref(),
            Some("0123456789ABCDEF0123456789ABCDEF01234567")
        );
        assert_eq!(keys[0].uids, vec!["Nuka Dev <dev@nukaos.dev>"]);
    }
}
