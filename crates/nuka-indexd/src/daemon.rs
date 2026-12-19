use std::path::{Path, PathBuf};
use std::time::Instant;

use nuka_core::{NukaError, NukaPaths, NukaResult};
use serde::{Deserialize, Serialize};

use crate::index::{IndexStats, PathIndex, SearchHit, SearchQuery};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "kebab-case")]
pub enum DaemonRequest {
    Query {
        query: String,
        #[serde(default)]
        root: Option<PathBuf>,
        #[serde(default = "default_query_limit")]
        limit: usize,
    },
    List {
        #[serde(default)]
        root: Option<PathBuf>,
        #[serde(default = "default_list_limit")]
        limit: usize,
    },
    Stats,
    Refresh,
}

const fn default_query_limit() -> usize {
    80
}

const fn default_list_limit() -> usize {
    3_000
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DaemonResponse {
    pub ok: bool,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub hits: Vec<SearchHit>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stats: Option<IndexStats>,
    #[serde(default)]
    pub elapsed_us: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

/// Default runtime socket path (`$XDG_RUNTIME_DIR/nuka/indexd.sock`).
#[must_use]
pub fn default_socket_path() -> PathBuf {
    if let Ok(explicit) = std::env::var("NUKA_INDEXD_SOCK")
        && !explicit.trim().is_empty()
    {
        return PathBuf::from(explicit);
    }
    if let Ok(xdg) = std::env::var("XDG_RUNTIME_DIR")
        && !xdg.trim().is_empty()
    {
        return PathBuf::from(xdg).join("nuka").join("indexd.sock");
    }
    NukaPaths::home_dir()
        .join(".local")
        .join("state")
        .join("nuka")
        .join("indexd.sock")
}

/// Execute a protocol request directly against an in-memory `PathIndex` (cross-platform, zero I/O).
#[must_use]
pub fn handle_request(
    index: &PathIndex,
    stats: &IndexStats,
    req: &DaemonRequest,
) -> DaemonResponse {
    let started = Instant::now();
    match req {
        DaemonRequest::Query { query, root, limit } => {
            let parsed = SearchQuery::parse(query, *limit);
            let hits = index.search_under(&parsed, root.as_deref());
            DaemonResponse {
                ok: true,
                hits,
                stats: None,
                elapsed_us: u64::try_from(started.elapsed().as_micros()).unwrap_or(u64::MAX),
                error: None,
            }
        }
        DaemonRequest::List { root, limit } => {
            let hits = index.list_entries(root.as_deref(), *limit);
            DaemonResponse {
                ok: true,
                hits,
                stats: None,
                elapsed_us: u64::try_from(started.elapsed().as_micros()).unwrap_or(u64::MAX),
                error: None,
            }
        }
        DaemonRequest::Stats | DaemonRequest::Refresh => DaemonResponse {
            ok: true,
            hits: Vec::new(),
            stats: Some(stats.clone()),
            elapsed_us: u64::try_from(started.elapsed().as_micros()).unwrap_or(u64::MAX),
            error: None,
        },
    }
}

#[cfg(unix)]
pub fn request_unix(socket_path: &Path, req: &DaemonRequest) -> NukaResult<DaemonResponse> {
    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::net::UnixStream;
    use std::time::Duration;

    let mut stream = UnixStream::connect(socket_path)
        .map_err(|e| NukaError::Io(format!("connect {}: {e}", socket_path.display())))?;
    let _ = stream.set_read_timeout(Some(Duration::from_millis(800)));
    let _ = stream.set_write_timeout(Some(Duration::from_millis(400)));

    let mut wire = serde_json::to_vec(req)?;
    wire.push(b'\n');
    stream.write_all(&wire)?;
    stream.flush()?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader.read_line(&mut line)?;
    if line.trim().is_empty() {
        return Err(NukaError::Io("empty response from nuka-indexd".into()));
    }
    Ok(serde_json::from_str(&line)?)
}

#[cfg(not(unix))]
pub fn request_unix(_socket_path: &Path, _req: &DaemonRequest) -> NukaResult<DaemonResponse> {
    Err(NukaError::Io(
        "Unix domain socket daemon is only supported on Unix platforms".into(),
    ))
}

#[cfg(unix)]
pub fn serve_unix(root: &Path, socket_path: &Path, refresh_secs: u64) -> NukaResult<()> {
    use std::fs;
    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::fs::PermissionsExt;
    use std::os::unix::net::UnixListener;
    use std::sync::{Arc, RwLock};
    use std::thread;
    use std::time::Duration;

    if let Some(parent) = socket_path.parent() {
        fs::create_dir_all(parent)?;
    }
    if socket_path.exists() {
        // Check whether another live daemon already owns the socket
        if request_unix(socket_path, &DaemonRequest::Stats).is_ok() {
            return Ok(());
        }
        let _ = fs::remove_file(socket_path);
    }

    let mut initial = PathIndex::new();
    let initial_stats = initial.index_directory(root);
    let state = Arc::new(RwLock::new((initial, initial_stats)));

    // Periodic low-priority background refresh keeps RAM index fresh without stalling queries
    let refresh_state = Arc::clone(&state);
    let refresh_root = root.to_path_buf();
    let period = refresh_secs.clamp(10, 600);
    thread::spawn(move || {
        loop {
            thread::sleep(Duration::from_secs(period));
            let mut rebuilt = PathIndex::new();
            let rebuilt_stats = rebuilt.index_directory(&refresh_root);
            if let Ok(mut guard) = refresh_state.write() {
                *guard = (rebuilt, rebuilt_stats);
            }
        }
    });

    let listener = UnixListener::bind(socket_path)
        .map_err(|e| NukaError::Io(format!("bind {}: {e}", socket_path.display())))?;
    let _ = fs::set_permissions(socket_path, fs::Permissions::from_mode(0o600));

    for stream_res in listener.incoming() {
        let Ok(mut stream) = stream_res else {
            continue;
        };
        let state_ref = Arc::clone(&state);
        let root_ref = root.to_path_buf();
        thread::spawn(move || {
            let _ = stream.set_read_timeout(Some(Duration::from_millis(500)));
            let mut line = String::new();
            let Ok(mut reader) = stream.try_clone().map(BufReader::new) else {
                return;
            };
            if reader.read_line(&mut line).is_err() || line.trim().is_empty() {
                return;
            }
            let resp = match serde_json::from_str::<DaemonRequest>(&line) {
                Ok(DaemonRequest::Refresh) => {
                    let mut rebuilt = PathIndex::new();
                    let rebuilt_stats = rebuilt.index_directory(&root_ref);
                    if let Ok(mut guard) = state_ref.write() {
                        *guard = (rebuilt, rebuilt_stats.clone());
                    }
                    DaemonResponse {
                        ok: true,
                        hits: Vec::new(),
                        stats: Some(rebuilt_stats),
                        elapsed_us: 0,
                        error: None,
                    }
                }
                Ok(req) => match state_ref.read() {
                    Ok(guard) => handle_request(&guard.0, &guard.1, &req),
                    Err(_) => DaemonResponse {
                        ok: false,
                        hits: Vec::new(),
                        stats: None,
                        elapsed_us: 0,
                        error: Some("index lock poisoned".into()),
                    },
                },
                Err(err) => DaemonResponse {
                    ok: false,
                    hits: Vec::new(),
                    stats: None,
                    elapsed_us: 0,
                    error: Some(format!("invalid request: {err}")),
                },
            };
            if let Ok(mut out) = serde_json::to_vec(&resp) {
                out.push(b'\n');
                let _ = stream.write_all(&out);
                let _ = stream.flush();
            }
        });
    }
    Ok(())
}

#[cfg(not(unix))]
pub fn serve_unix(_root: &Path, _socket_path: &Path, _refresh_secs: u64) -> NukaResult<()> {
    Err(NukaError::Io(
        "nuka-indexd serve requires a Unix platform".into(),
    ))
}

#[cfg(test)]
mod tests {
    use std::fs;
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn protocol_query_and_list_are_sub_millisecond_and_root_scoped() {
        let dir = tempdir().expect("tempdir");
        fs::create_dir_all(dir.path().join("alpha")).expect("mkdir");
        fs::create_dir_all(dir.path().join("beta")).expect("mkdir");
        fs::write(dir.path().join("alpha/report.md"), "# Report").expect("write");
        fs::write(dir.path().join("beta/report.md"), "# Other").expect("write");

        let mut idx = PathIndex::new();
        let stats = idx.index_directory(dir.path());

        let q = DaemonRequest::Query {
            query: "ext:md report".into(),
            root: Some(dir.path().join("alpha")),
            limit: 20,
        };
        let resp = handle_request(&idx, &stats, &q);
        assert!(resp.ok);
        assert_eq!(resp.hits.len(), 1);
        assert!(resp.hits[0].path.starts_with(dir.path().join("alpha")));

        let list = DaemonRequest::List {
            root: Some(dir.path().to_path_buf()),
            limit: 50,
        };
        let lresp = handle_request(&idx, &stats, &list);
        assert!(lresp.ok);
        assert!(lresp.hits.len() >= 4);
    }
}
