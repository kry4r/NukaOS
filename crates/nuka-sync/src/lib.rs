//! NukaOS cross-machine portable workstation configuration sync (`nuka-sync`).
//!
//! Exports, imports, and Git-synchronizes portable NukaOS user configuration files
//! across machines while strictly refusing plaintext secrets via [`SecretLeakGuard`].

pub mod bundle;
pub mod git_sync;
pub mod guard;

pub use bundle::{
    BUNDLE_SCHEMA_VERSION, ImportOutcome, MANAGED_CONFIG_PATHS, PortableBundle,
    SYNC_BACKUPS_REL_DIR, SyncStatusReport, SyncedFile, TrackedFileStatus, atomic_write_bytes,
    collect_portable_bundle, compute_sha256_hex, export_bundle, export_bundle_with_options,
    import_bundle, inspect_status, is_managed_rel_path, validate_bundle, write_bundle_atomic,
};
pub use git_sync::{
    GitSyncConfig, InitOutcome, PullOutcome, PushOutcome, REPO_FILES_SUBDIR,
    REPO_MANIFEST_FILENAME, SYNC_REPO_REL_DIR, default_sync_repo_dir, init_sync_repo,
    pull_sync_repo, push_sync_repo,
};
pub use guard::{
    REDACTED_PEM_PLACEHOLDER, REDACTED_PLACEHOLDER, SecretFinding, SecretKind, SecretLeakGuard,
    VAULT_GUIDANCE,
};
