use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum CopyMode {
    BtrfsReflink,
    StandardCopy,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CopyOutcome {
    pub src: PathBuf,
    pub dst: PathBuf,
    pub bytes: u64,
    pub mode: CopyMode,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[allow(clippy::struct_excessive_bools)]
pub struct DetailedStat {
    pub path: PathBuf,
    pub name: String,
    pub is_dir: bool,
    pub is_symlink: bool,
    pub symlink_target: Option<String>,
    pub size_bytes: u64,
    pub mtime_sec: i64,
    pub mode_octal: String,
    pub mode_rwx: String,
    pub is_executable: bool,
    pub readonly: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TrashOutcome {
    pub original: PathBuf,
    pub trashed_to: PathBuf,
    pub trashinfo: Option<PathBuf>,
}

/// Smart zero-copy file or recursive directory duplication: attempts copy-on-write reflink
/// on Btrfs/XFS (`cp --reflink=always` on Linux) and falls back cleanly without `unsafe`.
pub fn copy_smart(src: &Path, dst: &Path) -> NukaResult<CopyOutcome> {
    let meta = fs::symlink_metadata(src).map_err(|_| {
        NukaError::NotFound(format!("source path '{}' does not exist", src.display()))
    })?;
    if meta.file_type().is_symlink() {
        return copy_symlink(src, dst);
    }
    if meta.is_dir() {
        if is_same_or_descendant(src, dst) {
            return Err(NukaError::ValidationFailed(format!(
                "refusing to copy directory '{}' into itself or a descendant '{}'",
                src.display(),
                dst.display()
            )));
        }
        return copy_dir_recursive(src, dst);
    }
    if let Some(parent) = dst.parent().filter(|p| !p.as_os_str().is_empty()) {
        fs::create_dir_all(parent)?;
    }

    #[cfg(target_os = "linux")]
    {
        if !dst.is_dir()
            && let Ok(status) = std::process::Command::new("cp")
                .args(["--reflink=always", "--"])
                .arg(src)
                .arg(dst)
                .stdout(std::process::Stdio::null())
                .stderr(std::process::Stdio::null())
                .status()
            && status.success()
        {
            let bytes = fs::metadata(dst).map_or(0, |m| m.len());
            return Ok(CopyOutcome {
                src: src.to_path_buf(),
                dst: dst.to_path_buf(),
                bytes,
                mode: CopyMode::BtrfsReflink,
            });
        }
    }

    let bytes = fs::copy(src, dst)?;
    Ok(CopyOutcome {
        src: src.to_path_buf(),
        dst: dst.to_path_buf(),
        bytes,
        mode: CopyMode::StandardCopy,
    })
}

fn copy_symlink(src: &Path, dst: &Path) -> NukaResult<CopyOutcome> {
    if let Some(parent) = dst.parent().filter(|p| !p.as_os_str().is_empty()) {
        fs::create_dir_all(parent)?;
    }
    #[cfg(unix)]
    {
        let target = fs::read_link(src)?;
        if fs::symlink_metadata(dst).is_ok() {
            fs::remove_file(dst)?;
        }
        std::os::unix::fs::symlink(&target, dst)?;
        Ok(CopyOutcome {
            src: src.to_path_buf(),
            dst: dst.to_path_buf(),
            bytes: 0,
            mode: CopyMode::StandardCopy,
        })
    }
    #[cfg(not(unix))]
    {
        let bytes = fs::copy(src, dst)?;
        Ok(CopyOutcome {
            src: src.to_path_buf(),
            dst: dst.to_path_buf(),
            bytes,
            mode: CopyMode::StandardCopy,
        })
    }
}

fn is_same_or_descendant(src: &Path, dst: &Path) -> bool {
    let Ok(canon_src) = fs::canonicalize(src) else {
        return false;
    };
    let mut probe = dst.to_path_buf();
    let mut suffix = Vec::new();
    while !probe.exists() {
        if let Some(name) = probe.file_name() {
            suffix.push(name.to_os_string());
        } else {
            break;
        }
        if !probe.pop() {
            break;
        }
    }
    let Ok(mut canon_dst) = fs::canonicalize(if probe.as_os_str().is_empty() {
        Path::new(".")
    } else {
        probe.as_path()
    }) else {
        return false;
    };
    for part in suffix.into_iter().rev() {
        canon_dst.push(part);
    }
    canon_dst == canon_src || canon_dst.starts_with(&canon_src)
}

fn copy_dir_recursive(src: &Path, dst: &Path) -> NukaResult<CopyOutcome> {
    fs::create_dir_all(dst)?;
    let mut total_bytes: u64 = 0;
    let mut used_reflink = false;
    for entry in fs::read_dir(src)? {
        let entry = entry?;
        let child_src = entry.path();
        let child_dst = dst.join(entry.file_name());
        let outcome = copy_smart(&child_src, &child_dst)?;
        total_bytes = total_bytes.saturating_add(outcome.bytes);
        if outcome.mode == CopyMode::BtrfsReflink {
            used_reflink = true;
        }
    }
    Ok(CopyOutcome {
        src: src.to_path_buf(),
        dst: dst.to_path_buf(),
        bytes: total_bytes,
        mode: if used_reflink {
            CopyMode::BtrfsReflink
        } else {
            CopyMode::StandardCopy
        },
    })
}

/// Safely create a new folder under `parent` validating the folder name against path traversal.
pub fn mkdir_safe(parent: &Path, name: &str) -> NukaResult<PathBuf> {
    let clean = name.trim();
    if clean.is_empty()
        || clean == "."
        || clean == ".."
        || clean.contains('/')
        || clean.contains('\\')
        || clean.contains('\0')
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid directory name '{name}'"
        )));
    }
    let target = parent.join(clean);
    if target.exists() {
        return Err(NukaError::ValidationFailed(format!(
            "'{}' already exists",
            target.display()
        )));
    }
    fs::create_dir_all(&target)?;
    Ok(target)
}

/// Atomically rename a file or directory within its parent folder (rejects traversal & overwrite).
pub fn rename_safe(src: &Path, new_name: &str) -> NukaResult<PathBuf> {
    if !src.exists() && fs::symlink_metadata(src).is_err() {
        return Err(NukaError::NotFound(format!(
            "source '{}' does not exist",
            src.display()
        )));
    }
    let clean = new_name.trim();
    if clean.is_empty()
        || clean == "."
        || clean == ".."
        || clean.contains('/')
        || clean.contains('\\')
        || clean.contains('\0')
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid target name '{new_name}'"
        )));
    }
    let parent = src
        .parent()
        .ok_or_else(|| NukaError::ValidationFailed("cannot rename filesystem root".into()))?;
    let dst = parent.join(clean);
    if dst == src {
        return Ok(dst);
    }
    if dst.exists() || fs::symlink_metadata(&dst).is_ok() {
        return Err(NukaError::ValidationFailed(format!(
            "target '{}' already exists",
            dst.display()
        )));
    }
    fs::rename(src, &dst)?;
    Ok(dst)
}

fn percent_encode_trash_path(raw: &str) -> String {
    use std::fmt::Write as _;

    let mut out = String::with_capacity(raw.len());
    for b in raw.bytes() {
        let safe = b.is_ascii_alphanumeric() || matches!(b, b'/' | b'-' | b'_' | b'.' | b'~');
        if safe {
            out.push(char::from(b));
        } else {
            let _ = write!(out, "%{b:02X}");
        }
    }
    out
}

fn unique_dest_path(dir: &Path, name: &str) -> PathBuf {
    let candidate = dir.join(name);
    if !candidate.exists() && fs::symlink_metadata(&candidate).is_err() {
        return candidate;
    }
    let p = Path::new(name);
    let stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or(name);
    let ext = p.extension().and_then(|s| s.to_str()).unwrap_or("");
    for idx in 2..10_000 {
        let next = if ext.is_empty() {
            dir.join(format!("{stem}_{idx}"))
        } else {
            dir.join(format!("{stem}_{idx}.{ext}"))
        };
        if !next.exists() && fs::symlink_metadata(&next).is_err() {
            return next;
        }
    }
    dir.join(format!("{name}_trash"))
}

/// Move a file or folder into Freedesktop Trash (`$XDG_DATA_HOME/Trash/{files,info}`) with
/// a valid `.trashinfo` sidecar so it can always be restored cleanly.
pub fn move_to_trash(src: &Path, trash_root_override: Option<&Path>) -> NukaResult<TrashOutcome> {
    let src_meta = fs::symlink_metadata(src).map_err(|_| {
        NukaError::NotFound(format!("cannot trash missing path '{}'", src.display()))
    })?;
    let trash_root = if let Some(ov) = trash_root_override {
        ov.to_path_buf()
    } else if let Ok(xdg_data) = std::env::var("XDG_DATA_HOME")
        && !xdg_data.trim().is_empty()
    {
        PathBuf::from(xdg_data).join("Trash")
    } else {
        NukaPaths::home_dir()
            .join(".local")
            .join("share")
            .join("Trash")
    };

    let files_dir = trash_root.join("files");
    let info_dir = trash_root.join("info");
    fs::create_dir_all(&files_dir)?;
    fs::create_dir_all(&info_dir)?;

    let name = src
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| NukaError::ValidationFailed("cannot trash path without filename".into()))?;
    let dst = unique_dest_path(&files_dir, name);
    let dst_name = dst
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or(name)
        .to_owned();
    let info_path = info_dir.join(format!("{dst_name}.trashinfo"));

    // Resolve parent without dereferencing `src` itself so trashing a symlink records the symlink path.
    let abs_src = src
        .parent()
        .map(|p| {
            if p.as_os_str().is_empty() {
                Path::new(".")
            } else {
                p
            }
        })
        .and_then(|p| fs::canonicalize(p).ok())
        .map_or_else(|| src.to_path_buf(), |canon_parent| canon_parent.join(name));
    let encoded = percent_encode_trash_path(&abs_src.to_string_lossy());
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    let deletion_date = format_trash_deletion_date(secs);
    let info_content = format!("[Trash Info]\nPath={encoded}\nDeletionDate={deletion_date}\n");
    fs::write(&info_path, info_content)?;

    if fs::rename(src, &dst).is_err() {
        // Cross-device fallback (e.g., moving from external mount into ~/.local/share/Trash)
        let fallback_res: NukaResult<()> = (|| {
            copy_smart(src, &dst)?;
            if src_meta.is_dir() {
                fs::remove_dir_all(src)?;
            } else {
                fs::remove_file(src)?;
            }
            Ok(())
        })();
        if let Err(err) = fallback_res {
            let _ = fs::remove_file(&info_path);
            return Err(err);
        }
    }

    Ok(TrashOutcome {
        original: abs_src,
        trashed_to: dst,
        trashinfo: Some(info_path),
    })
}

/// Format a Unix epoch second timestamp into Freedesktop Trash 1.0 `YYYY-MM-DDThh:mm:ss` (UTC).
fn format_trash_deletion_date(unix_secs: u64) -> String {
    let days = i64::try_from(unix_secs / 86_400).unwrap_or(0);
    let sod = unix_secs % 86_400;
    let hh = sod / 3600;
    let mm = (sod % 3600) / 60;
    let ss = sod % 60;

    // Howard Hinnant civil-from-days algorithm (UTC).
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = y + i64::from(m <= 2);
    format!("{year:04}-{m:02}-{d:02}T{hh:02}:{mm:02}:{ss:02}")
}

#[must_use]
pub fn format_posix_rwx(mode: u32, is_dir: bool, is_symlink: bool) -> String {
    let lead = if is_symlink {
        'l'
    } else if is_dir {
        'd'
    } else {
        '-'
    };
    let mut s = String::with_capacity(10);
    s.push(lead);
    for shift in [6, 3, 0] {
        let bits = (mode >> shift) & 0o7;
        s.push(if bits & 0o4 != 0 { 'r' } else { '-' });
        s.push(if bits & 0o2 != 0 { 'w' } else { '-' });
        s.push(if bits & 0o1 != 0 { 'x' } else { '-' });
    }
    s
}

/// Inspect rich Linux/POSIX file metadata including permissions (`rwxr-xr-x`, octal) and symlink target.
pub fn stat_detailed(path: &Path) -> NukaResult<DetailedStat> {
    let lmeta = fs::symlink_metadata(path)?;
    let is_symlink = lmeta.file_type().is_symlink();
    let symlink_target = if is_symlink {
        fs::read_link(path)
            .ok()
            .map(|p| p.to_string_lossy().into_owned())
    } else {
        None
    };
    let meta = fs::metadata(path).unwrap_or(lmeta);
    let is_dir = meta.is_dir();
    let size_bytes = if is_dir { 0 } else { meta.len() };
    let mtime_sec = meta
        .modified()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .and_then(|d| i64::try_from(d.as_secs()).ok())
        .unwrap_or(0);

    #[cfg(unix)]
    let (mode_bits, is_executable) = {
        use std::os::unix::fs::PermissionsExt;
        let m = meta.permissions().mode() & 0o777;
        (m, (m & 0o111) != 0)
    };
    #[cfg(not(unix))]
    let (mode_bits, is_executable) = {
        let ro = meta.permissions().readonly();
        let ext = path
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();
        let exec = is_dir || matches!(ext.as_str(), "exe" | "bat" | "cmd" | "sh" | "ps1");
        let bits = match (ro, exec) {
            (true, true) => 0o555,
            (true, false) => 0o444,
            (false, true) => 0o755,
            (false, false) => 0o644,
        };
        (bits, exec)
    };

    Ok(DetailedStat {
        path: path.to_path_buf(),
        name: path
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("")
            .to_owned(),
        is_dir,
        is_symlink,
        symlink_target,
        size_bytes,
        mtime_sec,
        mode_octal: format!("{mode_bits:04o}"),
        mode_rwx: format_posix_rwx(mode_bits, is_dir, is_symlink),
        is_executable,
        readonly: meta.permissions().readonly(),
    })
}

/// Toggle POSIX executable bit (`chmod +x` / `-x`) cleanly on Unix; returns updated `DetailedStat`.
pub fn set_executable(path: &Path, executable: bool) -> NukaResult<DetailedStat> {
    if !path.is_file() {
        return Err(NukaError::ValidationFailed(format!(
            "'{}' is not a regular file",
            path.display()
        )));
    }
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let mut perms = fs::metadata(path)?.permissions();
        let mut mode = perms.mode();
        if executable {
            mode |= 0o111;
        } else {
            mode &= !0o111;
        }
        perms.set_mode(mode);
        fs::set_permissions(path, perms)?;
    }
    #[cfg(not(unix))]
    let _ = executable;

    stat_detailed(path)
}

/// Safe text/code preview snippet for Arke-style right preview column.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PreviewSnippet {
    pub path: PathBuf,
    pub size_bytes: u64,
    pub is_binary: bool,
    pub line_count: usize,
    pub text_preview: String,
    pub language_hint: String,
}

pub fn read_preview(path: &Path, max_bytes: usize) -> NukaResult<PreviewSnippet> {
    let meta = fs::metadata(path)?;
    if !meta.is_file() {
        return Err(nuka_core::NukaError::ValidationFailed(format!(
            "cannot preview non-regular file '{}'",
            path.display()
        )));
    }
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    let language_hint = match ext.as_str() {
        "rs" => "Rust",
        "toml" => "TOML",
        "json" | "jsonc" => "JSON",
        "qml" => "QML",
        "py" => "Python",
        "md" => "Markdown",
        "sh" | "zsh" => "Shell",
        "yaml" | "yml" => "YAML",
        "lua" => "Lua",
        "c" | "h" | "cpp" | "hpp" => "C/C++",
        _ => "Plain Text",
    }
    .to_owned();

    let cap = max_bytes.clamp(512, 65_536);
    let mut buf = vec![0u8; cap];
    let mut f = File::open(path)?;
    let n = f.read(&mut buf)?;
    buf.truncate(n);

    let is_binary = buf.contains(&0);
    let (text_preview, line_count) = if is_binary {
        (String::new(), 0)
    } else {
        let text = String::from_utf8_lossy(&buf).into_owned();
        let lines = text.lines().count();
        (text, lines)
    };

    Ok(PreviewSnippet {
        path: path.to_path_buf(),
        size_bytes: meta.len(),
        is_binary,
        line_count,
        text_preview,
        language_hint,
    })
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn mkdir_rename_stat_and_freedesktop_trash_roundtrip() {
        let dir = tempdir().expect("tempdir");
        let sub = mkdir_safe(dir.path(), "projects").expect("mkdir");
        assert!(sub.is_dir());
        assert!(mkdir_safe(dir.path(), "../escape").is_err());

        let file = sub.join("hello.sh");
        fs::write(&file, "#!/usr/bin/env bash\necho hi\n").expect("write");

        let renamed = rename_safe(&file, "run.sh").expect("rename");
        assert!(renamed.is_file());
        assert!(!file.exists());

        let st = stat_detailed(&renamed).expect("stat");
        assert_eq!(st.name, "run.sh");
        assert_eq!(st.mode_rwx.len(), 10);

        let trash_root = dir.path().join("Trash");
        let trashed = move_to_trash(&renamed, Some(&trash_root)).expect("trash");
        assert!(!renamed.exists());
        assert!(trashed.trashed_to.is_file());
        let info = trashed.trashinfo.expect("trashinfo");
        assert!(info.is_file());
        let info_txt = fs::read_to_string(info).expect("read info");
        assert!(info_txt.contains("[Trash Info]"));
        assert!(info_txt.contains("Path="));
    }

    #[test]
    fn recursive_directory_smart_copy_preserves_tree() {
        let dir = tempdir().expect("tempdir");
        let src = dir.path().join("pkg");
        fs::create_dir_all(src.join("nested")).expect("mkdir");
        fs::write(src.join("nested/data.txt"), "nukaos").expect("write");

        let dst = dir.path().join("pkg_copy");
        let out = copy_smart(&src, &dst).expect("copy dir");
        assert_eq!(out.bytes, 6);
        assert_eq!(
            fs::read_to_string(dst.join("nested/data.txt")).expect("read"),
            "nukaos"
        );
        // Reject self-copy / descendant copy instead of infinitely recursing.
        assert!(copy_smart(&src, &src.join("nested/self_copy")).is_err());
    }

    #[test]
    fn trash_deletion_date_uses_iso_8601_format() {
        assert_eq!(format_trash_deletion_date(0), "1970-01-01T00:00:00");
        assert_eq!(
            format_trash_deletion_date(1_766_145_600),
            "2025-12-19T12:00:00"
        );
    }
}
