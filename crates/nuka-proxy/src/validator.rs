use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;

use nuka_core::{NukaError, NukaResult};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tempfile::NamedTempFile;

use crate::uds::MihomoClient;

/// Outcome summary of a transactional `runtime.yaml` deployment.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ApplyOutcome {
    pub runtime_path: PathBuf,
    pub sha256: String,
    pub preflight_passed: bool,
    pub reloaded: bool,
    pub rolled_back: bool,
}

/// Validates a staged Mihomo YAML file before touching live `/etc/nuka/proxy/runtime.yaml`.
pub trait PreflightChecker {
    fn validate(&self, work_dir: &Path, staging_yaml: &Path) -> NukaResult<()>;
}

/// Default immutable GeoIP/GeoSite seed directory installed by `mihomo-bin`.
pub const BUNDLED_GEODATA_DIR: &str = "/usr/share/nuka/mihomo";

const SEED_GEODATA_FILES: &[&str] = &["geoip.metadb", "geoip.dat", "geosite.dat", "Country.mmdb"];

/// Copy any missing (or empty) offline GeoIP/GeoSite databases from `seed_dir` into `work_dir`
/// so `mihomo -t` never stalls trying to download MMDB/GeoSite over an unproxied network.
pub fn seed_bundled_geodata(work_dir: &Path, seed_dir: &Path) -> NukaResult<usize> {
    if !seed_dir.is_dir() {
        return Ok(0);
    }
    fs::create_dir_all(work_dir)?;
    let mut copied = 0usize;
    for name in SEED_GEODATA_FILES {
        let src = seed_dir.join(name);
        if !src.is_file() {
            continue;
        }
        let dst = work_dir.join(name);
        let needs_seed = fs::metadata(&dst).map_or(true, |m| m.len() == 0);
        if needs_seed {
            fs::copy(&src, &dst)?;
            copied += 1;
        }
    }
    Ok(copied)
}

/// Real production preflight checker invoking `mihomo -t -d <work_dir> -f <staging_yaml>`.
#[derive(Debug, Default, Clone, Copy)]
pub struct MihomoCliChecker;

impl PreflightChecker for MihomoCliChecker {
    fn validate(&self, work_dir: &Path, staging_yaml: &Path) -> NukaResult<()> {
        let _ = seed_bundled_geodata(work_dir, Path::new(BUNDLED_GEODATA_DIR));
        let output = Command::new("mihomo")
            .args([
                "-t",
                "-d",
                &work_dir.display().to_string(),
                "-f",
                &staging_yaml.display().to_string(),
            ])
            .output()
            .map_err(|e| NukaError::Io(format!("execute mihomo -t preflight: {e}")))?;

        if !output.status.success() {
            let stderr = String::from_utf8_lossy(&output.stderr);
            let stdout = String::from_utf8_lossy(&output.stdout);
            return Err(NukaError::ValidationFailed(format!(
                "mihomo -t preflight failed:\n{}{}",
                stdout.trim(),
                stderr.trim()
            )));
        }
        Ok(())
    }
}

/// Transactionally stage, preflight-check, backup, replace, hot-reload, and auto-rollback `runtime.yaml`.
pub fn apply_runtime_transactional(
    compiled_yaml: &str,
    runtime_path: &Path,
    work_dir: &Path,
    checker: Option<&dyn PreflightChecker>,
    client: Option<&dyn MihomoClient>,
) -> NukaResult<ApplyOutcome> {
    let parent = runtime_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let staging_path = parent.join("runtime.yaml.staging");
    let backup_path = parent.join("runtime.yaml.bak");

    // 1. Write staging file atomically
    atomic_write(&staging_path, compiled_yaml.as_bytes())?;

    // 2. Preflight validate via `mihomo -t` BEFORE overwriting active config
    let preflight_passed = if let Some(chk) = checker {
        if let Err(err) = chk.validate(work_dir, &staging_path) {
            let _ = fs::remove_file(&staging_path);
            return Err(err);
        }
        true
    } else {
        false
    };

    // 3. Snapshot previous runtime.yaml to runtime.yaml.bak
    let had_previous = runtime_path.exists();
    if had_previous {
        fs::copy(runtime_path, &backup_path)?;
    }

    // 4. Atomically swap staging -> runtime.yaml
    fs::rename(&staging_path, runtime_path)?;

    let mut hasher = Sha256::new();
    hasher.update(compiled_yaml.as_bytes());
    let sha256 = format!("{:x}", hasher.finalize());

    // 5. Trigger UDS hot reload + health probe, rolling back automatically on error
    let mut reloaded = false;
    let mut rolled_back = false;
    if let Some(uds) = client {
        let reload_ok = uds.reload_config(runtime_path).and_then(|()| uds.version());
        match reload_ok {
            Ok(_) => {
                reloaded = true;
            }
            Err(err) => {
                if had_previous && backup_path.exists() {
                    let _ = fs::copy(&backup_path, runtime_path);
                    let _ = uds.reload_config(runtime_path);
                    rolled_back = true;
                }
                return Err(NukaError::RolledBack(format!(
                    "Mihomo hot-reload failed (rolled_back={rolled_back}): {err}"
                )));
            }
        }
    }

    Ok(ApplyOutcome {
        runtime_path: runtime_path.to_path_buf(),
        sha256,
        preflight_passed,
        reloaded,
        rolled_back,
    })
}

fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    #[cfg(unix)]
    let target_gid = {
        use std::os::unix::fs::MetadataExt;
        fs::metadata(dest)
            .or_else(|_| fs::metadata(parent))
            .ok()
            .map(|m| m.gid())
    };
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::{PermissionsExt, chown};
        let _ = tmp
            .as_file()
            .set_permissions(fs::Permissions::from_mode(0o640));
        if let Some(gid) = target_gid {
            let _ = chown(tmp.path(), None, Some(gid));
        }
    }
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use std::cell::Cell;

    use tempfile::tempdir;

    use super::*;
    use crate::model::ProxyMode;
    use crate::uds::ProxyStatusSnapshot;

    struct FakeChecker {
        should_pass: bool,
    }
    impl PreflightChecker for FakeChecker {
        fn validate(&self, _work_dir: &Path, _staging_yaml: &Path) -> NukaResult<()> {
            if self.should_pass {
                Ok(())
            } else {
                Err(NukaError::ValidationFailed("syntax error line 42".into()))
            }
        }
    }

    struct FailingReloadClient {
        reload_calls: Cell<u32>,
    }
    impl MihomoClient for FailingReloadClient {
        fn version(&self) -> NukaResult<String> {
            Err(NukaError::Io("daemon crashed after reload".into()))
        }
        fn status(&self) -> NukaResult<ProxyStatusSnapshot> {
            Ok(ProxyStatusSnapshot::offline())
        }
        fn set_mode(&self, _mode: ProxyMode) -> NukaResult<()> {
            Ok(())
        }
        fn select_proxy(&self, _group: &str, _node: &str) -> NukaResult<()> {
            Ok(())
        }
        fn reload_config(&self, _runtime_yaml: &Path) -> NukaResult<()> {
            self.reload_calls.set(self.reload_calls.get() + 1);
            Ok(())
        }
    }

    #[test]
    fn rejects_invalid_yaml_without_overwriting_existing_runtime() {
        let dir = tempdir().expect("tempdir");
        let runtime = dir.path().join("runtime.yaml");
        fs::write(&runtime, "mode: rule\n# known-good\n").expect("write original");

        let err = apply_runtime_transactional(
            "broken: [yaml",
            &runtime,
            dir.path(),
            Some(&FakeChecker { should_pass: false }),
            None,
        )
        .expect_err("preflight must reject");
        assert!(err.to_string().contains("line 42"));
        assert_eq!(
            fs::read_to_string(&runtime).expect("read original"),
            "mode: rule\n# known-good\n"
        );
        assert!(!dir.path().join("runtime.yaml.staging").exists());
    }

    #[test]
    fn rolls_back_to_backup_when_health_probe_fails() {
        let dir = tempdir().expect("tempdir");
        let runtime = dir.path().join("runtime.yaml");
        fs::write(&runtime, "mode: rule\n# previous-good\n").expect("write original");

        let client = FailingReloadClient {
            reload_calls: Cell::new(0),
        };
        let err = apply_runtime_transactional(
            "mode: global\n# candidate\n",
            &runtime,
            dir.path(),
            Some(&FakeChecker { should_pass: true }),
            Some(&client),
        )
        .expect_err("must fail and rollback");
        assert!(err.to_string().contains("rolled_back=true"));
        assert_eq!(client.reload_calls.get(), 2);
        assert_eq!(
            fs::read_to_string(&runtime).expect("restored"),
            "mode: rule\n# previous-good\n"
        );
    }

    #[test]
    fn seeds_missing_and_empty_geodata_without_overwriting_existing() {
        let seed = tempdir().expect("seed dir");
        let work = tempdir().expect("work dir");
        fs::write(seed.path().join("geoip.metadb"), b"seed-mmdb").expect("write seed mmdb");
        fs::write(seed.path().join("geosite.dat"), b"seed-geosite").expect("write seed geosite");
        fs::write(work.path().join("geoip.metadb"), b"user-updated-mmdb").expect("existing");
        fs::write(work.path().join("geosite.dat"), b"").expect("empty broken file");

        let copied = seed_bundled_geodata(work.path(), seed.path()).expect("seed");
        assert_eq!(copied, 1);
        assert_eq!(
            fs::read(work.path().join("geoip.metadb")).expect("read mmdb"),
            b"user-updated-mmdb"
        );
        assert_eq!(
            fs::read(work.path().join("geosite.dat")).expect("read geosite"),
            b"seed-geosite"
        );
    }
}
