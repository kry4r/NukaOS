//! NukaOS Local Context Bus daemon and library.
//!
//! Unifies four local desktop context domains (files via `nuka-indexd`, mail via
//! `nuka-mail`, clipboard ring buffer, and Hyprland active window history) behind
//! a built-in privacy blacklist and secret/OTP redactor.

pub mod hypr;
pub mod privacy;
pub mod store;

pub use hypr::{HyprSocketEvent, hypr_socket2_path, parse_hypr_event};
pub use privacy::{
    RedactionResult, SENSITIVE_WINDOW_PATTERNS, is_sensitive_window, redact_sensitive_text,
};
pub use store::{
    ClipboardEntry, ContextConfig, ContextSearchResult, ContextSnapshot, ContextState,
    ContextStore, ContextTotals, IGNORED_DIRS, MAX_CLIPBOARD_BYTES, MAX_CLIPBOARD_ENTRIES,
    MAX_RECENT_FILES, MAX_WINDOW_ENTRIES, MailContextHit, RecentFileEntry, RecordOutcome,
    SearchDomain, WindowEntry,
};
