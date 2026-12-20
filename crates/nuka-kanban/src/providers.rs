use std::process::{Command, Stdio};

use serde_json::Value;

use crate::store::{
    KanbanTask, ProviderStatus, TaskColumn, TaskKind, TaskPriority, TaskSource, now_unix,
};

/// Fetch assigned issues, authored PRs, review-requested PRs, and participating notifications via `gh` CLI.
#[must_use]
pub fn fetch_github_items() -> (ProviderStatus, Vec<KanbanTask>) {
    let mut status = ProviderStatus::default();
    let Some(auth_out) = run_cli("gh", &["auth", "status"]) else {
        return (status, Vec::new());
    };
    status.installed = true;

    let combined = format!(
        "{}\n{}",
        String::from_utf8_lossy(&auth_out.stdout),
        String::from_utf8_lossy(&auth_out.stderr)
    );
    if !auth_out.status.success() {
        status.error = Some("gh not authenticated (run `gh auth login`)".to_owned());
        return (status, Vec::new());
    }
    status.authenticated = true;
    status.username = extract_gh_username(&combined);

    let mut items = Vec::new();

    // 1. PRs requesting my review -> directly in Review column with High priority
    if let Some(json) = run_cli_stdout(
        "gh",
        &[
            "search",
            "prs",
            "--review-requested=@me",
            "--state=open",
            "--limit=30",
            "--json",
            "number,title,url,repository,labels",
        ],
    ) {
        items.extend(parse_gh_search_json(
            &json,
            TaskKind::ReviewRequest,
            TaskColumn::Review,
            TaskPriority::High,
        ));
    }

    // 2. My authored open PRs -> InProgress
    if let Some(json) = run_cli_stdout(
        "gh",
        &[
            "search",
            "prs",
            "--author=@me",
            "--state=open",
            "--limit=30",
            "--json",
            "number,title,url,repository,labels",
        ],
    ) {
        items.extend(parse_gh_search_json(
            &json,
            TaskKind::PullRequest,
            TaskColumn::InProgress,
            TaskPriority::Normal,
        ));
    }

    // 3. Open issues assigned to me -> Todo
    if let Some(json) = run_cli_stdout(
        "gh",
        &[
            "search",
            "issues",
            "--assignee=@me",
            "--state=open",
            "--limit=30",
            "--json",
            "number,title,url,repository,labels",
        ],
    ) {
        items.extend(parse_gh_search_json(
            &json,
            TaskKind::Issue,
            TaskColumn::Todo,
            TaskPriority::Normal,
        ));
    }

    // 4. Participating unread notifications (review_requested / assign / mention)
    if let Some(json) = run_cli_stdout(
        "gh",
        &["api", "notifications?participating=true&per_page=30"],
    ) {
        items.extend(parse_gh_notifications_json(&json));
    }

    status.last_sync_unix = Some(now_unix());
    status.synced_count = items.len();
    (status, items)
}

/// Fetch assigned issues, MRs, reviewer MRs, and pending To-Dos via `glab` CLI.
#[must_use]
pub fn fetch_gitlab_items() -> (ProviderStatus, Vec<KanbanTask>) {
    let mut status = ProviderStatus::default();
    let Some(auth_out) = run_cli("glab", &["auth", "status"]) else {
        return (status, Vec::new());
    };
    status.installed = true;
    if !auth_out.status.success() {
        status.error = Some("glab not authenticated (run `glab auth login`)".to_owned());
        return (status, Vec::new());
    }
    status.authenticated = true;

    let username = run_cli_stdout("glab", &["api", "user"]).and_then(|raw| {
        serde_json::from_str::<Value>(&raw)
            .ok()
            .and_then(|v| v.get("username").and_then(Value::as_str).map(str::to_owned))
    });
    status.username.clone_from(&username);

    let mut items = Vec::new();

    // 1. MRs where I am requested as reviewer -> Review column
    if let Some(ref user) = username {
        let ep = format!("merge_requests?reviewer_username={user}&state=opened&per_page=30");
        if let Some(json) = run_cli_stdout("glab", &["api", &ep]) {
            items.extend(parse_glab_mrs_json(
                &json,
                TaskKind::ReviewRequest,
                TaskColumn::Review,
                TaskPriority::High,
            ));
        }
    }

    // 2. My assigned open MRs -> InProgress
    if let Some(json) = run_cli_stdout(
        "glab",
        &[
            "api",
            "merge_requests?scope=assigned_to_me&state=opened&per_page=30",
        ],
    ) {
        items.extend(parse_glab_mrs_json(
            &json,
            TaskKind::MergeRequest,
            TaskColumn::InProgress,
            TaskPriority::Normal,
        ));
    }

    // 3. My assigned open Issues -> Todo
    if let Some(json) = run_cli_stdout(
        "glab",
        &[
            "api",
            "issues?scope=assigned_to_me&state=opened&per_page=30",
        ],
    ) {
        items.extend(parse_glab_issues_json(&json));
    }

    // 4. Pending GitLab To-Dos (review requests, mentions, pipeline failures)
    if let Some(json) = run_cli_stdout("glab", &["api", "todos?state=pending&per_page=30"]) {
        items.extend(parse_glab_todos_json(&json));
    }

    status.last_sync_unix = Some(now_unix());
    status.synced_count = items.len();
    (status, items)
}

#[must_use]
pub fn parse_gh_search_json(
    raw: &str,
    kind: TaskKind,
    column: TaskColumn,
    priority: TaskPriority,
) -> Vec<KanbanTask> {
    let Ok(arr) = serde_json::from_str::<Vec<Value>>(raw) else {
        return Vec::new();
    };
    let now = now_unix();
    let mut out = Vec::new();
    for v in arr {
        let Some(title) = v.get("title").and_then(Value::as_str) else {
            continue;
        };
        let number = v.get("number").and_then(Value::as_u64).unwrap_or(0);
        let repo = v
            .get("repository")
            .and_then(|r| {
                r.get("nameWithOwner")
                    .or_else(|| r.get("name"))
                    .and_then(Value::as_str)
            })
            .map(str::to_owned);
        let url = v.get("url").and_then(Value::as_str).map(str::to_owned);
        let tags = v
            .get("labels")
            .and_then(Value::as_array)
            .map(|ls| {
                ls.iter()
                    .filter_map(|l| l.get("name").and_then(Value::as_str).map(str::to_owned))
                    .take(3)
                    .collect()
            })
            .unwrap_or_default();
        let ext = format!("gh:{}:{number}", repo.as_deref().unwrap_or("unknown"));
        out.push(KanbanTask {
            id: ext.replace(['/', ':'], "-"),
            title: title.trim().to_owned(),
            source: TaskSource::GitHub,
            kind,
            column,
            priority,
            repo,
            ref_label: (number > 0).then(|| format!("#{number}")),
            url,
            external_id: Some(ext),
            tags,
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        });
    }
    out
}

#[must_use]
pub fn parse_gh_notifications_json(raw: &str) -> Vec<KanbanTask> {
    let Ok(arr) = serde_json::from_str::<Vec<Value>>(raw) else {
        return Vec::new();
    };
    let now = now_unix();
    let mut out = Vec::new();
    for v in arr {
        let reason = v.get("reason").and_then(Value::as_str).unwrap_or("");
        if !matches!(reason, "review_requested" | "assign" | "mention" | "author") {
            continue;
        }
        let Some(title) = v
            .get("subject")
            .and_then(|s| s.get("title"))
            .and_then(Value::as_str)
        else {
            continue;
        };
        let repo = v
            .get("repository")
            .and_then(|r| r.get("full_name"))
            .and_then(Value::as_str)
            .map(str::to_owned);
        let notif_id = v.get("id").and_then(Value::as_str).unwrap_or("0");
        let is_review = reason == "review_requested";
        let ext = format!("gh-notif:{notif_id}");
        out.push(KanbanTask {
            id: format!("gh-n-{notif_id}"),
            title: title.trim().to_owned(),
            source: TaskSource::GitHub,
            kind: if is_review {
                TaskKind::ReviewRequest
            } else {
                TaskKind::Notification
            },
            column: if is_review {
                TaskColumn::Review
            } else {
                TaskColumn::Todo
            },
            priority: if is_review {
                TaskPriority::High
            } else {
                TaskPriority::Normal
            },
            repo,
            ref_label: Some(reason.replace('_', " ")),
            url: v
                .get("repository")
                .and_then(|r| r.get("html_url"))
                .and_then(Value::as_str)
                .map(str::to_owned),
            external_id: Some(ext),
            tags: vec![reason.to_owned()],
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        });
    }
    out
}

#[must_use]
pub fn parse_glab_mrs_json(
    raw: &str,
    kind: TaskKind,
    column: TaskColumn,
    priority: TaskPriority,
) -> Vec<KanbanTask> {
    let Ok(arr) = serde_json::from_str::<Vec<Value>>(raw) else {
        return Vec::new();
    };
    let now = now_unix();
    let mut out = Vec::new();
    for v in arr {
        let Some(title) = v.get("title").and_then(Value::as_str) else {
            continue;
        };
        let iid = v.get("iid").and_then(Value::as_u64).unwrap_or(0);
        let project_id = v.get("project_id").and_then(Value::as_u64).unwrap_or(0);
        let repo = v
            .get("references")
            .and_then(|r| r.get("full"))
            .and_then(Value::as_str)
            .and_then(|s| s.split('!').next())
            .map(str::to_owned);
        let url = v.get("web_url").and_then(Value::as_str).map(str::to_owned);
        let ext = format!("gl:mr:{project_id}:{iid}");
        out.push(KanbanTask {
            id: format!("gl-mr-{project_id}-{iid}"),
            title: title.trim().to_owned(),
            source: TaskSource::GitLab,
            kind,
            column,
            priority,
            repo,
            ref_label: (iid > 0).then(|| format!("!{iid}")),
            url,
            external_id: Some(ext),
            tags: extract_str_array(v.get("labels")),
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        });
    }
    out
}

#[must_use]
pub fn parse_glab_issues_json(raw: &str) -> Vec<KanbanTask> {
    let Ok(arr) = serde_json::from_str::<Vec<Value>>(raw) else {
        return Vec::new();
    };
    let now = now_unix();
    let mut out = Vec::new();
    for v in arr {
        let Some(title) = v.get("title").and_then(Value::as_str) else {
            continue;
        };
        let iid = v.get("iid").and_then(Value::as_u64).unwrap_or(0);
        let project_id = v.get("project_id").and_then(Value::as_u64).unwrap_or(0);
        let repo = v
            .get("references")
            .and_then(|r| r.get("full"))
            .and_then(Value::as_str)
            .and_then(|s| s.split('#').next())
            .map(str::to_owned);
        let url = v.get("web_url").and_then(Value::as_str).map(str::to_owned);
        let ext = format!("gl:issue:{project_id}:{iid}");
        out.push(KanbanTask {
            id: format!("gl-issue-{project_id}-{iid}"),
            title: title.trim().to_owned(),
            source: TaskSource::GitLab,
            kind: TaskKind::Issue,
            column: TaskColumn::Todo,
            priority: TaskPriority::Normal,
            repo,
            ref_label: (iid > 0).then(|| format!("#{iid}")),
            url,
            external_id: Some(ext),
            tags: extract_str_array(v.get("labels")),
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        });
    }
    out
}

#[must_use]
pub fn parse_glab_todos_json(raw: &str) -> Vec<KanbanTask> {
    let Ok(arr) = serde_json::from_str::<Vec<Value>>(raw) else {
        return Vec::new();
    };
    let now = now_unix();
    let mut out = Vec::new();
    for v in arr {
        let todo_id = v.get("id").and_then(Value::as_u64).unwrap_or(0);
        let action = v.get("action_name").and_then(Value::as_str).unwrap_or("");
        let title = v
            .get("target")
            .and_then(|t| t.get("title"))
            .and_then(Value::as_str)
            .or_else(|| v.get("body").and_then(Value::as_str))
            .unwrap_or("GitLab To-Do");
        let repo = v
            .get("project")
            .and_then(|p| p.get("path_with_namespace"))
            .and_then(Value::as_str)
            .map(str::to_owned);
        let url = v
            .get("target_url")
            .and_then(Value::as_str)
            .map(str::to_owned);
        let is_review = action == "review_requested";
        let ext = format!("gl:todo:{todo_id}");
        out.push(KanbanTask {
            id: format!("gl-todo-{todo_id}"),
            title: title.trim().to_owned(),
            source: TaskSource::GitLab,
            kind: if is_review {
                TaskKind::ReviewRequest
            } else {
                TaskKind::Notification
            },
            column: if is_review {
                TaskColumn::Review
            } else {
                TaskColumn::Todo
            },
            priority: if is_review {
                TaskPriority::High
            } else {
                TaskPriority::Normal
            },
            repo,
            ref_label: Some(action.replace('_', " ")),
            url,
            external_id: Some(ext),
            tags: vec![action.to_owned()],
            user_moved: false,
            created_unix: now,
            updated_unix: now,
        });
    }
    out
}

fn extract_str_array(val: Option<&Value>) -> Vec<String> {
    val.and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .take(3)
                .collect()
        })
        .unwrap_or_default()
}

fn extract_gh_username(output: &str) -> Option<String> {
    for line in output.lines() {
        if let Some(pos) = line.find("account ") {
            let rest = &line[pos + "account ".len()..];
            if let Some(user) = rest.split_whitespace().next() {
                return Some(user.trim_matches(|c| c == '(' || c == ')').to_owned());
            }
        }
    }
    None
}

fn run_cli(program: &str, args: &[&str]) -> Option<std::process::Output> {
    Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .ok()
}

fn run_cli_stdout(program: &str, args: &[&str]) -> Option<String> {
    let out = run_cli(program, args)?;
    if !out.status.success() {
        return None;
    }
    Some(String::from_utf8_lossy(&out.stdout).into_owned())
}
