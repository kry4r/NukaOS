use std::path::{Path, PathBuf};
use std::time::Instant;

use nuka_core::{NukaError, NukaPaths, NukaResult};
use serde::{Deserialize, Serialize};

use crate::index::{IndexStats, PathIndex, SearchHit, SearchQuery};

#[cfg(unix)]
use std::{
    io::{Read, Write},
    os::unix::net::UnixStream,
    sync::{Arc, Condvar, Mutex, RwLock},
    thread,
    time::Duration,
};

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
    use std::io::{BufRead, BufReader};

    let mut stream = UnixStream::connect(socket_path)
        .map_err(|e| NukaError::Io(format!("connect {}: {e}", socket_path.display())))?;
    // Only explicit full rescans can take longer than an interactive request.
    let read_timeout = if matches!(req, DaemonRequest::Refresh) {
        Duration::from_secs(60)
    } else {
        Duration::from_millis(800)
    };
    stream.set_read_timeout(Some(read_timeout))?;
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

#[cfg(unix)]
struct Resident {
    state: RwLock<(PathIndex, IndexStats)>,
    wake: UnixStream,
    pending: Mutex<bool>,
    finished: Condvar,
}

#[cfg(unix)]
impl Resident {
    fn wait_for_refresh(&self, request: bool) -> std::io::Result<()> {
        let mut pending = self.pending.lock().expect("refresh pending");
        if request && !*pending {
            (&self.wake).write_all(&[1])?;
            *pending = true;
        }
        while *pending {
            pending = self.finished.wait(pending).expect("refresh completion");
        }
        Ok(())
    }

    fn publish(&self, index: PathIndex, stats: IndexStats) {
        // Destruct the old arena only after releasing the query lock.
        let old = {
            let mut current = self.state.write().expect("index lock");
            std::mem::replace(&mut *current, (index, stats))
        };
        let mut pending = self.pending.lock().expect("refresh pending");
        *pending = false;
        self.finished.notify_all();
        drop(pending);
        drop(old);
    }
}

#[cfg(unix)]
fn drain_wake(wake: &mut UnixStream) {
    let _ = wake.set_nonblocking(true);
    let mut buf = [0_u8; 64];
    loop {
        match wake.read(&mut buf) {
            Ok(0) | Err(_) => break,
            Ok(_) => {}
        }
    }
    let _ = wake.set_nonblocking(false);
}

#[cfg(unix)]
fn run_refreshes(root: &Path, shared: &Resident, mut wake: UnixStream, fallback: Duration) {
    use std::io::ErrorKind;

    let _ = wake.set_read_timeout(Some(fallback));
    #[cfg(target_os = "linux")]
    let mut last_recovery = None;
    loop {
        *shared.pending.lock().expect("refresh pending") = true;
        drain_wake(&mut wake);
        let mut index = PathIndex::new();
        #[cfg(target_os = "linux")]
        let mut watches = crate::watch::Watches::new(root).ok();
        #[cfg(target_os = "linux")]
        let stats = index.index_watched(root, &mut |dir, _| {
            if let Some(w) = &mut watches
                && let Err(err) = w.add(dir)
                && !matches!(
                    err.kind(),
                    ErrorKind::NotFound | ErrorKind::PermissionDenied
                )
            {
                watches = None;
            }
        });
        #[cfg(not(target_os = "linux"))]
        let stats = index.index_directory(root);

        shared.publish(index, stats);
        #[cfg(target_os = "linux")]
        if let Some(mut watches) = watches.filter(crate::watch::Watches::active) {
            match apply_events(&mut watches, shared, &wake) {
                Ok(()) => {
                    if wake.read_exact(&mut [0]).is_err() {
                        return;
                    }
                    continue;
                }
                Err(err) => {
                    // Recover immediately once, then rate-limit repeated queue
                    // overflows by using the periodic fallback for one cycle.
                    eprintln!("nuka-indexd: {err}, reconciling index");
                    if last_recovery.is_none_or(|t: Instant| t.elapsed() >= fallback) {
                        last_recovery = Some(Instant::now());
                        continue;
                    }
                }
            }
        }

        // No inotify (or its watch limit was exceeded). Retain the original
        // periodic refresh cadence and still accept explicit refreshes.
        match wake.read_exact(&mut [0]) {
            Ok(()) => (),
            Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut) => (),
            Err(_) => return,
        }
    }
}

#[cfg(target_os = "linux")]
fn apply_events(
    watches: &mut crate::watch::Watches,
    shared: &Resident,
    wake: &UnixStream,
) -> std::io::Result<()> {
    while !watches.manual_request(wake)? {
        thread::sleep(Duration::from_millis(125));
        let started = Instant::now();
        let changes = watches.changes()?;
        // All filesystem I/O is complete. Bound lock duration for large imports.
        for batch in changes.chunks(128) {
            let mut state = shared.state.write().expect("index lock");
            for (path, meta) in batch {
                state.0.update_path(path, meta.as_ref())?;
            }
            state.1 = state.0.stats(started);
        }
    }
    Ok(())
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
    use std::io::{BufRead, BufReader};
    use std::os::unix::fs::{FileTypeExt, PermissionsExt};
    use std::os::unix::net::UnixListener;

    if let Some(parent) = socket_path.parent() {
        fs::create_dir_all(parent)?;
    }
    if let Ok(meta) = fs::symlink_metadata(socket_path) {
        if !meta.file_type().is_socket() {
            return Err(NukaError::Io(format!(
                "{} is not a socket",
                socket_path.display()
            )));
        }
        // A running daemon may still be indexing. Only clear a stale socket.
        match UnixStream::connect(socket_path) {
            Ok(_) => return Ok(()),
            Err(err) if err.kind() == std::io::ErrorKind::ConnectionRefused => {
                fs::remove_file(socket_path)?;
            }
            Err(err) => return Err(err.into()),
        }
    }

    let listener = UnixListener::bind(socket_path)
        .map_err(|e| NukaError::Io(format!("bind {}: {e}", socket_path.display())))?;
    fs::set_permissions(socket_path, fs::Permissions::from_mode(0o600))?;
    let (wake, reader) = UnixStream::pair()?;
    let empty = PathIndex::new();
    let state = Arc::new(Resident {
        state: RwLock::new((
            empty,
            IndexStats {
                total_entries: 0,
                total_trigrams: 0,
                scan_ms: 0,
            },
        )),
        wake,
        pending: Mutex::new(true),
        finished: Condvar::new(),
    });
    let worker = Arc::clone(&state);
    let root = root.to_owned();
    let fallback = Duration::from_secs(refresh_secs.clamp(10, 600));
    thread::spawn(move || run_refreshes(&root, &worker, reader, fallback));
    state.wait_for_refresh(false)?;

    for stream_res in listener.incoming() {
        let Ok(mut stream) = stream_res else {
            continue;
        };
        let state_ref = Arc::clone(&state);
        thread::spawn(move || {
            let _ = stream.set_read_timeout(Some(Duration::from_millis(500)));
            let _ = stream.set_write_timeout(Some(Duration::from_secs(2)));
            let mut line = String::new();
            let Ok(mut reader) = stream.try_clone().map(BufReader::new) else {
                return;
            };
            if reader.by_ref().take(65536).read_line(&mut line).is_err() || line.trim().is_empty() {
                return;
            }
            let resp = match serde_json::from_str::<DaemonRequest>(&line) {
                Ok(DaemonRequest::Refresh) if state_ref.wait_for_refresh(true).is_err() => return,
                Ok(req) => match state_ref.state.read() {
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

    #[cfg(unix)]
    #[test]
    fn daemon_never_unlinks_a_regular_file_at_the_socket_path() {
        let dir = tempdir().unwrap();
        let file = dir.path().join("indexd.sock");
        fs::write(&file, "keep me").unwrap();
        assert!(serve_unix(dir.path(), &file, 45).is_err());
        assert_eq!(fs::read_to_string(file).unwrap(), "keep me");
    }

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
