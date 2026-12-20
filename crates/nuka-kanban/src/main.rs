use std::process::{Command as ProcCommand, ExitCode, Stdio};

use clap::{Parser, Subcommand};
use nuka_kanban::{KanbanStore, TaskColumn, TaskPriority, TaskSource, sync_all_providers};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-kanban",
    version,
    about = "NukaOS system-level Kanban board (Local + GitHub gh + GitLab glab)"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List tasks (optionally filtered by source or column).
    List {
        #[arg(long, value_enum)]
        source: Option<TaskSource>,
        #[arg(long, value_enum)]
        column: Option<TaskColumn>,
        #[arg(long)]
        json: bool,
    },
    /// Add a user-created local task.
    Add {
        title: String,
        #[arg(long, value_enum, default_value_t = TaskColumn::Todo)]
        column: TaskColumn,
        #[arg(long, value_enum, default_value_t = TaskPriority::Normal)]
        priority: TaskPriority,
        #[arg(long)]
        tag: Vec<String>,
        #[arg(long)]
        json: bool,
    },
    /// Move a task to another column (`todo`, `in_progress`, `review`, `done`).
    Move {
        id: String,
        #[arg(value_enum)]
        column: TaskColumn,
        #[arg(long)]
        json: bool,
    },
    /// Delete a task by ID.
    Delete { id: String },
    /// Sync GitHub (`gh`) & GitLab (`glab`) issues, PRs/MRs, review requests & notifications.
    Sync {
        #[arg(long)]
        json: bool,
    },
    /// Open external GitHub/GitLab URL for a task via `xdg-open`.
    Open { id: String },
    /// Show compact Kanban counts and provider statuses.
    Status {
        #[arg(long)]
        json: bool,
    },
}

#[allow(clippy::too_many_lines)]
fn main() -> ExitCode {
    let cli = Cli::parse();
    let store = KanbanStore::standard();

    let res: Result<(), String> = match cli.command {
        Command::List {
            source,
            column,
            json,
        } => store.load().map_err(|e| e.to_string()).and_then(|mut board| {
            if let Some(src) = source {
                board.tasks.retain(|t| t.source == src);
            }
            if let Some(col) = column {
                board.tasks.retain(|t| t.column == col);
            }
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&board).map_err(|e| e.to_string())?
                );
            } else {
                for t in &board.tasks {
                    println!(
                        "{:<18} [{:?}/{:?}] {:<8} {}",
                        t.id,
                        t.source,
                        t.column,
                        t.ref_label.as_deref().unwrap_or("-"),
                        t.title
                    );
                }
            }
            Ok(())
        }),
        Command::Add {
            title,
            column,
            priority,
            tag,
            json,
        } => store
            .add_local(&title, column, priority, tag)
            .map_err(|e| e.to_string())
            .and_then(|task| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&task).map_err(|e| e.to_string())?
                    );
                } else {
                    println!("[OK] Added {} ({})", task.id, task.title);
                }
                Ok(())
            }),
        Command::Move { id, column, json } => store
            .move_task(&id, column)
            .map_err(|e| e.to_string())
            .and_then(|task| {
                if column == TaskColumn::Done {
                    let _ = ProcCommand::new("nuka-sound")
                        .arg("kanban-complete")
                        .stdin(Stdio::null())
                        .stdout(Stdio::null())
                        .stderr(Stdio::null())
                        .spawn();
                }
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&task).map_err(|e| e.to_string())?
                    );
                } else {
                    println!("[OK] Moved {} -> {:?}", task.id, task.column);
                }
                Ok(())
            }),
        Command::Delete { id } => store.delete_task(&id).map_err(|e| e.to_string()),
        Command::Sync { json } => sync_all_providers(&store)
            .map_err(|e| e.to_string())
            .and_then(|summary| {
                if summary.new_reviews > 0 {
                    let _ = ProcCommand::new("nuka-sound")
                        .arg("notify-important")
                        .stdin(Stdio::null())
                        .stdout(Stdio::null())
                        .stderr(Stdio::null())
                        .spawn();
                }
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&summary).map_err(|e| e.to_string())?
                    );
                } else {
                    println!(
                        "[OK] Synced (+{} ~{} done:{} new_reviews:{}) gh={} glab={}",
                        summary.added,
                        summary.updated,
                        summary.closed,
                        summary.new_reviews,
                        summary.github.authenticated,
                        summary.gitlab.authenticated
                    );
                }
                Ok(())
            }),
        Command::Open { id } => store.load().map_err(|e| e.to_string()).and_then(|board| {
            let task = board
                .tasks
                .iter()
                .find(|t| t.id == id)
                .ok_or_else(|| format!("task '{id}' not found"))?;
            let url = task
                .url
                .as_deref()
                .ok_or_else(|| format!("task '{id}' has no external URL"))?;
            let _ = ProcCommand::new("xdg-open")
                .arg(url)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            Ok(())
        }),
        Command::Status { json } => store.load().map_err(|e| e.to_string()).and_then(|board| {
            let open_total = board
                .tasks
                .iter()
                .filter(|t| t.column != TaskColumn::Done)
                .count();
            let review_count = board
                .tasks
                .iter()
                .filter(|t| t.column == TaskColumn::Review)
                .count();
            let local_count = board
                .tasks
                .iter()
                .filter(|t| t.source == TaskSource::Local && t.column != TaskColumn::Done)
                .count();
            let github_count = board
                .tasks
                .iter()
                .filter(|t| t.source == TaskSource::GitHub && t.column != TaskColumn::Done)
                .count();
            let gitlab_count = board
                .tasks
                .iter()
                .filter(|t| t.source == TaskSource::GitLab && t.column != TaskColumn::Done)
                .count();
            let payload = serde_json::json!({
                "open_total": open_total,
                "review_count": review_count,
                "local_count": local_count,
                "github_count": github_count,
                "gitlab_count": gitlab_count,
                "github": board.github,
                "gitlab": board.gitlab,
            });
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&payload).map_err(|e| e.to_string())?
                );
            } else {
                println!(
                    "open={open_total} review={review_count} local={local_count} gh={github_count} glab={gitlab_count}"
                );
            }
            Ok(())
        }),
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => {
            eprintln!("nuka-kanban: {msg}");
            ExitCode::FAILURE
        }
    }
}
