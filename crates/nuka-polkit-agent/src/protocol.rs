use std::collections::BTreeMap;
use std::fmt;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{AuditRecord, AuditStatus, NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

/// Canonical Arch Linux path to the setuid Polkit PAM helper binary.
pub const POLKIT_HELPER_BIN: &str = "/usr/lib/polkit-1/polkit-agent-helper-1";

/// Default binary name for the NukaOS liquid-glass approval overlay.
pub const APPROVAL_UI_BIN: &str = "nuka-approval-ui";

/// Primary system audit log written when running with sufficient privileges.
pub const PRIMARY_AUDIT_LOG_PATH: &str = NukaPaths::AUDIT_LOG_PATH;

/// Fallback audit filename inside `~/.local/state/nuka/` when non-root.
pub const FALLBACK_AUDIT_LOG_FILENAME: &str = "polkit-audit.jsonl";

/// Risk tier mapped onto `nuka-approval-ui`'s `"tier1"` / `"tier2"` visual badges.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize, JsonSchema,
)]
#[serde(rename_all = "lowercase")]
pub enum RiskTier {
    Tier1,
    Tier2,
}

impl RiskTier {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Tier1 => "tier1",
            Self::Tier2 => "tier2",
        }
    }
}

impl fmt::Display for RiskTier {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Incoming Polkit `BeginAuthentication` challenge payload.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PolkitChallenge {
    pub action_id: String,
    pub message: String,
    pub cookie: String,
    pub identities: Vec<String>,
    #[serde(default)]
    pub details: BTreeMap<String, String>,
    #[serde(default)]
    pub icon_name: Option<String>,
}

/// Authentication method selected in `nuka-approval-ui`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum AuthMethod {
    Password,
    Fingerprint,
}

impl AuthMethod {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Password => "password",
            Self::Fingerprint => "fingerprint",
        }
    }
}

impl fmt::Display for AuthMethod {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Decision returned by `nuka-approval-ui`.
///
/// Implements a custom [`fmt::Debug`] so captured passwords are never emitted to logs.
#[derive(Clone, PartialEq, Eq)]
pub enum PolkitDecision {
    Approved {
        password: Option<String>,
        method: AuthMethod,
    },
    Denied,
    TimedOut,
}

impl fmt::Debug for PolkitDecision {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Approved { password, method } => f
                .debug_struct("Approved")
                .field("password", &password.as_ref().map(|_| "[REDACTED]"))
                .field("method", method)
                .finish(),
            Self::Denied => f.write_str("Denied"),
            Self::TimedOut => f.write_str("TimedOut"),
        }
    }
}

impl PolkitDecision {
    #[must_use]
    pub const fn is_approved(&self) -> bool {
        matches!(self, Self::Approved { .. })
    }

    #[must_use]
    pub const fn method(&self) -> Option<AuthMethod> {
        match self {
            Self::Approved { method, .. } => Some(*method),
            Self::Denied | Self::TimedOut => None,
        }
    }
}

/// Classify a Polkit `action_id` into `RiskTier::Tier1` or `RiskTier::Tier2`.
///
/// High-privilege system actions (`org.nukaos.guard.*`, `org.freedesktop.systemd1.*`,
/// `org.archlinux.*`, `org.freedesktop.policykit.exec`, package/boot/account mutations)
/// map to `RiskTier::Tier2`. Desktop session, removable mount, network, Bluetooth,
/// color, and power-profile actions map to `RiskTier::Tier1`. Unknown actions fail
/// closed to `RiskTier::Tier2`.
#[must_use]
pub fn classify_polkit_tier(action_id: &str) -> RiskTier {
    let id = action_id.trim();

    if id.starts_with("org.nukaos.guard.")
        || id.starts_with("org.freedesktop.systemd1.")
        || id.starts_with("org.archlinux.")
        || id == "org.freedesktop.policykit.exec"
        || id.starts_with("org.freedesktop.policykit.")
        || id.starts_with("org.freedesktop.packagekit.")
        || id.starts_with("org.freedesktop.accounts.")
        || id.starts_with("org.freedesktop.timedate1.")
        || id.starts_with("org.freedesktop.hostname1.")
        || id.starts_with("org.freedesktop.udisks2.modify-device")
    {
        return RiskTier::Tier2;
    }

    if id.starts_with("org.freedesktop.NetworkManager.")
        || id.starts_with("org.freedesktop.ModemManager1.")
        || id.starts_with("org.freedesktop.udisks2.filesystem-mount")
        || id.starts_with("org.freedesktop.udisks2.eject")
        || id.starts_with("org.freedesktop.udisks2.encrypted-unlock")
        || id.starts_with("org.freedesktop.udisks2.power-off-drive")
        || id.starts_with("org.freedesktop.udisks2.loop-setup")
        || id.starts_with("org.freedesktop.color-manager.")
        || id.starts_with("org.freedesktop.RealtimeKit1.")
        || id.starts_with("org.freedesktop.UPower.")
        || id.starts_with("net.hadess.PowerProfiles.")
        || id.starts_with("org.freedesktop.bolt.")
        || id.starts_with("org.blueman.")
        || id == "org.freedesktop.login1.suspend"
        || id == "org.freedesktop.login1.hibernate"
    {
        return RiskTier::Tier1;
    }

    RiskTier::Tier2
}

/// Produce a concise source label for `nuka-approval-ui`'s card header.
#[must_use]
pub fn describe_polkit_source(challenge: &PolkitChallenge) -> String {
    let id = challenge.action_id.trim();
    if id == "org.freedesktop.policykit.exec" {
        if let Some(prog) = challenge.details.get("program")
            && !prog.trim().is_empty()
        {
            return format!("Polkit · pkexec ({})", prog.trim());
        }
        return "Polkit · pkexec".to_owned();
    }
    if id.starts_with("org.nukaos.guard.") {
        return "Polkit · nuka-guardd".to_owned();
    }
    if id.starts_with("org.freedesktop.systemd1.") {
        return "Polkit · systemd".to_owned();
    }
    if id.starts_with("org.archlinux.") {
        return "Polkit · pacman".to_owned();
    }
    if id.starts_with("org.freedesktop.NetworkManager.") {
        return "Polkit · NetworkManager".to_owned();
    }
    if id.starts_with("org.freedesktop.udisks2.") {
        return "Polkit · UDisks2".to_owned();
    }
    format!("Polkit · {id}")
}

/// Build the JSON payload passed to `nuka-approval-ui --request-json`.
///
/// Conforms to `nuka-approval-ui`'s schema (`tier`, `source`, `action`, `guard`, `diff`,
/// `require_auth: true`) while excluding sensitive cookies or secrets from display text.
#[must_use]
pub fn build_approval_ui_request(challenge: &PolkitChallenge) -> Value {
    let tier = classify_polkit_tier(&challenge.action_id);
    let source = describe_polkit_source(challenge);
    let action = if challenge.message.trim().is_empty() {
        challenge.action_id.clone()
    } else {
        challenge.message.trim().to_owned()
    };

    let primary_identity = challenge.identities.first().map_or("admin", String::as_str);

    let guard = match tier {
        RiskTier::Tier2 => {
            format!("Polkit PAM / fprintd · Privileged ({primary_identity}) · Audited")
        }
        RiskTier::Tier1 => {
            format!("Polkit PAM / fprintd · Session ({primary_identity}) · Audited")
        }
    };

    let mut diff_lines = Vec::new();
    diff_lines.push(format!("+ action: {}", challenge.action_id.trim()));
    if !challenge.identities.is_empty() {
        diff_lines.push(format!("+ identity: {}", challenge.identities.join(", ")));
    }
    if let Some(icon) = challenge.icon_name.as_deref()
        && !icon.trim().is_empty()
    {
        diff_lines.push(format!("  icon: {}", icon.trim()));
    }
    for (k, v) in &challenge.details {
        let lower_k = k.to_ascii_lowercase();
        if lower_k.contains("password")
            || lower_k.contains("secret")
            || lower_k.contains("token")
            || lower_k.contains("cookie")
        {
            continue;
        }
        let cleaned = v.replace(['\r', '\n'], " ");
        diff_lines.push(format!("+ {k}: {cleaned}"));
    }

    json!({
        "tier": tier.as_str(),
        "source": source,
        "action": action,
        "guard": guard,
        "diff": diff_lines.join("\n"),
        "require_auth": true,
    })
}

/// Parse stdout and process exit status from `nuka-approval-ui` into a [`PolkitDecision`].
///
/// Fails closed (`PolkitDecision::Denied`) on malformed output or non-zero exit codes
/// (except exit code `124` or explicit timeout reasons, which map to [`PolkitDecision::TimedOut`]).
#[must_use]
pub fn parse_approval_ui_output(stdout: &str, exit_code: i32) -> PolkitDecision {
    if exit_code == 124 {
        return PolkitDecision::TimedOut;
    }

    let trimmed = stdout.trim();
    let parsed: Option<Value> = serde_json::from_str::<Value>(trimmed).ok().or_else(|| {
        trimmed
            .lines()
            .rev()
            .map(str::trim)
            .find(|line| line.starts_with('{') && line.ends_with('}'))
            .and_then(|line| serde_json::from_str::<Value>(line).ok())
    });

    let Some(val) = parsed else {
        return PolkitDecision::Denied;
    };

    if is_timeout_payload(&val) {
        return PolkitDecision::TimedOut;
    }

    let approved = val.get("approved").and_then(Value::as_bool).or_else(|| {
        val.get("decision")
            .and_then(Value::as_str)
            .map(|d| d.eq_ignore_ascii_case("approved"))
    });

    if approved != Some(true) || exit_code != 0 {
        return PolkitDecision::Denied;
    }

    let method = match val
        .get("auth_method")
        .or_else(|| val.get("method"))
        .and_then(Value::as_str)
        .map(str::to_ascii_lowercase)
        .as_deref()
    {
        Some("fingerprint" | "fprintd" | "biometric") => AuthMethod::Fingerprint,
        _ => AuthMethod::Password,
    };

    let password = val
        .get("password")
        .and_then(Value::as_str)
        .filter(|p| !p.is_empty())
        .map(str::to_owned);

    PolkitDecision::Approved { password, method }
}

fn is_timeout_payload(val: &Value) -> bool {
    if let Some(decision) = val.get("decision").and_then(Value::as_str) {
        let lower = decision.to_ascii_lowercase();
        if lower == "timed-out" || lower == "timed_out" || lower == "timeout" {
            return true;
        }
    }
    if let Some(reason) = val.get("reason").and_then(Value::as_str) {
        let lower = reason.to_ascii_lowercase();
        if lower.contains("timeout") || lower.contains("timed_out") || lower.contains("timed-out") {
            return true;
        }
    }
    false
}

/// Single parsed protocol line from `/usr/lib/polkit-1/polkit-agent-helper-1`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "kind", content = "text", rename_all = "snake_case")]
pub enum HelperLine {
    PamPromptEchoOff(String),
    PamPromptEchoOn(String),
    PamErrorMsg(String),
    PamTextInfo(String),
    Success,
    Failure,
    Unknown(String),
}

/// Current state of a `polkit-agent-helper-1` PAM conversation.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum HelperPhase {
    AwaitingPrompt,
    NeedsSecret,
    NeedsInput,
    CompletedSuccess,
    CompletedFailure,
}

/// Line-oriented state machine parsing stdout from `/usr/lib/polkit-1/polkit-agent-helper-1`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PolkitHelperTranscript {
    phase: Option<HelperPhase>,
    prompts: Vec<String>,
    errors: Vec<String>,
    infos: Vec<String>,
    lines: Vec<HelperLine>,
}

impl PolkitHelperTranscript {
    #[must_use]
    pub const fn new() -> Self {
        Self {
            phase: None,
            prompts: Vec::new(),
            errors: Vec::new(),
            infos: Vec::new(),
            lines: Vec::new(),
        }
    }

    /// Parse a single line emitted by `polkit-agent-helper-1`.
    #[must_use]
    pub fn parse_line(raw: &str) -> HelperLine {
        let line = raw.trim_end_matches(['\r', '\n']);
        let trimmed = line.trim();

        if trimmed == "SUCCESS" {
            return HelperLine::Success;
        }
        if trimmed == "FAILURE" {
            return HelperLine::Failure;
        }
        if let Some(rest) = trimmed.strip_prefix("PAM_PROMPT_ECHO_OFF") {
            return HelperLine::PamPromptEchoOff(rest.trim().to_owned());
        }
        if let Some(rest) = trimmed.strip_prefix("PAM_PROMPT_ECHO_ON") {
            return HelperLine::PamPromptEchoOn(rest.trim().to_owned());
        }
        if let Some(rest) = trimmed.strip_prefix("PAM_ERROR_MSG") {
            return HelperLine::PamErrorMsg(rest.trim().to_owned());
        }
        if let Some(rest) = trimmed.strip_prefix("PAM_TEXT_INFO") {
            return HelperLine::PamTextInfo(rest.trim().to_owned());
        }
        HelperLine::Unknown(trimmed.to_owned())
    }

    /// Feed a single output line into the state machine and return its parsed variant.
    pub fn feed_line(&mut self, raw: &str) -> HelperLine {
        let parsed = Self::parse_line(raw);
        match &parsed {
            HelperLine::PamPromptEchoOff(prompt) => {
                self.prompts.push(prompt.clone());
                if !self.is_terminal() {
                    self.phase = Some(HelperPhase::NeedsSecret);
                }
            }
            HelperLine::PamPromptEchoOn(prompt) => {
                self.prompts.push(prompt.clone());
                if !self.is_terminal() {
                    self.phase = Some(HelperPhase::NeedsInput);
                }
            }
            HelperLine::PamErrorMsg(msg) => {
                self.errors.push(msg.clone());
            }
            HelperLine::PamTextInfo(info) => {
                self.infos.push(info.clone());
            }
            HelperLine::Success => {
                self.phase = Some(HelperPhase::CompletedSuccess);
            }
            HelperLine::Failure => {
                self.phase = Some(HelperPhase::CompletedFailure);
            }
            HelperLine::Unknown(_) => {}
        }
        self.lines.push(parsed.clone());
        parsed
    }

    /// Feed a multi-line transcript chunk into the state machine.
    pub fn feed_output(&mut self, output: &str) {
        for line in output.lines() {
            if !line.trim().is_empty() {
                self.feed_line(line);
            }
        }
    }

    #[must_use]
    pub fn phase(&self) -> HelperPhase {
        self.phase.unwrap_or(HelperPhase::AwaitingPrompt)
    }

    #[must_use]
    pub fn is_terminal(&self) -> bool {
        matches!(
            self.phase(),
            HelperPhase::CompletedSuccess | HelperPhase::CompletedFailure
        )
    }

    #[must_use]
    pub fn is_success(&self) -> bool {
        self.phase() == HelperPhase::CompletedSuccess
    }

    #[must_use]
    pub fn is_failure(&self) -> bool {
        self.phase() == HelperPhase::CompletedFailure
    }

    #[must_use]
    pub fn needs_secret(&self) -> bool {
        self.phase() == HelperPhase::NeedsSecret
    }

    #[must_use]
    pub fn prompts(&self) -> &[String] {
        &self.prompts
    }

    #[must_use]
    pub fn errors(&self) -> &[String] {
        &self.errors
    }

    #[must_use]
    pub fn infos(&self) -> &[String] {
        &self.infos
    }

    #[must_use]
    pub fn lines(&self) -> &[HelperLine] {
        &self.lines
    }

    /// Returns `true` if PAM emitted an informational prompt referencing fingerprint verification.
    #[must_use]
    pub fn has_fingerprint_hint(&self) -> bool {
        self.infos.iter().any(|msg| {
            let lower = msg.to_ascii_lowercase();
            lower.contains("finger") || lower.contains("fprint")
        })
    }
}

/// Build a structured [`AuditRecord`] for a Polkit authorization attempt.
///
/// Strictly guarantees that neither user passwords nor raw Polkit authentication cookies
/// are ever serialized into the audit record.
#[must_use]
pub fn build_polkit_audit_record(
    challenge: &PolkitChallenge,
    decision: &PolkitDecision,
    helper_verified: Option<bool>,
    uid: u32,
    duration_ms: u64,
) -> AuditRecord {
    let tier = classify_polkit_tier(&challenge.action_id);
    let identity = challenge
        .identities
        .first()
        .map_or("unknown", String::as_str);

    let (status, outcome_label, method_label) = match decision {
        PolkitDecision::Approved { method, .. } => match helper_verified {
            Some(true) | None => (AuditStatus::Ok, "approved", method.as_str()),
            Some(false) => (AuditStatus::Failed, "helper_failed", method.as_str()),
        },
        PolkitDecision::Denied => (AuditStatus::Denied, "denied", "none"),
        PolkitDecision::TimedOut => (AuditStatus::Denied, "timed_out", "none"),
    };

    let secret_password = match decision {
        PolkitDecision::Approved { password, .. } => password.as_deref(),
        PolkitDecision::Denied | PolkitDecision::TimedOut => None,
    };

    let safe_message = sanitize_audit_text(&challenge.message, &challenge.cookie, secret_password);

    let diff_summary = format!(
        "polkit tier={tier} outcome={outcome_label} method={method_label} message={safe_message}"
    );

    AuditRecord {
        ts: utc_rfc3339_now(),
        tx_id: next_polkit_tx_id(),
        actor: format!("polkit:{identity}"),
        uid,
        action: challenge.action_id.clone(),
        pre_snapshot: None,
        diff_summary,
        status,
        duration_ms,
    }
}

fn sanitize_audit_text(raw: &str, cookie: &str, password: Option<&str>) -> String {
    let mut cleaned = raw.replace(['\r', '\n'], " ").trim().to_owned();
    if !cookie.is_empty() && cleaned.contains(cookie) {
        cleaned = cleaned.replace(cookie, "[REDACTED_COOKIE]");
    }
    if let Some(pwd) = password
        && !pwd.is_empty()
        && cleaned.contains(pwd)
    {
        cleaned = cleaned.replace(pwd, "[REDACTED_SECRET]");
    }
    cleaned
}

/// Resolve the user fallback Polkit audit log path (`~/.local/state/nuka/polkit-audit.jsonl`).
#[must_use]
pub fn default_fallback_audit_log_path() -> PathBuf {
    NukaPaths::standard()
        .user_state_dir
        .join(FALLBACK_AUDIT_LOG_FILENAME)
}

/// Append a JSONL [`AuditRecord`] to `primary`, automatically falling back to `fallback`
/// when `primary` is not writable (for example when running as a non-root desktop agent).
pub fn append_polkit_audit_record(
    primary: &Path,
    fallback: &Path,
    record: &AuditRecord,
) -> NukaResult<PathBuf> {
    let line = record.to_jsonl_line()?;
    if try_append_line(primary, &line).is_ok() {
        return Ok(primary.to_path_buf());
    }
    try_append_line(fallback, &line).map_err(|err| {
        NukaError::Io(format!(
            "failed to append audit record to '{}' or fallback '{}': {err}",
            primary.display(),
            fallback.display()
        ))
    })?;
    Ok(fallback.to_path_buf())
}

fn try_append_line(path: &Path, line: &str) -> std::io::Result<()> {
    if let Some(parent) = path.parent()
        && !parent.as_os_str().is_empty()
    {
        fs::create_dir_all(parent)?;
    }
    let mut file = OpenOptions::new().create(true).append(true).open(path)?;
    writeln!(file, "{line}")?;
    Ok(())
}

static TX_COUNTER: AtomicU64 = AtomicU64::new(1);

fn next_polkit_tx_id() -> String {
    let seq = TX_COUNTER.fetch_add(1, Ordering::Relaxed);
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_nanos());
    format!("polkit_{:012x}_{seq:04x}", nanos & 0xFFFF_FFFF_FFFF)
}

/// Format current UTC time as RFC 3339 (`YYYY-MM-DDTHH:MM:SSZ`) without external time crates.
#[must_use]
pub fn utc_rfc3339_now() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    format_unix_secs_utc(secs)
}

#[must_use]
pub fn format_unix_secs_utc(secs: u64) -> String {
    let days = secs / 86_400;
    let rem = secs % 86_400;
    let hour = rem / 3_600;
    let minute = (rem % 3_600) / 60;
    let second = rem % 60;
    let (year, month, day) = civil_from_days(days);
    format!("{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}Z")
}

/// Howard Hinnant's civil-from-days algorithm for days since 1970-01-01.
#[allow(clippy::cast_possible_wrap, clippy::cast_sign_loss)]
const fn civil_from_days(days_since_epoch: u64) -> (i64, u64, u64) {
    let z = (days_since_epoch as i64) + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = if m <= 2 { y + 1 } else { y };
    (year, m, d)
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    fn sample_challenge(action_id: &str) -> PolkitChallenge {
        let mut details = BTreeMap::new();
        details.insert("program".into(), "/usr/bin/pacman".into());
        details.insert("command_line".into(), "/usr/bin/pacman -S ripgrep".into());
        PolkitChallenge {
            action_id: action_id.into(),
            message: "Authentication is required to install packages".into(),
            cookie: "cookie-opaque-987654321".into(),
            identities: vec!["unix-user:nuka".into()],
            details,
            icon_name: Some("system-software-install".into()),
        }
    }

    #[test]
    fn classifies_privileged_and_desktop_polkit_tiers() {
        assert_eq!(
            classify_polkit_tier("org.nukaos.guard.pkg-install"),
            RiskTier::Tier2
        );
        assert_eq!(
            classify_polkit_tier("org.freedesktop.systemd1.manage-units"),
            RiskTier::Tier2
        );
        assert_eq!(
            classify_polkit_tier("org.archlinux.pkexec.pacman"),
            RiskTier::Tier2
        );
        assert_eq!(
            classify_polkit_tier("org.freedesktop.policykit.exec"),
            RiskTier::Tier2
        );
        // Unknown actions must fail closed to Tier 2
        assert_eq!(
            classify_polkit_tier("com.example.unknown.root-action"),
            RiskTier::Tier2
        );

        // Desktop / mount / network actions classify as Tier 1
        assert_eq!(
            classify_polkit_tier("org.freedesktop.NetworkManager.settings.modify.own"),
            RiskTier::Tier1
        );
        assert_eq!(
            classify_polkit_tier("org.freedesktop.udisks2.filesystem-mount"),
            RiskTier::Tier1
        );
        assert_eq!(
            classify_polkit_tier("org.freedesktop.udisks2.eject-media"),
            RiskTier::Tier1
        );
        assert_eq!(
            classify_polkit_tier("org.freedesktop.color-manager.create-profile"),
            RiskTier::Tier1
        );
    }

    #[test]
    fn builds_approval_ui_request_matching_schema_without_leaking_cookie() {
        let mut challenge = sample_challenge("org.freedesktop.policykit.exec");
        challenge
            .details
            .insert("polkit.cookie".into(), "cookie-opaque-987654321".into());

        let req = build_approval_ui_request(&challenge);
        assert_eq!(req["tier"], "tier2");
        assert_eq!(req["source"], "Polkit · pkexec (/usr/bin/pacman)");
        assert_eq!(
            req["action"],
            "Authentication is required to install packages"
        );
        assert_eq!(req["require_auth"], true);
        assert!(
            req["guard"]
                .as_str()
                .expect("guard string")
                .contains("Polkit PAM / fprintd")
        );
        let diff = req["diff"].as_str().expect("diff string");
        assert!(diff.contains("+ action: org.freedesktop.policykit.exec"));
        assert!(diff.contains("+ program: /usr/bin/pacman"));
        assert!(
            !diff.contains("cookie-opaque-987654321"),
            "cookie must never appear in UI diff"
        );
    }

    #[test]
    fn parses_approval_ui_decisions_for_password_fingerprint_deny_and_timeout() {
        let pwd_stdout =
            r#"{"approved":true,"auth_method":"password","password":"s3cr3t-pass","nonce":"abc"}"#;
        let pwd = parse_approval_ui_output(pwd_stdout, 0);
        assert_eq!(
            pwd,
            PolkitDecision::Approved {
                password: Some("s3cr3t-pass".into()),
                method: AuthMethod::Password,
            }
        );
        assert!(
            !format!("{pwd:?}").contains("s3cr3t-pass"),
            "Debug formatting must redact password"
        );

        // Resilient when Qt writes diagnostic warning lines before the final JSON payload
        let fp_stdout = "qt.qpa.wayland: notice\n{\"approved\":true,\"auth_method\":\"fingerprint\",\"nonce\":\"xyz\"}\n";
        let fp = parse_approval_ui_output(fp_stdout, 0);
        assert_eq!(
            fp,
            PolkitDecision::Approved {
                password: None,
                method: AuthMethod::Fingerprint,
            }
        );

        let denied = parse_approval_ui_output(r#"{"approved":false,"reason":"user_denied"}"#, 1);
        assert_eq!(denied, PolkitDecision::Denied);

        let timeout_exit = parse_approval_ui_output("", 124);
        assert_eq!(timeout_exit, PolkitDecision::TimedOut);

        let timeout_json = parse_approval_ui_output(r#"{"decision":"timed-out"}"#, 1);
        assert_eq!(timeout_json, PolkitDecision::TimedOut);

        // Non-zero exit code with malformed output must fail closed
        assert_eq!(
            parse_approval_ui_output("not-json", 0),
            PolkitDecision::Denied
        );
    }

    #[test]
    fn parses_polkit_helper_transcript_state_machine() {
        let mut transcript = PolkitHelperTranscript::new();
        assert_eq!(transcript.phase(), HelperPhase::AwaitingPrompt);

        let info =
            transcript.feed_line("PAM_TEXT_INFO Place your right index finger on the reader");
        assert!(matches!(info, HelperLine::PamTextInfo(_)));
        assert!(transcript.has_fingerprint_hint());

        let prompt = transcript.feed_line("PAM_PROMPT_ECHO_OFF Password: ");
        assert_eq!(prompt, HelperLine::PamPromptEchoOff("Password:".into()));
        assert_eq!(transcript.phase(), HelperPhase::NeedsSecret);
        assert!(transcript.needs_secret());

        let err_line = transcript.feed_line("PAM_ERROR_MSG Authentication failure");
        assert_eq!(
            err_line,
            HelperLine::PamErrorMsg("Authentication failure".into())
        );
        assert_eq!(transcript.errors(), &["Authentication failure"]);

        let done = transcript.feed_line("SUCCESS");
        assert_eq!(done, HelperLine::Success);
        assert!(transcript.is_success());
        assert!(!transcript.is_failure());

        // Failure flow
        let mut failed = PolkitHelperTranscript::new();
        failed
            .feed_output("PAM_PROMPT_ECHO_ON Verification code:\nPAM_ERROR_MSG Denied\nFAILURE\n");
        assert!(failed.is_failure());
        assert_eq!(failed.prompts(), &["Verification code:"]);
    }

    #[test]
    fn audit_record_never_leaks_passwords_or_cookies_and_writes_fallback() {
        let mut challenge = sample_challenge("org.nukaos.guard.apply-proxy");
        challenge.message = "Apply proxy rule with cookie-opaque-987654321 and Hunter2Pass!".into();
        let decision = PolkitDecision::Approved {
            password: Some("Hunter2Pass!".into()),
            method: AuthMethod::Password,
        };

        let record = build_polkit_audit_record(&challenge, &decision, Some(true), 1000, 42);
        let jsonl = record.to_jsonl_line().expect("jsonl");
        assert!(
            !jsonl.contains("Hunter2Pass!"),
            "password must never be audited"
        );
        assert!(
            !jsonl.contains("cookie-opaque-987654321"),
            "cookie must never be audited"
        );
        assert!(jsonl.contains("[REDACTED_SECRET]"));
        assert!(jsonl.contains("[REDACTED_COOKIE]"));
        assert_eq!(record.status, AuditStatus::Ok);
        assert_eq!(record.action, "org.nukaos.guard.apply-proxy");

        // Verify JSONL persistence and fallback behavior when primary is unwritable (directory path)
        let tmp = tempdir().expect("tempdir");
        let unwritable_primary = tmp.path().join("occupied_dir");
        fs::create_dir_all(&unwritable_primary).expect("create dir");
        let fallback = tmp.path().join("state").join("polkit-audit.jsonl");

        let written_path =
            append_polkit_audit_record(&unwritable_primary, &fallback, &record).expect("fallback");
        assert_eq!(written_path, fallback);
        let content = fs::read_to_string(&fallback).expect("read fallback");
        assert_eq!(content.lines().count(), 1);
        assert!(!content.contains("Hunter2Pass!"));
    }
}
