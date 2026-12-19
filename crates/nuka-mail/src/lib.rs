pub mod providers;
pub mod security;
pub mod store;

pub use providers::{
    AuthMechanism, DiscoveredMailConfig, MailProviderPreset, all_presets, infer_provider_for_email,
    parse_autoconfig_xml,
};
pub use security::{
    DmarcSummary, PrivacyGuardDecision, SanitizedHtml, check_privacy_guard, parse_dmarc_header,
    sanitize_html_body,
};
pub use store::{DraftMessage, MailAccount, MailFolder, MailMessage, MailStore};
