use std::env;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Instant;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tracing::{info, warn};

use crate::protocol::{
    APPROVAL_UI_BIN, AuthMethod, POLKIT_HELPER_BIN, PRIMARY_AUDIT_LOG_PATH, PolkitChallenge,
    PolkitDecision, PolkitHelperTranscript, RiskTier, append_polkit_audit_record,
    build_approval_ui_request, build_polkit_audit_record, classify_polkit_tier,
    default_fallback_audit_log_path, parse_approval_ui_output,
};

/// D-Bus object path registered with `org.freedesktop.PolicyKit1.Authority`.
pub const POLKIT_AGENT_OBJECT_PATH: &str = "/org/nukaos/PolicyKit1/AuthenticationAgent";

/// Runtime configuration for `nuka-polkit-agent`.
#[derive(Debug, Clone)]
pub struct AgentConfig {
    pub approval_ui_bin: PathBuf,
    pub helper_bin: PathBuf,
    pub primary_audit_log: PathBuf,
    pub fallback_audit_log: PathBuf,
    pub session_id: Option<String>,
    pub locale: String,
}

impl Default for AgentConfig {
    fn default() -> Self {
        Self {
            approval_ui_bin: PathBuf::from(APPROVAL_UI_BIN),
            helper_bin: PathBuf::from(POLKIT_HELPER_BIN),
            primary_audit_log: PathBuf::from(PRIMARY_AUDIT_LOG_PATH),
            fallback_audit_log: default_fallback_audit_log_path(),
            session_id: env::var("XDG_SESSION_ID")
                .ok()
                .filter(|s| !s.trim().is_empty()),
            locale: env::var("LANG")
                .ok()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or_else(|| "en_US.UTF-8".into()),
        }
    }
}

/// Diagnostic snapshot returned by `nuka-polkit-agent status --json`.
#[allow(clippy::struct_excessive_bools)]
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct AgentStatus {
    pub platform: String,
    pub object_path: String,
    pub approval_ui_bin: String,
    pub approval_ui_available: bool,
    pub polkit_helper_bin: String,
    pub polkit_helper_available: bool,
    pub fprintd_available: bool,
    pub dbus_bridge_available: bool,
    pub session_id: Option<String>,
    pub primary_audit_log: String,
    pub fallback_audit_log: String,
}

/// Sanitized result of processing a single [`PolkitChallenge`] (never includes passwords).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ChallengeOutcome {
    pub action_id: String,
    pub tier: RiskTier,
    pub approved: bool,
    pub timed_out: bool,
    pub auth_method: Option<AuthMethod>,
    pub helper_verified: Option<bool>,
    pub audit_log_path: Option<String>,
    pub duration_ms: u64,
    pub errors: Vec<String>,
}

/// Probe host capabilities for `nuka-polkit-agent status`.
#[must_use]
pub fn probe_status(config: &AgentConfig) -> AgentStatus {
    let approval_ui_available = is_executable_available(&config.approval_ui_bin);
    let polkit_helper_available = is_executable_available(&config.helper_bin);
    let fprintd_available = is_executable_available(Path::new("fprintd-list"));
    let dbus_bridge_available = check_dbus_bridge_available();

    AgentStatus {
        platform: env::consts::OS.to_owned(),
        object_path: POLKIT_AGENT_OBJECT_PATH.to_owned(),
        approval_ui_bin: config.approval_ui_bin.display().to_string(),
        approval_ui_available,
        polkit_helper_bin: config.helper_bin.display().to_string(),
        polkit_helper_available,
        fprintd_available,
        dbus_bridge_available,
        session_id: config.session_id.clone(),
        primary_audit_log: config.primary_audit_log.display().to_string(),
        fallback_audit_log: config.fallback_audit_log.display().to_string(),
    }
}

/// Extract a Unix username from Polkit identity strings (e.g. `"unix-user:nuka"` -> `"nuka"`).
#[must_use]
pub fn resolve_identity_username(identities: &[String]) -> String {
    let current_user = env::var("USER")
        .ok()
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty());
    let mut first_user: Option<String> = None;
    for ident in identities {
        let trimmed = ident.trim();
        if trimmed.starts_with("unix-group:") || trimmed == "unix-group" {
            continue;
        }
        let candidate = if let Some(user) = trimmed.strip_prefix("unix-user:") {
            let user = user.trim();
            (!user.is_empty()).then_some(user)
        } else if !trimmed.is_empty() && !trimmed.contains(':') {
            Some(trimmed)
        } else {
            None
        };
        if let Some(user) = candidate {
            if current_user.as_deref() == Some(user) {
                return user.to_owned();
            }
            if first_user.is_none() {
                first_user = Some(user.to_owned());
            }
        }
    }
    first_user.or(current_user).unwrap_or_else(|| "root".into())
}

/// Launch `nuka-approval-ui --request-json <payload>` and parse its [`PolkitDecision`].
pub fn invoke_approval_ui(
    config: &AgentConfig,
    challenge: &PolkitChallenge,
) -> NukaResult<PolkitDecision> {
    let payload = serde_json::to_string(&build_approval_ui_request(challenge))?;
    let output = Command::new(&config.approval_ui_bin)
        .arg("--request-json")
        .arg(payload)
        .output()
        .map_err(|err| {
            NukaError::DaemonUnavailable(format!(
                "failed to launch '{}': {err}",
                config.approval_ui_bin.display()
            ))
        })?;

    let stdout = String::from_utf8_lossy(&output.stdout);
    let code = output.status.code().unwrap_or(1);
    Ok(parse_approval_ui_output(&stdout, code))
}

/// Execute PAM verification via Polkit >= 127 socket (`/run/polkit/agent-helper.socket`)
/// or legacy setuid `/usr/lib/polkit-1/polkit-agent-helper-1` on Linux.
#[cfg(target_os = "linux")]
#[allow(clippy::too_many_lines)]
pub fn verify_with_polkit_helper(
    config: &AgentConfig,
    username: &str,
    cookie: &str,
    password: Option<&str>,
) -> NukaResult<PolkitHelperTranscript> {
    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::net::UnixStream;
    use std::process::Stdio;

    use crate::protocol::HelperLine;

    const POLKIT_HELPER_SOCKET: &str = "/run/polkit/agent-helper.socket";

    if username.contains(['\r', '\n']) || cookie.contains(['\r', '\n']) {
        return Err(NukaError::ValidationFailed(
            "polkit username/cookie must not contain newline characters".into(),
        ));
    }
    if let Some(pwd) = password
        && pwd.contains(['\r', '\n'])
    {
        return Err(NukaError::ValidationFailed(
            "polkit password must not contain newline characters".into(),
        ));
    }

    // Modern Arch Linux (Polkit >= 127) uses systemd socket activation instead of setuid helper.
    // Only use the system socket when the default helper path is configured so explicit `--helper-bin` overrides work.
    if config.helper_bin == Path::new(POLKIT_HELPER_BIN)
        && Path::new(POLKIT_HELPER_SOCKET).exists()
        && let Ok(stream) = UnixStream::connect(POLKIT_HELPER_SOCKET)
    {
        let mut writer = stream.try_clone()?;
        writeln!(writer, "{username}")?;
        writeln!(writer, "{cookie}")?;
        writer.flush()?;

        let mut transcript = PolkitHelperTranscript::new();
        let mut password_sent = false;
        let reader = BufReader::new(stream);
        for line_res in reader.lines() {
            let line = line_res?;
            let parsed = transcript.feed_line(&line);
            match parsed {
                HelperLine::PamPromptEchoOff(_) => {
                    if password_sent {
                        transcript.feed_line("FAILURE");
                        break;
                    }
                    let Some(pwd) = password else {
                        transcript.feed_line("FAILURE");
                        break;
                    };
                    writeln!(writer, "{pwd}")?;
                    writer.flush()?;
                    password_sent = true;
                }
                HelperLine::PamPromptEchoOn(_) => {
                    transcript.feed_line("FAILURE");
                    break;
                }
                _ => {}
            }
            if transcript.is_terminal() {
                break;
            }
        }
        if !transcript.is_terminal() {
            transcript.feed_line("FAILURE");
        }
        return Ok(transcript);
    }

    let mut child = Command::new(&config.helper_bin)
        .arg(username)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|err| {
            NukaError::DaemonUnavailable(format!(
                "failed to spawn polkit helper '{}': {err}",
                config.helper_bin.display()
            ))
        })?;

    let mut stdin = child
        .stdin
        .take()
        .ok_or_else(|| NukaError::Io("polkit helper stdin pipe unavailable".into()))?;
    let stdout = child
        .stdout
        .take()
        .ok_or_else(|| NukaError::Io("polkit helper stdout pipe unavailable".into()))?;

    let mut transcript = PolkitHelperTranscript::new();
    let mut aborted_early = false;
    let io_res: std::io::Result<()> = (|| {
        writeln!(stdin, "{cookie}")?;
        stdin.flush()?;

        let mut password_sent = false;
        let reader = BufReader::new(stdout);
        for line_res in reader.lines() {
            let line = line_res?;
            let parsed = transcript.feed_line(&line);
            match parsed {
                HelperLine::PamPromptEchoOff(_) => {
                    if password_sent {
                        transcript.feed_line("FAILURE");
                        aborted_early = true;
                        break;
                    }
                    let Some(pwd) = password else {
                        transcript.feed_line("FAILURE");
                        aborted_early = true;
                        break;
                    };
                    writeln!(stdin, "{pwd}")?;
                    stdin.flush()?;
                    password_sent = true;
                }
                HelperLine::PamPromptEchoOn(_) => {
                    transcript.feed_line("FAILURE");
                    aborted_early = true;
                    break;
                }
                _ => {}
            }
            if transcript.is_terminal() {
                break;
            }
        }
        Ok(())
    })();

    drop(stdin);
    if io_res.is_err() || aborted_early {
        let _ = child.kill();
    }
    let status = child.wait()?;
    io_res?;
    if !transcript.is_terminal() {
        if status.success() {
            transcript.feed_line("SUCCESS");
        } else {
            transcript.feed_line("FAILURE");
        }
    }
    Ok(transcript)
}

/// Non-Linux stub returning a clear error when invoking the Linux-only PAM helper.
#[cfg(not(target_os = "linux"))]
pub fn verify_with_polkit_helper(
    config: &AgentConfig,
    _username: &str,
    _cookie: &str,
    _password: Option<&str>,
) -> NukaResult<PolkitHelperTranscript> {
    Err(NukaError::DaemonUnavailable(format!(
        "polkit helper '{}' is only available on Linux",
        config.helper_bin.display()
    )))
}

/// Handle a single Polkit authentication challenge end-to-end:
/// prompt via `nuka-approval-ui`, verify via `polkit-agent-helper-1` (unless `skip_helper`),
/// and write a password-free audit record.
pub fn handle_challenge(
    config: &AgentConfig,
    challenge: &PolkitChallenge,
    skip_helper: bool,
) -> NukaResult<ChallengeOutcome> {
    let started = Instant::now();
    let tier = classify_polkit_tier(&challenge.action_id);
    let decision = invoke_approval_ui(config, challenge)?;

    let mut helper_verified = None;
    let mut errors = Vec::new();

    if let PolkitDecision::Approved {
        ref password,
        method,
    } = decision
        && !skip_helper
    {
        let username = resolve_identity_username(&challenge.identities);
        let secret = match method {
            AuthMethod::Password => password.as_deref(),
            AuthMethod::Fingerprint => None,
        };
        match verify_with_polkit_helper(config, &username, &challenge.cookie, secret) {
            Ok(transcript) => {
                helper_verified = Some(transcript.is_success());
                errors.extend(transcript.errors().iter().cloned());
            }
            Err(err) => {
                helper_verified = Some(false);
                errors.push(err.to_string());
            }
        }
    }

    let duration_ms = u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX);
    let uid = current_uid();
    let audit_record =
        build_polkit_audit_record(challenge, &decision, helper_verified, uid, duration_ms);

    let audit_log_path = match append_polkit_audit_record(
        &config.primary_audit_log,
        &config.fallback_audit_log,
        &audit_record,
    ) {
        Ok(path) => Some(path.display().to_string()),
        Err(err) => {
            warn!("failed to persist polkit audit log: {err}");
            errors.push(err.to_string());
            None
        }
    };

    let approved = decision.is_approved() && helper_verified != Some(false);
    let timed_out = matches!(decision, PolkitDecision::TimedOut);

    info!(
        action_id = %challenge.action_id,
        tier = %tier,
        approved,
        timed_out,
        duration_ms,
        "polkit challenge handled"
    );

    Ok(ChallengeOutcome {
        action_id: challenge.action_id.clone(),
        tier,
        approved,
        timed_out,
        auth_method: decision.method(),
        helper_verified,
        audit_log_path,
        duration_ms,
        errors,
    })
}

/// Start the persistent Linux Polkit Authentication Agent registered on the System D-Bus.
///
/// Uses a zero-extra-crate `Gio.DBus` bridge (`python3` + `gi.repository.Gio`, standard on
/// Arch Linux desktop installs) that registers `/org/nukaos/PolicyKit1/AuthenticationAgent`
/// with `org.freedesktop.PolicyKit1.Authority` and delegates every `BeginAuthentication`
/// request back to this binary's `handle-challenge --stdin` subcommand.
#[cfg(target_os = "linux")]
pub fn serve_polkit_agent(config: &AgentConfig) -> NukaResult<()> {
    let session_id = resolve_linux_session_id(config)?;
    let self_exe = env::current_exe()
        .map_err(|err| NukaError::Io(format!("resolve nuka-polkit-agent binary path: {err}")))?;

    info!(
        session_id = %session_id,
        object_path = POLKIT_AGENT_OBJECT_PATH,
        "registering NukaOS Polkit authentication agent on system D-Bus"
    );

    let mut child = Command::new("python3")
        .arg("-c")
        .arg(LINUX_DBUS_AGENT_BRIDGE_PY)
        .stdin(std::process::Stdio::piped())
        .env("NUKA_POLKIT_AGENT_BIN", self_exe)
        .env("NUKA_POLKIT_SESSION_ID", session_id)
        .env("NUKA_POLKIT_LOCALE", &config.locale)
        .env("NUKA_POLKIT_OBJECT_PATH", POLKIT_AGENT_OBJECT_PATH)
        .env("NUKA_POLKIT_APPROVAL_UI", &config.approval_ui_bin)
        .env("NUKA_POLKIT_HELPER_BIN", &config.helper_bin)
        .env("NUKA_POLKIT_AUDIT_LOG", &config.primary_audit_log)
        .spawn()
        .map_err(|err| {
            NukaError::DaemonUnavailable(format!("failed to launch python3 D-Bus bridge: {err}"))
        })?;
    // Keep the write end of stdin open while parent lives; if parent is terminated, Python sees EOF/HUP and unregisters cleanly.
    let _parent_keepalive = child.stdin.take();
    let status = child.wait().map_err(|err| {
        NukaError::DaemonUnavailable(format!("failed waiting on python3 D-Bus bridge: {err}"))
    })?;

    if !status.success() {
        return Err(NukaError::DaemonUnavailable(format!(
            "polkit D-Bus agent exited with status {status}"
        )));
    }
    Ok(())
}

/// Non-Linux stub for `serve_polkit_agent`.
#[cfg(not(target_os = "linux"))]
pub fn serve_polkit_agent(_config: &AgentConfig) -> NukaResult<()> {
    Err(NukaError::DaemonUnavailable(
        "nuka-polkit-agent serve requires a Linux Polkit D-Bus session".into(),
    ))
}

#[cfg(target_os = "linux")]
fn resolve_linux_session_id(config: &AgentConfig) -> NukaResult<String> {
    if let Some(id) = config
        .session_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        return Ok(id.to_owned());
    }
    if let Ok(out) = Command::new("loginctl")
        .args(["show-session", "auto", "-p", "Id", "--value"])
        .output()
        && out.status.success()
    {
        let id = String::from_utf8_lossy(&out.stdout).trim().to_owned();
        if !id.is_empty() {
            return Ok(id);
        }
    }
    // For `systemd --user` services where `XDG_SESSION_ID` is unset, query logind Display session before `/proc/self/sessionid`.
    if let Ok(user) = env::var("USER")
        && !user.trim().is_empty()
        && let Ok(out) = Command::new("loginctl")
            .args(["show-user", user.trim(), "-p", "Display", "--value"])
            .output()
        && out.status.success()
    {
        let id = String::from_utf8_lossy(&out.stdout).trim().to_owned();
        if !id.is_empty() {
            return Ok(id);
        }
    }
    if let Ok(raw) = std::fs::read_to_string("/proc/self/sessionid") {
        let id = raw.trim();
        if !id.is_empty() && id != "4294967295" {
            return Ok(id.to_owned());
        }
    }
    Err(NukaError::DaemonUnavailable(
        "cannot determine active logind XDG_SESSION_ID for Polkit registration".into(),
    ))
}

#[cfg(target_os = "linux")]
const LINUX_DBUS_AGENT_BRIDGE_PY: &str = r#"
import json
import os
import signal
import subprocess
import sys
import threading

from gi.repository import Gio, GLib

INTROSPECTION_XML = """
<node>
  <interface name="org.freedesktop.PolicyKit1.AuthenticationAgent">
    <method name="BeginAuthentication">
      <arg name="action_id" type="s" direction="in"/>
      <arg name="message" type="s" direction="in"/>
      <arg name="icon_name" type="s" direction="in"/>
      <arg name="details" type="a{ss}" direction="in"/>
      <arg name="cookie" type="s" direction="in"/>
      <arg name="identities" type="a(sa{sv})" direction="in"/>
    </method>
    <method name="CancelAuthentication">
      <arg name="cookie" type="s" direction="in"/>
    </method>
  </interface>
</node>
"""

AGENT_BIN = os.environ["NUKA_POLKIT_AGENT_BIN"]
SESSION_ID = os.environ["NUKA_POLKIT_SESSION_ID"]
LOCALE = os.environ.get("NUKA_POLKIT_LOCALE", "en_US.UTF-8")
OBJECT_PATH = os.environ["NUKA_POLKIT_OBJECT_PATH"]
APPROVAL_UI = os.environ.get("NUKA_POLKIT_APPROVAL_UI", "nuka-approval-ui")
HELPER_BIN = os.environ.get("NUKA_POLKIT_HELPER_BIN", "/usr/lib/polkit-1/polkit-agent-helper-1")
AUDIT_LOG = os.environ.get("NUKA_POLKIT_AUDIT_LOG", "/var/log/nuka/ai-audit.jsonl")

active_procs = {}
cancelled_cookies = set()
active_lock = threading.Lock()
shutting_down = False

def _decode_identities(raw_identities):
    names = []
    for kind, props in raw_identities:
        if kind == "unix-user" and "uid" in props:
            uid = int(props["uid"])
            try:
                import pwd
                names.append(f"unix-user:{pwd.getpwuid(uid).pw_name}")
            except Exception:
                names.append(f"unix-user:{uid}")
        elif kind == "unix-group" and "gid" in props:
            names.append(f"unix-group:{int(props['gid'])}")
        else:
            names.append(str(kind))
    return names

def _handle_begin(invocation, params):
    cookie = None
    try:
        action_id, message, icon_name, details, cookie, raw_identities = params.unpack()
        with active_lock:
            if cookie in cancelled_cookies:
                cancelled_cookies.discard(cookie)
                invocation.return_dbus_error(
                    "org.freedesktop.PolicyKit1.Error.Cancelled",
                    "Authentication cancelled",
                )
                return
        challenge = {
            "action_id": action_id,
            "message": message,
            "cookie": cookie,
            "identities": _decode_identities(raw_identities),
            "details": dict(details),
            "icon_name": icon_name or None,
        }
        proc = subprocess.Popen(
            [
                AGENT_BIN,
                "--approval-ui", APPROVAL_UI,
                "--helper-bin", HELPER_BIN,
                "--audit-log", AUDIT_LOG,
                "handle-challenge",
                "--stdin",
            ],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            start_new_session=True,
        )
        with active_lock:
            if cookie in cancelled_cookies:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except Exception:
                    proc.terminate()
            active_procs[cookie] = proc
        try:
            stdout, stderr = proc.communicate(json.dumps(challenge))
        finally:
            with active_lock:
                active_procs.pop(cookie, None)
                was_cancelled = cookie in cancelled_cookies
                cancelled_cookies.discard(cookie)

        if was_cancelled:
            invocation.return_dbus_error(
                "org.freedesktop.PolicyKit1.Error.Cancelled",
                "Authentication cancelled",
            )
            return
        if proc.returncode == 0:
            invocation.return_value(None)
            return
        if proc.returncode == 2:
            invocation.return_dbus_error(
                "org.freedesktop.PolicyKit1.Error.Cancelled",
                "Authentication cancelled or timed out",
            )
            return
        invocation.return_dbus_error(
            "org.freedesktop.PolicyKit1.Error.Failed",
            (stderr or stdout or "Authentication failed").strip(),
        )
    except Exception as exc:
        if cookie is not None:
            with active_lock:
                active_procs.pop(cookie, None)
                cancelled_cookies.discard(cookie)
        invocation.return_dbus_error(
            "org.freedesktop.PolicyKit1.Error.Failed",
            str(exc) or "Authentication failed",
        )

def on_method_call(_conn, _sender, _path, _iface, method_name, params, invocation):
    if method_name == "BeginAuthentication":
        t = threading.Thread(target=_handle_begin, args=(invocation, params), daemon=True)
        t.start()
    elif method_name == "CancelAuthentication":
        (cookie,) = params.unpack()
        with active_lock:
            cancelled_cookies.add(cookie)
            proc = active_procs.get(cookie)
            if proc is not None:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                except Exception:
                    proc.terminate()
        invocation.return_value(None)

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
node_info = Gio.DBusNodeInfo.new_for_xml(INTROSPECTION_XML)
reg_id = bus.register_object(
    OBJECT_PATH,
    node_info.interfaces[0],
    on_method_call,
    None,
    None,
)

subject = ("unix-session", {"session-id": GLib.Variant("s", SESSION_ID)})
bus.call_sync(
    "org.freedesktop.PolicyKit1",
    "/org/freedesktop/PolicyKit1/Authority",
    "org.freedesktop.PolicyKit1.Authority",
    "RegisterAuthenticationAgent",
    GLib.Variant("((sa{sv})ss)", (subject, LOCALE, OBJECT_PATH)),
    None,
    Gio.DBusCallFlags.NONE,
    -1,
    None,
)

loop = GLib.MainLoop()

def _shutdown(*_args):
    global shutting_down
    if shutting_down:
        return GLib.SOURCE_REMOVE
    shutting_down = True
    with active_lock:
        procs = list(active_procs.values())
    for proc in procs:
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except Exception:
            try:
                proc.terminate()
            except Exception:
                pass
    try:
        bus.call_sync(
            "org.freedesktop.PolicyKit1",
            "/org/freedesktop/PolicyKit1/Authority",
            "org.freedesktop.PolicyKit1.Authority",
            "UnregisterAuthenticationAgent",
            GLib.Variant("((sa{sv})s)", (subject, OBJECT_PATH)),
            None,
            Gio.DBusCallFlags.NONE,
            -1,
            None,
        )
    except Exception:
        pass
    bus.unregister_object(reg_id)
    loop.quit()
    return GLib.SOURCE_REMOVE

def _on_parent_stdin(_source, condition):
    if condition & (GLib.IOCondition.HUP | GLib.IOCondition.ERR):
        return _shutdown()
    try:
        if not os.read(sys.stdin.fileno(), 64):
            return _shutdown()
    except OSError:
        return _shutdown()
    return GLib.SOURCE_CONTINUE

GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _shutdown)
GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _shutdown)
GLib.io_add_watch(
    sys.stdin.fileno(),
    GLib.PRIORITY_DEFAULT,
    GLib.IOCondition.IN | GLib.IOCondition.HUP | GLib.IOCondition.ERR,
    _on_parent_stdin,
)
loop.run()
"#;

fn current_uid() -> u32 {
    #[cfg(target_os = "linux")]
    {
        if let Ok(status) = std::fs::read_to_string("/proc/self/status") {
            for line in status.lines() {
                if let Some(rest) = line.strip_prefix("Uid:")
                    && let Some(first) = rest.split_whitespace().next()
                    && let Ok(uid) = first.parse::<u32>()
                {
                    return uid;
                }
            }
        }
    }
    0
}

fn check_dbus_bridge_available() -> bool {
    #[cfg(target_os = "linux")]
    {
        Command::new("python3")
            .args(["-c", "from gi.repository import Gio, GLib"])
            .output()
            .is_ok_and(|o| o.status.success())
    }
    #[cfg(not(target_os = "linux"))]
    {
        false
    }
}

fn is_executable_available(bin: &Path) -> bool {
    if bin.components().count() > 1 {
        return bin.is_file();
    }
    let Some(path_var) = env::var_os("PATH") else {
        return false;
    };
    for dir in env::split_paths(&path_var) {
        let candidate = dir.join(bin);
        if candidate.is_file() {
            return true;
        }
        #[cfg(windows)]
        {
            for ext in ["exe", "cmd", "bat"] {
                if candidate.with_extension(ext).is_file() {
                    return true;
                }
            }
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_unix_user_identity_cleanly() {
        assert_eq!(
            resolve_identity_username(&["unix-user:nuka".into()]),
            "nuka"
        );
        assert_eq!(resolve_identity_username(&["alice".into()]), "alice");
    }

    #[test]
    fn probes_agent_status_without_panicking() {
        let cfg = AgentConfig::default();
        let status = probe_status(&cfg);
        assert_eq!(status.object_path, POLKIT_AGENT_OBJECT_PATH);
        assert_ne!(status.platform, "");
        assert_ne!(status.primary_audit_log, "");
    }
}
