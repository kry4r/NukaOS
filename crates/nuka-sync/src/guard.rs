use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Guidance appended to every secret-leak refusal so users migrate credentials safely.
pub const VAULT_GUIDANCE: &str = "Store credentials in nuka-vault instead (e.g. `nuka-vault set --namespace <ns> --key <key> --label <label>`) and keep portable configs secret-free.";

/// Placeholder emitted in sanitized redaction mode.
pub const REDACTED_PLACEHOLDER: &str = "[REDACTED_USE_NUKA_VAULT]";

/// Placeholder emitted for stripped PEM private key blocks.
pub const REDACTED_PEM_PLACEHOLDER: &str = "[REDACTED_PRIVATE_KEY_USE_NUKA_VAULT]";

const API_KEY_PREFIXES: &[(&str, usize, &str)] = &[
    ("sk-", 8, "openai_or_anthropic_api_key"),
    ("AIza", 12, "google_api_key"),
    ("ghp_", 8, "github_pat"),
    ("gho_", 8, "github_oauth_token"),
    ("github_pat_", 10, "github_fine_grained_pat"),
    ("AKIA", 12, "aws_access_key"),
    ("xoxb-", 8, "slack_bot_token"),
    ("xoxp-", 8, "slack_user_token"),
    ("hf_", 12, "huggingface_token"),
];

const CLASH_CREDENTIAL_KEYS: &[&str] = &[
    "clash_secret",
    "clash-secret",
    "external-secret",
    "external_secret",
    "proxy_pass",
    "proxy-pass",
    "vmess_uuid",
    "vless_uuid",
    "trojan_password",
    "uuid",
    "secret",
];

const IMAP_CREDENTIAL_KEYS: &[&str] = &[
    "imap_password",
    "imap-password",
    "imap_pass",
    "imap_secret",
    "smtp_password",
    "smtp-password",
    "smtp_pass",
    "mail_password",
    "app_password",
    "oauth_refresh_token",
    "refresh_token",
];

const GENERIC_SECRET_KEYS: &[&str] = &[
    "password",
    "passwd",
    "passphrase",
    "private_key",
    "private-key",
    "client_secret",
    "secret",
    "api_key",
    "apikey",
    "auth_token",
    "access_token",
    "token",
];

const PROXY_URI_SCHEMES: &[&str] = &[
    "vmess://",
    "vless://",
    "trojan://",
    "ss://",
    "ssr://",
    "hysteria2://",
    "tuic://",
];

const CREDENTIAL_URI_SCHEMES: &[(&str, SecretKind)] = &[
    ("imap://", SecretKind::ImapCredential),
    ("imaps://", SecretKind::ImapCredential),
    ("smtp://", SecretKind::ImapCredential),
    ("smtps://", SecretKind::ImapCredential),
    ("http://", SecretKind::ClashCredential),
    ("https://", SecretKind::ClashCredential),
    ("socks5://", SecretKind::ClashCredential),
    ("socks5h://", SecretKind::ClashCredential),
    ("postgres://", SecretKind::GenericSecret),
    ("postgresql://", SecretKind::GenericSecret),
    ("mysql://", SecretKind::GenericSecret),
    ("redis://", SecretKind::GenericSecret),
];

/// Category of secret detected by [`SecretLeakGuard`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum SecretKind {
    PrivateKey,
    ApiKey,
    BearerToken,
    ClashCredential,
    ImapCredential,
    GenericSecret,
}

impl SecretKind {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::PrivateKey => "private_key",
            Self::ApiKey => "api_key",
            Self::BearerToken => "bearer_token",
            Self::ClashCredential => "clash_credential",
            Self::ImapCredential => "imap_credential",
            Self::GenericSecret => "generic_secret",
        }
    }
}

/// A single detected secret leak location (never embeds the raw secret value).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SecretFinding {
    pub path: String,
    pub line: usize,
    pub kind: SecretKind,
    pub rule: String,
    pub preview: String,
}

/// Strict pre-sync scanner that blocks plaintext secrets from leaving the local machine.
#[derive(Debug, Default, Clone, Copy)]
pub struct SecretLeakGuard;

impl SecretLeakGuard {
    /// Scan a single file's text and return all detected secret findings.
    #[must_use]
    pub fn scan_text(path: &str, content: &str) -> Vec<SecretFinding> {
        let mut findings = Vec::new();
        for (idx, line) in content.lines().enumerate() {
            let line_no = idx + 1;
            scan_line(path, line_no, line, &mut findings);
        }
        findings
    }

    /// Scan all candidate `(rel_path, content)` pairs and fail closed if any plaintext secret exists.
    pub fn check_files(files: &[(&str, &str)]) -> NukaResult<()> {
        let mut all_findings = Vec::new();
        for &(path, content) in files {
            all_findings.extend(Self::scan_text(path, content));
        }
        if all_findings.is_empty() {
            return Ok(());
        }
        let summary = all_findings
            .iter()
            .take(8)
            .map(|f| format!("{}:{} [{} / {}]", f.path, f.line, f.kind.as_str(), f.rule))
            .collect::<Vec<_>>()
            .join(", ");
        let extra = if all_findings.len() > 8 {
            format!(" (+{} more)", all_findings.len() - 8)
        } else {
            String::new()
        };
        Err(NukaError::ValidationFailed(format!(
            "secret leak guard blocked sync ({} finding(s)): {summary}{extra}. {VAULT_GUIDANCE}",
            all_findings.len()
        )))
    }

    /// Redact detected secrets from `content` for sanitized export mode, returning the
    /// scrubbed text alongside all detected findings.
    #[must_use]
    pub fn redact_text(path: &str, content: &str) -> (String, Vec<SecretFinding>) {
        let mut findings = Vec::new();
        let mut out_lines = Vec::new();
        let mut in_pem_block = false;

        let lines: Vec<&str> = content.lines().collect();
        for (idx, line) in lines.iter().enumerate() {
            let line_no = idx + 1;
            if is_pem_private_key_begin(line) {
                findings.push(SecretFinding {
                    path: path.to_owned(),
                    line: line_no,
                    kind: SecretKind::PrivateKey,
                    rule: "pem_private_key_header".into(),
                    preview: "-----BEGIN ... PRIVATE KEY-----".into(),
                });
                out_lines.push(REDACTED_PEM_PLACEHOLDER.to_owned());
                if lines[idx + 1..].iter().any(|l| is_pem_private_key_end(l)) {
                    in_pem_block = true;
                }
                continue;
            }
            if in_pem_block {
                if is_pem_private_key_end(line) {
                    in_pem_block = false;
                }
                continue;
            }

            let (scrubbed, line_findings) = redact_single_line(path, line_no, line);
            findings.extend(line_findings);
            out_lines.push(scrubbed);
        }

        let mut result = out_lines.join("\n");
        if content.ends_with('\n') {
            result.push('\n');
        }
        (result, findings)
    }
}

fn scan_line(path: &str, line_no: usize, line: &str, findings: &mut Vec<SecretFinding>) {
    if is_pem_private_key_begin(line) {
        findings.push(SecretFinding {
            path: path.to_owned(),
            line: line_no,
            kind: SecretKind::PrivateKey,
            rule: "pem_private_key_header".into(),
            preview: "-----BEGIN ... PRIVATE KEY-----".into(),
        });
        return;
    }

    let (_, line_findings) = redact_single_line(path, line_no, line);
    findings.extend(line_findings);
}

fn redact_single_line(path: &str, line_no: usize, line: &str) -> (String, Vec<SecretFinding>) {
    let mut findings = Vec::new();
    let step1 = redact_uri_credentials(path, line_no, line, &mut findings);
    let step2 = redact_bearer_tokens(path, line_no, &step1, &mut findings);
    let step3 = redact_prefixed_api_keys(path, line_no, &step2, &mut findings);
    let step4 = redact_kv_credentials(path, line_no, &step3, &mut findings);
    (step4, findings)
}

fn is_pem_private_key_begin(line: &str) -> bool {
    let upper = line.to_ascii_uppercase();
    upper.contains("-----BEGIN ")
        && (upper.contains("PRIVATE KEY-----") || upper.contains("PRIVATE KEY BLOCK-----"))
}

fn is_pem_private_key_end(line: &str) -> bool {
    let upper = line.to_ascii_uppercase();
    upper.contains("-----END ")
        && (upper.contains("PRIVATE KEY-----") || upper.contains("PRIVATE KEY BLOCK-----"))
}

fn redact_uri_credentials(
    path: &str,
    line_no: usize,
    input: &str,
    findings: &mut Vec<SecretFinding>,
) -> String {
    let mut text = input.to_owned();

    // Proxy link URIs (vmess://, vless://, trojan://, ss://, ...)
    for &scheme in PROXY_URI_SCHEMES {
        let mut cursor = 0usize;
        while let Some(rel) = find_ascii_ci(&text[cursor..], scheme) {
            let start = cursor + rel;
            let body_start = start + scheme.len();
            let body_end = text[body_start..]
                .find(|c: char| c.is_whitespace() || matches!(c, '"' | '\'' | ',' | ')' | ']'))
                .map_or(text.len(), |off| body_start + off);
            let body = &text[body_start..body_end];
            if body.len() >= 6 && !is_safe_placeholder(body) {
                findings.push(SecretFinding {
                    path: path.to_owned(),
                    line: line_no,
                    kind: SecretKind::ClashCredential,
                    rule: format!("proxy_uri_{}", scheme.trim_end_matches("://")),
                    preview: format!("{scheme}{REDACTED_PLACEHOLDER}"),
                });
                let replacement = format!("{scheme}{REDACTED_PLACEHOLDER}");
                text.replace_range(start..body_end, &replacement);
                cursor = start + replacement.len();
            } else {
                cursor = body_end;
            }
        }
    }

    // Standard URLs carrying `scheme://user:password@host`
    for &(scheme, kind) in CREDENTIAL_URI_SCHEMES {
        let mut cursor = 0usize;
        while let Some(rel) = find_ascii_ci(&text[cursor..], scheme) {
            let start = cursor + rel;
            let auth_start = start + scheme.len();
            let auth_end = text[auth_start..]
                .find(|c: char| {
                    c.is_whitespace() || matches!(c, '/' | '?' | '#' | '"' | '\'' | ',' | ')')
                })
                .map_or(text.len(), |off| auth_start + off);
            let authority = &text[auth_start..auth_end];
            if let Some(at_pos) = authority.rfind('@') {
                let userinfo = &authority[..at_pos];
                if let Some(colon_pos) = userinfo.find(':') {
                    let pass = &userinfo[colon_pos + 1..];
                    if !pass.is_empty() && !is_safe_placeholder(pass) {
                        findings.push(SecretFinding {
                            path: path.to_owned(),
                            line: line_no,
                            kind,
                            rule: format!("uri_userinfo_{}", scheme.trim_end_matches("://")),
                            preview: format!(
                                "{scheme}{}:{REDACTED_PLACEHOLDER}@...",
                                &userinfo[..colon_pos]
                            ),
                        });
                        let pass_start = auth_start + colon_pos + 1;
                        let pass_end = auth_start + at_pos;
                        text.replace_range(pass_start..pass_end, REDACTED_PLACEHOLDER);
                        cursor = pass_start + REDACTED_PLACEHOLDER.len();
                        continue;
                    }
                } else if !userinfo.is_empty()
                    && !is_safe_placeholder(userinfo)
                    && matches!(scheme, "http://" | "https://")
                {
                    // Token-only HTTPS Git / API URLs (`https://glpat-xxx@gitlab.com/...`)
                    findings.push(SecretFinding {
                        path: path.to_owned(),
                        line: line_no,
                        kind,
                        rule: format!("uri_token_{}", scheme.trim_end_matches("://")),
                        preview: format!("{scheme}{REDACTED_PLACEHOLDER}@..."),
                    });
                    text.replace_range(auth_start..auth_start + at_pos, REDACTED_PLACEHOLDER);
                    cursor = auth_start + REDACTED_PLACEHOLDER.len();
                    continue;
                }
            }
            cursor = auth_end;
        }
    }

    text
}

fn redact_bearer_tokens(
    path: &str,
    line_no: usize,
    input: &str,
    findings: &mut Vec<SecretFinding>,
) -> String {
    let mut out = String::with_capacity(input.len());
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        if bytes.len() - i >= 7 && bytes[i..i + 7].eq_ignore_ascii_case(b"bearer ") {
            let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
            if prev_ok {
                let mut start = i + 7;
                while start < bytes.len() && bytes[start] == b' ' {
                    start += 1;
                }
                let mut end = start;
                while end < bytes.len() && is_secret_val_byte(bytes[end]) {
                    end += 1;
                }
                let token = &input[start..end];
                if token.len() >= 6 && !is_safe_placeholder(token) {
                    findings.push(SecretFinding {
                        path: path.to_owned(),
                        line: line_no,
                        kind: SecretKind::BearerToken,
                        rule: "bearer_token".into(),
                        preview: format!("Bearer {REDACTED_PLACEHOLDER}"),
                    });
                    out.push_str(&input[i..start]);
                    out.push_str(REDACTED_PLACEHOLDER);
                    i = end;
                    continue;
                }
            }
        }
        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }
    out
}

fn redact_prefixed_api_keys(
    path: &str,
    line_no: usize,
    input: &str,
    findings: &mut Vec<SecretFinding>,
) -> String {
    let mut out = String::with_capacity(input.len());
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        let mut matched = false;
        if prev_ok {
            for &(prefix, min_suffix, rule) in API_KEY_PREFIXES {
                let plen = prefix.len();
                if bytes.len() - i >= plen + min_suffix && &bytes[i..i + plen] == prefix.as_bytes()
                {
                    let mut end = i + plen;
                    while end < bytes.len() && is_secret_val_byte(bytes[end]) {
                        end += 1;
                    }
                    if end - (i + plen) >= min_suffix {
                        findings.push(SecretFinding {
                            path: path.to_owned(),
                            line: line_no,
                            kind: SecretKind::ApiKey,
                            rule: rule.to_owned(),
                            preview: format!("{prefix}***"),
                        });
                        out.push_str(REDACTED_PLACEHOLDER);
                        i = end;
                        matched = true;
                        break;
                    }
                }
            }
        }
        if !matched {
            let ch = input[i..].chars().next().unwrap_or('\0');
            out.push(ch);
            i += ch.len_utf8();
        }
    }
    out
}

fn redact_kv_credentials(
    path: &str,
    line_no: usize,
    input: &str,
    findings: &mut Vec<SecretFinding>,
) -> String {
    let mut out = String::with_capacity(input.len());
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        // Allow snake_case/kebab-case prefixes (e.g. `db_password`, `proxy_password`, `my_secret`)
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        if prev_ok && let Some((key_len, kind, key_name)) = match_credential_key(&input[i..]) {
            let after_key = i + key_len;
            let key_boundary_ok = after_key >= bytes.len()
                || (!bytes[after_key].is_ascii_alphanumeric()
                    && !matches!(bytes[after_key], b'_' | b'-'));
            if key_boundary_ok {
                let mut pos = after_key;
                // Optional closing quote on JSON keys like `"secret": "..."`
                if pos < bytes.len() && matches!(bytes[pos], b'"' | b'\'') {
                    pos += 1;
                }
                while pos < bytes.len() && matches!(bytes[pos], b' ' | b'\t') {
                    pos += 1;
                }
                if pos < bytes.len() && matches!(bytes[pos], b'=' | b':') {
                    let mut val_start = pos + 1;
                    while val_start < bytes.len() && matches!(bytes[val_start], b' ' | b'\t') {
                        val_start += 1;
                    }
                    let quote =
                        if val_start < bytes.len() && matches!(bytes[val_start], b'"' | b'\'') {
                            let q = bytes[val_start];
                            val_start += 1;
                            Some(q)
                        } else {
                            None
                        };
                    let mut val_end = val_start;
                    if let Some(q) = quote {
                        while val_end < bytes.len() {
                            if bytes[val_end] == b'\\' && val_end + 1 < bytes.len() {
                                val_end += 2;
                                continue;
                            }
                            if bytes[val_end] == q {
                                break;
                            }
                            val_end += 1;
                        }
                    } else {
                        while val_end < bytes.len()
                            && !bytes[val_end].is_ascii_whitespace()
                            && !matches!(bytes[val_end], b',' | b';' | b')' | b']' | b'}')
                        {
                            val_end += 1;
                        }
                    }
                    let raw_val = &input[val_start..val_end];
                    if !raw_val.is_empty() && !is_safe_placeholder(raw_val) {
                        findings.push(SecretFinding {
                            path: path.to_owned(),
                            line: line_no,
                            kind,
                            rule: format!("kv_{key_name}"),
                            preview: format!("{key_name}={REDACTED_PLACEHOLDER}"),
                        });
                        out.push_str(&input[i..val_start]);
                        out.push_str(REDACTED_PLACEHOLDER);
                        i = val_end;
                        continue;
                    }
                }
            }
        }
        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }
    out
}

fn match_credential_key(slice: &str) -> Option<(usize, SecretKind, &'static str)> {
    for &key in IMAP_CREDENTIAL_KEYS {
        if starts_with_ci(slice, key) {
            return Some((key.len(), SecretKind::ImapCredential, key));
        }
    }
    for &key in CLASH_CREDENTIAL_KEYS {
        if starts_with_ci(slice, key) {
            return Some((key.len(), SecretKind::ClashCredential, key));
        }
    }
    for &key in GENERIC_SECRET_KEYS {
        if starts_with_ci(slice, key) {
            return Some((key.len(), SecretKind::GenericSecret, key));
        }
    }
    None
}

fn starts_with_ci(haystack: &str, needle: &str) -> bool {
    haystack.len() >= needle.len()
        && haystack.as_bytes()[..needle.len()].eq_ignore_ascii_case(needle.as_bytes())
}

fn find_ascii_ci(haystack: &str, needle: &str) -> Option<usize> {
    if needle.is_empty() || haystack.len() < needle.len() {
        return None;
    }
    let h = haystack.as_bytes();
    let n = needle.as_bytes();
    (0..=h.len() - n.len()).find(|&idx| h[idx..idx + n.len()].eq_ignore_ascii_case(n))
}

fn is_safe_placeholder(value: &str) -> bool {
    let trimmed = value.trim();
    if trimmed.is_empty() {
        return true;
    }
    let lower = trimmed.to_ascii_lowercase();
    matches!(lower.as_str(), "null" | "none" | "true" | "false" | "~")
        || trimmed.starts_with("[REDACTED")
        || trimmed.starts_with("vault://")
        || trimmed.starts_with("env:")
        || trimmed.starts_with("${")
        || trimmed.starts_with('$')
        || (trimmed.starts_with('<') && trimmed.ends_with('>'))
}

const fn is_secret_val_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'+' | b'/' | b'=')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_private_keys_api_keys_bearer_clash_and_imap_credentials() {
        let pem = "-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjE=\n-----END OPENSSH PRIVATE KEY-----\n";
        let err = SecretLeakGuard::check_files(&[(".config/nuka/theme-overrides.toml", pem)])
            .expect_err("must reject PEM private key");
        let msg = err.to_string();
        assert!(msg.contains("private_key"));
        assert!(msg.contains("nuka-vault"));

        let api_and_bearer = concat!(
            "openai = \"sk-proj-abc123456789xyz\"\n",
            "google = \"AIzaSyD-1234567890abcdef\"\n",
            "github = \"ghp_1234567890abcdef\"\n",
            "oauth = \"gho_abcdef1234567890\"\n",
            "header = \"Authorization: Bearer eyJhbGciOiJIUzI1NiJ9\"\n",
        );
        let findings =
            SecretLeakGuard::scan_text(".config/nuka/proxy-custom-rules.toml", api_and_bearer);
        assert!(
            findings
                .iter()
                .any(|f| f.kind == SecretKind::ApiKey && f.rule == "openai_or_anthropic_api_key")
        );
        assert!(
            findings
                .iter()
                .any(|f| f.kind == SecretKind::ApiKey && f.rule == "google_api_key")
        );
        assert!(
            findings
                .iter()
                .any(|f| f.kind == SecretKind::ApiKey && f.rule == "github_pat")
        );
        assert!(
            findings
                .iter()
                .any(|f| f.kind == SecretKind::ApiKey && f.rule == "github_oauth_token")
        );
        assert!(findings.iter().any(|f| f.kind == SecretKind::BearerToken));

        let clash_and_imap = concat!(
            "uuid: \"123e4567-e89b-12d3-a456-426614174000\"\n",
            "clash_secret = \"super-clash-ctrl-pass\"\n",
            "imap_password = \"mail-secret-pass-99\"\n",
            "uri = \"imaps://alice:secret42@imap.example.com:993\"\n",
        );
        let findings2 =
            SecretLeakGuard::scan_text(".config/nuka/proxy-custom-rules.toml", clash_and_imap);
        assert!(
            findings2
                .iter()
                .any(|f| f.kind == SecretKind::ClashCredential && f.rule == "kv_uuid")
        );
        assert!(
            findings2
                .iter()
                .any(|f| f.kind == SecretKind::ClashCredential && f.rule == "kv_clash_secret")
        );
        assert!(
            findings2
                .iter()
                .any(|f| f.kind == SecretKind::ImapCredential && f.rule == "kv_imap_password")
        );
        assert!(
            findings2
                .iter()
                .any(|f| f.kind == SecretKind::ImapCredential && f.rule == "uri_userinfo_imaps")
        );
    }

    #[test]
    fn allows_vault_references_and_redacts_cleanly_in_sanitized_mode() {
        let safe_cfg = concat!(
            "mode = \"dark\"\n",
            "clash_secret = \"vault://nuka-custom/clash-ctrl\"\n",
            "imap_password = \"${NUKA_MAIL_PASS}\"\n",
            "proxy = \"http://127.0.0.1:7890\"\n",
        );
        SecretLeakGuard::check_files(&[(".config/nuka/proxy-custom-rules.toml", safe_cfg)])
            .expect("safe config with vault refs must pass");

        let dirty = concat!(
            "-----BEGIN RSA PRIVATE KEY-----\n",
            "MIIEpAIBAAKCAQEAsecretbody\n",
            "-----END RSA PRIVATE KEY-----\n",
            "token = \"ghp_abcdef1234567890\"\n",
            "header = \"Bearer tok_supersecret999\"\n",
        );
        let (redacted, findings) =
            SecretLeakGuard::redact_text(".config/nuka/proxy-custom-rules.toml", dirty);
        assert_eq!(findings.len(), 3);
        assert!(!redacted.contains("secretbody"));
        assert!(!redacted.contains("ghp_abcdef1234567890"));
        assert!(!redacted.contains("tok_supersecret999"));
        assert!(
            SecretLeakGuard::scan_text(".config/nuka/proxy-custom-rules.toml", &redacted)
                .is_empty(),
            "sanitized output must pass secret scan cleanly"
        );

        // PGP private key block & unterminated header must not swallow trailing non-secret lines.
        let pgp_and_unterminated = concat!(
            "-----BEGIN PGP PRIVATE KEY BLOCK-----\n",
            "secretpgpdata\n",
            "-----END PGP PRIVATE KEY BLOCK-----\n",
            "# doc: -----BEGIN OPENSSH PRIVATE KEY-----\n",
            "keep_this_setting = true\n",
        );
        let (redacted_pgp, pgp_findings) =
            SecretLeakGuard::redact_text(".config/nuka/sample.toml", pgp_and_unterminated);
        assert_eq!(pgp_findings.len(), 2);
        assert!(!redacted_pgp.contains("secretpgpdata"));
        assert!(redacted_pgp.contains("keep_this_setting = true"));
    }
}
