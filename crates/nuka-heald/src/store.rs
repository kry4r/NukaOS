use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

use crate::parser::{IncidentSeverity, IncidentSource, RawIncidentEvent, compute_fingerprint};
use crate::sanitizer::sanitize_log_text;

/// Default deduplication window in seconds for `(unit, fingerprint_hash)`.
pub const DEFAULT_DEDUP_WINDOW_SECS: u64 = 60;

/// Lifecycle state of a persisted system incident.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum IncidentStatus {
    Open,
    Resolved,
}

/// Sanitized, deduplicated system incident persisted at `~/.local/state/nuka/incidents/<id>.json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct IncidentRecord {
    pub id: String,
    pub source: IncidentSource,
    pub severity: IncidentSeverity,
    pub unit: String,
    pub fingerprint_hash: String,
    pub summary: String,
    pub sanitized_message: String,
    pub redactions_applied: usize,
    pub occurrences: u64,
    pub first_seen_sec: u64,
    pub last_seen_sec: u64,
    pub status: IncidentStatus,
    pub resolved_at_sec: Option<u64>,
    pub metadata: BTreeMap<String, String>,
}

/// Result returned by [`IncidentStore::ingest`] and [`IncidentStore::ingest_at`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct IngestOutcome {
    pub incident: IncidentRecord,
    pub deduplicated: bool,
    pub path: PathBuf,
}

/// Persistent JSON incident store managing `~/.local/state/nuka/incidents/<id>.json`.
#[derive(Debug, Clone)]
pub struct IncidentStore {
    dir: PathBuf,
    dedup_window_secs: u64,
}

impl IncidentStore {
    #[must_use]
    pub const fn new(dir: PathBuf, dedup_window_secs: u64) -> Self {
        Self {
            dir,
            dedup_window_secs,
        }
    }

    #[must_use]
    pub fn discover() -> Self {
        let dir = NukaPaths::standard().user_state_dir.join("incidents");
        Self::new(dir, DEFAULT_DEDUP_WINDOW_SECS)
    }

    #[must_use]
    pub fn dir(&self) -> &Path {
        &self.dir
    }

    /// Ingest a raw incident using the current wall-clock timestamp.
    pub fn ingest(&self, event: &RawIncidentEvent) -> NukaResult<IngestOutcome> {
        let now = event.timestamp_sec.unwrap_or_else(unix_now_sec);
        self.ingest_at(event, now)
    }

    /// Ingest a raw incident at an explicit Unix timestamp (enables deterministic 60s dedup tests).
    pub fn ingest_at(&self, event: &RawIncidentEvent, now_sec: u64) -> NukaResult<IngestOutcome> {
        let unit = event.unit.trim();
        if unit.is_empty() {
            return Err(NukaError::ValidationFailed(
                "incident unit cannot be empty".into(),
            ));
        }
        if event.message.trim().is_empty() {
            return Err(NukaError::ValidationFailed(
                "incident message cannot be empty".into(),
            ));
        }

        let sanitized_msg = sanitize_log_text(&event.message);
        let mut total_redactions = sanitized_msg.redactions_applied;
        let mut clean_meta = BTreeMap::new();
        for (k, v) in &event.metadata {
            let s = sanitize_log_text(v);
            total_redactions += s.redactions_applied;
            clean_meta.insert(k.clone(), s.text);
        }

        let fingerprint = compute_fingerprint(unit, &sanitized_msg.text);
        let summary = build_summary(unit, &sanitized_msg.text);

        fs::create_dir_all(&self.dir)?;
        let _lock = IncidentLockGuard::acquire(&self.dir)?;

        // Check existing open incidents for (unit, fingerprint_hash) within dedup_window_secs.
        if let Some(mut existing) = self.find_dedup_match(unit, &fingerprint, now_sec)? {
            existing.occurrences = existing.occurrences.saturating_add(1);
            existing.last_seen_sec = existing.last_seen_sec.max(now_sec);
            let path = self.persist_record(&existing)?;
            return Ok(IngestOutcome {
                incident: existing,
                deduplicated: true,
                path,
            });
        }

        let id = self.allocate_incident_id(now_sec, &fingerprint);
        let record = IncidentRecord {
            id,
            source: event.source,
            severity: event.severity,
            unit: unit.to_owned(),
            fingerprint_hash: fingerprint,
            summary,
            sanitized_message: sanitized_msg.text,
            redactions_applied: total_redactions,
            occurrences: 1,
            first_seen_sec: now_sec,
            last_seen_sec: now_sec,
            status: IncidentStatus::Open,
            resolved_at_sec: None,
            metadata: clean_meta,
        };
        let path = self.persist_record(&record)?;
        Ok(IngestOutcome {
            incident: record,
            deduplicated: false,
            path,
        })
    }

    /// List persisted incidents sorted newest-first; set `include_resolved = false` for open only.
    pub fn list(&self, include_resolved: bool) -> NukaResult<Vec<IncidentRecord>> {
        if !self.dir.exists() {
            return Ok(Vec::new());
        }
        let mut records = Vec::new();
        for entry in fs::read_dir(&self.dir)? {
            let entry = entry?;
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("json") {
                continue;
            }
            if let Ok(raw) = fs::read_to_string(&path)
                && let Ok(rec) = serde_json::from_str::<IncidentRecord>(&raw)
                && (include_resolved || rec.status == IncidentStatus::Open)
            {
                records.push(rec);
            }
        }
        records.sort_by(|a, b| {
            b.last_seen_sec
                .cmp(&a.last_seen_sec)
                .then_with(|| b.id.cmp(&a.id))
        });
        Ok(records)
    }

    /// Load a single incident by ID.
    pub fn get(&self, id: &str) -> NukaResult<IncidentRecord> {
        let path = self.incident_path(id)?;
        if !path.is_file() {
            return Err(NukaError::NotFound(format!("incident '{id}' not found")));
        }
        let raw = fs::read_to_string(path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    /// Mark an incident as resolved and persist atomically.
    pub fn resolve(&self, id: &str) -> NukaResult<IncidentRecord> {
        let _ = self.incident_path(id)?;
        if !self.dir.exists() {
            return Err(NukaError::NotFound(format!("incident '{id}' not found")));
        }
        let _lock = IncidentLockGuard::acquire(&self.dir)?;
        let mut rec = self.get(id)?;
        rec.status = IncidentStatus::Resolved;
        rec.resolved_at_sec = Some(unix_now_sec());
        let _ = self.persist_record(&rec)?;
        Ok(rec)
    }

    fn find_dedup_match(
        &self,
        unit: &str,
        fingerprint: &str,
        now_sec: u64,
    ) -> NukaResult<Option<IncidentRecord>> {
        let open = self.list(false)?;
        Ok(open.into_iter().find(|rec| {
            rec.unit.eq_ignore_ascii_case(unit)
                && rec.fingerprint_hash == fingerprint
                && now_sec.abs_diff(rec.last_seen_sec) <= self.dedup_window_secs
        }))
    }

    fn allocate_incident_id(&self, now_sec: u64, fingerprint: &str) -> String {
        let base = format!("inc-{now_sec:x}-{}", &fingerprint[..8]);
        let mut candidate = base.clone();
        let mut suffix = 1u32;
        while self.dir.join(format!("{candidate}.json")).exists() {
            candidate = format!("{base}-{suffix}");
            suffix += 1;
        }
        candidate
    }

    fn incident_path(&self, id: &str) -> NukaResult<PathBuf> {
        let trimmed = id.trim();
        if trimmed.is_empty()
            || trimmed.contains('/')
            || trimmed.contains('\\')
            || trimmed.contains("..")
            || !trimmed
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_'))
        {
            return Err(NukaError::ValidationFailed(format!(
                "invalid incident id '{id}'"
            )));
        }
        Ok(self.dir.join(format!("{trimmed}.json")))
    }

    fn persist_record(&self, record: &IncidentRecord) -> NukaResult<PathBuf> {
        fs::create_dir_all(&self.dir)?;
        let target = self.incident_path(&record.id)?;
        let bytes = serde_json::to_vec_pretty(record)?;
        let mut tmp = NamedTempFile::new_in(&self.dir)?;
        tmp.write_all(&bytes)?;
        tmp.as_file().sync_all()?;
        tmp.persist(&target)
            .map_err(|e| NukaError::Io(format!("persist incident {}: {}", record.id, e.error)))?;
        Ok(target)
    }
}

fn build_summary(unit: &str, sanitized_message: &str) -> String {
    let first_line = sanitized_message
        .lines()
        .find(|l| !l.trim().is_empty())
        .unwrap_or("")
        .trim();
    let snippet: String = first_line.chars().take(120).collect();
    format!("{unit}: {snippet}")
}

struct IncidentLockGuard {
    path: PathBuf,
}

impl IncidentLockGuard {
    fn acquire(dir: &Path) -> NukaResult<Self> {
        fs::create_dir_all(dir)?;
        let lock_path = dir.join(".incidents.lock");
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
                            "timed out waiting for incident store lock {}",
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

impl Drop for IncidentLockGuard {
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
    use crate::parser::{parse_coredump_event, parse_pacman_hook_event};

    #[test]
    fn deduplicates_within_60s_and_opens_new_incident_after_window() {
        let dir = tempdir().expect("tempdir");
        let store = IncidentStore::new(dir.path().join("incidents"), DEFAULT_DEDUP_WINDOW_SECS);

        let ev1 = RawIncidentEvent {
            source: IncidentSource::Journal,
            severity: IncidentSeverity::Error,
            unit: "mihomo.service".into(),
            message:
                "Failed connecting to 192.168.10.5 pid=1001 Authorization: Bearer secret_tok_999"
                    .into(),
            timestamp_sec: Some(1000),
            metadata: BTreeMap::new(),
        };
        let first = store.ingest_at(&ev1, 1000).expect("ingest 1");
        assert!(!first.deduplicated);
        assert_eq!(first.incident.occurrences, 1);
        assert!(first.incident.redactions_applied >= 2);
        assert!(first.path.is_file());

        // Verify raw sensitive data never hits disk
        let disk_raw = fs::read_to_string(&first.path).expect("read disk json");
        assert!(!disk_raw.contains("192.168.10.5"));
        assert!(!disk_raw.contains("secret_tok_999"));
        assert!(disk_raw.contains("[REDACTED_IP]"));
        assert!(disk_raw.contains("[REDACTED_TOKEN]"));

        // Same unit + structurally identical message 30s later -> deduplicated!
        let ev2 = RawIncidentEvent {
            message:
                "Failed connecting to 192.168.10.9 pid=2002 Authorization: Bearer other_tok_111"
                    .into(),
            ..ev1.clone()
        };
        let second = store.ingest_at(&ev2, 1030).expect("ingest 2");
        assert!(second.deduplicated);
        assert_eq!(second.incident.id, first.incident.id);
        assert_eq!(second.incident.occurrences, 2);
        assert_eq!(second.incident.last_seen_sec, 1030);

        // 61s after last_seen (1030 + 61 = 1091) -> creates a new incident!
        let third = store.ingest_at(&ev2, 1091).expect("ingest 3");
        assert!(!third.deduplicated);
        assert_ne!(third.incident.id, first.incident.id);
        assert_eq!(store.list(false).expect("list open").len(), 2);
    }

    #[test]
    fn persists_shows_and_resolves_coredump_and_pacman_incidents() {
        let dir = tempdir().expect("tempdir");
        let store = IncidentStore::new(dir.path().join("incidents"), DEFAULT_DEDUP_WINDOW_SECS);

        let cd = parse_coredump_event(
            "systemd-coredump",
            "Process 412 (nuka-files) terminated by SIGABRT for user dev@nukaos.dev",
        );
        let cd_out = store.ingest_at(&cd, 2000).expect("coredump ingest");
        assert_eq!(cd_out.incident.source, IncidentSource::Coredump);
        assert_eq!(
            cd_out.incident.metadata.get("signal").map(String::as_str),
            Some("SIGABRT")
        );
        assert!(!cd_out.incident.sanitized_message.contains("dev@nukaos.dev"));

        let pac = parse_pacman_hook_event(
            "pacman-alpm",
            "mkinitcpio hook failed with exit code 1 (password=mysecret)",
        );
        let pac_out = store.ingest_at(&pac, 2005).expect("pacman ingest");
        assert_eq!(pac_out.incident.source, IncidentSource::Pacman);
        assert!(!pac_out.incident.sanitized_message.contains("mysecret"));

        let fetched = store.get(&cd_out.incident.id).expect("show");
        assert_eq!(fetched.id, cd_out.incident.id);

        let resolved = store.resolve(&cd_out.incident.id).expect("resolve");
        assert_eq!(resolved.status, IncidentStatus::Resolved);
        assert!(resolved.resolved_at_sec.is_some());

        assert_eq!(store.list(false).expect("open only").len(), 1);
        assert_eq!(store.list(true).expect("all").len(), 2);
    }
}
