use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tracing::{info, warn};

use crate::bundle::{
    ImportOutcome, MANAGED_CONFIG_PATHS, atomic_write_bytes, collect_portable_bundle,
    import_bundle, join_rel_path, utc_rfc3339_now, write_bundle_atomic,
};
use crate::guard::SecretLeakGuard;

/// Default relative directory under `$HOME` for the local `nuka-sync` Git mirror.
pub const SYNC_REPO_REL_DIR: &str = ".local/share/nuka/sync-repo";

/// Bundle manifest filename stored at the root of the sync Git repository.
pub const REPO_MANIFEST_FILENAME: &str = "manifest.json";

/// Subdirectory inside the sync Git repository storing mirrored human-readable config files.
pub const REPO_FILES_SUBDIR: &str = "files";

/// Configuration for Git-backed `nuka-sync` operations.
#[derive(Debug, Clone)]
pub struct GitSyncConfig {
    pub home_dir: PathBuf,
    pub repo_dir: PathBuf,
    /// When `true` on Linux, invokes `nuka-theme apply` and `hyprctl reload` after a live pull.
    pub apply_hooks: bool,
}

impl GitSyncConfig {
    #[must_use]
    pub fn for_home(home_dir: PathBuf) -> Self {
        let repo_dir = default_sync_repo_dir(&home_dir);
        Self {
            home_dir,
            repo_dir,
            apply_hooks: true,
        }
    }
}

/// Resolve `~/.local/share/nuka/sync-repo` relative to `home`.
#[must_use]
pub fn default_sync_repo_dir(home: &Path) -> PathBuf {
    join_rel_path(home, SYNC_REPO_REL_DIR)
}

/// Result of `nuka-sync init <remote>`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct InitOutcome {
    pub repo_dir: PathBuf,
    pub remote_url: String,
    pub newly_initialized: bool,
}

/// Result of `nuka-sync push`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PushOutcome {
    pub repo_dir: PathBuf,
    pub exported_files: usize,
    pub committed: bool,
    pub pushed: bool,
    pub commit_message: Option<String>,
}

/// Result of `nuka-sync pull`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PullOutcome {
    pub repo_dir: PathBuf,
    pub pulled: bool,
    pub import: ImportOutcome,
    pub hooks_triggered: Vec<String>,
}

/// Initialize (or re-point) `~/.local/share/nuka/sync-repo` with `origin` set to `remote_url`.
pub fn init_sync_repo(repo_dir: &Path, remote_url: &str) -> NukaResult<InitOutcome> {
    let trimmed = remote_url.trim();
    if trimmed.is_empty() || trimmed.contains(char::is_whitespace) || trimmed.starts_with('-') {
        return Err(NukaError::ValidationFailed(
            "remote URL must be non-empty, contain no whitespace, and not start with '-'".into(),
        ));
    }
    SecretLeakGuard::check_files(&[("remote_url", trimmed)])?;

    fs::create_dir_all(repo_dir)?;
    let newly_initialized = !repo_dir.join(".git").exists();
    if newly_initialized {
        run_git(repo_dir, &["init"])?;
        let _ = run_git(repo_dir, &["symbolic-ref", "HEAD", "refs/heads/main"]);
    }

    if run_git(repo_dir, &["remote", "get-url", "origin"]).is_ok() {
        run_git(repo_dir, &["remote", "set-url", "--", "origin", trimmed])?;
    } else {
        run_git(repo_dir, &["remote", "add", "--", "origin", trimmed])?;
    }

    Ok(InitOutcome {
        repo_dir: repo_dir.to_path_buf(),
        remote_url: trimmed.to_owned(),
        newly_initialized,
    })
}

/// Export tracked configs from `cfg.home_dir` into `cfg.repo_dir`, enforce [`SecretLeakGuard`],
/// commit any changes, and push to `origin`.
pub fn push_sync_repo(cfg: &GitSyncConfig, message: Option<&str>) -> NukaResult<PushOutcome> {
    ensure_repo_initialized(&cfg.repo_dir)?;

    // Strictly scan & collect tracked files BEFORE modifying the sync repository
    let bundle = collect_portable_bundle(&cfg.home_dir, false)?;
    let exported_files = bundle.entries.len();

    let manifest_path = cfg.repo_dir.join(REPO_MANIFEST_FILENAME);
    // Avoid rewriting `manifest.json` (whose `exported_at` timestamp changes every second)
    // when the tracked config entries are identical, preventing spurious empty sync commits.
    let entries_unchanged = fs::read_to_string(&manifest_path)
        .ok()
        .and_then(|raw| serde_json::from_str::<crate::bundle::PortableBundle>(&raw).ok())
        .is_some_and(|prev| prev.entries == bundle.entries);
    if !entries_unchanged {
        write_bundle_atomic(&bundle, &manifest_path)?;
    }

    let gitignore = cfg.repo_dir.join(".gitignore");
    if !gitignore.is_file() {
        atomic_write_bytes(
            &gitignore,
            b"# Never commit secrets or local backup snapshots\n*.key\n*.pem\n*vault-fallback*\n.DS_Store\n",
        )?;
    }

    let files_root = cfg.repo_dir.join(REPO_FILES_SUBDIR);
    fs::create_dir_all(&files_root)?;
    let present_paths: Vec<&str> = bundle.entries.iter().map(|e| e.rel_path.as_str()).collect();

    // Remove mirrored files that no longer exist in $HOME
    for &rel in MANAGED_CONFIG_PATHS {
        if !present_paths.contains(&rel) {
            let stale = join_rel_path(&files_root, rel);
            if stale.is_file() {
                let _ = fs::remove_file(stale);
            }
        }
    }
    for entry in &bundle.entries {
        let mirror_dest = join_rel_path(&files_root, &entry.rel_path);
        atomic_write_bytes(&mirror_dest, entry.content.as_bytes())?;
    }

    run_git(&cfg.repo_dir, &["add", "-A"])?;
    let porcelain = run_git(&cfg.repo_dir, &["status", "--porcelain"])?;

    let (committed, commit_message) = if porcelain.trim().is_empty() {
        (false, None)
    } else {
        let msg = message
            .map(str::trim)
            .filter(|m| !m.is_empty())
            .map_or_else(
                || {
                    format!(
                        "nuka-sync: {} ({} files at {})",
                        bundle.hostname,
                        exported_files,
                        utc_rfc3339_now()
                    )
                },
                str::to_owned,
            );
        commit_with_fallback_identity(&cfg.repo_dir, &msg)?;
        (true, Some(msg))
    };

    let has_head = run_git(&cfg.repo_dir, &["rev-parse", "--verify", "HEAD"]).is_ok();
    let pushed = if has_head {
        run_git(&cfg.repo_dir, &["push", "-u", "origin", "HEAD"])?;
        true
    } else {
        false
    };

    info!(
        exported_files,
        committed,
        pushed,
        repo = %cfg.repo_dir.display(),
        "nuka-sync push completed"
    );

    Ok(PushOutcome {
        repo_dir: cfg.repo_dir.clone(),
        exported_files,
        committed,
        pushed,
        commit_message,
    })
}

/// Pull latest changes in `cfg.repo_dir`, run backup-guarded [`import_bundle`], and optionally
/// invoke `nuka-theme apply` and `hyprctl reload` on Linux when files changed.
pub fn pull_sync_repo(cfg: &GitSyncConfig, dry_run: bool) -> NukaResult<PullOutcome> {
    ensure_repo_initialized(&cfg.repo_dir)?;

    let pulled = pull_origin_ff_only(&cfg.repo_dir)?;
    let manifest_path = cfg.repo_dir.join(REPO_MANIFEST_FILENAME);
    if !manifest_path.is_file() {
        return Err(NukaError::NotFound(format!(
            "sync repository '{}' does not contain '{REPO_MANIFEST_FILENAME}' yet",
            cfg.repo_dir.display()
        )));
    }

    let import = import_bundle(&cfg.home_dir, &manifest_path, dry_run)?;
    let mut hooks_triggered = Vec::new();
    if !dry_run && cfg.apply_hooks && !import.written_files.is_empty() {
        hooks_triggered = run_post_pull_reload_hooks(&cfg.home_dir);
    }

    Ok(PullOutcome {
        repo_dir: cfg.repo_dir.clone(),
        pulled,
        import,
        hooks_triggered,
    })
}

fn ensure_repo_initialized(repo_dir: &Path) -> NukaResult<()> {
    if !repo_dir.join(".git").exists() {
        return Err(NukaError::NotFound(format!(
            "sync repository '{}' is not initialized; run `nuka-sync init <remote>` first",
            repo_dir.display()
        )));
    }
    Ok(())
}

fn pull_origin_ff_only(repo_dir: &Path) -> NukaResult<bool> {
    let has_remote = run_git(repo_dir, &["remote", "get-url", "origin"]).is_ok();
    if !has_remote {
        return Ok(false);
    }
    let has_head = run_git(repo_dir, &["rev-parse", "--verify", "HEAD"]).is_ok();
    if has_head {
        if run_git(repo_dir, &["pull", "--ff-only"]).is_err() {
            // Fall back to explicit `origin <branch>` when HEAD has no upstream tracking ref yet
            run_git(repo_dir, &["fetch", "origin"])?;
            let branch = run_git(repo_dir, &["rev-parse", "--abbrev-ref", "HEAD"])
                .unwrap_or_else(|_| "main".into());
            let target = if run_git(
                repo_dir,
                &["rev-parse", "--verify", &format!("origin/{branch}")],
            )
            .is_ok()
            {
                branch
            } else if run_git(repo_dir, &["rev-parse", "--verify", "origin/main"]).is_ok() {
                "main".into()
            } else if run_git(repo_dir, &["rev-parse", "--verify", "origin/master"]).is_ok() {
                "master".into()
            } else {
                return Ok(false);
            };
            run_git(repo_dir, &["pull", "--ff-only", "origin", &target])?;
        }
    } else {
        // Freshly initialized local clone with no commits yet: fetch origin and track default branch
        run_git(repo_dir, &["fetch", "origin"])?;
        if run_git(repo_dir, &["rev-parse", "--verify", "origin/main"]).is_ok() {
            run_git(
                repo_dir,
                &["checkout", "-B", "main", "--track", "origin/main"],
            )?;
        } else if run_git(repo_dir, &["rev-parse", "--verify", "origin/master"]).is_ok() {
            run_git(
                repo_dir,
                &["checkout", "-B", "master", "--track", "origin/master"],
            )?;
        } else {
            return Ok(false);
        }
    }
    Ok(true)
}

fn commit_with_fallback_identity(repo_dir: &Path, message: &str) -> NukaResult<()> {
    let has_name = run_git(repo_dir, &["config", "user.name"]).is_ok_and(|s| !s.trim().is_empty());
    let has_email =
        run_git(repo_dir, &["config", "user.email"]).is_ok_and(|s| !s.trim().is_empty());

    if has_name && has_email {
        run_git(repo_dir, &["commit", "-m", message])?;
    } else {
        run_git(
            repo_dir,
            &[
                "-c",
                "user.name=nuka-sync",
                "-c",
                "user.email=nuka-sync@nukaos.local",
                "commit",
                "-m",
                message,
            ],
        )?;
    }
    Ok(())
}

fn run_git(repo_dir: &Path, args: &[&str]) -> NukaResult<String> {
    let output = Command::new("git")
        .current_dir(repo_dir)
        .args(args)
        .output()
        .map_err(|err| NukaError::Io(format!("spawn git {args:?}: {err}")))?;

    let stdout = String::from_utf8_lossy(&output.stdout).trim().to_owned();
    let stderr = String::from_utf8_lossy(&output.stderr).trim().to_owned();
    if !output.status.success() {
        return Err(NukaError::Io(format!(
            "git {} failed: {stderr} {stdout}",
            args.join(" ")
        )));
    }
    Ok(stdout)
}

fn run_post_pull_reload_hooks(home_dir: &Path) -> Vec<String> {
    #[cfg(target_os = "linux")]
    {
        use std::process::Stdio;

        let home_str = home_dir.to_string_lossy().into_owned();
        let overrides_path = home_dir.join(".config/nuka/theme-overrides.toml");
        let overrides_str = overrides_path.to_string_lossy().into_owned();
        let mut theme_args = vec!["apply", "--output-root", &home_str];
        if overrides_path.is_file() {
            theme_args.push("--overrides");
            theme_args.push(&overrides_str);
        }
        let mut triggered = Vec::new();
        for (label, prog, args) in [
            ("nuka-theme apply", "nuka-theme", theme_args),
            ("hyprctl reload", "hyprctl", vec!["reload"]),
        ] {
            match Command::new(prog)
                .args(&args)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
            {
                Ok(status) if status.success() => triggered.push(label.to_owned()),
                Ok(status) => warn!(hook = label, %status, "post-pull hook exited non-zero"),
                Err(err) => warn!(hook = label, %err, "post-pull hook unavailable"),
            }
        }
        triggered
    }
    #[cfg(not(target_os = "linux"))]
    {
        let _ = home_dir;
        warn!(
            "skipping Linux desktop reload hooks (nuka-theme apply / hyprctl reload) on non-Linux host"
        );
        Vec::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn git_sync_init_push_and_pull_round_trip_with_local_bare_remote() {
        let remote_dir = tempdir().expect("remote");
        run_git(remote_dir.path(), &["init", "--bare"]).expect("init bare remote");
        let remote_url = remote_dir.path().display().to_string();

        // Machine A prepares configs and pushes
        let home_a = tempdir().expect("home a");
        let cfg_a = GitSyncConfig {
            home_dir: home_a.path().to_path_buf(),
            repo_dir: default_sync_repo_dir(home_a.path()),
            apply_hooks: false,
        };
        let theme_a = join_rel_path(home_a.path(), ".config/nuka/theme-overrides.toml");
        fs::create_dir_all(theme_a.parent().expect("parent")).expect("mkdir");
        fs::write(&theme_a, "accent = \"#D4AF37\"\n").expect("write");

        let init_a = init_sync_repo(&cfg_a.repo_dir, &remote_url).expect("init a");
        assert!(init_a.newly_initialized);
        let pushed = push_sync_repo(&cfg_a, Some("initial workstation config")).expect("push a");
        assert_eq!(pushed.exported_files, 1);
        assert!(pushed.committed);
        assert!(pushed.pushed);

        // Machine B initializes pointing to same remote, pulls cleanly into fresh home
        let home_b = tempdir().expect("home b");
        let cfg_b = GitSyncConfig {
            home_dir: home_b.path().to_path_buf(),
            repo_dir: default_sync_repo_dir(home_b.path()),
            apply_hooks: false,
        };
        init_sync_repo(&cfg_b.repo_dir, &remote_url).expect("init b");
        let pulled = pull_sync_repo(&cfg_b, false).expect("pull b");
        assert!(pulled.pulled);
        assert_eq!(
            pulled.import.written_files,
            vec![".config/nuka/theme-overrides.toml"]
        );

        let synced_theme = fs::read_to_string(join_rel_path(
            home_b.path(),
            ".config/nuka/theme-overrides.toml",
        ))
        .expect("read synced theme");
        assert_eq!(synced_theme, "accent = \"#D4AF37\"\n");
    }
}
