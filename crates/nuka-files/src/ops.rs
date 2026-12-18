use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaResult};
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

/// Smart zero-copy file duplication: attempts copy-on-write reflink on Btrfs/XFS (`cp --reflink=always` on Linux)
/// and falls back cleanly to standard cross-platform copy without ever requiring `unsafe`.
pub fn copy_smart(src: &Path, dst: &Path) -> NukaResult<CopyOutcome> {
    if !src.is_file() {
        return Err(NukaError::NotFound(format!(
            "source file '{}' does not exist",
            src.display()
        )));
    }
    if let Some(parent) = dst.parent() {
        fs::create_dir_all(parent)?;
    }

    #[cfg(target_os = "linux")]
    {
        if let Ok(status) = std::process::Command::new("cp")
            .args(["--reflink=always", "--"])
            .arg(src)
            .arg(dst)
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
