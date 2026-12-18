use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Unified result alias used across NukaOS crates.
pub type NukaResult<T> = Result<T, NukaError>;

/// Structured, serializable error model shared across CLI, daemons, GPUI apps, and MCP tools.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema, thiserror::Error)]
#[serde(tag = "code", content = "detail", rename_all = "snake_case")]
pub enum NukaError {
    #[error("configuration validation failed: {0}")]
    ValidationFailed(String),

    #[error("permission denied or polkit authorization rejected: {0}")]
    PermissionDenied(String),

    #[error("global transaction lock busy (holder: {0})")]
    BusyLock(String),

    #[error("pre-flight snapshot guard aborted write operation: {0}")]
    SnapshotGuardAborted(String),

    #[error("backend daemon unavailable: {0}")]
    DaemonUnavailable(String),

    #[error("operation failed and automatic rollback completed: {0}")]
    RolledBack(String),

    #[error("I/O error: {0}")]
    Io(String),

    #[error("serialization or framing error: {0}")]
    Codec(String),

    #[error("resource not found: {0}")]
    NotFound(String),
}

impl From<std::io::Error> for NukaError {
    fn from(err: std::io::Error) -> Self {
        Self::Io(err.to_string())
    }
}

impl From<serde_json::Error> for NukaError {
    fn from(err: serde_json::Error) -> Self {
        Self::Codec(err.to_string())
    }
}

impl From<toml::de::Error> for NukaError {
    fn from(err: toml::de::Error) -> Self {
        Self::ValidationFailed(err.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn error_serializes_with_tagged_code() {
        let err = NukaError::SnapshotGuardAborted("snapper failed".into());
        let json = serde_json::to_string(&err).expect("serialize");
        assert_eq!(
            json,
            r#"{"code":"snapshot_guard_aborted","detail":"snapper failed"}"#
        );
        let decoded: NukaError = serde_json::from_str(&json).expect("deserialize");
        assert_eq!(decoded, err);
    }
}
