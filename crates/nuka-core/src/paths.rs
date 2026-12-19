use std::path::{Path, PathBuf};

/// Canonical path resolver for NukaOS system defaults, `/etc/nuka`, user XDG configs, and runtime sockets.
#[derive(Debug, Clone)]
pub struct NukaPaths {
    pub defaults_dir: PathBuf,
    pub system_config_dir: PathBuf,
    pub user_config_dir: PathBuf,
    pub user_cache_dir: PathBuf,
    pub user_state_dir: PathBuf,
    pub user_runtime_dir: PathBuf,
}

impl NukaPaths {
    pub const SYSTEM_DEFAULTS_DIR: &'static str = "/usr/share/nuka/defaults";
    pub const SYSTEM_CONFIG_DIR: &'static str = "/etc/nuka";
    pub const AGENTS_DOC_PATH: &'static str = "/etc/nuka/AGENTS.md";
    pub const GUARD_LOCK_PATH: &'static str = "/run/nuka-guard/tx.lock";
    pub const AUDIT_LOG_PATH: &'static str = "/var/log/nuka/ai-audit.jsonl";
    pub const FSWATCH_SOCK: &'static str = "/run/nuka-fswatch/events.sock";
    pub const MIHOMO_SOCK: &'static str = "/run/nuka-proxy/mihomo.sock";
    pub const PROXY_RUNTIME_YAML: &'static str = "/etc/nuka/proxy/runtime.yaml";

    /// Construct standard XDG + system paths for the current environment.
    #[must_use]
    pub fn standard() -> Self {
        let user_config_dir = dirs::config_dir()
            .unwrap_or_else(|| PathBuf::from(".config"))
            .join("nuka");
        let user_cache_dir = dirs::cache_dir()
            .unwrap_or_else(|| PathBuf::from(".cache"))
            .join("nuka");
        let user_state_dir = dirs::state_dir()
            .or_else(dirs::data_local_dir)
            .unwrap_or_else(|| PathBuf::from(".local/state"))
            .join("nuka");
        let user_runtime_dir = dirs::runtime_dir()
            .unwrap_or_else(std::env::temp_dir)
            .join("nuka");

        Self {
            defaults_dir: PathBuf::from(Self::SYSTEM_DEFAULTS_DIR),
            system_config_dir: PathBuf::from(Self::SYSTEM_CONFIG_DIR),
            user_config_dir,
            user_cache_dir,
            user_state_dir,
            user_runtime_dir,
        }
    }

    /// Resolve a relative config path with precedence:
    /// 1. `~/.config/nuka/<rel>`
    /// 2. `/etc/nuka/<rel>`
    /// 3. `/usr/share/nuka/defaults/<rel>`
    #[must_use]
    pub fn resolve_config(&self, rel: impl AsRef<Path>) -> PathBuf {
        let rel = rel.as_ref();
        let user = self.user_config_dir.join(rel);
        if user.exists() {
            return user;
        }
        let sys = self.system_config_dir.join(rel);
        if sys.exists() {
            return sys;
        }
        self.defaults_dir.join(rel)
    }

    /// Returns all existing layers for a relative config file in lowest-to-highest override order:
    /// defaults -> system -> user.
    #[must_use]
    pub fn config_layers(&self, rel: impl AsRef<Path>) -> Vec<PathBuf> {
        let rel = rel.as_ref();
        [
            self.defaults_dir.join(rel),
            self.system_config_dir.join(rel),
            self.user_config_dir.join(rel),
        ]
        .into_iter()
        .filter(|p| p.exists())
        .collect()
    }

    #[must_use]
    pub fn home_dir() -> PathBuf {
        dirs::home_dir().unwrap_or_else(|| PathBuf::from("."))
    }

    #[must_use]
    pub fn indexd_socket(&self) -> PathBuf {
        self.user_runtime_dir.join("indexd.sock")
    }

    #[must_use]
    pub fn gpui_theme_json(&self) -> PathBuf {
        self.user_config_dir.join("gpui-theme.json")
    }

    #[must_use]
    pub fn theme_overrides_toml(&self) -> PathBuf {
        self.user_config_dir.join("theme-overrides.toml")
    }

    #[must_use]
    pub fn shell_config_json(&self) -> PathBuf {
        self.user_config_dir
            .parent()
            .unwrap_or_else(|| Path::new(".config"))
            .join("quickshell")
            .join("nuka")
            .join("shell-config.json")
    }

    #[must_use]
    pub fn oobe_pending_marker(&self) -> PathBuf {
        self.user_state_dir.join("oobe.pending")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use tempfile::tempdir;

    #[test]
    fn resolve_config_respects_user_then_system_then_defaults() {
        let root = tempdir().expect("tempdir");
        let paths = NukaPaths {
            defaults_dir: root.path().join("defaults"),
            system_config_dir: root.path().join("etc"),
            user_config_dir: root.path().join("user"),
            user_cache_dir: root.path().join("cache"),
            user_state_dir: root.path().join("state"),
            user_runtime_dir: root.path().join("run"),
        };

        fs::create_dir_all(&paths.defaults_dir).unwrap();
        fs::create_dir_all(&paths.system_config_dir).unwrap();
        fs::create_dir_all(&paths.user_config_dir).unwrap();

        let default_file = paths.defaults_dir.join("tokens.toml");
        fs::write(&default_file, "active_mode = \"dark\"").unwrap();
        assert_eq!(paths.resolve_config("tokens.toml"), default_file);

        let sys_file = paths.system_config_dir.join("tokens.toml");
        fs::write(&sys_file, "active_mode = \"dark\"").unwrap();
        assert_eq!(paths.resolve_config("tokens.toml"), sys_file);

        let user_file = paths.user_config_dir.join("tokens.toml");
        fs::write(&user_file, "active_mode = \"light\"").unwrap();
        assert_eq!(paths.resolve_config("tokens.toml"), user_file);

        assert_eq!(
            paths.config_layers("tokens.toml"),
            vec![default_file, sys_file, user_file]
        );
    }
}
