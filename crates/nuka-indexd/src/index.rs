use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Instant, UNIX_EPOCH};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

const DEFAULT_IGNORED_DIRS: &[&str] = &[
    ".git",
    "node_modules",
    "target",
    ".snapshots",
    "__pycache__",
    ".cache",
];

/// Compact path-arena node storing parent index + filename.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct FileEntry {
    pub id: u32,
    pub parent: Option<u32>,
    pub name: String,
    pub name_lower: String,
    pub ext_lower: Option<String>,
    pub size: u64,
    pub mtime_sec: i64,
    pub is_dir: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SearchQuery {
    pub raw: String,
    pub limit: usize,
    pub ext_filter: Option<String>,
    pub dirs_only: bool,
}

impl SearchQuery {
    /// Parse Everything-style shorthand filters like `ext:rs main` or `dir: crates`.
    #[must_use]
    pub fn parse(input: &str, limit: usize) -> Self {
        let mut ext_filter = None;
        let mut dirs_only = false;
        let mut terms = Vec::new();
        for tok in input.split_whitespace() {
            if let Some(ext) = tok.strip_prefix("ext:") {
                let clean = ext.trim_start_matches('.').to_ascii_lowercase();
                if !clean.is_empty() {
                    ext_filter = Some(clean);
                }
            } else if tok.eq_ignore_ascii_case("type:dir") || tok.eq_ignore_ascii_case("is:dir") {
                dirs_only = true;
            } else {
                terms.push(tok.to_ascii_lowercase());
            }
        }
        Self {
            raw: terms.join(" "),
            limit: limit.clamp(1, 500),
            ext_filter,
            dirs_only,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SearchHit {
    pub path: PathBuf,
    pub name: String,
    pub size: u64,
    pub mtime_sec: i64,
    pub is_dir: bool,
    pub score: i32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct IndexStats {
    pub total_entries: usize,
    pub total_trigrams: usize,
    pub scan_ms: u64,
}

/// High-speed in-memory Path Arena + lowercase 3-gram inverted index (Everything-style instant search).
#[derive(Debug, Default)]
pub struct PathIndex {
    roots: Vec<PathBuf>,
    entries: Vec<FileEntry>,
    trigrams: HashMap<[u8; 3], Vec<u32>>,
    ext_index: HashMap<String, Vec<u32>>,
}

impl PathIndex {
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Recursively index a root directory with built-in noise exclusions (`.git`, `target`, `node_modules`).
    pub fn index_directory(&mut self, root: &Path) -> IndexStats {
        let started = Instant::now();
        let root_buf = root.to_path_buf();
        let root_id = self.push_entry(None, &root_buf, true, 0, 0);
        self.roots.push(root_buf.clone());
        self.walk_dir(root_id, &root_buf, 0, 14);
        IndexStats {
            total_entries: self.entries.len(),
            total_trigrams: self.trigrams.len(),
            scan_ms: u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX),
        }
    }

    fn walk_dir(&mut self, parent_id: u32, dir: &Path, depth: usize, max_depth: usize) {
        if depth >= max_depth {
            return;
        }
        let Ok(read_dir) = fs::read_dir(dir) else {
            return;
        };
        for entry in read_dir.flatten() {
            let path = entry.path();
            let file_name = entry.file_name();
            let name_str = file_name.to_string_lossy();
            let Ok(meta) = entry.metadata() else {
                continue;
            };
            let is_dir = meta.is_dir();
            if is_dir && DEFAULT_IGNORED_DIRS.contains(&name_str.as_ref()) {
                continue;
            }
            let mtime_sec = meta
                .modified()
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .and_then(|d| i64::try_from(d.as_secs()).ok())
                .unwrap_or(0);
            let id = self.push_entry(Some(parent_id), &path, is_dir, meta.len(), mtime_sec);
            if is_dir && !meta.file_type().is_symlink() {
                self.walk_dir(id, &path, depth + 1, max_depth);
            }
        }
    }

    fn push_entry(
        &mut self,
        parent: Option<u32>,
        path: &Path,
        is_dir: bool,
        size: u64,
        mtime_sec: i64,
    ) -> u32 {
        let id = u32::try_from(self.entries.len()).unwrap_or(u32::MAX);
        let name = if parent.is_none() {
            path.display().to_string()
        } else {
            path.file_name()
                .map_or_else(String::new, |n| n.to_string_lossy().into_owned())
        };
        let name_lower = name.to_ascii_lowercase();
        let ext_lower = if is_dir {
            None
        } else {
            path.extension()
                .and_then(|e| e.to_str())
                .map(str::to_ascii_lowercase)
        };

        // Populate lowercase 3-gram posting lists (deduplicated per filename)
        let bytes = name_lower.as_bytes();
        if bytes.len() >= 3 {
            let mut seen = HashSet::new();
            for win in bytes.windows(3) {
                let tri = [win[0], win[1], win[2]];
                if seen.insert(tri) {
                    self.trigrams.entry(tri).or_default().push(id);
                }
            }
        }
        if let Some(ext) = &ext_lower {
            self.ext_index.entry(ext.clone()).or_default().push(id);
        }

        self.entries.push(FileEntry {
            id,
            parent,
            name,
            name_lower,
            ext_lower,
            size,
            mtime_sec,
            is_dir,
        });
        id
    }

    /// Reconstruct full filesystem path from compact parent chain.
    #[must_use]
    pub fn materialize_path(&self, id: u32) -> PathBuf {
        let mut parts = Vec::new();
        let mut cur = Some(id);
        while let Some(idx) = cur {
            let Some(node) = self.entries.get(idx as usize) else {
                break;
            };
            parts.push(node.name.as_str());
            cur = node.parent;
        }
        parts.reverse();
        let mut out = PathBuf::new();
        for p in parts {
            out.push(p);
        }
        out
    }

    /// Execute `<5ms` ranked search combining trigram intersection, extension filter, and subsequence scoring.
    #[must_use]
    pub fn search(&self, query: &SearchQuery) -> Vec<SearchHit> {
        let candidates = self.narrow_candidates(query);
        let needle = query.raw.as_str();

        let mut scored: Vec<(i32, u32)> = Vec::new();
        for id in candidates {
            let Some(entry) = self.entries.get(id as usize) else {
                continue;
            };
            if entry.parent.is_none() {
                continue;
            }
            if query.dirs_only && !entry.is_dir {
                continue;
            }
            if let Some(ext) = &query.ext_filter
                && entry.ext_lower.as_deref() != Some(ext.as_str())
            {
                continue;
            }
            if let Some(score) = score_filename(&entry.name_lower, needle) {
                scored.push((score, id));
            }
        }

        scored.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
        scored.truncate(query.limit);

        scored
            .into_iter()
            .filter_map(|(score, id)| {
                let entry = self.entries.get(id as usize)?;
                Some(SearchHit {
                    path: self.materialize_path(id),
                    name: entry.name.clone(),
                    size: entry.size,
                    mtime_sec: entry.mtime_sec,
                    is_dir: entry.is_dir,
                    score,
                })
            })
            .collect()
    }

    /// Scoped fuzzy search restricted to paths under `root_prefix` (for instant per-folder search in Files & Rofi).
    #[must_use]
    pub fn search_under(&self, query: &SearchQuery, root_prefix: Option<&Path>) -> Vec<SearchHit> {
        let Some(prefix) = root_prefix else {
            return self.search(query);
        };
        let mut broadened = query.clone();
        broadened.limit = (query.limit * 6).clamp(query.limit, 2_000);
        let hits = self.search(&broadened);
        hits.into_iter()
            .filter(|h| h.path.starts_with(prefix) && h.path != prefix)
            .take(query.limit)
            .collect()
    }

    /// Ultra-fast RAM dump of indexed entries (sorted by mtime descending) for Rofi instant file browsing.
    #[must_use]
    pub fn list_entries(&self, root_prefix: Option<&Path>, limit: usize) -> Vec<SearchHit> {
        let cap = limit.clamp(1, 10_000);
        let mut out: Vec<SearchHit> = Vec::with_capacity(self.entries.len().min(cap * 2));
        for entry in &self.entries {
            if entry.parent.is_none() {
                continue;
            }
            let path = self.materialize_path(entry.id);
            if let Some(prefix) = root_prefix
                && (!path.starts_with(prefix) || path == prefix)
            {
                continue;
            }
            out.push(SearchHit {
                path,
                name: entry.name.clone(),
                size: entry.size,
                mtime_sec: entry.mtime_sec,
                is_dir: entry.is_dir,
                score: 0,
            });
        }
        out.sort_by(|a, b| {
            b.mtime_sec
                .cmp(&a.mtime_sec)
                .then_with(|| a.name.cmp(&b.name))
        });
        out.truncate(cap);
        out
    }

    fn narrow_candidates(&self, query: &SearchQuery) -> Vec<u32> {
        let all_or_ext = || -> Vec<u32> {
            if let Some(ext) = &query.ext_filter {
                self.ext_index.get(ext).cloned().unwrap_or_default()
            } else {
                (0..u32::try_from(self.entries.len()).unwrap_or(0)).collect()
            }
        };
        let bytes = query.raw.as_bytes();
        if bytes.len() < 3 || query.raw.contains(' ') {
            return all_or_ext();
        }
        let mut lists: Vec<&Vec<u32>> = Vec::new();
        for win in bytes.windows(3) {
            let tri = [win[0], win[1], win[2]];
            let Some(posting) = self.trigrams.get(&tri) else {
                // Fall back to full/ext scan so fuzzy subsequence queries (e.g. `mstr` -> `mail_store.rs`) match.
                return all_or_ext();
            };
            lists.push(posting);
        }
        lists.sort_by_key(|l| l.len());
        let mut acc = lists[0].clone();
        for other in &lists[1..] {
            acc = intersect_sorted(&acc, other);
            if acc.is_empty() {
                return all_or_ext();
            }
        }
        acc
    }

    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len()
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }
}

fn intersect_sorted(a: &[u32], b: &[u32]) -> Vec<u32> {
    let mut out = Vec::with_capacity(a.len().min(b.len()));
    let (mut i, mut j) = (0, 0);
    while i < a.len() && j < b.len() {
        match a[i].cmp(&b[j]) {
            std::cmp::Ordering::Less => i += 1,
            std::cmp::Ordering::Greater => j += 1,
            std::cmp::Ordering::Equal => {
                out.push(a[i]);
                i += 1;
                j += 1;
            }
        }
    }
    out
}

fn score_filename(name_lower: &str, needle: &str) -> Option<i32> {
    if needle.is_empty() {
        return Some(10);
    }
    if name_lower == needle {
        return Some(1000);
    }
    if name_lower.starts_with(needle) {
        return Some(800 - i32::try_from(name_lower.len()).unwrap_or(100));
    }
    if let Some(pos) = name_lower.find(needle) {
        return Some(500 - i32::try_from(pos).unwrap_or(100));
    }
    // Multi-token AND match
    if needle.contains(' ') {
        let all_match = needle
            .split_whitespace()
            .all(|part| name_lower.contains(part));
        if all_match {
            return Some(350);
        }
    }
    // Fuzzy ordered subsequence fallback
    let mut chars = needle.chars().peekable();
    for ch in name_lower.chars() {
        if chars.peek() == Some(&ch) {
            chars.next();
        }
    }
    if chars.peek().is_none() {
        Some(150 - i32::try_from(name_lower.len()).unwrap_or(100))
    } else {
        None
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn trigram_and_ext_search_finds_exact_files_instantly() {
        let dir = tempdir().expect("tempdir");
        fs::create_dir_all(dir.path().join("crates/nuka-mail")).expect("mkdir");
        fs::write(
            dir.path().join("crates/nuka-mail/Cargo.toml"),
            "name = \"nuka-mail\"",
        )
        .expect("toml");
        fs::write(
            dir.path().join("crates/nuka-mail/store.rs"),
            "pub struct MailStore;",
        )
        .expect("rs");
        fs::create_dir_all(dir.path().join("target/debug")).expect("ignored dir");
        fs::write(dir.path().join("target/debug/store.rs"), "ignored").expect("ignored file");

        let mut idx = PathIndex::new();
        let stats = idx.index_directory(dir.path());
        assert!(stats.total_entries >= 4);

        let hits = idx.search(&SearchQuery::parse("ext:rs store", 20));
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].name, "store.rs");
        assert!(!hits[0].path.to_string_lossy().contains("target"));
    }
}
