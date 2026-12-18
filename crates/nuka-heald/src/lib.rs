//! NukaOS system self-healing incident watcher and store.
//!
//! Ingests structured failure events from `journalctl -o json`, `systemd-coredump`,
//! and Pacman ALPM hooks, applies 60-second `(unit, fingerprint_hash)` deduplication,
//! sanitizes sensitive tokens/PII before disk persistence, and exposes incident
//! queries for `nuka-mcp` and desktop notifications.

pub mod parser;
pub mod sanitizer;
pub mod store;

pub use parser::{
    IncidentSeverity, IncidentSource, RawIncidentEvent, compute_fingerprint, is_benign_noise,
    parse_coredump_event, parse_journalctl_json_line, parse_pacman_hook_event,
};
pub use sanitizer::{SanitizeResult, sanitize_log_text};
pub use store::{
    DEFAULT_DEDUP_WINDOW_SECS, IncidentRecord, IncidentStatus, IncidentStore, IngestOutcome,
};
