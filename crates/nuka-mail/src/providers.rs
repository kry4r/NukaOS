use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum AuthMechanism {
    OAuth2Pkce,
    AppPassword,
    ImapPassword,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, JsonSchema)]
pub struct MailProviderPreset {
    pub id: &'static str,
    pub label: &'static str,
    pub category: &'static str,
    pub domains: &'static [&'static str],
    pub imap_host: &'static str,
    pub imap_port: u16,
    pub smtp_host: &'static str,
    pub smtp_port: u16,
    pub auth: AuthMechanism,
    /// `NetEase` 163/126 require RFC 2971 IMAP `ID` command right after login.
    pub requires_rfc2971_id: bool,
    /// Legacy fallback charset hint (e.g. `GB18030` for QQ/163, `EUC-KR` for Naver).
    pub legacy_charset: Option<&'static str>,
}

const PRESETS: &[MailProviderPreset] = &[
    MailProviderPreset {
        id: "linux-do",
        label: "Linux.do Community Mail",
        category: "Community",
        domains: &["linux.do"],
        imap_host: "mail.linux.do",
        imap_port: 993,
        smtp_host: "mail.linux.do",
        smtp_port: 465,
        auth: AuthMechanism::ImapPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "gmail",
        label: "Gmail",
        category: "Global",
        domains: &["gmail.com", "googlemail.com"],
        imap_host: "imap.gmail.com",
        imap_port: 993,
        smtp_host: "smtp.gmail.com",
        smtp_port: 465,
        auth: AuthMechanism::OAuth2Pkce,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "outlook",
        label: "Outlook / Hotmail",
        category: "Global",
        domains: &["outlook.com", "hotmail.com", "live.com", "msn.com"],
        imap_host: "outlook.office365.com",
        imap_port: 993,
        smtp_host: "smtp.office365.com",
        smtp_port: 587,
        auth: AuthMechanism::OAuth2Pkce,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "icloud",
        label: "iCloud Mail",
        category: "Global",
        domains: &["icloud.com", "me.com", "mac.com"],
        imap_host: "imap.mail.me.com",
        imap_port: 993,
        smtp_host: "smtp.mail.me.com",
        smtp_port: 587,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "qq",
        label: "QQ / Foxmail",
        category: "China",
        domains: &["qq.com", "foxmail.com"],
        imap_host: "imap.qq.com",
        imap_port: 993,
        smtp_host: "smtp.qq.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "netease-163",
        label: "NetEase 163",
        category: "China",
        domains: &["163.com"],
        imap_host: "imap.163.com",
        imap_port: 993,
        smtp_host: "smtp.163.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: true,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "netease-126",
        label: "NetEase 126",
        category: "China",
        domains: &["126.com", "yeah.net"],
        imap_host: "imap.126.com",
        imap_port: 993,
        smtp_host: "smtp.126.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: true,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "yahoo",
        label: "Yahoo Mail",
        category: "Global",
        domains: &["yahoo.com", "ymail.com"],
        imap_host: "imap.mail.yahoo.com",
        imap_port: 993,
        smtp_host: "smtp.mail.yahoo.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "yandex",
        label: "Yandex Mail",
        category: "Global",
        domains: &["yandex.com", "yandex.ru"],
        imap_host: "imap.yandex.com",
        imap_port: 993,
        smtp_host: "smtp.yandex.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "naver",
        label: "Naver Mail",
        category: "Regional",
        domains: &["naver.com"],
        imap_host: "imap.naver.com",
        imap_port: 993,
        smtp_host: "smtp.naver.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: Some("EUC-KR"),
    },
    MailProviderPreset {
        id: "fastmail",
        label: "Fastmail",
        category: "Global",
        domains: &["fastmail.com", "fastmail.fm"],
        imap_host: "imap.fastmail.com",
        imap_port: 993,
        smtp_host: "smtp.fastmail.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "tencent-exmail",
        label: "Tencent Exmail (企业邮)",
        category: "Enterprise",
        domains: &["exmail.qq.com"],
        imap_host: "imap.exmail.qq.com",
        imap_port: 993,
        smtp_host: "smtp.exmail.qq.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "aliyun-enterprise",
        label: "Alibaba Mail (阿里企业邮)",
        category: "Enterprise",
        domains: &["aliyun.com"],
        imap_host: "imap.qiye.aliyun.com",
        imap_port: 993,
        smtp_host: "smtp.qiye.aliyun.com",
        smtp_port: 465,
        auth: AuthMechanism::ImapPassword,
        requires_rfc2971_id: false,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "netease-lingxi",
        label: "NetEase Enterprise (灵犀企业邮)",
        category: "Enterprise",
        domains: &["qiye.163.com"],
        imap_host: "imaphz.qiye.163.com",
        imap_port: 993,
        smtp_host: "smtphz.qiye.163.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: true,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "feishu",
        label: "Feishu Mail (飞书邮箱)",
        category: "Enterprise",
        domains: &["feishu.cn", "larksuite.com"],
        imap_host: "imap.feishu.cn",
        imap_port: 993,
        smtp_host: "smtp.feishu.cn",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "263-mail",
        label: "263 Enterprise Mail",
        category: "Enterprise",
        domains: &["263.net"],
        imap_host: "imap.263.net",
        imap_port: 993,
        smtp_host: "smtp.263.net",
        smtp_port: 465,
        auth: AuthMechanism::ImapPassword,
        requires_rfc2971_id: false,
        legacy_charset: Some("GB18030"),
    },
    MailProviderPreset {
        id: "zoho",
        label: "Zoho Workplace",
        category: "Enterprise",
        domains: &["zoho.com", "zohomail.com"],
        imap_host: "imappro.zoho.com",
        imap_port: 993,
        smtp_host: "smtppro.zoho.com",
        smtp_port: 465,
        auth: AuthMechanism::AppPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
    MailProviderPreset {
        id: "generic-imap",
        label: "Custom IMAP / SMTP (Mailcow / Stalwart)",
        category: "Custom",
        domains: &[],
        imap_host: "",
        imap_port: 993,
        smtp_host: "",
        smtp_port: 465,
        auth: AuthMechanism::ImapPassword,
        requires_rfc2971_id: false,
        legacy_charset: None,
    },
];

#[must_use]
pub fn all_presets() -> &'static [MailProviderPreset] {
    PRESETS
}

/// Infer the best matching provider preset from an email address domain.
#[must_use]
pub fn infer_provider_for_email(email: &str) -> &'static MailProviderPreset {
    let domain = email
        .trim()
        .rsplit_once('@')
        .map_or("", |(_, d)| d)
        .to_ascii_lowercase();
    PRESETS
        .iter()
        .find(|p| p.domains.iter().any(|d| *d == domain))
        .unwrap_or(&PRESETS[PRESETS.len() - 1])
}

/// Discovered mail server settings parsed from Thunderbird ISPDB / RFC Autoconfig XML.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DiscoveredMailConfig {
    pub domain: String,
    pub display_name: String,
    pub imap_host: String,
    pub imap_port: u16,
    pub smtp_host: String,
    pub smtp_port: u16,
    pub auth: AuthMechanism,
}

fn extract_xml_tag(xml: &str, tag: &str) -> Option<String> {
    let open = format!("<{tag}>");
    let close = format!("</{tag}>");
    let start = xml.find(&open)? + open.len();
    let rest = &xml[start..];
    let end = rest.find(&close)?;
    Some(rest[..end].trim().to_owned())
}

fn extract_server_block<'a>(xml: &'a str, tag: &str, want_type: &str) -> Option<&'a str> {
    let open_prefix = format!("<{tag}");
    let close_tag = format!("</{tag}>");
    let mut cursor = xml;
    while let Some(pos) = cursor.find(&open_prefix) {
        let slice = &cursor[pos..];
        let header_end = slice.find('>')?;
        let header = &slice[..header_end];
        if header.trim_end().ends_with('/') {
            cursor = &slice[header_end + 1..];
            continue;
        }
        let block_end = slice.find(&close_tag)? + close_tag.len();
        if header.contains(&format!("type=\"{want_type}\""))
            || header.contains(&format!("type='{want_type}'"))
        {
            return Some(&slice[..block_end]);
        }
        cursor = &slice[block_end..];
    }
    None
}

/// Parse a Mozilla Thunderbird ISPDB / domain `.well-known/autoconfig/mail/config-v1.1.xml` document.
#[must_use]
pub fn parse_autoconfig_xml(domain: &str, xml: &str) -> Option<DiscoveredMailConfig> {
    let imap_block = extract_server_block(xml, "incomingServer", "imap")?;
    let imap_host = extract_xml_tag(imap_block, "hostname")?;
    if imap_host.is_empty() {
        return None;
    }
    let imap_port = extract_xml_tag(imap_block, "port")
        .and_then(|s| s.parse::<u16>().ok())
        .unwrap_or(993);

    let smtp_block = extract_server_block(xml, "outgoingServer", "smtp");
    let smtp_host = smtp_block
        .and_then(|b| extract_xml_tag(b, "hostname"))
        .unwrap_or_else(|| imap_host.replacen("imap.", "smtp.", 1));
    let smtp_port = smtp_block
        .and_then(|b| extract_xml_tag(b, "port"))
        .and_then(|s| s.parse::<u16>().ok())
        .unwrap_or(465);

    let auth_tag = extract_xml_tag(imap_block, "authentication")
        .unwrap_or_default()
        .to_ascii_lowercase();
    let auth = if auth_tag.contains("oauth2") {
        AuthMechanism::OAuth2Pkce
    } else {
        AuthMechanism::AppPassword
    };

    let display_name = extract_xml_tag(xml, "displayShortName")
        .or_else(|| extract_xml_tag(xml, "displayName"))
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| domain.to_owned());

    Some(DiscoveredMailConfig {
        domain: domain.trim().to_ascii_lowercase(),
        display_name,
        imap_host,
        imap_port,
        smtp_host,
        smtp_port,
        auth,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_thunderbird_ispdb_autoconfig_xml() {
        let xml = r#"<?xml version="1.0" encoding="UTF-8"?>
<clientConfig version="1.1">
  <emailProvider id="fastmail.com">
    <displayShortName>Fastmail</displayShortName>
    <incomingServer type="imap">
      <hostname>imap.fastmail.com</hostname>
      <port>993</port>
      <socketType>SSL</socketType>
      <authentication>OAuth2</authentication>
    </incomingServer>
    <outgoingServer type="smtp">
      <hostname>smtp.fastmail.com</hostname>
      <port>465</port>
      <socketType>SSL</socketType>
    </outgoingServer>
  </emailProvider>
</clientConfig>"#;
        let cfg = parse_autoconfig_xml("fastmail.com", xml).expect("parsed");
        assert_eq!(cfg.display_name, "Fastmail");
        assert_eq!(cfg.imap_host, "imap.fastmail.com");
        assert_eq!(cfg.imap_port, 993);
        assert_eq!(cfg.smtp_host, "smtp.fastmail.com");
        assert_eq!(cfg.smtp_port, 465);
        assert_eq!(cfg.auth, AuthMechanism::OAuth2Pkce);
    }
}
