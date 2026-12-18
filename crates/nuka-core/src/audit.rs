use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::error::NukaResult;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum AuditStatus {
    Ok,
    Denied,
    RolledBack,
    Failed,
}

/// Structured audit record appended as JSONL to `/var/log/nuka/ai-audit.jsonl` by `nuka-guardd`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AuditRecord {
    pub ts: String,
    pub tx_id: String,
    pub actor: String,
    pub uid: u32,
    pub action: String,
    pub pre_snapshot: Option<u64>,
    pub diff_summary: String,
    pub status: AuditStatus,
    pub duration_ms: u64,
}

impl AuditRecord {
    /// Serialize as a single compact JSONL line (without trailing newline).
    pub fn to_jsonl_line(&self) -> NukaResult<String> {
        Ok(serde_json::to_string(self)?)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn audit_record_emits_single_line_json() {
        let rec = AuditRecord {
            ts: "2026-12-18T09:12:04+08:00".into(),
            tx_id: "tx_001".into(),
            actor: "nuka-mcp:codex".into(),
            uid: 1000,
            action: "ApplyProxyRuntime".into(),
            pre_snapshot: Some(12),
            diff_summary: "+1 rule: PROCESS-NAME,cursor,Proxy-JP".into(),
            status: AuditStatus::Ok,
            duration_ms: 215,
        };
        let line = rec.to_jsonl_line().expect("jsonl");
        assert!(!line.contains('\n'));
        let parsed: AuditRecord = serde_json::from_str(&line).expect("parse");
        assert_eq!(parsed, rec);
    }
}
