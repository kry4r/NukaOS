use std::fmt::Write as _;
use std::fs;
use std::io::Write as _;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tempfile::NamedTempFile;

use crate::guard::SecretLeakGuard;

/// Current portable sync bundle JSON schema version.
pub const BUNDLE_SCHEMA_VERSION: u32 = 1;

/// Relative path under `$HOME` where pre-import backups are stored.
pub const SYNC_BACKUPS_REL_DIR: &str = ".local/state/nuka/sync-backups";

/// Canonical portable NukaOS configuration inventory (all paths relative to `$HOME`).
pub const MANAGED_CONFIG_PATHS: &[&str] = &[
    ".config/nuka/theme-overrides.toml",
    ".config/nuka/theme-state.toml",
    ".config/nuka/locale.json",
    ".config/nuka/scheduler.toml",
    ".config/nuka/soundscape.json",
    ".config/nuka/display-profiles.json",
    ".config/nuka/proxy-custom-rules.toml",
    ".config/hypr/user-overrides.conf",
    ".config/hypr/user-overrides.lua",
    ".config/quickshell/nuka/shell-config.json",
];

/// Single tracked configuration file inside a [`PortableBundle`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SyncedFile {
    pub rel_path: String,
    pub sha256: String,
    pub content: String,
}

/// Versioned portable workstation configuration bundle.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PortableBundle {
    pub schema_version: u32,
    pub exported_at: String,
    pub hostname: String,
    pub entries: Vec<SyncedFile>,
}

/// Per-file inventory status returned by [`inspect_status`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TrackedFileStatus {
    pub rel_path: String,
    pub present: bool,
    pub size_bytes: Option<u64>,
    pub sha256: Option<String>,
    pub secret_findings: usize,
}

/// Full local sync readiness report returned by `nuka-sync status`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SyncStatusReport {
    pub home_dir: String,
    pub sync_repo_dir: String,
    pub sync_repo_initialized: bool,
    pub present_count: usize,
    pub total_tracked: usize,
    pub total_secret_findings: usize,
    pub files: Vec<TrackedFileStatus>,
}

/// Summary returned by [`import_bundle`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ImportOutcome {
    pub dry_run: bool,
    pub schema_version: u32,
    pub source_hostname: String,
    pub backup_dir: Option<PathBuf>,
    pub backed_up_files: Vec<String>,
    pub written_files: Vec<String>,
    pub unchanged_files: Vec<String>,
}

/// Compute lowercase hexadecimal SHA-256 digest of `bytes`.
#[must_use]
pub fn compute_sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    let mut hex = String::with_capacity(64);
    for byte in digest {
        let _ = write!(hex, "{byte:02x}");
    }
    hex
}

/// Return `true` only if `rel_path` is an exact member of [`MANAGED_CONFIG_PATHS`].
#[must_use]
pub fn is_managed_rel_path(rel_path: &str) -> bool {
    MANAGED_CONFIG_PATHS.contains(&rel_path)
}

/// Inspect all managed configuration files under `home`, computing deterministic SHA-256 digests
/// and secret-leak counts without mutating disk state.
pub fn inspect_status(home: &Path, sync_repo: &Path) -> NukaResult<SyncStatusReport> {
    let mut files = Vec::with_capacity(MANAGED_CONFIG_PATHS.len());
    let mut present_count = 0usize;
    let mut total_secret_findings = 0usize;

    for &rel in MANAGED_CONFIG_PATHS {
        let full = join_rel_path(home, rel);
        if full.is_file() {
            let content = fs::read_to_string(&full).map_err(|err| {
                NukaError::Io(format!("read tracked file '{}': {err}", full.display()))
            })?;
            let bytes = content.as_bytes();
            let findings = SecretLeakGuard::scan_text(rel, &content).len();
            present_count += 1;
            total_secret_findings += findings;
            files.push(TrackedFileStatus {
                rel_path: rel.to_owned(),
                present: true,
                size_bytes: Some(bytes.len() as u64),
                sha256: Some(compute_sha256_hex(bytes)),
                secret_findings: findings,
            });
        } else {
            files.push(TrackedFileStatus {
                rel_path: rel.to_owned(),
                present: false,
                size_bytes: None,
                sha256: None,
                secret_findings: 0,
            });
        }
    }

    Ok(SyncStatusReport {
        home_dir: home.display().to_string(),
        sync_repo_dir: sync_repo.display().to_string(),
        sync_repo_initialized: sync_repo.join(".git").exists(),
        present_count,
        total_tracked: MANAGED_CONFIG_PATHS.len(),
        total_secret_findings,
        files,
    })
}

/// Collect all existing managed config files under `home` into an in-memory [`PortableBundle`].
///
/// When `sanitize` is `false`, any plaintext secret detected by [`SecretLeakGuard`] aborts export.
/// When `sanitize` is `true`, detected secrets are replaced with `[REDACTED_USE_NUKA_VAULT]`.
pub fn collect_portable_bundle(home: &Path, sanitize: bool) -> NukaResult<PortableBundle> {
    let mut raw_files: Vec<(&'static str, String)> = Vec::new();
    for &rel in MANAGED_CONFIG_PATHS {
        let full = join_rel_path(home, rel);
        if full.is_file() {
            let content = fs::read_to_string(&full).map_err(|err| {
                NukaError::Io(format!("read tracked file '{}': {err}", full.display()))
            })?;
            raw_files.push((rel, content));
        }
    }

    let entries = if sanitize {
        raw_files
            .into_iter()
            .map(|(rel, content)| {
                let (clean, _) = SecretLeakGuard::redact_text(rel, &content);
                let sha256 = compute_sha256_hex(clean.as_bytes());
                SyncedFile {
                    rel_path: rel.to_owned(),
                    sha256,
                    content: clean,
                }
            })
            .collect()
    } else {
        let refs: Vec<(&str, &str)> = raw_files
            .iter()
            .map(|(rel, content)| (*rel, content.as_str()))
            .collect();
        SecretLeakGuard::check_files(&refs)?;
        raw_files
            .into_iter()
            .map(|(rel, content)| {
                let sha256 = compute_sha256_hex(content.as_bytes());
                SyncedFile {
                    rel_path: rel.to_owned(),
                    sha256,
                    content,
                }
            })
            .collect()
    };

    Ok(PortableBundle {
        schema_version: BUNDLE_SCHEMA_VERSION,
        exported_at: utc_rfc3339_now(),
        hostname: detect_hostname(),
        entries,
    })
}

/// Atomically export all managed configs under `home` into a versioned JSON bundle at `out_path`.
///
/// Strictly enforces [`SecretLeakGuard`] before writing anything to disk.
pub fn export_bundle(home: &Path, out_path: &Path) -> NukaResult<PortableBundle> {
    export_bundle_with_options(home, out_path, false)
}

/// Atomically export managed configs into `out_path` with optional sanitized redaction mode.
pub fn export_bundle_with_options(
    home: &Path,
    out_path: &Path,
    sanitize: bool,
) -> NukaResult<PortableBundle> {
    let bundle = collect_portable_bundle(home, sanitize)?;
    write_bundle_atomic(&bundle, out_path)?;
    Ok(bundle)
}

/// Atomically write a [`PortableBundle`] as formatted JSON with LF trailing newline.
pub fn write_bundle_atomic(bundle: &PortableBundle, out_path: &Path) -> NukaResult<()> {
    let mut serialized = serde_json::to_string_pretty(bundle)?;
    serialized.push('\n');
    atomic_write_bytes(out_path, serialized.as_bytes())
}

/// Validate and import a [`PortableBundle`] into `home`.
///
/// - Rejects unsupported schema versions, unmanaged paths, path traversal, checksum mismatches,
///   and plaintext secrets.
/// - When `dry_run` is `true`, performs zero disk mutations and creates no backup directory.
/// - When `dry_run` is `false`, writes a pre-import backup of every existing target file under
///   `~/.local/state/nuka/sync-backups/<timestamp>/` before atomically updating any file.
pub fn import_bundle(home: &Path, bundle_path: &Path, dry_run: bool) -> NukaResult<ImportOutcome> {
    let raw = fs::read_to_string(bundle_path).map_err(|err| {
        NukaError::Io(format!(
            "read portable bundle '{}': {err}",
            bundle_path.display()
        ))
    })?;
    let bundle: PortableBundle = serde_json::from_str(&raw)?;
    validate_bundle(&bundle)?;

    let mut to_write: Vec<&SyncedFile> = Vec::new();
    let mut to_backup: Vec<(String, PathBuf)> = Vec::new();
    let mut unchanged_files = Vec::new();

    for entry in &bundle.entries {
        let dest = join_rel_path(home, &entry.rel_path);
        if dest.is_file() {
            let existing = fs::read(&dest).map_err(|err| {
                NukaError::Io(format!("read existing file '{}': {err}", dest.display()))
            })?;
            if compute_sha256_hex(&existing) == entry.sha256 {
                unchanged_files.push(entry.rel_path.clone());
                continue;
            }
            to_backup.push((entry.rel_path.clone(), dest));
        }
        to_write.push(entry);
    }

    let backed_up_files: Vec<String> = to_backup.iter().map(|(rel, _)| rel.clone()).collect();
    let written_files: Vec<String> = to_write.iter().map(|e| e.rel_path.clone()).collect();

    if dry_run {
        return Ok(ImportOutcome {
            dry_run: true,
            schema_version: bundle.schema_version,
            source_hostname: bundle.hostname,
            backup_dir: None,
            backed_up_files,
            written_files,
            unchanged_files,
        });
    }

    let backup_dir = if to_backup.is_empty() {
        None
    } else {
        let dir = create_unique_backup_dir(home)?;
        for (rel, existing_path) in &to_backup {
            let backup_dest = join_rel_path(&dir, rel);
            if let Some(parent) = backup_dest.parent() {
                fs::create_dir_all(parent)?;
            }
            fs::copy(existing_path, &backup_dest).map_err(|err| {
                NukaError::Io(format!(
                    "backup '{}' -> '{}': {err}",
                    existing_path.display(),
                    backup_dest.display()
                ))
            })?;
        }
        Some(dir)
    };

    for entry in to_write {
        let dest = join_rel_path(home, &entry.rel_path);
        atomic_write_bytes(&dest, entry.content.as_bytes())?;
    }

    Ok(ImportOutcome {
        dry_run: false,
        schema_version: bundle.schema_version,
        source_hostname: bundle.hostname,
        backup_dir,
        backed_up_files,
        written_files,
        unchanged_files,
    })
}

/// Validate schema version, managed path whitelist, SHA-256 checksums, and secret-free contents.
pub fn validate_bundle(bundle: &PortableBundle) -> NukaResult<()> {
    if bundle.schema_version != BUNDLE_SCHEMA_VERSION {
        return Err(NukaError::ValidationFailed(format!(
            "unsupported portable bundle schema_version {} (expected {BUNDLE_SCHEMA_VERSION})",
            bundle.schema_version
        )));
    }

    for entry in &bundle.entries {
        if !is_managed_rel_path(&entry.rel_path) {
            return Err(NukaError::ValidationFailed(format!(
                "bundle contains unmanaged or unsafe path '{}'",
                entry.rel_path
            )));
        }
        let actual_sha = compute_sha256_hex(entry.content.as_bytes());
        if actual_sha != entry.sha256 {
            return Err(NukaError::ValidationFailed(format!(
                "SHA-256 mismatch for '{}' (expected {}, got {actual_sha})",
                entry.rel_path, entry.sha256
            )));
        }
    }

    let pairs: Vec<(&str, &str)> = bundle
        .entries
        .iter()
        .map(|e| (e.rel_path.as_str(), e.content.as_str()))
        .collect();
    SecretLeakGuard::check_files(&pairs)?;
    Ok(())
}

/// Atomically write `bytes` to `target` via same-directory `NamedTempFile` + persist.
pub fn atomic_write_bytes(target: &Path, bytes: &[u8]) -> NukaResult<()> {
    let parent = target
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(bytes)?;
    tmp.as_file().sync_all()?;
    tmp.persist(target)
        .map_err(|err| NukaError::Io(format!("persist '{}': {}", target.display(), err.error)))?;
    Ok(())
}

pub(crate) fn join_rel_path(base: &Path, rel: &str) -> PathBuf {
    let mut out = base.to_path_buf();
    for part in rel.split('/') {
        if !part.is_empty() {
            out.push(part);
        }
    }
    out
}

fn create_unique_backup_dir(home: &Path) -> NukaResult<PathBuf> {
    let root = join_rel_path(home, SYNC_BACKUPS_REL_DIR);
    fs::create_dir_all(&root)?;
    let stamp = compact_utc_timestamp();
    let base_candidate = root.join(&stamp);
    if !base_candidate.exists() {
        fs::create_dir_all(&base_candidate)?;
        return Ok(base_candidate);
    }
    for suffix in 1u32..=999 {
        let candidate = root.join(format!("{stamp}-{suffix:03}"));
        if !candidate.exists() {
            fs::create_dir_all(&candidate)?;
            return Ok(candidate);
        }
    }
    Err(NukaError::Io(format!(
        "exhausted unique backup directory names under '{}'",
        root.display()
    )))
}

fn detect_hostname() -> String {
    if let Ok(name) = std::env::var("HOSTNAME")
        && !name.trim().is_empty()
    {
        return name.trim().to_owned();
    }
    if let Ok(name) = std::env::var("COMPUTERNAME")
        && !name.trim().is_empty()
    {
        return name.trim().to_owned();
    }
    if let Ok(raw) = fs::read_to_string("/etc/hostname") {
        let trimmed = raw.trim();
        if !trimmed.is_empty() {
            return trimmed.to_owned();
        }
    }
    "nuka-host".to_owned()
}

pub(crate) fn utc_rfc3339_now() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    let (y, m, d, hh, mm, ss) = split_unix_secs_utc(secs);
    format!("{y:04}-{m:02}-{d:02}T{hh:02}:{mm:02}:{ss:02}Z")
}

fn compact_utc_timestamp() -> String {
    let dur = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    let (y, m, d, hh, mm, ss) = split_unix_secs_utc(dur.as_secs());
    let ms = dur.subsec_millis();
    format!("{y:04}{m:02}{d:02}T{hh:02}{mm:02}{ss:02}Z-{ms:03}")
}

#[allow(clippy::cast_possible_wrap, clippy::cast_sign_loss)]
const fn split_unix_secs_utc(secs: u64) -> (i64, u64, u64, u64, u64, u64) {
    let days = secs / 86_400;
    let rem = secs % 86_400;
    let hour = rem / 3_600;
    let minute = (rem % 3_600) / 60;
    let second = rem % 60;

    let z = (days as i64) + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = if m <= 2 { y + 1 } else { y };

    (year, m, d, hour, minute, second)
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    fn write_home_file(home: &Path, rel: &str, content: &str) {
        let path = join_rel_path(home, rel);
        fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
        fs::write(&path, content).expect("write");
    }

    #[test]
    fn clean_round_trip_export_and_import_into_fresh_home() {
        let src_home = tempdir().expect("src home");
        let dst_home = tempdir().expect("dst home");
        let bundle_dir = tempdir().expect("bundle dir");
        let bundle_path = bundle_dir.path().join("nuka-sync-bundle.json");

        write_home_file(
            src_home.path(),
            ".config/nuka/theme-overrides.toml",
            "accent = \"#D4AF37\"\n",
        );
        write_home_file(
            src_home.path(),
            ".config/nuka/locale.json",
            "{\"lang\":\"en_US\"}\n",
        );
        write_home_file(
            src_home.path(),
            ".config/hypr/user-overrides.conf",
            "input { kb_layout = us }\n",
        );

        let exported = export_bundle(src_home.path(), &bundle_path).expect("export ok");
        assert_eq!(exported.schema_version, BUNDLE_SCHEMA_VERSION);
        assert_eq!(exported.entries.len(), 3);

        let outcome = import_bundle(dst_home.path(), &bundle_path, false).expect("import ok");
        assert!(!outcome.dry_run);
        assert_eq!(outcome.written_files.len(), 3);
        assert_eq!(outcome.backed_up_files, Vec::<String>::new());
        assert!(outcome.backup_dir.is_none());

        assert_eq!(
            fs::read_to_string(join_rel_path(
                dst_home.path(),
                ".config/nuka/theme-overrides.toml"
            ))
            .expect("read"),
            "accent = \"#D4AF37\"\n"
        );
        assert_eq!(
            fs::read_to_string(join_rel_path(
                dst_home.path(),
                ".config/hypr/user-overrides.conf"
            ))
            .expect("read"),
            "input { kb_layout = us }\n"
        );
    }

    #[test]
    fn creates_pre_import_backup_before_overwriting_existing_files() {
        let src_home = tempdir().expect("src home");
        let dst_home = tempdir().expect("dst home");
        let bundle_dir = tempdir().expect("bundle dir");
        let bundle_path = bundle_dir.path().join("bundle.json");

        write_home_file(
            src_home.path(),
            ".config/nuka/theme-state.toml",
            "active_mode = \"light\"\n",
        );
        write_home_file(
            dst_home.path(),
            ".config/nuka/theme-state.toml",
            "active_mode = \"dark\"\n",
        );

        export_bundle(src_home.path(), &bundle_path).expect("export ok");
        let outcome = import_bundle(dst_home.path(), &bundle_path, false).expect("import ok");

        assert_eq!(
            outcome.backed_up_files,
            vec![".config/nuka/theme-state.toml"]
        );
        assert_eq!(outcome.written_files, vec![".config/nuka/theme-state.toml"]);
        let backup_dir = outcome.backup_dir.expect("backup dir created");
        assert!(backup_dir.starts_with(join_rel_path(dst_home.path(), SYNC_BACKUPS_REL_DIR)));

        let backed_up_content =
            fs::read_to_string(join_rel_path(&backup_dir, ".config/nuka/theme-state.toml"))
                .expect("read backup");
        assert_eq!(backed_up_content, "active_mode = \"dark\"\n");

        let live_content = fs::read_to_string(join_rel_path(
            dst_home.path(),
            ".config/nuka/theme-state.toml",
        ))
        .expect("read live");
        assert_eq!(live_content, "active_mode = \"light\"\n");
    }

    #[test]
    fn dry_run_import_does_not_mutate_target_or_create_backups() {
        let src_home = tempdir().expect("src home");
        let dst_home = tempdir().expect("dst home");
        let bundle_dir = tempdir().expect("bundle dir");
        let bundle_path = bundle_dir.path().join("bundle.json");

        write_home_file(
            src_home.path(),
            ".config/nuka/soundscape.json",
            "{\"enabled\":true}\n",
        );
        write_home_file(
            dst_home.path(),
            ".config/nuka/soundscape.json",
            "{\"enabled\":false}\n",
        );

        export_bundle(src_home.path(), &bundle_path).expect("export ok");
        let outcome = import_bundle(dst_home.path(), &bundle_path, true).expect("dry run ok");

        assert!(outcome.dry_run);
        assert_eq!(
            outcome.backed_up_files,
            vec![".config/nuka/soundscape.json"]
        );
        assert_eq!(outcome.written_files, vec![".config/nuka/soundscape.json"]);
        assert!(outcome.backup_dir.is_none());
        assert!(!join_rel_path(dst_home.path(), SYNC_BACKUPS_REL_DIR).exists());
        assert_eq!(
            fs::read_to_string(join_rel_path(
                dst_home.path(),
                ".config/nuka/soundscape.json"
            ))
            .expect("read"),
            "{\"enabled\":false}\n"
        );
    }

    #[test]
    fn status_reports_deterministic_sha256_and_export_rejects_secrets() {
        let home = tempdir().expect("home");
        let repo = tempdir().expect("repo");
        let out_bundle = repo.path().join("out.json");

        let clean_body = "lang = \"zh_CN\"\n";
        write_home_file(home.path(), ".config/nuka/locale.json", clean_body);

        let status1 = inspect_status(home.path(), repo.path()).expect("status 1");
        let status2 = inspect_status(home.path(), repo.path()).expect("status 2");
        assert_eq!(status1.files, status2.files);
        assert_eq!(status1.present_count, 1);
        assert_eq!(status1.total_tracked, MANAGED_CONFIG_PATHS.len());
        assert_eq!(status1.total_secret_findings, 0);

        let locale_entry = status1
            .files
            .iter()
            .find(|f| f.rel_path == ".config/nuka/locale.json")
            .expect("locale entry");
        assert_eq!(
            locale_entry.sha256.as_deref(),
            Some(compute_sha256_hex(clean_body.as_bytes()).as_str())
        );

        // Inject a plaintext API key into a tracked file -> status flags it & export refuses
        write_home_file(
            home.path(),
            ".config/nuka/proxy-custom-rules.toml",
            "api_key = \"sk-live-secret1234567890\"\n",
        );
        let status_dirty = inspect_status(home.path(), repo.path()).expect("dirty status");
        assert!(status_dirty.total_secret_findings >= 1);

        let err = export_bundle(home.path(), &out_bundle).expect_err("must block secret leak");
        assert!(err.to_string().contains("nuka-vault"));
        assert!(!out_bundle.exists(), "blocked export must not write bundle");
    }

    #[test]
    fn import_rejects_unmanaged_paths_and_corrupted_checksums() {
        let dst_home = tempdir().expect("dst");
        let dir = tempdir().expect("dir");

        // Unmanaged traversal path
        let bad_path_bundle = PortableBundle {
            schema_version: BUNDLE_SCHEMA_VERSION,
            exported_at: utc_rfc3339_now(),
            hostname: "attacker".into(),
            entries: vec![SyncedFile {
                rel_path: ".ssh/authorized_keys".into(),
                sha256: compute_sha256_hex(b"ssh-ed25519 AAAA"),
                content: "ssh-ed25519 AAAA".into(),
            }],
        };
        let p1 = dir.path().join("bad-path.json");
        write_bundle_atomic(&bad_path_bundle, &p1).expect("write");
        assert!(import_bundle(dst_home.path(), &p1, false).is_err());

        // Corrupted checksum
        let bad_sha_bundle = PortableBundle {
            schema_version: BUNDLE_SCHEMA_VERSION,
            exported_at: utc_rfc3339_now(),
            hostname: "peer".into(),
            entries: vec![SyncedFile {
                rel_path: ".config/nuka/locale.json".into(),
                sha256: "0000000000000000000000000000000000000000000000000000000000000000".into(),
                content: "{\"lang\":\"en\"}\n".into(),
            }],
        };
        let p2 = dir.path().join("bad-sha.json");
        write_bundle_atomic(&bad_sha_bundle, &p2).expect("write");
        assert!(import_bundle(dst_home.path(), &p2, false).is_err());
    }
}
