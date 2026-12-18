pub mod providers;
pub mod security;
pub mod store;

pub use providers::{AuthMechanism, MailProviderPreset, all_presets, infer_provider_for_email};
pub use security::{
    DmarcSummary, PrivacyGuardDecision, SanitizedHtml, check_privacy_guard, parse_dmarc_header,
    sanitize_html_body,
};
pub use store::{DraftMessage, MailAccount, MailFolder, MailMessage, MailStore};
