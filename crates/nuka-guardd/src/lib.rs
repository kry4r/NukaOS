pub mod policy;
pub mod tx;

pub use policy::{
    ApprovalDecision, ApprovalPrompter, ApprovalRequest, GuardAction, MockApprovalPrompter,
    PROTECTED_PACKAGES, RiskTier, ServiceOp, UiApprovalPrompter, classify_action, validate_action,
    validate_package_name, validate_service_unit,
};
pub use tx::{
    GuardBackend, GuardConfig, GuardOutcome, LinuxGuardBackend, SnapshotEntry, TxLockGuard,
    execute_transaction, execute_transaction_with_approval,
};
