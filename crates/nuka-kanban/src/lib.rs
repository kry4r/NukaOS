//! NukaOS System-Level Kanban Board Engine.
//!
//! Combines local user tasks with live GitHub (`gh`) and GitLab (`glab`) CLI
//! synchronization for Issues, PRs/MRs, Review Requests, and Notifications while
//! strictly distinguishing each item's origin (`Local` | `GitHub` | `GitLab`).

pub mod providers;
pub mod store;

pub use providers::{
    fetch_github_items, fetch_gitlab_items, parse_gh_notifications_json, parse_gh_search_json,
    parse_glab_issues_json, parse_glab_mrs_json, parse_glab_todos_json,
};
pub use store::{
    KanbanBoard, KanbanStore, KanbanTask, ProviderStatus, SyncSummary, TaskColumn, TaskKind,
    TaskPriority, TaskSource,
};

use nuka_core::NukaResult;

/// Synchronize both GitHub (`gh`) and GitLab (`glab`) providers into the local Kanban store.
pub fn sync_all_providers(store: &KanbanStore) -> NukaResult<SyncSummary> {
    let (github_status, github_items) = fetch_github_items();
    let (gitlab_status, gitlab_items) = fetch_gitlab_items();

    let (a1, u1, c1, r1) =
        store.merge_remote_source(TaskSource::GitHub, github_items, github_status.clone())?;
    let (a2, u2, c2, r2) =
        store.merge_remote_source(TaskSource::GitLab, gitlab_items, gitlab_status.clone())?;

    Ok(SyncSummary {
        added: a1 + a2,
        updated: u1 + u2,
        closed: c1 + c2,
        new_reviews: r1 + r2,
        github: github_status,
        gitlab: gitlab_status,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn distinguishes_local_github_and_gitlab_items_and_preserves_manual_moves() {
        let dir = tempdir().unwrap();
        let store = KanbanStore {
            board_path: dir.path().join("board.json"),
        };

        let local = store
            .add_local(
                "Audit memory footprint",
                TaskColumn::Todo,
                TaskPriority::High,
                vec!["core".to_owned()],
            )
            .unwrap();
        assert_eq!(local.source, TaskSource::Local);

        let github_items = parse_gh_search_json(
            r#"[{"number":145,"title":"Merge IPC schema v3","url":"https://github.com/kry4r/NukaOS/pull/145","repository":{"nameWithOwner":"kry4r/NukaOS"},"labels":[{"name":"rust"}]}]"#,
            TaskKind::ReviewRequest,
            TaskColumn::Review,
            TaskPriority::High,
        );
        let gitlab_items = parse_glab_mrs_json(
            r#"[{"iid":88,"project_id":9,"title":"Update blur shader","web_url":"https://gitlab.com/nuka/shell/-/merge_requests/88","references":{"full":"nuka/shell!88"},"labels":["qml"]}]"#,
            TaskKind::ReviewRequest,
            TaskColumn::Review,
            TaskPriority::High,
        );

        let ok_status = ProviderStatus {
            installed: true,
            authenticated: true,
            username: Some("kry4r".to_owned()),
            last_sync_unix: Some(100),
            synced_count: 1,
            error: None,
        };
        let (a1, _, _, r1) = store
            .merge_remote_source(TaskSource::GitHub, github_items.clone(), ok_status.clone())
            .unwrap();
        let (a2, _, _, r2) = store
            .merge_remote_source(TaskSource::GitLab, gitlab_items, ok_status.clone())
            .unwrap();
        assert_eq!((a1, r1, a2, r2), (1, 1, 1, 1));

        let board = store.load().unwrap();
        assert_eq!(board.tasks.len(), 3);
        let github_task = board
            .tasks
            .iter()
            .find(|t| t.source == TaskSource::GitHub)
            .unwrap();
        assert_eq!(github_task.ref_label.as_deref(), Some("#145"));
        let gitlab_task = board
            .tasks
            .iter()
            .find(|t| t.source == TaskSource::GitLab)
            .unwrap();
        assert_eq!(gitlab_task.ref_label.as_deref(), Some("!88"));

        // Move GitHub PR manually -> subsequent sync must respect user_moved
        let gh_id = github_task.id.clone();
        store.move_task(&gh_id, TaskColumn::InProgress).unwrap();
        store
            .merge_remote_source(TaskSource::GitHub, github_items, ok_status)
            .unwrap();
        let reloaded = store.load().unwrap();
        let moved = reloaded.tasks.iter().find(|t| t.id == gh_id).unwrap();
        assert_eq!(moved.column, TaskColumn::InProgress);
    }
}
