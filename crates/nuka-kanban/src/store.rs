use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use clap::ValueEnum;
use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

/// Strict origin discriminator: Local user-created vs GitHub CLI vs GitLab CLI.
#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum TaskSource {
    Local,
    GitHub,
    GitLab,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum TaskKind {
    Task,
    Issue,
    PullRequest,
    MergeRequest,
    ReviewRequest,
    Notification,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum TaskColumn {
    Todo,
    InProgress,
    Review,
    Done,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum TaskPriority {
    Low,
    Normal,
    High,
    Urgent,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProviderStatus {
    pub installed: bool,
    pub authenticated: bool,
    pub username: Option<String>,
    pub last_sync_unix: Option<u64>,
    pub synced_count: usize,
    pub error: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct KanbanTask {
    pub id: String,
    pub title: String,
    pub source: TaskSource,
    pub kind: TaskKind,
    pub column: TaskColumn,
    pub priority: TaskPriority,
    #[serde(default)]
    pub repo: Option<String>,
    /// Short display reference such as `#142` (GitHub) or `!88` (GitLab).
    #[serde(default)]
    pub ref_label: Option<String>,
    #[serde(default)]
    pub url: Option<String>,
    #[serde(default)]
    pub external_id: Option<String>,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default)]
    pub user_moved: bool,
    pub created_unix: u64,
    pub updated_unix: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct KanbanBoard {
    pub schema_version: u16,
    pub next_local_seq: u64,
    pub github: ProviderStatus,
    pub gitlab: ProviderStatus,
    pub tasks: Vec<KanbanTask>,
}

impl Default for KanbanBoard {
    fn default() -> Self {
        Self {
            schema_version: 1,
            next_local_seq: 1,
            github: ProviderStatus::default(),
            gitlab: ProviderStatus::default(),
            tasks: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct SyncSummary {
    pub added: usize,
    pub updated: usize,
    pub closed: usize,
    pub new_reviews: usize,
    pub github: ProviderStatus,
    pub gitlab: ProviderStatus,
}

#[derive(Debug, Clone)]
pub struct KanbanStore {
    pub board_path: PathBuf,
}

impl KanbanStore {
    #[must_use]
    pub fn standard() -> Self {
        let data = dirs::data_local_dir()
            .unwrap_or_else(|| NukaPaths::home_dir().join(".local/share"))
            .join("nuka")
            .join("kanban");
        Self {
            board_path: data.join("board.json"),
        }
    }

    pub fn load(&self) -> NukaResult<KanbanBoard> {
        if !self.board_path.is_file() {
            return Ok(KanbanBoard::default());
        }
        let raw = fs::read_to_string(&self.board_path)?;
        serde_json::from_str(&raw).map_err(|e| NukaError::ValidationFailed(e.to_string()))
    }

    pub fn save(&self, board: &KanbanBoard) -> NukaResult<()> {
        let parent = self
            .board_path
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."));
        fs::create_dir_all(parent)?;
        let json = serde_json::to_string_pretty(board)?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        tmp.write_all(json.as_bytes())?;
        tmp.write_all(b"\n")?;
        tmp.as_file().sync_all()?;
        tmp.persist(&self.board_path).map_err(|e| {
            NukaError::Io(format!(
                "persist '{}': {}",
                self.board_path.display(),
                e.error
            ))
        })?;
        Ok(())
    }

    /// Add a user-created local task (`source = TaskSource::Local`).
    pub fn add_local(
        &self,
        title: &str,
        column: TaskColumn,
        priority: TaskPriority,
        tags: Vec<String>,
    ) -> NukaResult<KanbanTask> {
        let trimmed = title.trim();
        if trimmed.is_empty() {
            return Err(NukaError::ValidationFailed(
                "task title cannot be empty".to_owned(),
            ));
        }
        let mut board = self.load()?;
        let seq = board.next_local_seq;
        board.next_local_seq += 1;
        let now = now_unix();
        let task = KanbanTask {
            id: format!("local-{seq}"),
            title: trimmed.to_owned(),
            source: TaskSource::Local,
            kind: TaskKind::Task,
            column,
            priority,
            repo: None,
            ref_label: None,
            url: None,
            external_id: None,
            tags,
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        };
        board.tasks.insert(0, task.clone());
        self.save(&board)?;
        Ok(task)
    }

    pub fn move_task(&self, id: &str, column: TaskColumn) -> NukaResult<KanbanTask> {
        let mut board = self.load()?;
        let task = board
            .tasks
            .iter_mut()
            .find(|t| t.id == id)
            .ok_or_else(|| NukaError::ValidationFailed(format!("task '{id}' not found")))?;
        task.column = column;
        task.user_moved = true;
        task.updated_unix = now_unix();
        let cloned = task.clone();
        self.save(&board)?;
        Ok(cloned)
    }

    pub fn delete_task(&self, id: &str) -> NukaResult<()> {
        let mut board = self.load()?;
        let before = board.tasks.len();
        board.tasks.retain(|t| t.id != id);
        if board.tasks.len() == before {
            return Err(NukaError::ValidationFailed(format!(
                "task '{id}' not found"
            )));
        }
        self.save(&board)
    }

    /// Merge freshly fetched remote items for `source` while preserving user manual moves
    /// and never touching local tasks or other providers' tasks.
    pub fn merge_remote_source(
        &self,
        source: TaskSource,
        incoming: Vec<KanbanTask>,
        provider_status: ProviderStatus,
    ) -> NukaResult<(usize, usize, usize, usize)> {
        let mut board = self.load()?;
        let mut existing_by_ext: BTreeMap<String, usize> = BTreeMap::new();
        for (idx, t) in board.tasks.iter().enumerate() {
            if t.source == source
                && let Some(ext) = &t.external_id
            {
                existing_by_ext.insert(ext.clone(), idx);
            }
        }

        let mut seen_ext: BTreeSet<String> = BTreeSet::new();
        let mut added = 0usize;
        let mut updated = 0usize;
        let mut new_reviews = 0usize;

        for mut item in incoming {
            let Some(ext_id) = item.external_id.clone() else {
                continue;
            };
            if !seen_ext.insert(ext_id.clone()) {
                continue;
            }
            if let Some(&idx) = existing_by_ext.get(&ext_id) {
                let existing = &mut board.tasks[idx];
                existing.title = item.title;
                existing.repo = item.repo;
                existing.ref_label = item.ref_label;
                existing.url = item.url;
                existing.tags = item.tags;
                existing.kind = item.kind;
                existing.updated_unix = now_unix();
                if !existing.user_moved {
                    existing.column = item.column;
                }
                updated += 1;
            } else {
                if item.kind == TaskKind::ReviewRequest {
                    new_reviews += 1;
                }
                item.updated_unix = now_unix();
                board.tasks.push(item);
                added += 1;
            }
        }

        // Auto-complete previously synced items that are no longer open remotely
        let mut closed = 0usize;
        if provider_status.authenticated && provider_status.error.is_none() {
            for t in &mut board.tasks {
                if t.source == source
                    && t.column != TaskColumn::Done
                    && let Some(ext) = &t.external_id
                    && !seen_ext.contains(ext)
                {
                    t.column = TaskColumn::Done;
                    t.updated_unix = now_unix();
                    closed += 1;
                }
            }
        }

        match source {
            TaskSource::GitHub => board.github = provider_status,
            TaskSource::GitLab => board.gitlab = provider_status,
            TaskSource::Local => {}
        }

        self.save(&board)?;
        Ok((added, updated, closed, new_reviews))
    }
}

#[must_use]
pub fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}
