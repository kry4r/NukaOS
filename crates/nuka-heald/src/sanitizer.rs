use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

const PASSWORD_KEYS: &[&str] = &[
    "password",
    "passwd",
    "proxy_pass",
    "passphrase",
    "secret",
    "client_secret",
    "db_pass",
];

const API_KEY_FIELDS: &[&str] = &[
    "api_key",
    "apikey",
    "access_token",
    "refresh_token",
    "auth_token",
    "token",
];

const API_KEY_PREFIXES: &[(&str, usize)] = &[
    ("sk-", 4),
    ("ghp_", 4),
    ("gho_", 4),
    ("github_pat_", 6),
    ("AKIA", 8),
    ("AIza", 8),
    ("xoxb-", 6),
    ("eyJ", 12),
];

/// Output of sanitizing an incident log string prior to disk persistence.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SanitizeResult {
    pub text: String,
    pub redactions_applied: usize,
}

/// Redact private IPv4 addresses, Bearer tokens, passwords, email addresses, and API keys
/// from system logs before writing `~/.local/state/nuka/incidents/<id>.json`.
#[must_use]
pub fn sanitize_log_text(input: &str) -> SanitizeResult {
    let mut total = 0usize;

    let (step1, c1) = redact_url_credentials(input);
    total += c1;

    let (step2, c2) = redact_bearer_tokens(&step1);
    total += c2;

    let (step3, c3) = redact_kv_secrets(&step2);
    total += c3;

    let (step4, c4) = redact_prefixed_api_keys(&step3);
    total += c4;

    let (step5, c5) = redact_emails(&step4);
    total += c5;

    let (step6, c6) = redact_private_ipv4(&step5);
    total += c6;

    SanitizeResult {
        text: step6,
        redactions_applied: total,
    }
}

fn redact_url_credentials(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
    let mut rest = input;

    while let Some(scheme_pos) = rest.find("://") {
        let after_scheme_idx = scheme_pos + 3;
        out.push_str(&rest[..after_scheme_idx]);
        let after_scheme = &rest[after_scheme_idx..];

        let authority_end = after_scheme
            .find(|c: char| c.is_whitespace() || matches!(c, '/' | '?' | '#' | '"' | '\''))
            .unwrap_or(after_scheme.len());
        let authority = &after_scheme[..authority_end];

        if let Some(at_pos) = authority.rfind('@') {
            let userinfo = &authority[..at_pos];
            if let Some(colon_pos) = userinfo.find(':') {
                out.push_str(&userinfo[..=colon_pos]);
                out.push_str("[REDACTED_PASSWORD]");
                out.push_str(&authority[at_pos..]);
                count += 1;
                rest = &after_scheme[authority_end..];
                continue;
            }
        }
        out.push_str(authority);
        rest = &after_scheme[authority_end..];
    }
    out.push_str(rest);
    (out, count)
}

fn redact_bearer_tokens(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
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
                if end > start && !input[start..end].starts_with("[REDACTED_") {
                    out.push_str(&input[i..start]);
                    out.push_str("[REDACTED_TOKEN]");
                    count += 1;
                    i = end;
                    continue;
                }
            }
        }
        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }
    (out, count)
}

fn redact_kv_secrets(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        // Allow snake_case/kebab-case prefixes (e.g. `DB_PASSWORD=`, `SMTP_PASSWORD=`, `MY_SECRET=`)
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        if prev_ok && let Some((matched_len, placeholder)) = match_kv_key(&input[i..]) {
            let mut pos = i + matched_len;
            // Allow closing JSON/YAML quote on keys like `"password": "..."`
            if pos < bytes.len() && matches!(bytes[pos], b'"' | b'\'') {
                pos += 1;
            }
            while pos < bytes.len() && matches!(bytes[pos], b' ' | b'\t') {
                pos += 1;
            }
            if pos < bytes.len() && matches!(bytes[pos], b'=' | b':') {
                let sep_end = pos + 1;
                let mut val_start = sep_end;
                while val_start < bytes.len() && matches!(bytes[val_start], b' ' | b'\t') {
                    val_start += 1;
                }
                let quote = if val_start < bytes.len() && matches!(bytes[val_start], b'"' | b'\'') {
                    let q = bytes[val_start];
                    val_start += 1;
                    Some(q)
                } else {
                    None
                };
                let mut val_end = val_start;
                if let Some(q) = quote {
                    while val_end < bytes.len() && bytes[val_end] != b'\n' {
                        if bytes[val_end] == b'\\'
                            && val_end + 1 < bytes.len()
                            && bytes[val_end + 1] != b'\n'
                        {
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
                if val_end > val_start && !input[val_start..val_end].starts_with("[REDACTED_") {
                    out.push_str(&input[i..val_start]);
                    out.push_str(placeholder);
                    count += 1;
                    i = val_end;
                    continue;
                }
            }
        }
        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }
    (out, count)
}

fn match_kv_key(slice: &str) -> Option<(usize, &'static str)> {
    for &key in PASSWORD_KEYS {
        if slice.len() >= key.len()
            && slice.as_bytes()[..key.len()].eq_ignore_ascii_case(key.as_bytes())
        {
            return Some((key.len(), "[REDACTED_PASSWORD]"));
        }
    }
    for &key in API_KEY_FIELDS {
        if slice.len() >= key.len()
            && slice.as_bytes()[..key.len()].eq_ignore_ascii_case(key.as_bytes())
        {
            return Some((key.len(), "[REDACTED_API_KEY]"));
        }
    }
    None
}

fn redact_prefixed_api_keys(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        let mut matched = false;
        if prev_ok {
            for &(prefix, min_suffix) in API_KEY_PREFIXES {
                let plen = prefix.len();
                if bytes.len() - i >= plen + min_suffix && &bytes[i..i + plen] == prefix.as_bytes()
                {
                    let mut end = i + plen;
                    while end < bytes.len() && is_secret_val_byte(bytes[end]) {
                        end += 1;
                    }
                    if end - (i + plen) >= min_suffix {
                        out.push_str("[REDACTED_API_KEY]");
                        count += 1;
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
    (out, count)
}

fn redact_emails(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        if is_email_local_byte(bytes[i]) {
            let start = i;
            while i < bytes.len() && is_email_local_byte(bytes[i]) {
                i += 1;
            }
            if i < bytes.len() && bytes[i] == b'@' && i > start {
                let at = i;
                let mut dom_end = at + 1;
                while dom_end < bytes.len() && is_email_domain_byte(bytes[dom_end]) {
                    dom_end += 1;
                }
                let domain = &input[at + 1..dom_end];
                let trimmed_domain = domain.trim_end_matches('.');
                let actual_end = at + 1 + trimmed_domain.len();
                if is_valid_email_domain(trimmed_domain) {
                    out.push_str("[REDACTED_EMAIL]");
                    count += 1;
                    i = actual_end;
                    continue;
                }
            }
            out.push_str(&input[start..i]);
        } else {
            let ch = input[i..].chars().next().unwrap_or('\0');
            out.push(ch);
            i += ch.len_utf8();
        }
    }
    (out, count)
}

fn redact_private_ipv4(input: &str) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut count = 0usize;
    let bytes = input.as_bytes();
    let mut i = 0;

    while i < bytes.len() {
        let prev_ok = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        if prev_ok
            && bytes[i].is_ascii_digit()
            && let Some((octets, len)) = parse_ipv4_prefix(&input[i..])
        {
            let next_ok = i + len == bytes.len()
                || (!bytes[i + len].is_ascii_alphanumeric() && bytes[i + len] != b'.');
            if next_ok && is_private_ipv4(octets) {
                out.push_str("[REDACTED_IP]");
                count += 1;
                i += len;
                continue;
            }
        }
        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }
    (out, count)
}

fn parse_ipv4_prefix(s: &str) -> Option<([u8; 4], usize)> {
    let mut octets = [0u8; 4];
    let bytes = s.as_bytes();
    let mut pos = 0;
    for (idx, slot) in octets.iter_mut().enumerate() {
        let start = pos;
        while pos < bytes.len() && bytes[pos].is_ascii_digit() && pos - start < 3 {
            pos += 1;
        }
        if pos == start {
            return None;
        }
        *slot = s[start..pos].parse::<u8>().ok()?;
        if idx < 3 {
            if pos >= bytes.len() || bytes[pos] != b'.' {
                return None;
            }
            pos += 1;
        }
    }
    Some((octets, pos))
}

const fn is_private_ipv4(octets: [u8; 4]) -> bool {
    octets[0] == 10
        || (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31)
        || (octets[0] == 192 && octets[1] == 168)
        || octets[0] == 127
        || (octets[0] == 169 && octets[1] == 254)
}

const fn is_secret_val_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'+' | b'/' | b'=')
}

const fn is_email_local_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'%' | b'+' | b'-')
}

const fn is_email_domain_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-')
}

fn is_valid_email_domain(domain: &str) -> bool {
    let Some((head, tld)) = domain.rsplit_once('.') else {
        return false;
    };
    !head.is_empty()
        && !head.starts_with('.')
        && !head.starts_with('-')
        && tld.len() >= 2
        && tld.bytes().all(|b| b.is_ascii_alphabetic())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sanitizes_private_ips_bearer_passwords_emails_and_api_keys() {
        let raw = concat!(
            "Failed connecting to 192.168.1.42 and 10.0.0.8 (public 8.8.8.8 ok) ",
            "via http://alice:superSecret99@proxy.local:7890 ",
            "Authorization: Bearer tok_9911223344 ",
            "password=hunter2 api_key=sk-proj-abc987654321 ",
            "contact admin@nukaos.dev token ghp_xyz987654321"
        );
        let res = sanitize_log_text(raw);
        assert!(res.redactions_applied >= 7);
        assert!(!res.text.contains("192.168.1.42"));
        assert!(!res.text.contains("10.0.0.8"));
        assert!(res.text.contains("8.8.8.8"));
        assert!(!res.text.contains("superSecret99"));
        assert!(!res.text.contains("tok_9911223344"));
        assert!(!res.text.contains("hunter2"));
        assert!(!res.text.contains("sk-proj-abc987654321"));
        assert!(!res.text.contains("admin@nukaos.dev"));
        assert!(!res.text.contains("ghp_xyz987654321"));
        assert!(res.text.contains("[REDACTED_IP]"));
        assert!(res.text.contains("Bearer [REDACTED_TOKEN]"));
        assert!(res.text.contains("[REDACTED_PASSWORD]"));
        assert!(res.text.contains("[REDACTED_EMAIL]"));
        assert!(res.text.contains("[REDACTED_API_KEY]"));

        // Tab-separated and escaped-quote values must also be fully redacted.
        let tabbed = "password:\t\"my\\\"secret\\\"val\" trailing=ok";
        let res2 = sanitize_log_text(tabbed);
        assert!(!res2.text.contains("secret"));
        assert!(res2.text.contains("trailing=ok"));
    }
}
