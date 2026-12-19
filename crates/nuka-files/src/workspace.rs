use std::fs;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

use nuka_core::NukaResult;
use nuka_ui::format_bytes;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum SortKey {
    Name,
    Size,
    Modified,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PinnedBookmark {
    pub label: String,
    pub path: PathBuf,
    pub icon: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DirRow {
    pub name: String,
    pub path: PathBuf,
    pub is_dir: bool,
    pub size_bytes: u64,
    pub size_display: String,
    pub mtime_sec: i64,
    pub ext: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FilePaneState {
    pub cwd: PathBuf,
    pub history_back: Vec<PathBuf>,
    pub history_forward: Vec<PathBuf>,
    pub show_hidden: bool,
    pub sort_key: SortKey,
    pub rows: Vec<DirRow>,
}

impl FilePaneState {
    pub fn open(dir: &Path, show_hidden: bool, sort_key: SortKey) -> NukaResult<Self> {
        let rows = list_directory(dir, show_hidden, sort_key)?;
        Ok(Self {
            cwd: dir.to_path_buf(),
            history_back: Vec::new(),
            history_forward: Vec::new(),
            show_hidden,
            sort_key,
            rows,
        })
    }

    pub fn navigate(&mut self, next_dir: &Path) -> NukaResult<()> {
        let rows = list_directory(next_dir, self.show_hidden, self.sort_key)?;
        self.history_back.push(self.cwd.clone());
        self.history_forward.clear();
        self.cwd = next_dir.to_path_buf();
        self.rows = rows;
        Ok(())
    }

    pub fn go_back(&mut self) -> NukaResult<bool> {
        let Some(prev) = self.history_back.pop() else {
            return Ok(false);
        };
        let rows = list_directory(&prev, self.show_hidden, self.sort_key)?;
        self.history_forward.push(self.cwd.clone());
        self.cwd = prev;
        self.rows = rows;
        Ok(true)
    }
}

/// Arke-modeled workspace state: pinned bookmarks, multi-tab list, optional split dual-pane,
/// and right preview column toggle.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct FilesWorkspace {
    pub bookmarks: Vec<PinnedBookmark>,
    pub tabs: Vec<FilePaneState>,
    pub active_tab: usize,
    pub dual_pane: bool,
    pub show_preview: bool,
}

impl FilesWorkspace {
    pub fn new_at(home: &Path) -> NukaResult<Self> {
        let bookmarks = vec![
            PinnedBookmark {
                label: "Home".into(),
                path: home.to_path_buf(),
                icon: "home".into(),
            },
            PinnedBookmark {
                label: "Downloads".into(),
                path: home.join("Downloads"),
                icon: "download".into(),
            },
            PinnedBookmark {
                label: "Documents".into(),
                path: home.join("Documents"),
                icon: "folder".into(),
            },
        ];
        let pane = FilePaneState::open(home, false, SortKey::Name)?;
        Ok(Self {
            bookmarks,
            tabs: vec![pane],
            active_tab: 0,
            dual_pane: false,
            show_preview: true,
        })
    }

    pub fn open_tab(&mut self, dir: &Path) -> NukaResult<usize> {
        let pane = FilePaneState::open(dir, false, SortKey::Name)?;
        self.tabs.push(pane);
        self.active_tab = self.tabs.len() - 1;
        Ok(self.active_tab)
    }
}

pub fn list_directory(dir: &Path, show_hidden: bool, sort_key: SortKey) -> NukaResult<Vec<DirRow>> {
    let mut rows = Vec::new();
    for entry in fs::read_dir(dir)? {
        let Ok(entry) = entry else {
            continue;
        };
        let name = entry.file_name().to_string_lossy().into_owned();
        if !show_hidden && name.starts_with('.') {
            continue;
        }
        let path = entry.path();
        // Follow symlinks so symlinked directories are classified as directories; fall back to
        // symlink metadata for broken links and skip unreadable entries gracefully.
        let Ok(meta) = fs::metadata(&path).or_else(|_| entry.metadata()) else {
            continue;
        };
        let is_dir = meta.is_dir();
        let size_bytes = if is_dir { 0 } else { meta.len() };
        let mtime_sec = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .and_then(|d| i64::try_from(d.as_secs()).ok())
            .unwrap_or(0);
        let ext = if is_dir {
            "Folder".into()
        } else {
            path.extension()
                .and_then(|e| e.to_str())
                .map_or_else(|| "File".into(), str::to_ascii_uppercase)
        };
        rows.push(DirRow {
            name,
            path,
            is_dir,
            size_bytes,
            size_display: if is_dir {
                "—".into()
            } else {
                format_bytes(size_bytes)
            },
            mtime_sec,
            ext,
        });
    }

    rows.sort_by(|a, b| {
        b.is_dir.cmp(&a.is_dir).then_with(|| match sort_key {
            SortKey::Name => a
                .name
                .to_ascii_lowercase()
                .cmp(&b.name.to_ascii_lowercase()),
            SortKey::Size => b.size_bytes.cmp(&a.size_bytes),
            SortKey::Modified => b.mtime_sec.cmp(&a.mtime_sec),
        })
    });
    Ok(rows)
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;
    use crate::ops::{copy_smart, read_preview};

    #[test]
    fn workspace_lists_navigates_copies_and_previews_files() {
        let dir = tempdir().expect("tempdir");
        fs::create_dir_all(dir.path().join("src")).expect("mkdir");
        let main_rs = dir.path().join("src/main.rs");
        fs::write(&main_rs, "fn main() {\n    println!(\"NukaOS\");\n}\n").expect("write");

        let mut ws = FilesWorkspace::new_at(dir.path()).expect("workspace");
        assert_eq!(ws.tabs[0].rows[0].name, "src");
        assert!(ws.tabs[0].rows[0].is_dir);

        ws.tabs[0].navigate(&dir.path().join("src")).expect("nav");
        assert_eq!(ws.tabs[0].rows[0].name, "main.rs");

        let preview = read_preview(&main_rs, 4096).expect("preview");
        assert_eq!(preview.language_hint, "Rust");
        assert_eq!(preview.line_count, 3);

        let copied = copy_smart(&main_rs, &dir.path().join("src/main_copy.rs")).expect("copy");
        assert!(copied.bytes > 0);
        assert!(ws.tabs[0].go_back().expect("back"));
    }
}
