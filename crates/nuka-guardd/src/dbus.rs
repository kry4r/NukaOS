//! Resident System D-Bus service (`org.nukaos.Guard1`) and typed client proxy.
//!
//! Enforces strict typed whitelisted methods (zero raw shell execution):
//! `validate_action` -> Polkit `CheckAuthorization` -> `TxLockGuard` -> pre-tx Snapper snapshot
//! -> controlled execution -> `/var/log/nuka/ai-audit.jsonl`.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;

use nuka_core::{AuditRecord, AuditStatus, NukaError, NukaResult};
use zbus::blocking::Connection;
use zbus::zvariant::Value;
use zbus::{interface, message::Header};

use crate::policy::{GuardAction, ServiceOp, classify_action, validate_action};
use crate::tx::{GuardBackend, GuardConfig, GuardOutcome, LinuxGuardBackend, execute_transaction};

pub const GUARD_BUS_NAME: &str = "org.nukaos.Guard1";
pub const GUARD_OBJECT_PATH: &str = "/org/nukaos/Guard1";
pub const GUARD_INTERFACE_NAME: &str = "org.nukaos.Guard1";

/// Caller identity resolved from the System D-Bus daemon.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CallerIdentity {
    pub bus_name: String,
    pub uid: u32,
    pub pid: Option<u32>,
}

/// Polkit authorization abstraction (real `org.freedesktop.PolicyKit1.Authority` on System Bus,
/// deterministic mock in unit tests).
pub trait PolkitAuthorizer: Send + Sync {
    fn check_authorization(
        &self,
        caller: &CallerIdentity,
        action_id: &str,
        allow_interaction: bool,
    ) -> NukaResult<bool>;
}

/// Production Polkit authorizer calling `org.freedesktop.PolicyKit1.Authority.CheckAuthorization`
/// over the System D-Bus.
#[derive(Debug, Default, Clone, Copy)]
pub struct SystemBusPolkitAuthorizer;

impl SystemBusPolkitAuthorizer {
    fn resolve_caller_identity(conn: &Connection, sender: &str) -> CallerIdentity {
        let uid = conn
            .call_method(
                Some("org.freedesktop.DBus"),
                "/org/freedesktop/DBus",
                Some("org.freedesktop.DBus"),
                "GetConnectionUnixUser",
                &(sender,),
            )
            .ok()
            .and_then(|msg| msg.body().deserialize::<u32>().ok())
            .unwrap_or(u32::MAX);

        let pid = conn
            .call_method(
                Some("org.freedesktop.DBus"),
                "/org/freedesktop/DBus",
                Some("org.freedesktop.DBus"),
                "GetConnectionUnixProcessID",
                &(sender,),
            )
            .ok()
            .and_then(|msg| msg.body().deserialize::<u32>().ok());

        CallerIdentity {
            bus_name: sender.to_owned(),
            uid,
            pid,
        }
    }
}

impl PolkitAuthorizer for SystemBusPolkitAuthorizer {
    fn check_authorization(
        &self,
        caller: &CallerIdentity,
        action_id: &str,
        allow_interaction: bool,
    ) -> NukaResult<bool> {
        if caller.uid == 0 {
            return Ok(true);
        }
        let conn = Connection::system()
            .map_err(|e| NukaError::DaemonUnavailable(format!("system dbus unavailable: {e}")))?;
        let mut subject_details: HashMap<&str, Value<'_>> = HashMap::new();
        subject_details.insert("name", Value::from(caller.bus_name.as_str()));
        let subject = ("system-bus-name", subject_details);
        let details: HashMap<&str, &str> = HashMap::new();
        let flags: u32 = u32::from(allow_interaction);
        let cancellation_id = "";

        let reply = conn
            .call_method(
                Some("org.freedesktop.PolicyKit1"),
                "/org/freedesktop/PolicyKit1/Authority",
                Some("org.freedesktop.PolicyKit1.Authority"),
                "CheckAuthorization",
                &(subject, action_id, details, flags, cancellation_id),
            )
            .map_err(|e| {
                NukaError::PermissionDenied(format!("Polkit CheckAuthorization failed: {e}"))
            })?;

        let (is_authorized, _is_challenge, _out_details): (bool, bool, HashMap<String, String>) =
            reply.body().deserialize().map_err(|e| {
                NukaError::PermissionDenied(format!("invalid Polkit CheckAuthorization reply: {e}"))
            })?;
        Ok(is_authorized)
    }
}

/// Core D-Bus request dispatcher separated from `zbus` transport so the entire policy -> Polkit ->
/// lock -> snapshot -> backend -> audit pipeline can be unit tested cross-platform.
pub struct GuardDispatcher {
    cfg: GuardConfig,
    backend: Arc<dyn GuardBackend + Send + Sync>,
    polkit: Arc<dyn PolkitAuthorizer>,
}

impl GuardDispatcher {
    #[must_use]
    pub fn new(
        cfg: GuardConfig,
        backend: Arc<dyn GuardBackend + Send + Sync>,
        polkit: Arc<dyn PolkitAuthorizer>,
    ) -> Self {
        Self {
            cfg,
            backend,
            polkit,
        }
    }

    pub fn dispatch(
        &self,
        caller: &CallerIdentity,
        action: &GuardAction,
        dry_run: bool,
    ) -> NukaResult<GuardOutcome> {
        // 1. Validate whitelist & action parameters BEFORE touching Polkit or locks.
        validate_action(action)?;

        let actor = format!("dbus:uid={}:{}", caller.uid, caller.bus_name);

        // 2. Enforce Polkit authorization for non-dry-run privileged requests (combined with 50-nuka-guardd.rules).
        if !dry_run {
            let polkit_id = action.polkit_action_id();
            let authorized = self.polkit.check_authorization(caller, polkit_id, true)?;
            if !authorized {
                record_polkit_denial(&self.cfg, &actor, caller.uid, action, polkit_id);
                return Err(NukaError::PermissionDenied(format!(
                    "Polkit denied '{polkit_id}' for uid={} ({})",
                    caller.uid, caller.bus_name
                )));
            }
        }

        // 3. Execute full guarded transaction: TxLockGuard -> mandatory pre-snapshot -> command -> JSONL audit.
        execute_transaction(
            &self.cfg,
            self.backend.as_ref(),
            &actor,
            caller.uid,
            action,
            dry_run,
        )
    }
}

fn record_polkit_denial(
    cfg: &GuardConfig,
    actor: &str,
    uid: u32,
    action: &GuardAction,
    polkit_id: &str,
) {
    if let Some(parent) = cfg.audit_log_path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let rec = AuditRecord {
        ts: format!(
            "unix:{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |d| d.as_secs())
        ),
        tx_id: format!(
            "tx_pk_{:x}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |d| d.as_nanos())
                & 0xFFFF_FFFF
        ),
        actor: actor.to_owned(),
        uid,
        action: action.action_name().to_owned(),
        pre_snapshot: None,
        diff_summary: format!("POLKIT_DENIED({polkit_id}): {}", action.summary()),
        status: AuditStatus::Denied,
        duration_ms: 0,
    };
    if let Ok(line) = rec.to_jsonl_line()
        && let Ok(mut f) = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(&cfg.audit_log_path)
    {
        use std::io::Write as _;
        let _ = writeln!(f, "{line}");
    }
}

/// Exported System D-Bus interface `org.nukaos.Guard1` at `/org/nukaos/Guard1`.
pub struct GuardDbusService {
    dispatcher: Arc<GuardDispatcher>,
}

impl GuardDbusService {
    #[must_use]
    pub fn new(dispatcher: Arc<GuardDispatcher>) -> Self {
        Self { dispatcher }
    }

    fn caller_from_header(conn: &Connection, header: &Header<'_>) -> CallerIdentity {
        let sender = header
            .sender()
            .map_or_else(|| "unknown".to_owned(), ToString::to_string);
        SystemBusPolkitAuthorizer::resolve_caller_identity(conn, &sender)
    }

    fn run_action(
        &self,
        header: &Header<'_>,
        action: &GuardAction,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        let conn = Connection::system()
            .map_err(|e| zbus::fdo::Error::Failed(format!("system bus error: {e}")))?;
        let caller = Self::caller_from_header(&conn, header);
        let outcome = self
            .dispatcher
            .dispatch(&caller, action, dry_run)
            .map_err(map_nuka_err)?;
        serde_json::to_string(&outcome)
            .map_err(|e| zbus::fdo::Error::Failed(format!("serialize outcome: {e}")))
    }
}

#[interface(name = "org.nukaos.Guard1")]
#[allow(clippy::needless_pass_by_value)]
impl GuardDbusService {
    /// Validate a JSON-encoded `GuardAction` without executing any privileged command.
    #[allow(clippy::unused_self)]
    fn check_action(&self, action_json: &str) -> zbus::fdo::Result<String> {
        let parsed: GuardAction = serde_json::from_str(action_json)
            .map_err(|e| zbus::fdo::Error::InvalidArgs(format!("invalid GuardAction JSON: {e}")))?;
        validate_action(&parsed).map_err(map_nuka_err)?;
        let payload = serde_json::json!({
            "allowed": true,
            "action": parsed.action_name(),
            "polkit_action_id": parsed.polkit_action_id(),
            "risk_tier": classify_action(&parsed),
            "requires_pre_snapshot": parsed.requires_pre_snapshot(),
            "summary": parsed.summary(),
        });
        serde_json::to_string(&payload)
            .map_err(|e| zbus::fdo::Error::Failed(format!("serialize check: {e}")))
    }

    fn list_snapshots(&self, #[zbus(header)] header: Header<'_>) -> zbus::fdo::Result<String> {
        self.run_action(&header, &GuardAction::SnapshotList, false)
    }

    fn create_snapshot(
        &self,
        #[zbus(header)] header: Header<'_>,
        reason: &str,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(
            &header,
            &GuardAction::SnapshotCreate {
                reason: reason.to_owned(),
            },
            dry_run,
        )
    }

    fn schedule_snapshot_restore(
        &self,
        #[zbus(header)] header: Header<'_>,
        snapshot_id: u64,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(
            &header,
            &GuardAction::SnapshotScheduleRestore { snapshot_id },
            dry_run,
        )
    }

    fn sync_system_theme(
        &self,
        #[zbus(header)] header: Header<'_>,
        bundle_dir: &str,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(
            &header,
            &GuardAction::SyncSystemTheme {
                bundle_dir: PathBuf::from(bundle_dir),
            },
            dry_run,
        )
    }

    fn apply_proxy_runtime(
        &self,
        #[zbus(header)] header: Header<'_>,
        staging_yaml: &str,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(
            &header,
            &GuardAction::ApplyProxyRuntime {
                staging_yaml: PathBuf::from(staging_yaml),
            },
            dry_run,
        )
    }

    fn service_action(
        &self,
        #[zbus(header)] header: Header<'_>,
        unit: &str,
        op: &str,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        let parsed_op = parse_service_op(op)?;
        self.run_action(
            &header,
            &GuardAction::ServiceAction {
                unit: unit.to_owned(),
                op: parsed_op,
            },
            dry_run,
        )
    }

    fn pkg_install(
        &self,
        #[zbus(header)] header: Header<'_>,
        packages: Vec<String>,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(&header, &GuardAction::PkgInstall { packages }, dry_run)
    }

    fn pkg_remove(
        &self,
        #[zbus(header)] header: Header<'_>,
        packages: Vec<String>,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(&header, &GuardAction::PkgRemove { packages }, dry_run)
    }

    fn system_update(
        &self,
        #[zbus(header)] header: Header<'_>,
        dry_run: bool,
    ) -> zbus::fdo::Result<String> {
        self.run_action(&header, &GuardAction::SystemUpdate, dry_run)
    }
}

fn parse_service_op(raw: &str) -> zbus::fdo::Result<ServiceOp> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "start" => Ok(ServiceOp::Start),
        "stop" => Ok(ServiceOp::Stop),
        "restart" => Ok(ServiceOp::Restart),
        "reload" => Ok(ServiceOp::Reload),
        "status" => Ok(ServiceOp::Status),
        other => Err(zbus::fdo::Error::InvalidArgs(format!(
            "unsupported service op '{other}'"
        ))),
    }
}

fn map_nuka_err(err: NukaError) -> zbus::fdo::Error {
    match err {
        NukaError::PermissionDenied(msg) => zbus::fdo::Error::AccessDenied(msg),
        NukaError::ValidationFailed(msg) => zbus::fdo::Error::InvalidArgs(msg),
        other => zbus::fdo::Error::Failed(other.to_string()),
    }
}

/// Start the resident `org.nukaos.Guard1` System D-Bus daemon and serve until terminated.
pub fn serve_system_dbus(cfg: GuardConfig) -> NukaResult<()> {
    let dispatcher = Arc::new(GuardDispatcher::new(
        cfg,
        Arc::new(LinuxGuardBackend),
        Arc::new(SystemBusPolkitAuthorizer),
    ));
    let service = GuardDbusService::new(dispatcher);
    let _conn = zbus::blocking::connection::Builder::system()
        .map_err(|e| NukaError::DaemonUnavailable(format!("connect system dbus: {e}")))?
        .name(GUARD_BUS_NAME)
        .map_err(|e| NukaError::DaemonUnavailable(format!("claim {GUARD_BUS_NAME}: {e}")))?
        .serve_at(GUARD_OBJECT_PATH, service)
        .map_err(|e| NukaError::DaemonUnavailable(format!("serve {GUARD_OBJECT_PATH}: {e}")))?
        .build()
        .map_err(|e| NukaError::DaemonUnavailable(format!("start dbus server: {e}")))?;

    tracing::info!(
        bus = GUARD_BUS_NAME,
        path = GUARD_OBJECT_PATH,
        "nuka-guardd resident System D-Bus daemon ready"
    );

    // Park main thread cleanly while zbus background executor handles incoming D-Bus calls.
    loop {
        std::thread::park();
    }
}

/// Typed System D-Bus client for `org.nukaos.Guard1`, used by `nuka-mcp` and GUI tools.
#[derive(Debug, Default, Clone, Copy)]
pub struct GuardDbusClient;

impl GuardDbusClient {
    #[allow(clippy::too_many_lines)]
    pub fn execute_via_system_bus(action: &GuardAction, dry_run: bool) -> NukaResult<GuardOutcome> {
        validate_action(action)?;
        let conn = Connection::system().map_err(|e| {
            NukaError::DaemonUnavailable(format!(
                "cannot connect to System D-Bus ({GUARD_BUS_NAME}): {e}"
            ))
        })?;

        let raw_json: String = match action {
            GuardAction::SnapshotList => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "ListSnapshots",
                    &(),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::SnapshotCreate { reason } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "CreateSnapshot",
                    &(reason.as_str(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::SnapshotScheduleRestore { snapshot_id } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "ScheduleSnapshotRestore",
                    &(*snapshot_id, dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::SyncSystemTheme { bundle_dir } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "SyncSystemTheme",
                    &(bundle_dir.to_string_lossy().as_ref(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::ApplyProxyRuntime { staging_yaml } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "ApplyProxyRuntime",
                    &(staging_yaml.to_string_lossy().as_ref(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::ServiceAction { unit, op } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "ServiceAction",
                    &(unit.as_str(), op.as_str(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::PkgInstall { packages } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "PkgInstall",
                    &(packages.clone(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::PkgRemove { packages } => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "PkgRemove",
                    &(packages.clone(), dry_run),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
            GuardAction::SystemUpdate => conn
                .call_method(
                    Some(GUARD_BUS_NAME),
                    GUARD_OBJECT_PATH,
                    Some(GUARD_INTERFACE_NAME),
                    "SystemUpdate",
                    &(dry_run,),
                )
                .map_err(map_dbus_call_err)?
                .body()
                .deserialize()
                .map_err(map_dbus_decode_err)?,
        };

        serde_json::from_str(&raw_json)
            .map_err(|e| NukaError::Io(format!("invalid GuardOutcome JSON from D-Bus: {e}")))
    }
}

#[allow(clippy::needless_pass_by_value)]
fn map_dbus_call_err(err: zbus::Error) -> NukaError {
    let msg = err.to_string();
    if msg.contains("AccessDenied") {
        NukaError::PermissionDenied(msg)
    } else if msg.contains("InvalidArgs") {
        NukaError::ValidationFailed(msg)
    } else {
        NukaError::DaemonUnavailable(format!("org.nukaos.Guard1 call failed: {msg}"))
    }
}

#[allow(clippy::needless_pass_by_value)]
fn map_dbus_decode_err(err: zbus::Error) -> NukaError {
    NukaError::Io(format!("failed to decode D-Bus reply: {err}"))
}

#[cfg(test)]
mod tests {
    use std::path::Path;
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::time::Duration;

    use tempfile::tempdir;

    use super::*;
    use crate::tx::SnapshotEntry;

    struct StubBackend {
        snaps: AtomicU64,
    }

    impl GuardBackend for StubBackend {
        fn create_snapshot(&self, _actor: &str, _reason: &str) -> NukaResult<u64> {
            Ok(self.snaps.fetch_add(1, Ordering::SeqCst) + 1)
        }
        fn list_snapshots(&self) -> NukaResult<Vec<SnapshotEntry>> {
            Ok(vec![SnapshotEntry {
                id: 1,
                description: "baseline".into(),
            }])
        }
        fn schedule_restore(&self, id: u64) -> NukaResult<String> {
            Ok(format!("scheduled #{id}"))
        }
        fn sync_system_theme(&self, _b: &Path) -> NukaResult<String> {
            Ok("synced".into())
        }
        fn apply_proxy_runtime(&self, _s: &Path) -> NukaResult<String> {
            Ok("applied".into())
        }
        fn service_action(&self, unit: &str, op: ServiceOp) -> NukaResult<String> {
            Ok(format!("{} {unit}", op.as_str()))
        }
        fn pkg_install(&self, pkgs: &[String]) -> NukaResult<String> {
            Ok(format!("installed {}", pkgs.join(",")))
        }
        fn pkg_remove(&self, pkgs: &[String]) -> NukaResult<String> {
            Ok(format!("removed {}", pkgs.join(",")))
        }
        fn system_update(&self) -> NukaResult<String> {
            Ok("upgraded".into())
        }
    }

    struct StubPolkit {
        allow: bool,
    }

    impl PolkitAuthorizer for StubPolkit {
        fn check_authorization(
            &self,
            _caller: &CallerIdentity,
            _action_id: &str,
            _allow_interaction: bool,
        ) -> NukaResult<bool> {
            Ok(self.allow)
        }
    }

    #[test]
    fn dispatcher_enforces_polkit_pre_snapshot_lock_and_audit() {
        let dir = tempdir().expect("tempdir");
        let cfg = GuardConfig {
            lock_path: dir.path().join("tx.lock"),
            audit_log_path: dir.path().join("ai-audit.jsonl"),
            lock_timeout: Duration::from_millis(80),
        };
        let caller = CallerIdentity {
            bus_name: ":1.42".into(),
            uid: 1000,
            pid: Some(4242),
        };

        // 1. Denied by Polkit -> rejected + audit entry written
        let deny_disp = GuardDispatcher::new(
            cfg.clone(),
            Arc::new(StubBackend {
                snaps: AtomicU64::new(0),
            }),
            Arc::new(StubPolkit { allow: false }),
        );
        let denied = deny_disp
            .dispatch(&caller, &GuardAction::SystemUpdate, false)
            .expect_err("must deny when polkit refuses");
        assert!(matches!(denied, NukaError::PermissionDenied(_)));
        let audit_after_deny = std::fs::read_to_string(&cfg.audit_log_path).expect("audit");
        assert!(audit_after_deny.contains("POLKIT_DENIED(org.nukaos.guard.system-update)"));

        // 2. Approved by Polkit -> pre-snapshot #1 created + action executed + audit logged
        let allow_disp = GuardDispatcher::new(
            cfg.clone(),
            Arc::new(StubBackend {
                snaps: AtomicU64::new(0),
            }),
            Arc::new(StubPolkit { allow: true }),
        );
        let ok = allow_disp
            .dispatch(
                &caller,
                &GuardAction::PkgInstall {
                    packages: vec!["ripgrep".into()],
                },
                false,
            )
            .expect("approved install");
        assert_eq!(ok.pre_snapshot, Some(1));
        assert!(ok.audit_written);
        assert_eq!(ok.detail, "installed ripgrep");
    }
}
