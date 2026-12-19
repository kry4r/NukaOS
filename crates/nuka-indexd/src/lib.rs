pub mod daemon;
pub mod index;

pub use daemon::{
    DaemonRequest, DaemonResponse, default_socket_path, handle_request, request_unix, serve_unix,
};
pub use index::{FileEntry, IndexStats, PathIndex, SearchHit, SearchQuery};
