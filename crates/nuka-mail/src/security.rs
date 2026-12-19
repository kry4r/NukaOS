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

    // Strip <script ...>...</script> segments case-insensitively
    while let Some(start) = find_ascii_case_insensitive(rest, "<script") {
        out.push_str(&rest[..start]);
        let after = &rest[start..];
        if let Some(end) = find_ascii_case_insensitive(after, "</script>") {
            rest = &after[end + 9..];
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

fn strip_inline_event_handlers(html: &str) -> (String, usize) {
    let bytes = html.as_bytes();
    let mut out = String::with_capacity(html.len());
    let mut i = 0usize;
    let mut count = 0usize;
    let mut in_tag = false;
    while i < bytes.len() {
        let b = bytes[i];
        if b == b'<' {
            in_tag = true;
            out.push('<');
            i += 1;
            continue;
        }
        if b == b'>' {
            in_tag = false;
            out.push('>');
            i += 1;
            continue;
        }
        if in_tag
            && b.is_ascii_whitespace()
            && i + 3 < bytes.len()
            && bytes[i + 1].eq_ignore_ascii_case(&b'o')
            && bytes[i + 2].eq_ignore_ascii_case(&b'n')
            && bytes[i + 3].is_ascii_alphabetic()
        {
            let mut j = i + 3;
            while j < bytes.len() && bytes[j].is_ascii_alphabetic() {
                j += 1;
            }
            let mut k = j;
            while k < bytes.len() && bytes[k].is_ascii_whitespace() {
                k += 1;
            }
            if k < bytes.len() && bytes[k] == b'=' {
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
                    while k < bytes.len() && !bytes[k].is_ascii_whitespace() && bytes[k] != b'>' {
                        k += 1;
                    }
                }
                count += 1;
                i = k;
                continue;
            }
        }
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
    let mut redactions = 0usize;
    let mut tokens = Vec::new();
    for word in input.split_whitespace() {
        let clean = word.trim_matches(|c: char| !c.is_ascii_alphanumeric() && c != '-' && c != '_');
        let is_secret = clean.starts_with("sk-")
            || clean.starts_with("ghp_")
            || clean.starts_with("AIza")
            || clean.starts_with("eyJ");
        let is_cn_phone = clean.len() == 11
            && clean.starts_with('1')
            && clean.bytes().all(|b| b.is_ascii_digit());
        let is_id_or_card = (clean.len() == 18 || (16..=19).contains(&clean.len()))
            && clean
                .bytes()
                .take(clean.len() - 1)
                .all(|b| b.is_ascii_digit());

        if is_secret {
            redactions += 1;
            tokens.push("[REDACTED_SECRET]");
        } else if is_cn_phone {
            redactions += 1;
            tokens.push("[REDACTED_PHONE]");
        } else if is_id_or_card {
            redactions += 1;
            tokens.push("[REDACTED_ID]");
        } else {
            tokens.push(word);
        }
    }
    (tokens.join(" "), redactions)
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
    }
}
