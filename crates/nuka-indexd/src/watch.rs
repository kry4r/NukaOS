//! Linux change feed. Install each watch before scanning its children so events
//! during cold start or a directory rename are replayed by the next batch.
use std::collections::{BTreeSet, HashMap};
use std::fs;
use std::io;
use std::mem::MaybeUninit;
use std::os::fd::OwnedFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};

use rustix::event::{PollFd, PollFlags, poll};
use rustix::fs::inotify::{self, CreateFlags, ReadFlags, WatchFlags};

use crate::index::{DEFAULT_IGNORED_DIRS, MAX_DEPTH};

const MAX_BATCH: usize = 8192;
pub(crate) type Changes = Vec<(PathBuf, Option<fs::Metadata>)>;

pub(crate) struct Watches {
    fd: OwnedFd,
    directories: HashMap<i32, PathBuf>,
    root: PathBuf,
}

impl Watches {
    pub(crate) fn active(&self) -> bool {
        !self.directories.is_empty()
    }

    pub(crate) fn new(root: &Path) -> io::Result<Self> {
        Ok(Self {
            fd: inotify::init(CreateFlags::CLOEXEC | CreateFlags::NONBLOCK)?,
            directories: HashMap::new(),
            root: root.to_owned(),
        })
    }

    pub(crate) fn add(&mut self, path: &Path) -> io::Result<()> {
        let flags = WatchFlags::CREATE
            | WatchFlags::DELETE
            | WatchFlags::MOVE
            | WatchFlags::CLOSE_WRITE
            | WatchFlags::ATTRIB
            | WatchFlags::DELETE_SELF
            | WatchFlags::MOVE_SELF
            | WatchFlags::ONLYDIR
            | WatchFlags::DONT_FOLLOW;
        let wd = inotify::add_watch(&self.fd, path, flags)?;
        if let Some(prev) = self.directories.insert(wd, path.to_owned())
            && prev != path
        {
            return Err(io::Error::other("ambiguous inotify path"));
        }
        Ok(())
    }

    pub(crate) fn manual_request(&self, wake: &UnixStream) -> io::Result<bool> {
        let mut fds = [
            PollFd::new(wake, PollFlags::IN),
            PollFd::new(&self.fd, PollFlags::IN),
        ];
        loop {
            match poll(&mut fds, None) {
                Err(rustix::io::Errno::INTR) => (),
                Err(err) => return Err(err.into()),
                Ok(_) => return Ok(!fds[0].revents().is_empty()),
            }
        }
    }

    fn read_paths(&mut self) -> io::Result<(BTreeSet<PathBuf>, BTreeSet<PathBuf>)> {
        let mut paths = BTreeSet::new();
        let mut dirs = BTreeSet::new();
        let mut buf = [MaybeUninit::uninit(); 8192];
        let mut reader = inotify::Reader::new(&self.fd, &mut buf);
        loop {
            let ev = match reader.next() {
                Err(rustix::io::Errno::AGAIN) => break,
                Err(err) => return Err(err.into()),
                Ok(ev) => ev,
            };
            let flags = ev.events();
            if flags.intersects(ReadFlags::QUEUE_OVERFLOW | ReadFlags::UNMOUNT) {
                return Err(io::Error::other("inotify event loss"));
            }
            if flags.contains(ReadFlags::IGNORED) {
                if self.directories.remove(&ev.wd()).as_deref() == Some(self.root.as_path()) {
                    return Err(io::Error::other("index root changed"));
                }
                continue;
            }
            let Some(dir) = self.directories.get(&ev.wd()) else {
                continue;
            };
            if flags.intersects(ReadFlags::DELETE_SELF | ReadFlags::MOVE_SELF) && dir == &self.root
            {
                return Err(io::Error::other("index root changed"));
            }
            let Some(name) = ev.file_name() else { continue };
            let name = std::ffi::OsStr::from_bytes(name.to_bytes());
            let path = dir.join(name);
            if flags.contains(ReadFlags::ISDIR) {
                if DEFAULT_IGNORED_DIRS.contains(&name.to_string_lossy().as_ref()) {
                    continue;
                }
                let structural = flags.intersects(
                    ReadFlags::CREATE
                        | ReadFlags::DELETE
                        | ReadFlags::MOVED_FROM
                        | ReadFlags::MOVED_TO,
                );
                if !structural && self.directories.values().any(|watched| watched == &path) {
                    continue;
                }
                dirs.insert(path.clone());
            }
            paths.insert(path);
            if paths.len() > MAX_BATCH {
                return Err(io::Error::other("too many inotify paths"));
            }
        }
        Ok((paths, dirs))
    }

    pub(crate) fn changes(&mut self) -> io::Result<Changes> {
        let (paths, dirs) = self.read_paths()?;
        // Moved directories keep their old watch descriptors, even outside
        // our root. Retire these before registering the new subtree.
        if !dirs.is_empty() {
            self.directories.retain(|wd, dir| {
                if dir.ancestors().any(|p| dirs.contains(p)) {
                    let _ = inotify::remove_watch(&self.fd, *wd);
                    false
                } else {
                    true
                }
            });
        }
        let mut changes = Vec::new();
        for path in paths {
            if path.ancestors().skip(1).any(|p| dirs.contains(p)) {
                continue;
            }
            let depth = path
                .strip_prefix(&self.root)
                .expect("event under root")
                .components()
                .count();
            self.prepare(path, depth, &mut changes)?;
        }
        Ok(changes)
    }

    fn prepare(&mut self, path: PathBuf, depth: usize, out: &mut Changes) -> io::Result<()> {
        if out.len() >= MAX_BATCH {
            return Err(io::Error::other("directory import exceeds batch limit"));
        }
        let meta = match fs::symlink_metadata(&path) {
            Ok(meta) => Some(meta),
            Err(err) if err.kind() == io::ErrorKind::NotFound => None,
            Err(err) if err.kind() == io::ErrorKind::PermissionDenied => return Ok(()),
            Err(err) => return Err(err),
        };
        let is_dir = meta.as_ref().is_some_and(fs::Metadata::is_dir);
        if is_dir
            && DEFAULT_IGNORED_DIRS.contains(
                &path
                    .file_name()
                    .unwrap_or_default()
                    .to_string_lossy()
                    .as_ref(),
            )
        {
            return Ok(());
        }
        if depth < MAX_DEPTH && is_dir {
            match self.add(&path) {
                Ok(()) => {}
                Err(err) if err.kind() == io::ErrorKind::NotFound => {
                    out.push((path, None));
                    return Ok(());
                }
                Err(err) if err.kind() == io::ErrorKind::PermissionDenied => {
                    out.push((path, meta));
                    return Ok(());
                }
                Err(err) => return Err(err),
            }
            let entries = match fs::read_dir(&path) {
                Ok(entries) => entries,
                Err(err) if err.kind() == io::ErrorKind::NotFound => {
                    out.push((path, None));
                    return Ok(());
                }
                Err(err) if err.kind() == io::ErrorKind::PermissionDenied => {
                    out.push((path, meta));
                    return Ok(());
                }
                Err(err) => return Err(err),
            };
            out.push((path, meta));
            for entry in entries {
                let entry = match entry {
                    Ok(entry) => entry,
                    Err(err)
                        if matches!(
                            err.kind(),
                            io::ErrorKind::NotFound | io::ErrorKind::PermissionDenied
                        ) =>
                    {
                        continue;
                    }
                    Err(err) => return Err(err),
                };
                self.prepare(entry.path(), depth + 1, out)?;
            }
        } else {
            out.push((path, meta));
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{PathIndex, SearchQuery};

    #[test]
    fn real_events_update_files_and_replace_directory_watches() {
        let dir = tempfile::tempdir().expect("dir");
        let root = dir.path();
        let mut index = PathIndex::new();
        let mut watches = Watches::new(root).expect("init");
        index.index_watched(root, &mut |path, _| watches.add(path).expect("watch"));
        let apply = |index: &mut PathIndex, watches: &mut Watches| {
            for (path, meta) in watches.changes().expect("read events") {
                index.update_path(&path, meta.as_ref()).unwrap();
            }
        };
        fs::create_dir_all(root.join("a/sub")).unwrap();
        fs::write(root.join("a/sub/aaaa.txt"), "old").unwrap();
        fs::create_dir_all(root.join("target/ignored")).unwrap();
        fs::write(root.join("target/ignored/text.txt"), "ignored").unwrap();
        apply(&mut index, &mut watches);
        assert_eq!(index.len(), 4);
        let query = SearchQuery::parse("ext:txt aaaa", 10);
        assert_eq!(index.search(&query).len(), 1);
        fs::rename(root.join("a"), root.join("b")).unwrap();
        apply(&mut index, &mut watches);
        let moved = root.join("b/sub/aaaa.txt");
        assert_eq!(index.search(&query)[0].path, moved);
        fs::write(&moved, "updated").unwrap();
        apply(&mut index, &mut watches);
        assert_eq!(index.search(&query)[0].size, 7);
        fs::remove_file(moved).unwrap();
        fs::write(root.join("bbb.rs"), "new").unwrap();
        apply(&mut index, &mut watches);
        assert_eq!(index.search(&query), []);
        assert_eq!(index.search(&SearchQuery::parse("ext:rs bbb", 3)).len(), 1);
        fs::remove_dir_all(root.join("b")).unwrap();
        apply(&mut index, &mut watches);
        assert_eq!(index.len(), 2);
        assert_eq!(watches.directories.len(), 1);
    }
}
