use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::Path;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use tempfile::NamedTempFile;

use crate::probe::HarnessKind;

/// Reusable named configuration profile for a specific AI harness.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HarnessProfile {
    pub id: String,
    pub label: String,
    pub harness: HarnessKind,
    /// If true, clears API key overrides so the harness uses its official OAuth account login.
    #[serde(default)]
    pub use_account_login: bool,
    #[serde(default)]
    pub base_url: Option<String>,
    #[serde(default)]
    pub api_key: Option<String>,
    #[serde(default)]
    pub model: Option<String>,
    /// Optional preferred `nuka-proxy` outbound node for this profile.
    #[serde(default)]
    pub proxy_node: Option<String>,
    #[serde(default)]
    pub extra_env: BTreeMap<String, String>,
}

/// Persistent user store (`~/.config/nuka/ai-profiles.toml`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProfileStore {
    #[serde(default)]
    pub active_profiles: BTreeMap<String, String>,
    #[serde(default)]
    pub profiles: Vec<HarnessProfile>,
}

impl ProfileStore {
    pub fn load(path: &Path) -> NukaResult<Self> {
        if !path.exists() {
            return Ok(Self::default());
        }
        let raw = fs::read_to_string(path)?;
        let store: Self = toml::from_str(&raw)?;
        Ok(store)
    }

    pub fn save(&self, path: &Path) -> NukaResult<()> {
        let body = toml::to_string_pretty(self)
            .map_err(|e| NukaError::Codec(format!("serialize ai-profiles.toml: {e}")))?;
        atomic_write(path, body.as_bytes())
    }

    pub fn upsert(&mut self, profile: HarnessProfile) {
        self.profiles
            .retain(|p| !(p.harness == profile.harness && p.id == profile.id));
        self.profiles.push(profile);
    }

    #[must_use]
    pub fn find(&self, harness: HarnessKind, id: &str) -> Option<&HarnessProfile> {
        self.profiles
            .iter()
            .find(|p| p.harness == harness && p.id == id)
    }
}

/// Atomically apply a `HarnessProfile` to the harness's native live config file under `home_dir`.
pub fn switch_profile(home_dir: &Path, profile: &HarnessProfile) -> NukaResult<String> {
    match profile.harness {
        HarnessKind::ClaudeCode => apply_claude_profile(home_dir, profile),
        HarnessKind::Codex => apply_codex_profile(home_dir, profile),
        HarnessKind::GeminiCli => apply_gemini_profile(home_dir, profile),
        HarnessKind::OpenCode => apply_opencode_profile(home_dir, profile),
        HarnessKind::Copilot => Err(NukaError::ValidationFailed(
            "GitHub Copilot uses native GitHub OAuth login and has no custom API endpoint".into(),
        )),
        other => apply_generic_env_profile(home_dir, other, profile),
    }
}

fn apply_generic_env_profile(
    home: &Path,
    kind: HarnessKind,
    profile: &HarnessProfile,
) -> NukaResult<String> {
    let env_path = home
        .join(".config/nuka/ai-hub/profiles")
        .join(format!("{}.env", kind.id()));
    let mut lines = Vec::new();
    if let Some(url) = &profile.base_url {
        lines.push(format!("NUKA_HARNESS_BASE_URL={url}"));
    }
    if let Some(key) = &profile.api_key {
        lines.push(format!("NUKA_HARNESS_API_KEY={key}"));
    }
    if let Some(model) = &profile.model {
        lines.push(format!("NUKA_HARNESS_MODEL={model}"));
    }
    for (k, v) in &profile.extra_env {
        lines.push(format!("{k}={v}"));
    }
    let body = format!("{}\n", lines.join("\n"));
    atomic_write(&env_path, body.as_bytes())?;
    Ok(env_path.display().to_string())
}

fn apply_claude_profile(home: &Path, profile: &HarnessProfile) -> NukaResult<String> {
    let settings_path = home.join(".claude").join("settings.json");
    let mut root = fs::read_to_string(&settings_path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or_else(|| json!({}));

    let env_map = root
        .as_object_mut()
        .ok_or_else(|| NukaError::ValidationFailed("settings.json root must be an object".into()))?
        .entry("env")
        .or_insert_with(|| Value::Object(Map::new()))
        .as_object_mut()
        .ok_or_else(|| NukaError::ValidationFailed("settings.json env must be an object".into()))?;

    if profile.use_account_login {
        env_map.remove("ANTHROPIC_AUTH_TOKEN");
        env_map.remove("ANTHROPIC_API_KEY");
        env_map.remove("ANTHROPIC_BASE_URL");
    } else {
        if let Some(url) = &profile.base_url {
            env_map.insert("ANTHROPIC_BASE_URL".into(), Value::String(url.clone()));
        } else {
            // Clear any prior relay base URL so official API keys are never sent to a third-party endpoint.
            env_map.remove("ANTHROPIC_BASE_URL");
        }
        if let Some(key) = &profile.api_key {
            env_map.remove("ANTHROPIC_API_KEY");
            env_map.insert("ANTHROPIC_AUTH_TOKEN".into(), Value::String(key.clone()));
        }
    }
    if let Some(model) = &profile.model {
        env_map.insert("ANTHROPIC_MODEL".into(), Value::String(model.clone()));
    } else {
        env_map.remove("ANTHROPIC_MODEL");
    }
    for (k, v) in &profile.extra_env {
        env_map.insert(k.clone(), Value::String(v.clone()));
    }

    let rendered = serde_json::to_string_pretty(&root)?;
    atomic_write(&settings_path, rendered.as_bytes())?;
    Ok(settings_path.display().to_string())
}

fn apply_codex_profile(home: &Path, profile: &HarnessProfile) -> NukaResult<String> {
    let codex_dir = home.join(".codex");
    let auth_path = codex_dir.join("auth.json");
    let cfg_path = codex_dir.join("config.toml");

    let mut auth = fs::read_to_string(&auth_path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or_else(|| json!({}));

    if let Some(obj) = auth.as_object_mut() {
        if profile.use_account_login {
            obj.remove("OPENAI_API_KEY");
        } else if let Some(key) = &profile.api_key {
            obj.insert("OPENAI_API_KEY".into(), Value::String(key.clone()));
        }
    }
    atomic_write(&auth_path, serde_json::to_string_pretty(&auth)?.as_bytes())?;

    // Preserve existing user settings (MCP servers, sandbox rules, other providers) in `~/.codex/config.toml`
    // and serialize via `toml` so labels/URLs cannot inject arbitrary TOML keys.
    let mut cfg_table = fs::read_to_string(&cfg_path)
        .ok()
        .and_then(|raw| toml::from_str::<toml::Table>(&raw).ok())
        .unwrap_or_default();

    if let Some(model) = &profile.model {
        cfg_table.insert("model".into(), toml::Value::String(model.clone()));
    }
    if !profile.use_account_login
        && let Some(url) = &profile.base_url
    {
        cfg_table.insert(
            "model_provider".into(),
            toml::Value::String("nuka_custom".into()),
        );
        let providers = cfg_table
            .entry("model_providers".to_owned())
            .or_insert_with(|| toml::Value::Table(toml::Table::new()));
        if let Some(prov_tbl) = providers.as_table_mut() {
            let mut custom = toml::Table::new();
            custom.insert("name".into(), toml::Value::String(profile.label.clone()));
            custom.insert("base_url".into(), toml::Value::String(url.clone()));
            custom.insert("wire_api".into(), toml::Value::String("responses".into()));
            prov_tbl.insert("nuka_custom".into(), toml::Value::Table(custom));
        }
    } else {
        if cfg_table
            .get("model_provider")
            .and_then(toml::Value::as_str)
            == Some("nuka_custom")
        {
            cfg_table.remove("model_provider");
        }
        if let Some(prov_tbl) = cfg_table
            .get_mut("model_providers")
            .and_then(toml::Value::as_table_mut)
        {
            prov_tbl.remove("nuka_custom");
        }
    }
    let rendered_toml = toml::to_string_pretty(&cfg_table)
        .map_err(|e| NukaError::Codec(format!("encode codex config.toml: {e}")))?;
    atomic_write(&cfg_path, rendered_toml.as_bytes())?;
    Ok(cfg_path.display().to_string())
}

fn apply_gemini_profile(home: &Path, profile: &HarnessProfile) -> NukaResult<String> {
    let env_path = home.join(".gemini").join(".env");
    let mut entries: BTreeMap<String, String> = fs::read_to_string(&env_path)
        .ok()
        .map(|raw| crate::probe::parse_dotenv(&raw).into_iter().collect())
        .unwrap_or_default();

    entries.remove("GEMINI_API_KEY");
    entries.remove("GOOGLE_GEMINI_BASE_URL");
    entries.remove("GEMINI_MODEL");

    if !profile.use_account_login {
        if let Some(key) = &profile.api_key {
            entries.insert("GEMINI_API_KEY".into(), key.clone());
        }
        if let Some(url) = &profile.base_url {
            entries.insert("GOOGLE_GEMINI_BASE_URL".into(), url.clone());
        }
    }
    if let Some(model) = &profile.model {
        entries.insert("GEMINI_MODEL".into(), model.clone());
    }
    for (k, v) in &profile.extra_env {
        entries.insert(k.clone(), v.clone());
    }
    let lines: Vec<String> = entries
        .into_iter()
        .map(|(k, v)| format!("{k}={v}"))
        .collect();
    let body = if lines.is_empty() {
        String::new()
    } else {
        lines.join("\n") + "\n"
    };
    atomic_write(&env_path, body.as_bytes())?;
    Ok(env_path.display().to_string())
}

fn apply_opencode_profile(home: &Path, profile: &HarnessProfile) -> NukaResult<String> {
    let cfg_path = home.join(".config").join("opencode").join("opencode.json");
    let mut root = fs::read_to_string(&cfg_path)
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or_else(|| json!({}));
    if let Some(obj) = root.as_object_mut()
        && let Some(model) = &profile.model
    {
        obj.insert("model".into(), Value::String(model.clone()));
    }
    atomic_write(&cfg_path, serde_json::to_string_pretty(&root)?.as_bytes())?;
    Ok(cfg_path.display().to_string())
}

fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;
    use crate::probe::{AuthState, scan_harnesses};

    #[test]
    fn switches_claude_between_relay_and_official_account_preserving_oauth() {
        let dir = tempdir().expect("tempdir");
        fs::write(
            dir.path().join(".claude.json"),
            r#"{"oauthAccount":{"emailAddress":"uka@nukaos.dev"}}"#,
        )
        .expect("write oauth");

        let relay = HarnessProfile {
            id: "deepseek-relay".into(),
            label: "DeepSeek Relay".into(),
            harness: HarnessKind::ClaudeCode,
            use_account_login: false,
            base_url: Some("https://api.deepseek.com/anthropic".into()),
            api_key: Some("sk-deepseek-test-key-9999".into()),
            model: Some("deepseek-chat".into()),
            proxy_node: Some("DIRECT".into()),
            extra_env: BTreeMap::new(),
        };
        switch_profile(dir.path(), &relay).expect("apply relay");
        let after_relay = scan_harnesses(dir.path());
        let claude = after_relay
            .iter()
            .find(|r| r.kind == HarnessKind::ClaudeCode)
            .expect("claude");
        assert!(matches!(claude.auth, AuthState::ApiKey { .. }));

        let account = HarnessProfile {
            id: "official-account".into(),
            label: "Official Claude Account".into(),
            harness: HarnessKind::ClaudeCode,
            use_account_login: true,
            base_url: None,
            api_key: None,
            model: Some("claude-sonnet-4-5".into()),
            proxy_node: Some("US-Clean-01".into()),
            extra_env: BTreeMap::new(),
        };
        switch_profile(dir.path(), &account).expect("apply official");
        let after_account = scan_harnesses(dir.path());
        let claude = after_account
            .iter()
            .find(|r| r.kind == HarnessKind::ClaudeCode)
            .expect("claude");
        assert!(matches!(claude.auth, AuthState::AccountLoggedIn { .. }));
    }
}
