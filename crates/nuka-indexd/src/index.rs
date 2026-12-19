use std::cmp::Reverse;
use std::collections::{BinaryHeap, HashMap};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Instant, UNIX_EPOCH};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

pub(crate) const MAX_DEPTH: usize = 14;
pub(crate) const DEFAULT_IGNORED_DIRS: &[&str] = &[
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
    roots: Vec<(PathBuf, u32)>,
    entries: Vec<Node>,
    children: HashMap<u32, Vec<u32>>,
    vacant: Vec<u32>,
    trigrams: HashMap<[u8; 3], Vec<u32>>,
    ext_index: HashMap<String, Vec<u32>>,
}

// Avoid allocating two identical names and a separate extension per indexed file.
// FileEntry remains the public wire type.
#[derive(Debug, Default)]
struct Node {
    parent: Option<u32>,
    name: Box<str>,
    lower: Option<Box<str>>,
    size: u64,
    mtime_sec: i64,
    is_dir: bool,
}

impl Node {
    fn lower(&self) -> &str {
        self.lower.as_deref().unwrap_or(&self.name)
    }

    fn extension(&self) -> Option<&str> {
        if self.is_dir {
            return None;
        }
        Path::new(self.lower()).extension()?.to_str()
    }
}

fn keep_best<T: Ord>(best: &mut BinaryHeap<T>, limit: usize, candidate: T) {
    if best.len() < limit {
        best.push(candidate);
    } else if let Some(mut worst) = best.peek_mut()
        && candidate < *worst
    {
        *worst = candidate;
    }
}

fn add_posting(ids: &mut Vec<u32>, id: u32) {
    if ids.last().is_none_or(|&last| id > last) {
        ids.push(id);
    } else if ids.last() != Some(&id)
        && let Err(pos) = ids.binary_search(&id)
    {
        ids.insert(pos, id);
    }
}

pub(crate) fn modified_secs(meta: &fs::Metadata) -> i64 {
    meta.modified()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .and_then(|d| i64::try_from(d.as_secs()).ok())
        .unwrap_or(0)
}

impl PathIndex {
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Recursively index a root directory with built-in noise exclusions (`.git`, `target`, `node_modules`).
    pub fn index_directory(&mut self, root: &Path) -> IndexStats {
        self.index_watched(root, &mut |_, _| {})
    }

    pub(crate) fn index_watched(
        &mut self,
        root: &Path,
        watch: &mut dyn FnMut(&Path, u32),
    ) -> IndexStats {
        let started = Instant::now();
        let root_id = self.push_entry(None, root, true, 0, 0);
        self.roots.push((root.to_path_buf(), root_id));
        self.walk_dir(root_id, root, 0, watch);
        self.stats(started)
    }

    pub(crate) fn stats(&self, started: Instant) -> IndexStats {
        IndexStats {
            total_entries: self.len(),
            total_trigrams: self.trigrams.len(),
            scan_ms: u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX),
        }
    }

    fn walk_dir(
        &mut self,
        parent_id: u32,
        dir: &Path,
        depth: usize,
        watch: &mut dyn FnMut(&Path, u32),
    ) {
        if depth >= MAX_DEPTH {
            return;
        }
        let Ok(read_dir) = fs::read_dir(dir) else {
            return;
        };
        watch(dir, parent_id);
        for entry in read_dir.flatten() {
            let file_name = entry.file_name();
            let name_str = file_name.to_string_lossy();
            let Ok(meta) = entry.metadata() else {
                continue;
            };
            let is_dir = meta.is_dir();
            if is_dir && DEFAULT_IGNORED_DIRS.contains(&name_str.as_ref()) {
                continue;
            }
            let id = self.push_entry(
                Some(parent_id),
                Path::new(&file_name),
                is_dir,
                meta.len(),
                modified_secs(&meta),
            );
            if is_dir && !meta.file_type().is_symlink() {
                self.walk_dir(id, &entry.path(), depth + 1, watch);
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
        let id = self.vacant.pop().unwrap_or_else(|| {
            let id = u32::try_from(self.entries.len()).expect("index exceeds u32 capacity");
            self.entries.push(Node::default());
            id
        });
        let name = if parent.is_none() {
            path.display().to_string()
        } else {
            path.file_name()
                .map_or_else(String::new, |n| n.to_string_lossy().into_owned())
        };
        let node = Node {
            parent,
            lower: name
                .bytes()
                .any(|b| b.is_ascii_uppercase())
                .then(|| name.to_ascii_lowercase().into_boxed_str()),
            name: name.into_boxed_str(),
            size,
            mtime_sec,
            is_dir,
        };
        for win in node.lower().as_bytes().windows(3) {
            let tri = [win[0], win[1], win[2]];
            add_posting(self.trigrams.entry(tri).or_default(), id);
        }
        if let Some(ext) = node.extension() {
            if let Some(ids) = self.ext_index.get_mut(ext) {
                add_posting(ids, id);
            } else {
                self.ext_index.insert(ext.to_owned(), vec![id]);
            }
        }
        if let Some(parent) = parent {
            self.children.entry(parent).or_default().push(id);
        }
        self.entries[id as usize] = node;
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
            parts.push(node.name.as_ref());
            cur = node.parent;
        }
        parts.reverse();
        let mut out = PathBuf::new();
        for p in parts {
            out.push(p);
        }
        out
    }

    fn child(&self, parent: u32, name: &str) -> Option<u32> {
        self.children
            .get(&parent)?
            .iter()
            .copied()
            .find(|&id| self.entries[id as usize].name.as_ref() == name)
    }

    #[cfg(target_os = "linux")]
    fn fits_removal_budget(&self, id: u32, remaining: &mut usize) -> bool {
        let Some(children) = self.children.get(&id) else {
            return true;
        };
        if children.len() > *remaining {
            return false;
        }
        *remaining -= children.len();
        children
            .iter()
            .all(|&child| self.fits_removal_budget(child, remaining))
    }

    #[cfg(target_os = "linux")]
    fn remove_subtree(&mut self, id: u32) {
        if let Some(children) = self.children.remove(&id) {
            for child in children {
                self.remove_subtree(child);
            }
        }
        let old = std::mem::take(&mut self.entries[id as usize]);
        for win in old.lower().as_bytes().windows(3) {
            drop_posting(&mut self.trigrams, &[win[0], win[1], win[2]], id);
        }
        if let Some(ext) = old.extension() {
            drop_posting(&mut self.ext_index, ext, id);
        }
        self.vacant.push(id);
    }

    /// Apply a prepared change. Directory replacements include their children in parent-first order.
    #[cfg(target_os = "linux")]
    pub(crate) fn update_path(
        &mut self,
        path: &Path,
        meta: Option<&fs::Metadata>,
    ) -> std::io::Result<()> {
        let Some(parent) = self
            .scope(path.parent())
            .and_then(|ids| ids.first().copied())
        else {
            return Ok(());
        };
        let Some(name) = path.file_name() else {
            return Ok(());
        };
        if let Some(id) = self.child(parent, &name.to_string_lossy()) {
            let node = &mut self.entries[id as usize];
            if let Some(meta) = meta
                && !meta.is_dir()
                && !node.is_dir
            {
                node.size = meta.len();
                node.mtime_sec = modified_secs(meta);
                return Ok(());
            }
            // A single MOVED_FROM can invalidate an arbitrarily large tree.
            // Reconcile such moves off-lock instead of editing every posting here.
            if node.is_dir && !self.fits_removal_budget(id, &mut 512) {
                return Err(std::io::Error::other("large subtree removal"));
            }
            self.remove_subtree(id);
            if let Some(children) = self.children.get_mut(&parent) {
                children.retain(|&child| child != id);
            }
        }
        if let Some(meta) = meta {
            self.push_entry(
                Some(parent),
                path,
                meta.is_dir(),
                meta.len(),
                modified_secs(meta),
            );
        }
        Ok(())
    }

    fn scope(&self, prefix: Option<&Path>) -> Option<Vec<u32>> {
        let prefix = prefix?;
        let mut roots = Vec::new();
        for (path, id) in &self.roots {
            if path.starts_with(prefix) {
                roots.push(*id);
            } else if let Ok(rel) = prefix.strip_prefix(path)
                && let Some(id) = rel
                    .iter()
                    .try_fold(*id, |dir, name| self.child(dir, &name.to_string_lossy()))
            {
                roots.push(id);
            }
        }
        Some(roots)
    }

    fn search_scope(&self, prefix: Option<&Path>) -> Option<Vec<u32>> {
        // A request scoped to the indexed home needs no per-entry ancestor walk.
        self.scope(prefix.filter(|p| !self.roots.iter().all(|(root, _)| root.starts_with(p))))
    }

    fn in_scope(&self, node: &Node, roots: Option<&[u32]>) -> bool {
        let Some(roots) = roots else {
            return node.parent.is_some();
        };
        let mut current = node.parent;
        while let Some(id) = current {
            if roots.contains(&id) {
                return true;
            }
            current = self.entries[id as usize].parent;
        }
        false
    }

    fn hit(&self, id: u32, score: i32) -> SearchHit {
        let entry = &self.entries[id as usize];
        SearchHit {
            path: self.materialize_path(id),
            name: entry.name.to_string(),
            size: entry.size,
            mtime_sec: entry.mtime_sec,
            is_dir: entry.is_dir,
            score,
        }
    }

    /// Execute ranked search combining trigram intersection, extension filter, and subsequence scoring.
    #[must_use]
    pub fn search(&self, query: &SearchQuery) -> Vec<SearchHit> {
        self.search_under(query, None)
    }

    /// Scope before ranking so hits elsewhere cannot crowd out matches under this directory.
    #[must_use]
    pub fn search_under(&self, query: &SearchQuery, root_prefix: Option<&Path>) -> Vec<SearchHit> {
        let roots = self.search_scope(root_prefix);
        if roots.as_ref().is_some_and(Vec::is_empty) {
            return Vec::new();
        }
        let mut best = BinaryHeap::new();
        for id in self.narrow_candidates(query) {
            let entry = &self.entries[id as usize];
            if (query.dirs_only && !entry.is_dir)
                || !self.in_scope(entry, roots.as_deref())
                || query
                    .ext_filter
                    .as_ref()
                    .is_some_and(|ext| entry.extension() != Some(ext.as_str()))
            {
                continue;
            }
            if let Some(score) = score_filename(entry.lower(), &query.raw) {
                keep_best(&mut best, query.limit, (Reverse(score), id));
            }
        }
        best.into_sorted_vec()
            .into_iter()
            .map(|(Reverse(score), id)| self.hit(id, score))
            .collect()
    }

    /// Bound scratch memory by the result cap. Construct paths only for the returned rows.
    #[must_use]
    pub fn list_entries(&self, root_prefix: Option<&Path>, limit: usize) -> Vec<SearchHit> {
        let cap = limit.clamp(1, 10_000);
        let roots = self.search_scope(root_prefix);
        if roots.as_ref().is_some_and(Vec::is_empty) {
            return Vec::new();
        }
        let mut best = BinaryHeap::with_capacity(cap);
        for (id, entry) in self.entries.iter().enumerate() {
            if self.in_scope(entry, roots.as_deref()) {
                keep_best(&mut best, cap, (Reverse(entry.mtime_sec), &entry.name, id));
            }
        }
        best.into_sorted_vec()
            .into_iter()
            .map(|(_, _, id)| self.hit(u32::try_from(id).expect("index fits u32"), 0))
            .collect()
    }

    fn narrow_candidates<'a>(&'a self, query: &SearchQuery) -> Box<dyn Iterator<Item = u32> + 'a> {
        let all_or_ext = || -> Box<dyn Iterator<Item = u32> + 'a> {
            if let Some(ext) = &query.ext_filter {
                Box::new(self.ext_index.get(ext).into_iter().flatten().copied())
            } else {
                Box::new(0..u32::try_from(self.entries.len()).unwrap_or(0))
            }
        };
        let bytes = query.raw.as_bytes();
        if bytes.len() < 3 || query.raw.contains(' ') {
            return all_or_ext();
        }
        let mut lists = Vec::new();
        for win in bytes.windows(3) {
            let tri = [win[0], win[1], win[2]];
            let Some(posting) = self.trigrams.get(&tri) else {
                // Fall back to full/ext scan to support fuzzy subsequences.
                return all_or_ext();
            };
            lists.push(posting);
        }
        lists.sort_unstable_by_key(|ids| ids.len());
        if lists.len() == 1 {
            return Box::new(lists[0].iter().copied());
        }
        let mut acc = intersect_sorted(lists[0], lists[1]);
        for other in &lists[2..] {
            if acc.is_empty() {
                break;
            }
            acc = intersect_sorted(&acc, other);
        }
        if acc.is_empty() {
            all_or_ext()
        } else {
            Box::new(acc.into_iter())
        }
    }
    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len() - self.vacant.len()
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }
}

#[cfg(target_os = "linux")]
fn drop_posting<
    K: std::hash::Hash + Eq + std::borrow::Borrow<Q>,
    Q: ?Sized + std::hash::Hash + Eq,
>(
    postings: &mut HashMap<K, Vec<u32>>,
    key: &Q,
    id: u32,
) {
    if let Some(ids) = postings.get_mut(key)
        && let Ok(pos) = ids.binary_search(&id)
    {
        ids.remove(pos);
        if ids.is_empty() {
            postings.remove(key);
        }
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
    fn scope_precedes_ranking_and_bounded_list_preserves_order() {
        let mut index = PathIndex::new();
        let root = Path::new("root");
        let root_id = index.push_entry(None, root, true, 0, 0);
        index.roots.push((root.to_owned(), root_id));
        for n in 0..100 {
            index.push_entry(Some(root_id), Path::new("report.md"), false, 1, n);
        }
        let scope = index.push_entry(Some(root_id), Path::new("scope"), true, 0, 1);
        for name in ["z.md", "b.md", "a.md", "my-report.MD"] {
            index.push_entry(Some(scope), Path::new(name), false, 7, 10);
        }
        let dir = root.join("scope");
        let scoped = index.search_under(&SearchQuery::parse("ext:md report", 1), Some(&dir));
        assert_eq!(scoped[0].path, dir.join("my-report.MD"));
        let list = index.list_entries(Some(&dir), 2);
        assert_eq!(list.len(), 2);
        assert_eq!(list[0].name, "a.md");
        assert_eq!(list[1].name, "b.md");
        assert_eq!(index.list_entries(None, 1)[0].mtime_sec, 99);
        assert_eq!(index.list_entries(Some(&root.join("missing")), 1), []);
    }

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
