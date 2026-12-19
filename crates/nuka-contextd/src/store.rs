use std::collections::VecDeque;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

use clap::ValueEnum;
use nuka_core::{NukaError, NukaPaths, NukaResult};
use nuka_indexd::{PathIndex, SearchHit, SearchQuery};
use nuka_mail::MailMessage;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tempfile::NamedTempFile;

use crate::privacy::{is_sensitive_window, redact_sensitive_text};

/// Maximum entries retained in the clipboard ring buffer.
pub const MAX_CLIPBOARD_ENTRIES: usize = 500;
/// Maximum byte length stored for any single clipboard entry (32 KiB).
pub const MAX_CLIPBOARD_BYTES: usize = 32 * 1024;
/// Maximum entries retained in the active window ring buffer.
pub const MAX_WINDOW_ENTRIES: usize = 50;
/// Maximum recently modified files retained in cached state.
pub const MAX_RECENT_FILES: usize = 50;

/// Directory names excluded from file scanning and trigram indexing.
pub const IGNORED_DIRS: &[&str] = &[
    ".git",
    "target",
    "node_modules",
    ".cache",
    ".snapshots",
    "__pycache__",
];

/// Domain filter for unified cross-domain context search.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema, ValueEnum,
)]
#[serde(rename_all = "lowercase")]
pub enum SearchDomain {
    #[default]
    All,
    Files,
    Mail,
    Clipboard,
    Windows,
}

/// Persisted clipboard ring-buffer item (always redacted prior to persistence).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ClipboardEntry {
    pub id: String,
    pub content: String,
    pub content_sha256: String,
    pub byte_len: usize,
    pub truncated: bool,
    pub redacted: bool,
    pub redaction_reasons: Vec<String>,
    pub app_class: Option<String>,
    pub recorded_at_sec: u64,
}

/// Persisted active window focus event from Hyprland IPC or CLI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WindowEntry {
    pub address: String,
    pub class: String,
    pub title: String,
    pub workspace: String,
    pub fullscreen: bool,
    pub pid: Option<u32>,
    pub cwd: Option<String>,
    pub focused_at_sec: u64,
}

/// Lightweight metadata for a recently modified file under watched `$HOME` roots.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RecentFileEntry {
    pub path: PathBuf,
    pub name: String,
    pub size: u64,
    pub mtime_sec: i64,
    pub is_dir: bool,
}

/// Lightweight read-only mail search hit extracted from `~/.local/share/nuka-mail/`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MailContextHit {
    pub id: String,
    pub from: String,
    pub subject: String,
    pub snippet: String,
    pub date_iso: String,
    pub unread: bool,
    pub dmarc_trusted: bool,
}

/// Persistent JSON state written atomically to `~/.local/state/nuka/context-state.json`.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ContextState {
    pub schema_version: u32,
    pub updated_at_sec: u64,
    pub active_workspace: Option<String>,
    pub active_fullscreen: bool,
    pub privacy_paused: bool,
    pub clipboard: VecDeque<ClipboardEntry>,
    pub windows: VecDeque<WindowEntry>,
    pub recent_files: Vec<RecentFileEntry>,
}

impl Default for ContextState {
    fn default() -> Self {
        Self {
            schema_version: 1,
            updated_at_sec: 0,
            active_workspace: None,
            active_fullscreen: false,
            privacy_paused: false,
            clipboard: VecDeque::new(),
            windows: VecDeque::new(),
            recent_files: Vec::new(),
        }
    }
}

/// Summary counters included in `ContextSnapshot`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ContextTotals {
    pub clipboard_entries: usize,
    pub window_entries: usize,
    pub recent_files: usize,
    pub mail_messages: usize,
}

/// Compact snapshot consumed by `nuka-mcp`'s `context_snapshot` tool and CLI.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ContextSnapshot {
    pub generated_at_sec: u64,
    pub active_window: Option<WindowEntry>,
    pub active_workspace: Option<String>,
    pub fullscreen: bool,
    pub privacy_paused: bool,
    pub recent_clipboard: Vec<ClipboardEntry>,
    pub recent_files: Vec<RecentFileEntry>,
    pub unread_mail_count: usize,
    pub recent_mail: Vec<MailContextHit>,
    pub totals: ContextTotals,
}

/// Unified 4-domain search response consumed by `nuka-mcp`'s `context_search` tool and CLI.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ContextSearchResult {
    pub query: String,
    pub domain: SearchDomain,
    pub total_hits: usize,
    pub files: Vec<SearchHit>,
    pub mail: Vec<MailContextHit>,
    pub clipboard: Vec<ClipboardEntry>,
    pub windows: Vec<WindowEntry>,
}

/// Result of attempting to record a clipboard or window event.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "status", rename_all = "kebab-case")]
pub enum RecordOutcome<T> {
    Recorded {
        entry: T,
    },
    BlockedPrivacy {
        matched_pattern: String,
        reason: String,
    },
    IgnoredEmpty,
}

/// Filesystem paths configuring a [`ContextStore`] instance.
#[derive(Debug, Clone)]
pub struct ContextConfig {
    pub state_path: PathBuf,
    pub home_roots: Vec<PathBuf>,
    pub mail_dir: PathBuf,
}

impl ContextConfig {
    /// Discover canonical NukaOS context paths (`~/.local/state/nuka/context-state.json`, `$HOME`, `~/.local/share/nuka/mail`).
    #[must_use]
    pub fn discover() -> Self {
        let paths = NukaPaths::standard();
        let home = NukaPaths::home_dir();
        let primary_mail = home.join(".local/share/nuka/mail");
        let legacy_mail = home.join(".local/share/nuka-mail");
        let mail_dir = if primary_mail.exists() || !legacy_mail.exists() {
            primary_mail
        } else {
            legacy_mail
        };
        Self {
            state_path: paths.user_state_dir.join("context-state.json"),
            home_roots: vec![home],
            mail_dir,
        }
    }
}

#[derive(Debug, Default, Deserialize)]
struct MailIndexFile {
    #[serde(default)]
    messages: Vec<MailMessage>,
}

/// Cross-platform local context bus store managing ring-buffered JSON state + on-demand `PathIndex` & mail queries.
#[derive(Debug, Clone)]
pub struct ContextStore {
    config: ContextConfig,
    /// Serializes load-modify-save cycles across daemon threads so background polling never
    /// overwrites `privacy_paused` or active-window updates from Hyprland IPC.
    io_lock: Arc<Mutex<()>>,
    /// In-memory SHA-256 of clipboard text observed while a sensitive window was active,
    /// preventing Alt-Tab from leaking a still-populated password manager clipboard entry.
    suppressed_clip_sha: Arc<Mutex<Option<String>>>,
}

impl ContextStore {
    #[must_use]
    pub fn new(config: ContextConfig) -> Self {
        Self {
            config,
            io_lock: Arc::new(Mutex::new(())),
            suppressed_clip_sha: Arc::new(Mutex::new(None)),
        }
    }

    #[must_use]
    pub fn discover() -> Self {
        Self::new(ContextConfig::discover())
    }

    #[must_use]
    pub const fn config(&self) -> &ContextConfig {
        &self.config
    }

    /// Load current persisted context state, returning a clean default when the state file does not yet exist.
    pub fn load_state(&self) -> NukaResult<ContextState> {
        if !self.config.state_path.exists() {
            return Ok(ContextState::default());
        }
        let raw = fs::read_to_string(&self.config.state_path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    /// Atomically persist `state` to `state_path` via same-directory temp file + rename.
    pub fn save_state(&self, state: &ContextState) -> NukaResult<()> {
        let parent = self
            .config
            .state_path
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."));
        fs::create_dir_all(parent)?;
        let bytes = serde_json::to_vec_pretty(state)?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        tmp.write_all(&bytes)?;
        tmp.persist(&self.config.state_path)
            .map_err(|e| NukaError::Io(format!("persist context state: {}", e.error)))?;
        Ok(())
    }

    /// Record a clipboard item after enforcing the privacy window blacklist, 32 KiB limit,
    /// secret/OTP redactor, and 500-entry ring buffer cap.
    pub fn record_clipboard(
        &self,
        raw_text: &str,
        app_class: Option<&str>,
        window_title: Option<&str>,
    ) -> NukaResult<RecordOutcome<ClipboardEntry>> {
        if raw_text.trim().is_empty() {
            return Ok(RecordOutcome::IgnoredEmpty);
        }

        let _guard = self
            .io_lock
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let mut state = self.load_state()?;
        let raw_sha = sha256_hex(raw_text.as_bytes());

        let effective_class = app_class.or_else(|| state.windows.front().map(|w| w.class.as_str()));
        let effective_title =
            window_title.or_else(|| state.windows.front().map(|w| w.title.as_str()));

        if let Some(pat) = is_sensitive_window(
            effective_class.unwrap_or_default(),
            effective_title.unwrap_or_default(),
        ) {
            if let Ok(mut sup) = self.suppressed_clip_sha.lock() {
                *sup = Some(raw_sha);
            }
            return Ok(RecordOutcome::BlockedPrivacy {
                matched_pattern: pat.to_owned(),
                reason: format!("clipboard capture blocked by privacy blacklist pattern '{pat}'"),
            });
        }

        if app_class.is_none() && window_title.is_none() && state.privacy_paused {
            if let Ok(mut sup) = self.suppressed_clip_sha.lock() {
                *sup = Some(raw_sha);
            }
            return Ok(RecordOutcome::BlockedPrivacy {
                matched_pattern: "privacy_paused".to_owned(),
                reason: "clipboard capture paused while a sensitive window is active".to_owned(),
            });
        }

        // If this exact clipboard payload was copied while a sensitive app (e.g. KeePassXC) had
        // focus, keep suppressing it even after Alt-Tabbing to another window until the clipboard changes.
        if app_class.is_none()
            && window_title.is_none()
            && let Ok(mut sup) = self.suppressed_clip_sha.lock()
        {
            if sup.as_deref() == Some(raw_sha.as_str()) {
                return Ok(RecordOutcome::BlockedPrivacy {
                    matched_pattern: "sensitive_clipboard_carryover".to_owned(),
                    reason: "clipboard payload originated from a sensitive window".to_owned(),
                });
            }
            *sup = None;
        }

        let (capped, truncated) = truncate_utf8_bytes(raw_text, MAX_CLIPBOARD_BYTES);
        let redaction = redact_sensitive_text(capped);
        let content = redaction.text;
        let sha = sha256_hex(content.as_bytes());
        let now = unix_now_sec();

        if let Some(front) = state.clipboard.front_mut()
            && front.content_sha256 == sha
        {
            // Background samples of an unchanged clipboard are not new copies.
            // Keep the original timestamp and skip rewriting the whole ring.
            if app_class.is_none() && window_title.is_none() {
                return Ok(RecordOutcome::Recorded {
                    entry: front.clone(),
                });
            }
            front.recorded_at_sec = now;
            if let Some(cls) = app_class {
                front.app_class = Some(cls.to_owned());
            }
            let updated = front.clone();
            state.updated_at_sec = now;
            self.save_state(&state)?;
            return Ok(RecordOutcome::Recorded { entry: updated });
        }

        let entry = ClipboardEntry {
            id: format!("clip-{}", &sha[..12]),
            byte_len: content.len(),
            content,
            content_sha256: sha,
            truncated,
            redacted: redaction.redacted,
            redaction_reasons: redaction.reasons,
            app_class: effective_class.map(str::to_owned),
            recorded_at_sec: now,
        };

        state.clipboard.push_front(entry.clone());
        while state.clipboard.len() > MAX_CLIPBOARD_ENTRIES {
            state.clipboard.pop_back();
        }
        state.updated_at_sec = now;
        self.save_state(&state)?;
        Ok(RecordOutcome::Recorded { entry })
    }

    /// Record an active window focus change into the 50-entry ring buffer, blocking sensitive windows
    /// and toggling `privacy_paused` when a blacklisted app takes focus.
    pub fn record_window(&self, mut entry: WindowEntry) -> NukaResult<RecordOutcome<WindowEntry>> {
        let now = unix_now_sec();
        if entry.focused_at_sec == 0 {
            entry.focused_at_sec = now;
        }
        let _guard = self
            .io_lock
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let mut state = self.load_state()?;

        if let Some(pat) = is_sensitive_window(&entry.class, &entry.title) {
            state.privacy_paused = true;
            state.updated_at_sec = now;
            self.save_state(&state)?;
            return Ok(RecordOutcome::BlockedPrivacy {
                matched_pattern: pat.to_owned(),
                reason: format!("window archive blocked by privacy blacklist pattern '{pat}'"),
            });
        }

        state.privacy_paused = false;
        if !entry.workspace.trim().is_empty() {
            state.active_workspace = Some(entry.workspace.clone());
        }
        state.active_fullscreen = entry.fullscreen;

        // Deduplicate back-to-back identical focus events (`activewindow` + `activewindowv2`)
        if let Some(front) = state.windows.front_mut()
            && front.class == entry.class
            && front.title == entry.title
            && now.saturating_sub(front.focused_at_sec) <= 2
        {
            if !entry.address.is_empty() {
                front.address.clone_from(&entry.address);
            }
            if !entry.workspace.is_empty() {
                front.workspace.clone_from(&entry.workspace);
            }
            if entry.pid.is_some() {
                front.pid = entry.pid;
            }
            if entry.cwd.is_some() {
                front.cwd.clone_from(&entry.cwd);
            }
            front.fullscreen = entry.fullscreen;
            front.focused_at_sec = now;
            let updated = front.clone();
            state.updated_at_sec = now;
            self.save_state(&state)?;
            return Ok(RecordOutcome::Recorded { entry: updated });
        }

        state.windows.push_front(entry.clone());
        while state.windows.len() > MAX_WINDOW_ENTRIES {
            state.windows.pop_back();
        }
        state.updated_at_sec = now;
        self.save_state(&state)?;
        Ok(RecordOutcome::Recorded { entry })
    }

    /// Update workspace and fullscreen metadata from Hyprland IPC events.
    pub fn update_workspace_state(
        &self,
        workspace: Option<String>,
        fullscreen: Option<bool>,
    ) -> NukaResult<()> {
        let _guard = self
            .io_lock
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let mut state = self.load_state()?;
        let mut changed = false;
        if let Some(ws) = workspace
            && state.active_workspace.as_deref() != Some(ws.as_str())
        {
            state.active_workspace = Some(ws);
            changed = true;
        }
        if let Some(fs_flag) = fullscreen
            && state.active_fullscreen != fs_flag
        {
            state.active_fullscreen = fs_flag;
            if let Some(front) = state.windows.front_mut() {
                front.fullscreen = fs_flag;
            }
            changed = true;
        }
        if !changed {
            return Ok(());
        }
        state.updated_at_sec = unix_now_sec();
        self.save_state(&state)
    }

    /// Scan configured `home_roots` for recently modified files while skipping ignored noise dirs.
    pub fn refresh_recent_files(&self, max_depth: usize) -> NukaResult<Vec<RecentFileEntry>> {
        let recent = self
            .indexed_recent_files(max_depth)
            .unwrap_or_else(|| scan_recent_files(&self.config, MAX_RECENT_FILES, max_depth));
        let _guard = self
            .io_lock
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        let mut state = self.load_state()?;
        if state.recent_files == recent {
            return Ok(recent);
        }
        state.recent_files.clone_from(&recent);
        state.updated_at_sec = unix_now_sec();
        self.save_state(&state)?;
        Ok(recent)
    }

    // Reuse the resident home index when available. Custom roots and partial
    // candidate sets still use the local scanner to preserve depth limits.
    fn indexed_recent_files(&self, max_depth: usize) -> Option<Vec<RecentFileEntry>> {
        let [root] = self.config.home_roots.as_slice() else {
            return None;
        };
        if *root != NukaPaths::home_dir() {
            return None;
        }
        let limit = MAX_RECENT_FILES * 4;
        let response = nuka_indexd::request_unix(
            &nuka_indexd::default_socket_path(),
            &nuka_indexd::DaemonRequest::List {
                root: Some(root.clone()),
                limit,
            },
        )
        .ok()?;
        if !response.ok || response.hits.is_empty() {
            return None;
        }
        let possibly_truncated = response.hits.len() == limit;
        let mut recent = Vec::new();
        for hit in response.hits {
            if hit.is_dir
                || hit.path == self.config.state_path
                || hit.path.strip_prefix(root).ok()?.components().count() > max_depth
                || !fs::symlink_metadata(&hit.path).is_ok_and(|m| m.is_file())
            {
                continue;
            }
            recent.push(RecentFileEntry {
                path: hit.path,
                name: hit.name,
                size: hit.size,
                mtime_sec: hit.mtime_sec,
                is_dir: false,
            });
        }
        if possibly_truncated && recent.len() < MAX_RECENT_FILES {
            return None;
        }
        sort_recent(&mut recent, MAX_RECENT_FILES);
        Some(recent)
    }

    /// Build a compact real-time snapshot across all 4 context domains.
    pub fn snapshot(&self, refresh_files: bool) -> NukaResult<ContextSnapshot> {
        let mut state = self.load_state()?;
        if refresh_files || state.recent_files.is_empty() {
            state.recent_files = self
                .indexed_recent_files(6)
                .unwrap_or_else(|| scan_recent_files(&self.config, MAX_RECENT_FILES, 6));
        }
        let mail_messages = load_mail_messages(&self.config.mail_dir);
        let unread_mail_count = mail_messages.iter().filter(|m| m.unread).count();
        let recent_mail: Vec<MailContextHit> = mail_messages
            .iter()
            .rev()
            .take(5)
            .map(mail_to_hit)
            .collect();

        Ok(ContextSnapshot {
            generated_at_sec: unix_now_sec(),
            active_window: state.windows.front().cloned(),
            active_workspace: state.active_workspace.clone(),
            fullscreen: state.active_fullscreen,
            privacy_paused: state.privacy_paused,
            recent_clipboard: state.clipboard.iter().take(5).cloned().collect(),
            recent_files: state.recent_files.iter().take(10).cloned().collect(),
            unread_mail_count,
            recent_mail,
            totals: ContextTotals {
                clipboard_entries: state.clipboard.len(),
                window_entries: state.windows.len(),
                recent_files: state.recent_files.len(),
                mail_messages: mail_messages.len(),
            },
        })
    }

    /// Execute a unified local search over `files`, `mail`, `clipboard`, and `windows`.
    pub fn search(
        &self,
        query: &str,
        domain: SearchDomain,
        limit: usize,
    ) -> NukaResult<ContextSearchResult> {
        let clamped_limit = limit.clamp(1, 200);
        let needle = query.trim().to_ascii_lowercase();
        let state = self.load_state()?;

        let files = if matches!(domain, SearchDomain::All | SearchDomain::Files) {
            search_files(&self.config.home_roots, query, clamped_limit)
        } else {
            Vec::new()
        };

        let mail = if matches!(domain, SearchDomain::All | SearchDomain::Mail) {
            search_mail(&self.config.mail_dir, &needle, clamped_limit)
        } else {
            Vec::new()
        };

        let clipboard = if matches!(domain, SearchDomain::All | SearchDomain::Clipboard) {
            state
                .clipboard
                .iter()
                .filter(|c| {
                    needle.is_empty()
                        || c.content.to_ascii_lowercase().contains(&needle)
                        || c.app_class
                            .as_deref()
                            .is_some_and(|a| a.to_ascii_lowercase().contains(&needle))
                })
                .take(clamped_limit)
                .cloned()
                .collect()
        } else {
            Vec::new()
        };

        let windows = if matches!(domain, SearchDomain::All | SearchDomain::Windows) {
            state
                .windows
                .iter()
                .filter(|w| {
                    needle.is_empty()
                        || w.class.to_ascii_lowercase().contains(&needle)
                        || w.title.to_ascii_lowercase().contains(&needle)
                        || w.workspace.to_ascii_lowercase().contains(&needle)
                        || w.cwd
                            .as_deref()
                            .is_some_and(|cwd| cwd.to_ascii_lowercase().contains(&needle))
                })
                .take(clamped_limit)
                .cloned()
                .collect()
        } else {
            Vec::new()
        };

        let total_hits = files.len() + mail.len() + clipboard.len() + windows.len();
        Ok(ContextSearchResult {
            query: query.to_owned(),
            domain,
            total_hits,
            files,
            mail,
            clipboard,
            windows,
        })
    }
}

fn search_files(roots: &[PathBuf], query: &str, limit: usize) -> Vec<SearchHit> {
    if roots.len() == 1
        && roots[0] == NukaPaths::home_dir()
        && let Ok(resp) = nuka_indexd::request_unix(
            &nuka_indexd::default_socket_path(),
            &nuka_indexd::DaemonRequest::Query {
                query: query.to_owned(),
                root: Some(roots[0].clone()),
                limit,
            },
        )
        && resp.ok
    {
        return resp.hits;
    }
    let mut index = PathIndex::new();
    for root in roots {
        if root.is_dir() {
            let _ = index.index_directory(root);
        }
    }
    let parsed = SearchQuery::parse(query, limit);
    index.search(&parsed)
}

fn load_mail_messages(mail_dir: &Path) -> Vec<MailMessage> {
    let index_path = mail_dir.join("mail-index.json");
    if !index_path.is_file() {
        return Vec::new();
    }
    let Ok(raw) = fs::read_to_string(index_path) else {
        return Vec::new();
    };
    serde_json::from_str::<MailIndexFile>(&raw)
        .map(|f| f.messages)
        .unwrap_or_default()
}

fn search_mail(mail_dir: &Path, needle_lower: &str, limit: usize) -> Vec<MailContextHit> {
    load_mail_messages(mail_dir)
        .into_iter()
        .filter(|m| {
            needle_lower.is_empty()
                || m.subject.to_ascii_lowercase().contains(needle_lower)
                || m.from.to_ascii_lowercase().contains(needle_lower)
                || m.snippet.to_ascii_lowercase().contains(needle_lower)
                || m.body_plain.to_ascii_lowercase().contains(needle_lower)
        })
        .take(limit)
        .map(|m| mail_to_hit(&m))
        .collect()
}

fn mail_to_hit(m: &MailMessage) -> MailContextHit {
    MailContextHit {
        id: m.id.clone(),
        from: m.from.clone(),
        subject: m.subject.clone(),
        snippet: m.snippet.clone(),
        date_iso: m.date_iso.clone(),
        unread: m.unread,
        dmarc_trusted: m.dmarc.trusted,
    }
}

fn scan_recent_files(
    config: &ContextConfig,
    limit: usize,
    max_depth: usize,
) -> Vec<RecentFileEntry> {
    let mut files = Vec::new();
    for root in &config.home_roots {
        if root.is_dir() {
            walk_recent(root, 0, max_depth, &mut files);
        }
    }
    // Otherwise each state write becomes a new file change on the next poll.
    files.retain(|entry| entry.path != config.state_path);
    sort_recent(&mut files, limit);
    files
}

fn sort_recent(files: &mut Vec<RecentFileEntry>, limit: usize) {
    files.sort_by(|a, b| {
        b.mtime_sec
            .cmp(&a.mtime_sec)
            .then_with(|| a.path.cmp(&b.path))
    });
    files.truncate(limit);
}

fn walk_recent(dir: &Path, depth: usize, max_depth: usize, out: &mut Vec<RecentFileEntry>) {
    if depth >= max_depth || out.len() >= 10_000 {
        return;
    }
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let file_name = entry.file_name();
        let name = file_name.to_string_lossy().into_owned();
        let Ok(file_type) = entry.file_type() else {
            continue;
        };
        if file_type.is_symlink() {
            continue;
        }
        let path = entry.path();
        if file_type.is_dir() {
            if IGNORED_DIRS.contains(&name.as_str()) {
                continue;
            }
            walk_recent(&path, depth + 1, max_depth, out);
        } else if file_type.is_file()
            && let Ok(meta) = entry.metadata()
        {
            let mtime_sec = meta
                .modified()
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .and_then(|d| i64::try_from(d.as_secs()).ok())
                .unwrap_or(0);
            out.push(RecentFileEntry {
                path,
                name,
                size: meta.len(),
                mtime_sec,
                is_dir: false,
            });
        }
    }
}

fn truncate_utf8_bytes(s: &str, max_bytes: usize) -> (&str, bool) {
    if s.len() <= max_bytes {
        return (s, false);
    }
    let mut cut = max_bytes;
    while cut > 0 && !s.is_char_boundary(cut) {
        cut -= 1;
    }
    (&s[..cut], true)
}

fn sha256_hex(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    format!("{:x}", hasher.finalize())
}

fn unix_now_sec() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[cfg(test)]
mod tests {
    use nuka_mail::{MailFolder, MailStore};
    use tempfile::tempdir;

    use super::*;

    fn test_store(root: &Path) -> ContextStore {
        let home = root.join("home");
        let mail = root.join("mail");
        fs::create_dir_all(&home).expect("mkdir home");
        fs::create_dir_all(&mail).expect("mkdir mail");
        ContextStore::new(ContextConfig {
            state_path: root.join("state/context-state.json"),
            home_roots: vec![home],
            mail_dir: mail,
        })
    }

    #[test]
    fn repeated_samples_do_not_rewrite_or_index_the_context_state() {
        let dir = tempdir().expect("tempdir");
        let root = dir.path();
        let store = ContextStore::new(ContextConfig {
            state_path: root.join("context-state.json"),
            home_roots: vec![root.to_owned()],
            mail_dir: root.join("mail"),
        });
        store
            .record_clipboard("unchanged", None, None)
            .expect("first");
        let mut state = store.load_state().expect("read state");
        state.clipboard[0].recorded_at_sec = 100;
        store.save_state(&state).expect("set known timestamp");
        let before = fs::read(&store.config.state_path).expect("before");
        store
            .record_clipboard("unchanged", None, None)
            .expect("repeat");
        assert_eq!(store.refresh_recent_files(6).expect("recent"), []);
        assert_eq!(fs::read(&store.config.state_path).expect("after"), before);
    }

    #[test]
    fn blocks_sensitive_windows_and_redacts_secrets_and_enforces_caps() {
        let dir = tempdir().expect("tempdir");
        let store = test_store(dir.path());

        // Sensitive window must be blocked and pause clipboard capture
        let blocked_win = store
            .record_window(WindowEntry {
                address: "0x1".into(),
                class: "org.keepassxc.KeePassXC".into(),
                title: "Secrets.kdbx".into(),
                workspace: "2".into(),
                fullscreen: false,
                pid: Some(42),
                cwd: None,
                focused_at_sec: 100,
            })
            .expect("record window");
        assert!(matches!(
            blocked_win,
            RecordOutcome::BlockedPrivacy { ref matched_pattern, .. } if matched_pattern == "keepassxc"
        ));

        // Clipboard while privacy_paused must be blocked
        let blocked_clip = store
            .record_clipboard("super-secret-master-password", None, None)
            .expect("record clip");
        assert!(matches!(blocked_clip, RecordOutcome::BlockedPrivacy { .. }));

        // Switching to a normal window resumes recording
        let normal_win = store
            .record_window(WindowEntry {
                address: "0x2".into(),
                class: "ghostty".into(),
                title: "NukaOS dev shell".into(),
                workspace: "1".into(),
                fullscreen: false,
                pid: Some(100),
                cwd: Some("/home/user/NukaOS".into()),
                focused_at_sec: 105,
            })
            .expect("normal window");
        assert!(matches!(normal_win, RecordOutcome::Recorded { .. }));

        // Clipboard secret/OTP must be redacted before persisting
        let secret_clip = store
            .record_clipboard(
                "Authorization: Bearer tok_live_987654\nkey=sk-proj-abc123456\nOTP verification code: 749201",
                Some("ghostty"),
                Some("NukaOS dev shell"),
            )
            .expect("redacted clip");
        match secret_clip {
            RecordOutcome::Recorded { entry } => {
                assert!(entry.redacted);
                assert!(!entry.content.contains("tok_live_987654"));
                assert!(!entry.content.contains("sk-proj-abc123456"));
                assert!(!entry.content.contains("749201"));
                assert!(entry.content.contains("Bearer [REDACTED_TOKEN]"));
                assert!(entry.content.contains("[REDACTED_SECRET]"));
                assert!(entry.content.contains("[REDACTED_OTP]"));
            }
            other => panic!("expected recorded redacted entry, got {other:?}"),
        }

        // Oversized clipboard entry must be truncated to <= 32 KiB
        let big = "A".repeat(MAX_CLIPBOARD_BYTES + 4096);
        let big_res = store
            .record_clipboard(&big, Some("ghostty"), Some("NukaOS"))
            .expect("big clip");
        match big_res {
            RecordOutcome::Recorded { entry } => {
                assert!(entry.truncated);
                assert_eq!(entry.byte_len, MAX_CLIPBOARD_BYTES);
            }
            other => panic!("expected recorded entry, got {other:?}"),
        }

        // Verify disk file never contains raw secrets
        let raw_json = fs::read_to_string(&store.config().state_path).expect("read state json");
        assert!(!raw_json.contains("super-secret-master-password"));
        assert!(!raw_json.contains("sk-proj-abc123456"));
        assert!(!raw_json.contains("749201"));
    }

    #[test]
    fn unified_four_domain_search_and_snapshot_json() {
        let dir = tempdir().expect("tempdir");
        let store = test_store(dir.path());
        let home = &store.config().home_roots[0];

        // 1. Files domain (with ignored .git/target dirs skipped)
        fs::create_dir_all(home.join("projects/nuka")).expect("mkdir");
        fs::write(
            home.join("projects/nuka/scheduler_notes.md"),
            "NukaOS dynamic scheduler notes",
        )
        .expect("write file");
        fs::create_dir_all(home.join("projects/nuka/target/debug")).expect("mkdir target");
        fs::write(
            home.join("projects/nuka/target/debug/scheduler_notes.md"),
            "ignored build artifact",
        )
        .expect("write ignored");

        // 2. Mail domain
        let mail_store = MailStore::open(&store.config().mail_dir).expect("open mail");
        let eml = concat!(
            "From: ops@nukaos.dev\r\n",
            "To: dev@nukaos.dev\r\n",
            "Subject: Scheduler release checklist\r\n",
            "Date: Fri, 18 Dec 2026 10:00:00 +0000\r\n",
            "Authentication-Results: mx.nukaos.dev; spf=pass; dkim=pass; dmarc=pass\r\n",
            "\r\n",
            "Please review the dynamic scheduler rollout before tagging.\r\n"
        );
        mail_store
            .ingest_raw_eml("dev@nukaos.dev", MailFolder::Inbox, eml.as_bytes())
            .expect("ingest mail");

        // 3. Window domain
        store
            .record_window(WindowEntry {
                address: "0xdeadbeef".into(),
                class: "zed".into(),
                title: "scheduler.toml — NukaOS".into(),
                workspace: "3".into(),
                fullscreen: false,
                pid: Some(777),
                cwd: Some("/home/dev/NukaOS".into()),
                focused_at_sec: 200,
            })
            .expect("record window");

        // 4. Clipboard domain
        store
            .record_clipboard(
                "cargo test -p nuka-schedd # scheduler check",
                Some("zed"),
                Some("scheduler.toml — NukaOS"),
            )
            .expect("record clipboard");

        // Search across all 4 domains simultaneously
        let all = store
            .search("scheduler", SearchDomain::All, 20)
            .expect("search all");
        assert_eq!(all.files.len(), 1);
        assert_eq!(all.files[0].name, "scheduler_notes.md");
        assert!(!all.files[0].path.to_string_lossy().contains("target"));
        assert_eq!(all.mail.len(), 1);
        assert_eq!(all.mail[0].subject, "Scheduler release checklist");
        assert_eq!(all.clipboard.len(), 1);
        assert_eq!(all.windows.len(), 1);
        assert_eq!(all.total_hits, 4);

        // Domain-scoped search
        let mail_only = store
            .search("scheduler", SearchDomain::Mail, 10)
            .expect("search mail");
        assert_eq!(mail_only.mail.len(), 1);
        assert_eq!(mail_only.files.len(), 0);
        assert_eq!(mail_only.clipboard.len(), 0);
        assert_eq!(mail_only.windows.len(), 0);

        // Snapshot JSON round-trip
        let snap = store.snapshot(true).expect("snapshot");
        let encoded = serde_json::to_string(&snap).expect("encode snapshot");
        let decoded: ContextSnapshot = serde_json::from_str(&encoded).expect("decode snapshot");
        assert_eq!(decoded.unread_mail_count, 1);
        assert_eq!(decoded.active_workspace.as_deref(), Some("3"));
        assert_eq!(
            decoded.active_window.as_ref().map(|w| w.class.as_str()),
            Some("zed")
        );
        assert_eq!(decoded.recent_clipboard.len(), 1);
        assert_eq!(decoded.recent_files.len(), 1);
        assert_eq!(decoded.recent_files[0].name, "scheduler_notes.md");
    }

    #[test]
    fn enforces_ring_buffer_limits() {
        let dir = tempdir().expect("tempdir");
        let store = test_store(dir.path());
        for i in 0..60 {
            let _ = store
                .record_window(WindowEntry {
                    address: format!("0x{i:x}"),
                    class: "ghostty".into(),
                    title: format!("tab {i}"),
                    workspace: "1".into(),
                    fullscreen: false,
                    pid: Some(i),
                    cwd: None,
                    focused_at_sec: u64::from(i) + 1,
                })
                .expect("win");
        }
        let state = store.load_state().expect("state");
        assert_eq!(state.windows.len(), MAX_WINDOW_ENTRIES);
        assert_eq!(state.windows[0].title, "tab 59");
    }
}
