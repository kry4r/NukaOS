//! NukaOS unified Polkit authentication agent.
//!
//! Routes system Polkit authorization challenges (`pkexec`, `systemctl`, `pacman`,
//! `nuka-guardd`, disk/network mounts) into the top-right liquid-glass `nuka-approval-ui`
//! with parallel `fprintd` fingerprint authentication and password-free JSONL auditing.

pub mod agent;
pub mod protocol;

pub use agent::{
    AgentConfig, AgentStatus, ChallengeOutcome, POLKIT_AGENT_OBJECT_PATH, handle_challenge,
    invoke_approval_ui, probe_status, resolve_identity_username, serve_polkit_agent,
    verify_with_polkit_helper,
};
pub use protocol::{
    APPROVAL_UI_BIN, AuthMethod, FALLBACK_AUDIT_LOG_FILENAME, HelperLine, HelperPhase,
    POLKIT_HELPER_BIN, PRIMARY_AUDIT_LOG_PATH, PolkitChallenge, PolkitDecision,
    PolkitHelperTranscript, RiskTier, append_polkit_audit_record, build_approval_ui_request,
    build_polkit_audit_record, classify_polkit_tier, default_fallback_audit_log_path,
    describe_polkit_source, parse_approval_ui_output, utc_rfc3339_now,
};
