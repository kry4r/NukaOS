use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

const SENSITIVE_KEYWORDS: &[&str] = &[
    "verification code",
    "security code",
    "one-time password",
    "otp",
    "2fa",
    "验证码",
    "动态码",
    "安全码",
    "登录确认",
    "银行账单",
    "信用卡账单",
    "bank statement",
    "wire transfer",
    "password reset",
    "重置密码",
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DmarcSummary {
    pub spf: String,
    pub dkim: String,
    pub dmarc: String,
    pub trusted: bool,
}

/// Parse standard `Authentication-Results` header into SPF/DKIM/DMARC trust indicators.
#[must_use]
pub fn parse_dmarc_header(header_value: &str) -> DmarcSummary {
    let lower = header_value.to_ascii_lowercase();
    let extract = |key: &str| -> String {
        lower.find(&format!("{key}=")).map_or_else(
            || "none".to_owned(),
            |idx| {
                lower[idx + key.len() + 1..]
                    .split(|c: char| c.is_whitespace() || c == ';')
                    .next()
                    .unwrap_or("none")
                    .to_owned()
            },
        )
    };
    let spf = extract("spf");
    let dkim = extract("dkim");
    let dmarc = extract("dmarc");
    let trusted = dmarc == "pass" || (spf == "pass" && dkim == "pass");
    DmarcSummary {
        spf,
        dkim,
        dmarc,
        trusted,
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SanitizedHtml {
    pub html: String,
    pub blocked_remote_images: usize,
    pub stripped_scripts: usize,
}

/// Sanitize email HTML: strip `<script>` blocks, inline `on*` handlers, JS URIs, and optionally block remote `http(s)://` / `//` images.
#[must_use]
pub fn sanitize_html_body(raw_html: &str, allow_remote_images: bool) -> SanitizedHtml {
    let mut out = String::with_capacity(raw_html.len());
    let mut stripped_scripts = 0usize;
    let mut rest = raw_html;

    // Strip <script ...>...</script ...> segments case-insensitively
    while let Some(start) = find_ascii_case_insensitive(rest, "<script") {
        out.push_str(&rest[..start]);
        let after = &rest[start..];
        if let Some(close_end) = find_script_close_end(after) {
            rest = &after[close_end..];
            stripped_scripts += 1;
        } else {
            rest = "";
            stripped_scripts += 1;
            break;
        }
    }
    out.push_str(rest);

    // Strip inline `on*=` HTML event handlers (e.g. `onerror=`, `onclick=`, `onload=`)
    let (without_handlers, handler_count) = strip_inline_event_handlers(&out);
    stripped_scripts += handler_count;

    // Neutralize `javascript:` and `vbscript:` links case-insensitively
    let cleaned = replace_ascii_case_insensitive(
        &replace_ascii_case_insensitive(&without_handlers, "javascript:", "blocked:"),
        "vbscript:",
        "blocked:",
    );

    let mut blocked_remote_images = 0usize;
    let final_html = if allow_remote_images {
        cleaned
    } else {
        let mut rewritten = cleaned;
        for (needle, replacement) in [
            ("src=\"http", "data-blocked-src=\"http"),
            ("src='http", "data-blocked-src='http"),
            ("src=\"//", "data-blocked-src=\"//"),
            ("src='//", "data-blocked-src='//"),
        ] {
            let (next, hits) =
                replace_ascii_case_insensitive_counted(&rewritten, needle, replacement);
            blocked_remote_images += hits;
            rewritten = next;
        }
        rewritten
    };

    SanitizedHtml {
        html: final_html,
        blocked_remote_images,
        stripped_scripts,
    }
}

fn replace_ascii_case_insensitive(input: &str, needle: &str, replacement: &str) -> String {
    replace_ascii_case_insensitive_counted(input, needle, replacement).0
}

fn replace_ascii_case_insensitive_counted(
    input: &str,
    needle: &str,
    replacement: &str,
) -> (String, usize) {
    let mut out = String::with_capacity(input.len());
    let mut cursor = input;
    let mut count = 0usize;
    while let Some(pos) = find_ascii_case_insensitive(cursor, needle) {
        out.push_str(&cursor[..pos]);
        out.push_str(replacement);
        cursor = &cursor[pos + needle.len()..];
        count += 1;
    }
    out.push_str(cursor);
    (out, count)
}

fn find_script_close_end(slice: &str) -> Option<usize> {
    let mut offset = 0;
    while let Some(rel) = find_ascii_case_insensitive(&slice[offset..], "</script") {
        let mut pos = offset + rel + "</script".len();
        let bytes = slice.as_bytes();
        while pos < bytes.len() && bytes[pos].is_ascii_whitespace() {
            pos += 1;
        }
        if pos < bytes.len() && bytes[pos] == b'>' {
            return Some(pos + 1);
        }
        offset = offset + rel + "</script".len();
    }
    None
}

fn consume_inline_event_handler(bytes: &[u8], start: usize) -> Option<usize> {
    if start + 2 >= bytes.len()
        || !bytes[start].eq_ignore_ascii_case(&b'o')
        || !bytes[start + 1].eq_ignore_ascii_case(&b'n')
        || !bytes[start + 2].is_ascii_alphabetic()
    {
        return None;
    }
    let mut j = start + 2;
    while j < bytes.len() && bytes[j].is_ascii_alphabetic() {
        j += 1;
    }
    let mut k = j;
    while k < bytes.len() && bytes[k].is_ascii_whitespace() {
        k += 1;
    }
    if k >= bytes.len() || bytes[k] != b'=' {
        return None;
    }
    k += 1;
    while k < bytes.len() && bytes[k].is_ascii_whitespace() {
        k += 1;
    }
    if k < bytes.len() && (bytes[k] == b'"' || bytes[k] == b'\'') {
        let quote = bytes[k];
        k += 1;
        while k < bytes.len() && bytes[k] != quote {
            k += 1;
        }
        if k < bytes.len() {
            k += 1;
        }
    } else {
        while k < bytes.len()
            && !bytes[k].is_ascii_whitespace()
            && bytes[k] != b'>'
            && bytes[k] != b'/'
        {
            k += 1;
        }
    }
    Some(k)
}

fn strip_inline_event_handlers(html: &str) -> (String, usize) {
    let bytes = html.as_bytes();
    let mut out = String::with_capacity(html.len());
    let mut i = 0usize;
    let mut count = 0usize;
    let mut in_tag = false;
    let mut in_quote: Option<u8> = None;
    let mut after_attr_delim = false;

    while i < bytes.len() {
        let b = bytes[i];
        if !in_tag {
            if b == b'<' {
                in_tag = true;
                in_quote = None;
                after_attr_delim = false;
                out.push('<');
                i += 1;
                continue;
            }
            let ch = html[i..].chars().next().unwrap_or(' ');
            out.push(ch);
            i += ch.len_utf8();
            continue;
        }

        if let Some(q) = in_quote {
            if b == q {
                in_quote = None;
                after_attr_delim = true;
                out.push(char::from(b));
                i += 1;
                continue;
            }
            let ch = html[i..].chars().next().unwrap_or(' ');
            out.push(ch);
            i += ch.len_utf8();
            continue;
        }

        if b == b'>' {
            in_tag = false;
            after_attr_delim = false;
            out.push('>');
            i += 1;
            continue;
        }
        if b == b'"' || b == b'\'' {
            in_quote = Some(b);
            after_attr_delim = false;
            out.push(char::from(b));
            i += 1;
            continue;
        }
        if after_attr_delim && let Some(next_idx) = consume_inline_event_handler(bytes, i) {
            count += 1;
            i = next_idx;
            after_attr_delim = true;
            continue;
        }
        if b.is_ascii_whitespace() || b == b'/' {
            after_attr_delim = true;
            out.push(char::from(b));
            i += 1;
            continue;
        }
        after_attr_delim = false;
        let ch = html[i..].chars().next().unwrap_or(' ');
        out.push(ch);
        i += ch.len_utf8();
    }
    (out, count)
}

/// 5-Step `PrivacyGuard` evaluation result before any BYOK AI summarize/draft call.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "status", rename_all = "kebab-case")]
pub enum PrivacyGuardDecision {
    Blocked {
        reason: String,
    },
    Allowed {
        redacted_subject: Option<String>,
        redacted_body: String,
        redactions_applied: usize,
    },
}

/// Execute the 5-step `PrivacyGuard` protocol:
/// 1. Hard-block OTP / verification / login / banking / financial messages.
/// 2. Body-only extraction (never accepts raw headers or attachments).
/// 3. Redact CN mobile numbers, 18-digit IDs, API keys (`sk-`, `ghp_`, `AIza`), and JWTs.
/// 4. Requires explicit `user_triggered = true` flag (blocks background auto-upload).
/// 5. Output is strictly read-only/draft-only (enforced at tool/UI layer).
#[must_use]
pub fn check_privacy_guard(
    subject: &str,
    plain_body: &str,
    include_subject: bool,
    user_triggered: bool,
) -> PrivacyGuardDecision {
    if !user_triggered {
        return PrivacyGuardDecision::Blocked {
            reason: "Background AI inspection is disabled by PrivacyGuard (step 4)".into(),
        };
    }
    let combined = format!("{subject}\n{plain_body}").to_ascii_lowercase();
    for kw in SENSITIVE_KEYWORDS {
        if combined.contains(&kw.to_ascii_lowercase()) {
            return PrivacyGuardDecision::Blocked {
                reason: format!("Sensitive email category blocked by PrivacyGuard: '{kw}'"),
            };
        }
    }

    let (redacted_body, mut count) = redact_pii(plain_body);
    let redacted_subject = if include_subject {
        let (s, c) = redact_pii(subject);
        count += c;
        Some(s)
    } else {
        None
    };

    PrivacyGuardDecision::Allowed {
        redacted_subject,
        redacted_body,
        redactions_applied: count,
    }
}

fn redact_pii(input: &str) -> (String, usize) {
    const SECRET_PREFIXES: &[&str] = &["sk-", "ghp_", "AIza", "eyJ"];

    let bytes = input.as_bytes();
    let mut out = String::with_capacity(input.len());
    let mut redactions = 0usize;
    let mut i = 0usize;

    while i < bytes.len() {
        let prev_boundary =
            i == 0 || (!bytes[i - 1].is_ascii_alphanumeric() && bytes[i - 1] != b'_');
        if prev_boundary {
            if let Some(&prefix) = SECRET_PREFIXES.iter().find(|&&p| input[i..].starts_with(p)) {
                let mut end = i + prefix.len();
                while end < bytes.len()
                    && (bytes[end].is_ascii_alphanumeric()
                        || matches!(bytes[end], b'-' | b'_' | b'.'))
                {
                    end += 1;
                }
                while end > i + prefix.len() && bytes[end - 1] == b'.' {
                    end -= 1;
                }
                if end > i + prefix.len() {
                    out.push_str("[REDACTED_SECRET]");
                    redactions += 1;
                    i = end;
                    continue;
                }
            }

            if bytes[i].is_ascii_digit() {
                let mut end = i;
                while end < bytes.len() && bytes[end].is_ascii_digit() {
                    end += 1;
                }
                let digit_len = end - i;
                if digit_len == 17
                    && end < bytes.len()
                    && matches!(bytes[end], b'X' | b'x')
                    && (end + 1 == bytes.len() || !bytes[end + 1].is_ascii_alphanumeric())
                {
                    out.push_str("[REDACTED_ID]");
                    redactions += 1;
                    i = end + 1;
                    continue;
                }
                let next_boundary = end == bytes.len() || !bytes[end].is_ascii_alphanumeric();
                if next_boundary {
                    if digit_len == 11 && bytes[i] == b'1' {
                        out.push_str("[REDACTED_PHONE]");
                        redactions += 1;
                        i = end;
                        continue;
                    }
                    if (16..=19).contains(&digit_len) {
                        out.push_str("[REDACTED_ID]");
                        redactions += 1;
                        i = end;
                        continue;
                    }
                }
            }
        }

        let ch = input[i..].chars().next().unwrap_or('\0');
        out.push(ch);
        i += ch.len_utf8();
    }

    (out, redactions)
}

fn find_ascii_case_insensitive(haystack: &str, needle: &str) -> Option<usize> {
    let h = haystack.to_ascii_lowercase();
    let n = needle.to_ascii_lowercase();
    h.find(&n)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn privacy_guard_blocks_otp_and_redacts_secrets_and_phones() {
        let blocked =
            check_privacy_guard("Your login OTP", "Use verification code 884122", true, true);
        assert!(matches!(blocked, PrivacyGuardDecision::Blocked { .. }));

        let allowed = check_privacy_guard(
            "Release Notes",
            "Call 13800138000 or check token sk-proj-998877665544 before release",
            true,
            true,
        );
        match allowed {
            PrivacyGuardDecision::Allowed {
                redacted_body,
                redactions_applied,
                ..
            } => {
                assert_eq!(redactions_applied, 2);
                assert!(redacted_body.contains("[REDACTED_PHONE]"));
                assert!(redacted_body.contains("[REDACTED_SECRET]"));
                assert!(!redacted_body.contains("13800138000"));
                assert!(!redacted_body.contains("sk-proj-"));
            }
            PrivacyGuardDecision::Blocked { reason } => panic!("unexpected block: {reason}"),
        }
    }

    #[test]
    fn sanitizes_scripts_and_blocks_remote_tracking_pixels() {
        let html =
            r#"<p>Hello</p><script>alert(1)</script><img src="https://track.example/pixel.gif">"#;
        let out = sanitize_html_body(html, false);
        assert_eq!(out.stripped_scripts, 1);
        assert_eq!(out.blocked_remote_images, 1);
        assert!(!out.html.contains("<script"));
        assert!(
            out.html
                .contains("data-blocked-src=\"https://track.example/pixel.gif\"")
        );

        // Edge cases: whitespace before `>` in </script >, slash-delimited and quoted-`>` handlers
        let edge_html = concat!(
            r#"<script>bad()</script ><p>keep</p>"#,
            r#"<img/onerror=alert(1) alt="a>b" onclick="evil()">"#,
        );
        let edge_out = sanitize_html_body(edge_html, true);
        assert_eq!(edge_out.stripped_scripts, 3);
        assert!(edge_out.html.contains("<p>keep</p>"));
        assert!(!edge_out.html.contains("onerror"));
        assert!(!edge_out.html.contains("onclick"));
    }

    #[test]
    fn redacts_inline_pii_while_preserving_newlines_and_cjk() {
        let body = "手机13800138000\ntoken=sk-abc123456\n身份证11010119900101123X";
        let decision = check_privacy_guard("Weekly Sync", body, false, true);
        match decision {
            PrivacyGuardDecision::Allowed {
                redacted_body,
                redactions_applied,
                ..
            } => {
                assert_eq!(redactions_applied, 3);
                assert_eq!(
                    redacted_body,
                    "手机[REDACTED_PHONE]\ntoken=[REDACTED_SECRET]\n身份证[REDACTED_ID]"
                );
            }
            PrivacyGuardDecision::Blocked { reason } => panic!("unexpected block: {reason}"),
        }
    }
}
