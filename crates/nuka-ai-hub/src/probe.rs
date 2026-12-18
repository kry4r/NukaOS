use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Supported AI coding CLI & agent harnesses (built-in probes + dynamic custom registry).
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
    Cursor,
    Aider,
    QwenCode,
    KimiCli,
    Goose,
    Amp,
    Cline,
    Droid,
    Antigravity,
    Custom,
}

impl HarnessKind {
    pub const ALL: [Self; 14] = [
        Self::ClaudeCode,
        Self::Codex,
        Self::GeminiCli,
        Self::OpenCode,
        Self::Copilot,
        Self::Cursor,
        Self::Aider,
        Self::QwenCode,
        Self::KimiCli,
        Self::Goose,
        Self::Amp,
        Self::Cline,
        Self::Droid,
        Self::Antigravity,
    ];

    #[must_use]
    pub const fn id(self) -> &'static str {
        match self {
            Self::ClaudeCode => "claude",
            Self::Codex => "codex",
            Self::GeminiCli => "gemini",
            Self::OpenCode => "opencode",
            Self::Copilot => "copilot",
            Self::Cursor => "cursor",
            Self::Aider => "aider",
            Self::QwenCode => "qwen",
            Self::KimiCli => "kimi",
            Self::Goose => "goose",
            Self::Amp => "amp",
            Self::Cline => "cline",
            Self::Droid => "droid",
            Self::Antigravity => "antigravity",
            Self::Custom => "custom",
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
            Self::Cursor => "Cursor Agent",
            Self::Aider => "Aider",
            Self::QwenCode => "Qwen Code",
            Self::KimiCli => "Kimi CLI",
            Self::Goose => "Goose",
            Self::Amp => "Amp",
            Self::Cline => "Cline CLI",
            Self::Droid => "Factory Droid",
            Self::Antigravity => "Antigravity (agy)",
            Self::Custom => "Custom Harness",
        }
    }

    #[must_use]
    pub const fn binary_name(self) -> &'static str {
        match self {
            Self::ClaudeCode => "claude",
            Self::Codex => "codex",
            Self::GeminiCli => "gemini",
            Self::OpenCode => "opencode",
            Self::Copilot => "copilot",
            Self::Cursor => "cursor-agent",
            Self::Aider => "aider",
            Self::QwenCode => "qwen",
            Self::KimiCli => "kimi",
            Self::Goose => "goose",
            Self::Amp => "amp",
            Self::Cline => "cline",
            Self::Droid => "droid",
            Self::Antigravity => "agy",
            Self::Custom => "custom",
        }
    }

    /// Corresponding Mihomo proxy group in `nuka-proxy`.
    #[must_use]
    pub const fn proxy_group(self) -> &'static str {
        match self {
            Self::ClaudeCode => "AI-Claude",
            Self::Codex => "AI-Codex",
            Self::GeminiCli | Self::Antigravity => "AI-Gemini",
            Self::Copilot => "AI-Copilot",
            Self::QwenCode | Self::KimiCli => "AI-CN-Direct",
            Self::OpenCode
            | Self::Cursor
            | Self::Aider
            | Self::Goose
            | Self::Amp
            | Self::Cline
            | Self::Droid
            | Self::Custom => "PROXY",
        }
    }

    #[must_use]
    pub fn parse_id(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "claude" | "claude-code" => Some(Self::ClaudeCode),
            "codex" | "openai-codex" => Some(Self::Codex),
            "gemini" | "gemini-cli" => Some(Self::GeminiCli),
            "opencode" | "open-code" => Some(Self::OpenCode),
            "copilot" | "github-copilot" => Some(Self::Copilot),
            "cursor" | "cursor-agent" => Some(Self::Cursor),
            "aider" => Some(Self::Aider),
            "qwen" | "qwen-code" => Some(Self::QwenCode),
            "kimi" | "kimi-cli" => Some(Self::KimiCli),
            "goose" => Some(Self::Goose),
            "amp" => Some(Self::Amp),
            "cline" => Some(Self::Cline),
            "droid" | "factory-droid" => Some(Self::Droid),
            "antigravity" | "agy" => Some(Self::Antigravity),
            "custom" => Some(Self::Custom),
            _ => None,
        }
    }
}

/// Optional user-registered local harness entry loaded from `~/.config/nuka/ai-hub/harnesses.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CustomHarnessSpec {
    pub id: String,
    pub label: String,
    pub binary: String,
    #[serde(default)]
    pub config_dir: Option<String>,
    #[serde(default)]
    pub env_key: Option<String>,
    #[serde(default = "default_proxy_group")]
    pub proxy_group: String,
}

#[derive(Debug, Default, Deserialize)]
struct CustomHarnessesFile {
    #[serde(default)]
    harnesses: Vec<CustomHarnessSpec>,
}

fn default_proxy_group() -> String {
    "PROXY".into()
}

/// Detected authentication mode (extracted from `cc-switch` & Orca harness conventions).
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
    pub discovery_source: String,
    pub auth: AuthState,
    pub active_model: Option<String>,
    pub active_base_url: Option<String>,
    pub proxy_group: String,
}

/// Dynamic scan of all known & custom AI harnesses under `home_dir` + system/user `PATH`.
#[must_use]
pub fn scan_harnesses(home_dir: &Path) -> Vec<HarnessReport> {
    let mut reports: Vec<HarnessReport> = HarnessKind::ALL
        .into_iter()
        .map(|kind| match kind {
            HarnessKind::ClaudeCode => probe_claude(home_dir),
            HarnessKind::Codex => probe_codex(home_dir),
            HarnessKind::GeminiCli => probe_gemini(home_dir),
            HarnessKind::OpenCode => probe_opencode(home_dir),
            HarnessKind::Copilot => probe_copilot(home_dir),
            HarnessKind::Cursor => probe_generic(
                home_dir,
                HarnessKind::Cursor,
                &["cursor-agent", "cursor"],
                home_dir.join(".cursor"),
                &["CURSOR_API_KEY"],
                &["auth.json", "cli-config.json"],
            ),
            HarnessKind::Aider => probe_generic(
                home_dir,
                HarnessKind::Aider,
                &["aider"],
                home_dir.join(".aider.conf.yml"),
                &["OPENAI_API_KEY", "ANTHROPIC_API_KEY", "DEEPSEEK_API_KEY"],
                &[],
            ),
            HarnessKind::QwenCode => probe_generic(
                home_dir,
                HarnessKind::QwenCode,
                &["qwen", "qwen-code"],
                home_dir.join(".qwen"),
                &["DASHSCOPE_API_KEY", "QWEN_API_KEY"],
                &["settings.json", "oauth_creds.json"],
            ),
            HarnessKind::KimiCli => probe_generic(
                home_dir,
                HarnessKind::KimiCli,
                &["kimi"],
                home_dir.join(".kimi"),
                &["MOONSHOT_API_KEY", "KIMI_API_KEY"],
                &["config.toml", "config.json"],
            ),
            HarnessKind::Goose => probe_generic(
                home_dir,
                HarnessKind::Goose,
                &["goose"],
                home_dir.join(".config").join("goose"),
                &["GOOSE_API_KEY"],
                &["config.yaml", "profiles.yaml"],
            ),
            HarnessKind::Amp => probe_generic(
                home_dir,
                HarnessKind::Amp,
                &["amp"],
                home_dir.join(".config").join("amp"),
                &["AMP_API_KEY"],
                &["settings.json", "secrets.json"],
            ),
            HarnessKind::Cline => probe_generic(
                home_dir,
                HarnessKind::Cline,
                &["cline"],
                home_dir.join(".cline"),
                &["CLINE_API_KEY"],
                &["config.json"],
            ),
            HarnessKind::Droid => probe_generic(
                home_dir,
                HarnessKind::Droid,
                &["droid"],
                home_dir.join(".factory"),
                &["FACTORY_API_KEY"],
                &["settings.json", "auth.json"],
            ),
            HarnessKind::Antigravity => probe_antigravity(home_dir),
            HarnessKind::Custom => unreachable!(),
        })
        .collect();

    reports.extend(probe_custom_registry(home_dir));
    reports
}

/// Return only AI harnesses genuinely discovered on the local machine (`installed == true`).
#[must_use]
pub fn scan_installed_harnesses(home_dir: &Path) -> Vec<HarnessReport> {
    scan_harnesses(home_dir)
        .into_iter()
        .filter(|r| r.installed)
        .collect()
}

fn discovery_label(binary_path: Option<&PathBuf>, has_config: bool) -> String {
    match (binary_path.is_some(), has_config) {
        (true, true) => "binary + config".into(),
        (true, false) => "binary (PATH)".into(),
        (false, true) => "config dir".into(),
        (false, false) => "not-found".into(),
    }
}

fn probe_claude(home: &Path) -> HarnessReport {
    let config_dir = home.join(".claude");
    let binary_path = find_binary(home, &["claude"]);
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

    let has_config = config_dir.exists() || claude_json.is_some();
    let installed = binary_path.is_some() || has_config;
    HarnessReport {
        kind: HarnessKind::ClaudeCode,
        id: HarnessKind::ClaudeCode.id().into(),
        label: HarnessKind::ClaudeCode.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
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
    let binary_path = find_binary(home, &["codex"]);
    let auth_json = read_json(&config_dir.join("auth.json"));
    let config_toml = fs::read_to_string(config_dir.join("config.toml"))
        .ok()
        .and_then(|raw| toml::from_str::<toml::Value>(&raw).ok());

    let model = config_toml
        .as_ref()
        .and_then(|t| t.get("model"))
        .and_then(toml::Value::as_str)
        .map(ToOwned::to_owned);

    let active_provider_tbl = config_toml.as_ref().and_then(|t| {
        let provider = t.get("model_provider").and_then(toml::Value::as_str)?;
        t.get("model_providers")?.get(provider)
    });

    let base_url = active_provider_tbl
        .and_then(|p| p.get("base_url"))
        .and_then(toml::Value::as_str)
        .filter(|s| !s.trim().is_empty())
        .map(ToOwned::to_owned);

    let toml_bearer = active_provider_tbl
        .and_then(|p| {
            p.get("experimental_bearer_token")
                .or_else(|| p.get("bearer_token"))
                .or_else(|| p.get("api_key"))
        })
        .and_then(toml::Value::as_str)
        .filter(|s| !s.trim().is_empty());

    let provider_env_key = active_provider_tbl
        .and_then(|p| p.get("env_key"))
        .and_then(toml::Value::as_str)
        .and_then(|k| env::var(k).ok())
        .filter(|s| !s.trim().is_empty());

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
    } else if let Some(tok) = toml_bearer {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(tok),
            source: "~/.codex/config.toml".into(),
        }
    } else if let Some(ref key) = provider_env_key {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(key),
            source: "env (codex model_provider)".into(),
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

    let has_config = config_dir.exists();
    let installed = binary_path.is_some() || has_config;
    HarnessReport {
        kind: HarnessKind::Codex,
        id: HarnessKind::Codex.id().into(),
        label: HarnessKind::Codex.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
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
    let binary_path = find_binary(home, &["gemini"]);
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

    let env_api_key = env::var("GEMINI_API_KEY")
        .ok()
        .filter(|s| !s.trim().is_empty());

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
    } else if let Some(ref key) = env_api_key {
        AuthState::ApiKey {
            base_url: base_url.clone(),
            masked_key: mask_secret(key),
            source: "env GEMINI_API_KEY".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    let has_config = config_dir.exists();
    let installed = binary_path.is_some() || has_config;
    HarnessReport {
        kind: HarnessKind::GeminiCli,
        id: HarnessKind::GeminiCli.id().into(),
        label: HarnessKind::GeminiCli.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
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
    let binary_path = find_binary(home, &["opencode"]);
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

    let has_config = config_dir.exists() || auth_json.is_some();
    let installed = binary_path.is_some() || has_config;
    HarnessReport {
        kind: HarnessKind::OpenCode,
        id: HarnessKind::OpenCode.id().into(),
        label: HarnessKind::OpenCode.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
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
    let alt_dir = home.join(".copilot");
    let binary_path = find_binary(home, &["copilot", "github-copilot-cli"]);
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

    let has_config = config_dir.exists() || alt_dir.exists();
    let installed = binary_path.is_some() || has_config;
    HarnessReport {
        kind: HarnessKind::Copilot,
        id: HarnessKind::Copilot.id().into(),
        label: HarnessKind::Copilot.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
        binary_path,
        config_dir: if config_dir.exists() {
            config_dir
        } else if alt_dir.exists() {
            alt_dir
        } else {
            config_dir
        },
        auth,
        active_model: None,
        active_base_url: None,
        proxy_group: HarnessKind::Copilot.proxy_group().into(),
    }
}

fn probe_antigravity(home: &Path) -> HarnessReport {
    let config_dir = home.join(".gemini").join("antigravity");
    let alt_dir = home.join(".antigravity");
    let binary_path = find_binary(home, &["agy", "antigravity"]);
    let has_config = config_dir.exists() || alt_dir.exists();
    let installed = binary_path.is_some() || has_config;
    let auth = if installed && has_config {
        AuthState::AccountLoggedIn {
            email: None,
            plan: Some("Antigravity Session".into()),
            source: "~/.gemini/antigravity".into(),
        }
    } else {
        AuthState::NotAuthenticated
    };

    HarnessReport {
        kind: HarnessKind::Antigravity,
        id: HarnessKind::Antigravity.id().into(),
        label: HarnessKind::Antigravity.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
        binary_path,
        config_dir: if config_dir.exists() {
            config_dir
        } else {
            alt_dir
        },
        auth,
        active_model: None,
        active_base_url: None,
        proxy_group: HarnessKind::Antigravity.proxy_group().into(),
    }
}

fn probe_generic(
    home: &Path,
    kind: HarnessKind,
    binaries: &[&str],
    config_dir: PathBuf,
    env_keys: &[&str],
    auth_files: &[&str],
) -> HarnessReport {
    let binary_path = find_binary(home, binaries);
    let has_config = config_dir.exists();
    let installed = binary_path.is_some() || has_config;

    let mut auth = AuthState::NotAuthenticated;
    if installed {
        for key_name in env_keys {
            if let Ok(val) = env::var(key_name)
                && !val.trim().is_empty()
            {
                auth = AuthState::ApiKey {
                    base_url: None,
                    masked_key: mask_secret(&val),
                    source: format!("env {key_name}"),
                };
                break;
            }
        }
        if matches!(auth, AuthState::NotAuthenticated) && config_dir.is_dir() {
            for file in auth_files {
                let p = config_dir.join(file);
                if p.is_file() && fs::metadata(&p).is_ok_and(|m| m.len() > 2) {
                    auth = AuthState::AccountLoggedIn {
                        email: None,
                        plan: Some("Configured".into()),
                        source: p.display().to_string(),
                    };
                    break;
                }
            }
        }
    }

    HarnessReport {
        kind,
        id: kind.id().into(),
        label: kind.label().into(),
        installed,
        discovery_source: discovery_label(binary_path.as_ref(), has_config),
        binary_path,
        config_dir,
        auth,
        active_model: None,
        active_base_url: None,
        proxy_group: kind.proxy_group().into(),
    }
}

fn probe_custom_registry(home: &Path) -> Vec<HarnessReport> {
    let reg_path = home.join(".config/nuka/ai-hub/harnesses.toml");
    let Ok(raw) = fs::read_to_string(&reg_path) else {
        return Vec::new();
    };
    let Ok(file) = toml::from_str::<CustomHarnessesFile>(&raw) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for spec in file.harnesses {
        let binary_path = find_binary(home, &[&spec.binary]);
        let config_dir = spec.config_dir.as_deref().map_or_else(
            || home.join(format!(".{}", spec.id)),
            |p| expand_home(home, p),
        );
        let has_config = config_dir.exists();
        let installed = binary_path.is_some() || has_config;
        let auth = spec
            .env_key
            .as_deref()
            .and_then(|k| env::var(k).ok().map(|v| (k.to_owned(), v)))
            .filter(|(_, v)| !v.trim().is_empty())
            .map_or(AuthState::NotAuthenticated, |(k, v)| AuthState::ApiKey {
                base_url: None,
                masked_key: mask_secret(&v),
                source: format!("env {k}"),
            });
        out.push(HarnessReport {
            kind: HarnessKind::Custom,
            id: spec.id,
            label: spec.label,
            installed,
            discovery_source: discovery_label(binary_path.as_ref(), has_config),
            binary_path,
            config_dir,
            auth,
            active_model: None,
            active_base_url: None,
            proxy_group: spec.proxy_group,
        });
    }
    out
}

fn expand_home(home: &Path, raw: &str) -> PathBuf {
    if let Some(rest) = raw.strip_prefix("~/") {
        home.join(rest)
    } else {
        PathBuf::from(raw)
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

/// Search `PATH` plus standard user CLI bin directories (npm, cargo, bun, ~/.local/bin, agy).
fn find_binary(home: &Path, names: &[&str]) -> Option<PathBuf> {
    let mut search_dirs: Vec<PathBuf> = Vec::new();
    if let Some(path_var) = env::var_os("PATH") {
        search_dirs.extend(env::split_paths(&path_var));
    }
    search_dirs.push(home.join(".local").join("bin"));
    search_dirs.push(home.join(".cargo").join("bin"));
    search_dirs.push(home.join(".bun").join("bin"));
    search_dirs.push(home.join(".npm-global").join("bin"));
    #[cfg(windows)]
    {
        search_dirs.push(home.join("AppData/Roaming/npm"));
        search_dirs.push(home.join("AppData/Local/agy/bin"));
    }

    for name in names {
        for dir in &search_dirs {
            if let Some(found) = check_binary_in_dir(dir, name) {
                return Some(found);
            }
        }
    }
    None
}

fn check_binary_in_dir(dir: &Path, binary: &str) -> Option<PathBuf> {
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
    None
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn detects_claude_oauth_codex_bearer_and_custom_registry_harnesses() {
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
            dir.path().join(".codex/config.toml"),
            "model = \"gpt-6.2-astra\"\nmodel_provider = \"custom\"\n[model_providers.custom]\nbase_url = \"https://relay.example.com/v1\"\nexperimental_bearer_token = \"sk-relay-abcdef123456\"\n",
        )
        .expect("write codex toml");

        fs::create_dir_all(dir.path().join(".config/nuka/ai-hub")).expect("mkdir custom");
        fs::create_dir_all(dir.path().join(".my-agent")).expect("mkdir agent cfg");
        fs::write(
            dir.path().join(".config/nuka/ai-hub/harnesses.toml"),
            "[[harnesses]]\nid = \"my-agent\"\nlabel = \"My Local Agent\"\nbinary = \"my-agent-cli\"\nconfig_dir = \"~/.my-agent\"\nproxy_group = \"PROXY\"\n",
        )
        .expect("write custom harnesses");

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
        assert_eq!(codex.active_model.as_deref(), Some("gpt-6.2-astra"));
        assert!(matches!(
            &codex.auth,
            AuthState::ApiKey {
                base_url: Some(url),
                source,
                ..
            } if url == "https://relay.example.com/v1" && source == "~/.codex/config.toml"
        ));

        let custom = reports
            .iter()
            .find(|r| r.id == "my-agent")
            .expect("custom harness discovered");
        assert!(custom.installed);
        assert_eq!(custom.label, "My Local Agent");
    }
}
