use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Supported AI coding CLI harnesses.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord, Serialize, Deserialize, JsonSchema,
)]
#[serde(rename_all = "kebab-case")]
pub enum HarnessKind {
    ClaudeCode,
    Codex,
    GeminiCli,
    OpenCode,
    Copilot,
}

impl HarnessKind {
    pub const ALL: [Self; 5] = [
        Self::ClaudeCode,
        Self::Codex,
        Self::GeminiCli,
        Self::OpenCode,
        Self::Copilot,
    ];

    #[must_use]
    pub const fn id(self) -> &'static str {
        match self {
            Self::ClaudeCode => "claude",
            Self::Codex => "codex",
            Self::GeminiCli => "gemini",
            Self::OpenCode => "opencode",
            Self::Copilot => "copilot",
        }
    }

    #[must_use]
    pub const fn label(self) -> &'static str {
        match self {
            Self::ClaudeCode => "Claude Code",
            Self::Codex => "OpenAI Codex",
            Self::GeminiCli => "Gemini CLI",
            Self::OpenCode => "OpenCode",
            Self::Copilot => "GitHub Copilot",
        }
    }

    #[must_use]
    pub const fn binary_name(self) -> &'static str {
        match self {
            Self::ClaudeCode => "claude",
            Self::Codex => "codex",
            Self::GeminiCli => "gemini",
            Self::OpenCode => "opencode",
            Self::Copilot => "gh",
        }
    }

    /// Corresponding Mihomo proxy group in `nuka-proxy`.
    #[must_use]
    pub const fn proxy_group(self) -> &'static str {
        match self {
            Self::ClaudeCode => "AI-Claude",
            Self::Codex => "AI-Codex",
            Self::GeminiCli => "AI-Gemini",
            Self::OpenCode => "PROXY",
            Self::Copilot => "AI-Copilot",
        }
    }

    #[must_use]
    pub fn parse_id(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "claude" | "claude-code" => Some(Self::ClaudeCode),
            "codex" | "openai-codex" => Some(Self::Codex),
            "gemini" | "gemini-cli" => Some(Self::GeminiCli),
            "opencode" => Some(Self::OpenCode),
            "copilot" | "github-copilot" => Some(Self::Copilot),
            _ => None,
        }
    }
}

/// Detected authentication mode (extracted from `cc-switch` account/config conventions).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "mode", rename_all = "kebab-case")]
pub enum AuthState {
    AccountLoggedIn {
        email: Option<String>,
        plan: Option<String>,
        source: String,
    },
    ApiKey {
        base_url: Option<String>,
        masked_key: String,
        source: String,
    },
    NotAuthenticated,
}

/// Discovery report for a single AI harness on the local machine.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HarnessReport {
    pub kind: HarnessKind,
    pub id: String,
    pub label: String,
    pub installed: bool,
    pub binary_path: Option<PathBuf>,
    pub config_dir: PathBuf,
    pub auth: AuthState,
    pub active_model: Option<String>,
    pub active_base_url: Option<String>,
    pub proxy_group: String,
}

/// One-click scan of all known AI harnesses under `home_dir` + system `PATH`.
#[must_use]
pub fn scan_harnesses(home_dir: &Path) -> Vec<HarnessReport> {
    HarnessKind::ALL
        .into_iter()
        .map(|kind| match kind {
            HarnessKind::ClaudeCode => probe_claude(home_dir),
            HarnessKind::Codex => probe_codex(home_dir),
            HarnessKind::GeminiCli => probe_gemini(home_dir),
            HarnessKind::OpenCode => probe_opencode(home_dir),
            HarnessKind::Copilot => probe_copilot(home_dir),
        })
        .collect()
}

fn probe_claude(home: &Path) -> HarnessReport {
    let config_dir = home.join(".claude");
    let binary_path = find_in_path("claude");
    let settings_json = read_json(&config_dir.join("settings.json"));
    let claude_json = read_json(&home.join(".claude.json"));
    let creds_json = read_json(&config_dir.join(".credentials.json"));

    let env_obj = settings_json.as_ref().and_then(|v| v.get("env"));
    let api_token = env_obj
        .and_then(|e| {
            e.get("ANTHROPIC_AUTH_TOKEN")
                .or_else(|| e.get("ANTHROPIC_API_KEY"))
        })
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty());
    let base_url = env_obj
        .and_then(|e| e.get("ANTHROPIC_BASE_URL"))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .map(ToOwned::to_owned);
    let model = env_obj
        .and_then(|e| e.get("ANTHROPIC_MODEL"))
        .or_else(|| settings_json.as_ref().and_then(|v| v.get("model")))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);

    let oauth_account = claude_json.as_ref().and_then(|v| v.get("oauthAccount"));
    let oauth_creds = creds_json.as_ref().and_then(|v| v.get("claudeAiOauth"));

    let auth = if let Some(tok) = api_token {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(tok),
            source: "~/.claude/settings.json".into(),
        }
    } else if oauth_account.is_some() || oauth_creds.is_some() {
        let email = oauth_account
            .and_then(|a| a.get("emailAddress"))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned);
        let plan = oauth_creds
            .and_then(|c| c.get("subscriptionType").or_else(|| c.get("rateLimitTier")))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned);
        AuthState::AccountLoggedIn {
            email,
            plan,
            source: "~/.claude.json / .credentials.json".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let installed = binary_path.is_some() || config_dir.exists() || claude_json.is_some();
    HarnessReport {
        kind: HarnessKind::ClaudeCode,
        id: HarnessKind::ClaudeCode.id().into(),
        label: HarnessKind::ClaudeCode.label().into(),
        installed,
        binary_path,
        config_dir,
        auth,
        active_model: model,
        active_base_url: base_url,
        proxy_group: HarnessKind::ClaudeCode.proxy_group().into(),
    }
}

fn probe_codex(home: &Path) -> HarnessReport {
    let config_dir = home.join(".codex");
    let binary_path = find_in_path("codex");
    let auth_json = read_json(&config_dir.join("auth.json"));
    let config_toml = fs::read_to_string(config_dir.join("config.toml"))
        .ok()
        .and_then(|raw| toml::from_str::<toml::Value>(&raw).ok());

    let model = config_toml
        .as_ref()
        .and_then(|t| t.get("model"))
        .and_then(toml::Value::as_str)
        .map(ToOwned::to_owned);

    let base_url = config_toml.as_ref().and_then(|t| {
        let provider = t.get("model_provider").and_then(toml::Value::as_str)?;
        t.get("model_providers")?
            .get(provider)?
            .get("base_url")?
            .as_str()
            .map(ToOwned::to_owned)
    });

    let api_key = auth_json
        .as_ref()
        .and_then(|v| v.get("OPENAI_API_KEY"))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty());
    let oauth_tokens = auth_json
        .as_ref()
        .and_then(|v| v.get("tokens"))
        .and_then(|t| t.get("access_token").or_else(|| t.get("id_token")))
        .and_then(Value::as_str)
        .filter(|s| !s.trim().is_empty());

    let auth = if oauth_tokens.is_some() && base_url.is_none() {
        let plan = auth_json
            .as_ref()
            .and_then(|v| v.get("auth_mode"))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned)
            .or_else(|| Some("ChatGPT OAuth".into()));
        AuthState::AccountLoggedIn {
            email: None,
            plan,
            source: "~/.codex/auth.json".into(),
        }
    } else if let Some(key) = api_key {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(key),
            source: "~/.codex/auth.json".into(),
        }
    } else if oauth_tokens.is_some() {
        AuthState::AccountLoggedIn {
            email: None,
            plan: Some("ChatGPT OAuth".into()),
            source: "~/.codex/auth.json".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let installed = binary_path.is_some() || config_dir.exists();
    HarnessReport {
        kind: HarnessKind::Codex,
        id: HarnessKind::Codex.id().into(),
        label: HarnessKind::Codex.label().into(),
        installed,
        binary_path,
        config_dir,
        auth,
        active_model: model,
        active_base_url: base_url,
        proxy_group: HarnessKind::Codex.proxy_group().into(),
    }
}

fn probe_gemini(home: &Path) -> HarnessReport {
    let config_dir = home.join(".gemini");
    let binary_path = find_in_path("gemini");
    let env_map = fs::read_to_string(config_dir.join(".env"))
        .map(|s| parse_dotenv(&s))
        .unwrap_or_default();
    let oauth_creds = read_json(&config_dir.join("oauth_creds.json"));
    let google_accounts = read_json(&config_dir.join("google_accounts.json"));

    let base_url = env_map
        .get("GOOGLE_GEMINI_BASE_URL")
        .filter(|s| !s.is_empty())
        .cloned();
    let model = env_map
        .get("GEMINI_MODEL")
        .filter(|s| !s.is_empty())
        .cloned();

    let auth = if let Some(key) = env_map.get("GEMINI_API_KEY").filter(|s| !s.is_empty()) {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(key),
            source: "~/.gemini/.env".into(),
        }
    } else if oauth_creds
        .as_ref()
        .and_then(|v| v.get("access_token").or_else(|| v.get("refresh_token")))
        .is_some()
        || google_accounts
            .as_ref()
            .and_then(|v| v.get("active"))
            .is_some()
    {
        let email = google_accounts
            .as_ref()
            .and_then(|v| v.get("active"))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned);
        AuthState::AccountLoggedIn {
            email,
            plan: Some("Google OAuth".into()),
            source: "~/.gemini/oauth_creds.json".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let installed = binary_path.is_some() || config_dir.exists();
    HarnessReport {
        kind: HarnessKind::GeminiCli,
        id: HarnessKind::GeminiCli.id().into(),
        label: HarnessKind::GeminiCli.label().into(),
        installed,
        binary_path,
        config_dir,
        auth,
        active_model: model,
        active_base_url: base_url,
        proxy_group: HarnessKind::GeminiCli.proxy_group().into(),
    }
}

fn probe_opencode(home: &Path) -> HarnessReport {
    let config_dir = home.join(".config").join("opencode");
    let binary_path = find_in_path("opencode");
    let cfg_json = read_json(&config_dir.join("opencode.json"));
    let auth_json = read_json(&home.join(".local/share/opencode/auth.json"));

    let model = cfg_json
        .as_ref()
        .and_then(|v| v.get("model"))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);

    let auth = if let Some(obj) = auth_json.as_ref().and_then(Value::as_object)
        && !obj.is_empty()
    {
        let provider = obj.keys().next().cloned();
        AuthState::AccountLoggedIn {
            email: None,
            plan: provider,
            source: "~/.local/share/opencode/auth.json".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let installed = binary_path.is_some() || config_dir.exists() || auth_json.is_some();
    HarnessReport {
        kind: HarnessKind::OpenCode,
        id: HarnessKind::OpenCode.id().into(),
        label: HarnessKind::OpenCode.label().into(),
        installed,
        binary_path,
        config_dir,
        auth,
        active_model: model,
        active_base_url: None,
        proxy_group: HarnessKind::OpenCode.proxy_group().into(),
    }
}

fn probe_copilot(home: &Path) -> HarnessReport {
    let config_dir = home.join(".config").join("github-copilot");
    let hosts_json = read_json(&config_dir.join("hosts.json"));
    let apps_json = read_json(&config_dir.join("apps.json"));

    let auth = if let Some(obj) = hosts_json
        .as_ref()
        .or(apps_json.as_ref())
        .and_then(Value::as_object)
        && !obj.is_empty()
    {
        let user = obj
            .values()
            .next()
            .and_then(|v| v.get("user"))
            .and_then(Value::as_str)
            .map(ToOwned::to_owned);
        AuthState::AccountLoggedIn {
            email: user,
            plan: Some("GitHub Copilot".into()),
            source: "~/.config/github-copilot/".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let installed = config_dir.exists();
    HarnessReport {
        kind: HarnessKind::Copilot,
        id: HarnessKind::Copilot.id().into(),
        label: HarnessKind::Copilot.label().into(),
        installed,
        binary_path: None,
        config_dir,
        auth,
        active_model: None,
        active_base_url: None,
        proxy_group: HarnessKind::Copilot.proxy_group().into(),
    }
}

fn read_json(path: &Path) -> Option<Value> {
    let raw = fs::read_to_string(path).ok()?;
    serde_json::from_str(&raw).ok()
}

pub(crate) fn parse_dotenv(content: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    for line in content.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let line = line.strip_prefix("export ").unwrap_or(line);
        if let Some((k, v)) = line.split_once('=') {
            let key = k.trim();
            let val = v.trim().trim_matches('"').trim_matches('\'').to_owned();
            if !key.is_empty() {
                map.insert(key.to_owned(), val);
            }
        }
    }
    map
}

fn mask_secret(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.len() <= 8 {
        return "••••".into();
    }
    format!("{}••••{}", &trimmed[..4], &trimmed[trimmed.len() - 4..])
}

fn find_in_path(binary: &str) -> Option<PathBuf> {
    let path_var = env::var_os("PATH")?;
    for dir in env::split_paths(&path_var) {
        let candidate = dir.join(binary);
        if candidate.is_file() {
            return Some(candidate);
        }
        #[cfg(windows)]
        {
            for ext in ["exe", "cmd", "bat"] {
                let win_candidate = dir.join(format!("{binary}.{ext}"));
                if win_candidate.is_file() {
                    return Some(win_candidate);
                }
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn detects_claude_oauth_account_and_codex_api_key() {
        let dir = tempdir().expect("tempdir");
        fs::write(
            dir.path().join(".claude.json"),
            r#"{"oauthAccount":{"emailAddress":"uka@nukaos.dev"}}"#,
        )
        .expect("write claude json");
        fs::create_dir_all(dir.path().join(".claude")).expect("mkdir");
        fs::write(
            dir.path().join(".claude/.credentials.json"),
            r#"{"claudeAiOauth":{"subscriptionType":"max"}}"#,
        )
        .expect("write creds");

        fs::create_dir_all(dir.path().join(".codex")).expect("mkdir codex");
        fs::write(
            dir.path().join(".codex/auth.json"),
            r#"{"OPENAI_API_KEY":"sk-proj-1234567890abcd"}"#,
        )
        .expect("write codex auth");
        fs::write(
            dir.path().join(".codex/config.toml"),
            "model = \"gpt-5.3-codex\"\nmodel_provider = \"relay\"\n[model_providers.relay]\nbase_url = \"https://relay.example.com/v1\"\n",
        )
        .expect("write codex toml");

        let reports = scan_harnesses(dir.path());
        let claude = reports
            .iter()
            .find(|r| r.kind == HarnessKind::ClaudeCode)
            .expect("claude");
        assert!(matches!(
            &claude.auth,
            AuthState::AccountLoggedIn {
                email: Some(email),
                plan: Some(plan),
                ..
            } if email == "uka@nukaos.dev" && plan == "max"
        ));

        let codex = reports
            .iter()
            .find(|r| r.kind == HarnessKind::Codex)
            .expect("codex");
        assert_eq!(codex.active_model.as_deref(), Some("gpt-5.3-codex"));
        assert!(matches!(
            &codex.auth,
            AuthState::ApiKey {
                base_url: Some(url),
                ..
            } if url == "https://relay.example.com/v1"
        ));
    }
}
