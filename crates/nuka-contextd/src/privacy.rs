use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Lowercase substrings matching sensitive windows whose clipboard/title activity must never be archived.
pub const SENSITIVE_WINDOW_PATTERNS: &[&str] = &[
    "keepassxc",
    "1password",
    "bitwarden",
    "nuka-approval",
    "nuka-vault",
    "private browsing",
    "inprivate",
    "polkit",
];

const OTP_LINE_KEYWORDS: &[&str] = &[
    "otp",
    "verification",
    "verify",
    "security code",
    "one-time",
    "passcode",
    "2fa",
    "login code",
    "auth code",
    "sign-in code",
    "验证码",
    "动态码",
    "安全码",
    "校验码",
    "登录码",
];

const SECRET_PREFIXES: &[(&str, usize)] = &[
    ("sk-", 4),
    ("ghp_", 4),
    ("gho_", 4),
    ("github_pat_", 6),
    ("AKIA", 8),
    ("AIza", 8),
];

/// Returns the matched blacklist pattern when either `class` or `title` belongs to a sensitive app.
#[must_use]
pub fn is_sensitive_window(class: &str, title: &str) -> Option<&'static str> {
    let class_lower = class.to_ascii_lowercase();
    let title_lower = title.to_ascii_lowercase();
    SENSITIVE_WINDOW_PATTERNS
        .iter()
        .copied()
        .find(|pat| class_lower.contains(pat) || title_lower.contains(pat))
}

/// Output of running the built-in clipboard/text secret redactor.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RedactionResult {
    pub text: String,
    pub redacted: bool,
    pub redactions_applied: usize,
    pub reasons: Vec<String>,
}

/// Redact private keys, API keys (`sk-`, `ghp_`, `AKIA`), `Bearer ` tokens, and 6-digit OTP
/// verification lines before persisting any clipboard or context text.
#[must_use]
pub fn redact_sensitive_text(input: &str) -> RedactionResult {
    let trimmed = input.trim();
    if trimmed.len() == 6 && trimmed.bytes().all(|b| b.is_ascii_digit()) {
        return RedactionResult {
            text: "[REDACTED_OTP]".to_owned(),
            redacted: true,
            redactions_applied: 1,
            reasons: vec!["standalone_6digit_otp".to_owned()],
        };
    }

    let mut out_lines: Vec<String> = Vec::new();
    let mut redactions_applied = 0usize;
    let mut reasons: Vec<String> = Vec::new();
    let mut in_private_key_block = false;

    for raw_line in input.lines() {
        let upper = raw_line.to_ascii_uppercase();
        if in_private_key_block {
            if upper.contains("END") && upper.contains("PRIVATE KEY") {
                in_private_key_block = false;
            }
            continue;
        }

        if upper.contains("BEGIN") && upper.contains("PRIVATE KEY") {
            redactions_applied += 1;
            push_unique(&mut reasons, "private_key");
            out_lines.push("[REDACTED_PRIVATE_KEY]".to_owned());
            if !(upper.contains("END") && upper.contains("PRIVATE KEY")) {
                in_private_key_block = true;
            }
            continue;
        }

        if is_otp_verification_line(raw_line) {
            redactions_applied += 1;
            push_unique(&mut reasons, "otp_verification_line");
            out_lines.push("[REDACTED_OTP]".to_owned());
            continue;
        }

        let (after_bearer, bearer_hits) = redact_bearer_tokens(raw_line);
        if bearer_hits > 0 {
            redactions_applied += bearer_hits;
            push_unique(&mut reasons, "bearer_token");
        }

        let (after_keys, key_hits) = redact_prefixed_secrets(&after_bearer);
        if key_hits > 0 {
            redactions_applied += key_hits;
            push_unique(&mut reasons, "api_key");
        }

        out_lines.push(after_keys);
    }

    let text = out_lines.join("\n");
    RedactionResult {
        text,
        redacted: redactions_applied > 0,
        redactions_applied,
        reasons,
    }
}

fn is_otp_verification_line(line: &str) -> bool {
    let lower = line.to_ascii_lowercase();
    let has_cue = OTP_LINE_KEYWORDS.iter().any(|kw| lower.contains(kw));
    has_cue && contains_standalone_six_digits(line)
}

fn contains_standalone_six_digits(text: &str) -> bool {
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i].is_ascii_digit() {
            let start = i;
            while i < bytes.len() && bytes[i].is_ascii_digit() {
                i += 1;
            }
            if i - start == 6 {
                let prev_ok = start == 0 || !bytes[start - 1].is_ascii_alphanumeric();
                let next_ok = i == bytes.len() || !bytes[i].is_ascii_alphanumeric();
                if prev_ok && next_ok {
                    return true;
                }
            }
        } else {
            i += 1;
        }
    }
    false
}

fn redact_bearer_tokens(line: &str) -> (String, usize) {
    let mut out = String::with_capacity(line.len());
    let mut hits = 0usize;
    let bytes = line.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        if bytes.len() - i >= 7 && bytes[i..i + 7].eq_ignore_ascii_case(b"bearer ") {
            let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
            if prev_ok {
                let mut token_start = i + 7;
                while token_start < bytes.len() && bytes[token_start] == b' ' {
                    token_start += 1;
                }
                let mut token_end = token_start;
                while token_end < bytes.len() && is_token_byte(bytes[token_end]) {
                    token_end += 1;
                }
                if token_end > token_start {
                    out.push_str(&line[i..token_start]);
                    out.push_str("[REDACTED_TOKEN]");
                    hits += 1;
                    i = token_end;
                    continue;
                }
            }
        }
        let ch = line[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }

    (out, hits)
}

fn redact_prefixed_secrets(line: &str) -> (String, usize) {
    let mut out = String::with_capacity(line.len());
    let mut hits = 0usize;
    let bytes = line.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        let mut matched = false;
        if prev_ok {
            for &(prefix, min_suffix_len) in SECRET_PREFIXES {
                let plen = prefix.len();
                if bytes.len() - i >= plen + min_suffix_len
                    && &bytes[i..i + plen] == prefix.as_bytes()
                {
                    let mut end = i + plen;
                    while end < bytes.len() && is_token_byte(bytes[end]) {
                        end += 1;
                    }
                    if end - (i + plen) >= min_suffix_len {
                        out.push_str("[REDACTED_SECRET]");
                        hits += 1;
                        i = end;
                        matched = true;
                        break;
                    }
                }
            }
        }
        if !matched {
            let ch = line[i..].chars().next().unwrap_or('\0');
            out.push(ch);
            i += ch.len_utf8();
        }
    }

    (out, hits)
}

const fn is_token_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'+' | b'/' | b'=')
}

fn push_unique(vec: &mut Vec<String>, item: &str) {
    if !vec.iter().any(|existing| existing == item) {
        vec.push(item.to_owned());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sensitive_window_blacklist_matches_class_and_title_case_insensitively() {
        assert_eq!(
            is_sensitive_window("org.keepassxc.KeePassXC", "Passwords.kdbx"),
            Some("keepassxc")
        );
        assert_eq!(is_sensitive_window("1Password", "Vault"), Some("1password"));
        assert_eq!(
            is_sensitive_window("Bitwarden", "Bitwarden"),
            Some("bitwarden")
        );
        assert_eq!(
            is_sensitive_window("nuka-approval-ui", "Approve Action"),
            Some("nuka-approval")
        );
        assert_eq!(
            is_sensitive_window("nuka-vault", "Secrets"),
            Some("nuka-vault")
        );
        assert_eq!(
            is_sensitive_window("zen-browser", "Bank Login — Private Browsing"),
            Some("private browsing")
        );
        assert_eq!(
            is_sensitive_window("msedge", "Docs - InPrivate"),
            Some("inprivate")
        );
        assert_eq!(
            is_sensitive_window("polkit-agent", "Authentication Required"),
            Some("polkit")
        );
        assert_eq!(is_sensitive_window("ghostty", "cargo test"), None);
    }

    #[test]
    fn redacts_private_keys_api_keys_bearer_tokens_and_otp_lines() {
        let pem = concat!(
            "-----BEGIN OPENSSH PRIVATE KEY-----\n",
            "b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAAB\n",
            "-----END OPENSSH PRIVATE KEY-----\n",
            "normal trailing note"
        );
        let pem_res = redact_sensitive_text(pem);
        assert!(pem_res.redacted);
        assert!(pem_res.text.contains("[REDACTED_PRIVATE_KEY]"));
        assert!(!pem_res.text.contains("b3BlbnNzaC"));
        assert!(pem_res.text.contains("normal trailing note"));

        let api_res = redact_sensitive_text(
            "export OPENAI_API_KEY=sk-proj-998877665544\nGITHUB=ghp_abcDEF123456\nAWS=AKIAIOSFODNN7EXAMPLE\nAuthorization: Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig",
        );
        assert!(api_res.redacted);
        assert_eq!(api_res.redactions_applied, 4);
        assert!(!api_res.text.contains("sk-proj-"));
        assert!(!api_res.text.contains("ghp_abc"));
        assert!(!api_res.text.contains("AKIAIOSFODNN7EXAMPLE"));
        assert!(!api_res.text.contains("eyJhbGci"));
        assert!(api_res.text.contains("Bearer [REDACTED_TOKEN]"));

        let otp_line =
            redact_sensitive_text("Your login verification code is 482910 (valid 5 min)");
        assert!(otp_line.redacted);
        assert_eq!(otp_line.text, "[REDACTED_OTP]");
        assert!(!otp_line.text.contains("482910"));

        let standalone_otp = redact_sensitive_text("  918273 \n");
        assert!(standalone_otp.redacted);
        assert_eq!(standalone_otp.text, "[REDACTED_OTP]");

        let normal = redact_sensitive_text("Listening on port 8080 for release 2026");
        assert!(!normal.redacted);
        assert_eq!(normal.text, "Listening on port 8080 for release 2026");
    }
}
