use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[allow(clippy::struct_excessive_bools)]
pub struct BackendAvailability {
    pub mpv: bool,
    pub vlc: bool,
    pub ffprobe: bool,
    pub yt_dlp: bool,
    pub recommended: String,
    pub ipc_socket: PathBuf,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct LivePlaybackStatus {
    pub running: bool,
    pub engine: String,
    pub target: String,
    pub title: String,
    pub paused: bool,
    pub position_secs: f64,
    pub duration_secs: f64,
    pub volume: f64,
    pub muted: bool,
    pub speed: f64,
    pub hwdec: String,
}

impl Default for LivePlaybackStatus {
    fn default() -> Self {
        Self {
            running: false,
            engine: "mpv".into(),
            target: String::new(),
            title: String::new(),
            paused: true,
            position_secs: 0.0,
            duration_secs: 0.0,
            volume: 85.0,
            muted: false,
            speed: 1.0,
            hwdec: "auto-safe".into(),
        }
    }
}

#[must_use]
pub fn default_ipc_socket() -> PathBuf {
    if let Ok(explicit) = std::env::var("NUKA_PLAYER_SOCK")
        && !explicit.trim().is_empty()
    {
        return PathBuf::from(explicit);
    }
    if let Ok(xdg) = std::env::var("XDG_RUNTIME_DIR")
        && !xdg.trim().is_empty()
    {
        return PathBuf::from(xdg).join("nuka").join("player.sock");
    }
    NukaPaths::home_dir()
        .join(".local")
        .join("state")
        .join("nuka")
        .join("player.sock")
}

fn binary_on_path(name: &str) -> bool {
    let Some(paths) = std::env::var_os("PATH") else {
        return false;
    };
    for dir in std::env::split_paths(&paths) {
        if dir.join(name).is_file() {
            return true;
        }
        #[cfg(windows)]
        if dir.join(format!("{name}.exe")).is_file() {
            return true;
        }
    }
    false
}

#[must_use]
pub fn detect_backends() -> BackendAvailability {
    let mpv = binary_on_path("mpv");
    let vlc = binary_on_path("vlc") || binary_on_path("cvlc");
    let ffprobe = binary_on_path("ffprobe");
    let yt_dlp = binary_on_path("yt-dlp");
    let recommended = if mpv {
        "mpv"
    } else if vlc {
        "vlc"
    } else {
        "qt-multimedia"
    }
    .to_owned();
    BackendAvailability {
        mpv,
        vlc,
        ffprobe,
        yt_dlp,
        recommended,
        ipc_socket: default_ipc_socket(),
    }
}

/// Build optimal Wayland/Vulkan `mpv` CLI launch arguments with hardware-decode & VM safety.
#[must_use]
pub fn build_mpv_args(
    target: &str,
    socket: &Path,
    hwdec: &str,
    start_secs: f64,
    audio_only: bool,
    is_vm: bool,
) -> Vec<String> {
    let mut args = vec![
        "--idle=yes".into(),
        "--keep-open=yes".into(),
        "--force-window=immediate".into(),
        "--sub-auto=fuzzy".into(),
        format!("--input-ipc-server={}", socket.display()),
        format!("--hwdec={hwdec}"),
    ];
    if is_vm {
        args.push("--vo=gpu".into());
    } else {
        args.push("--vo=gpu-next".into());
        args.push("--gpu-context=wayland".into());
    }
    if audio_only {
        args.push("--no-video".into());
    }
    if start_secs >= 1.0 {
        args.push(format!("--start={start_secs:.2}"));
    }
    args.push("--".into());
    args.push(target.to_owned());
    args
}

/// Format an `mpv` JSON-RPC IPC command line.
#[must_use]
pub fn format_mpv_ipc_payload(command: &[Value]) -> String {
    let mut line = json!({ "command": command }).to_string();
    line.push('\n');
    line
}

#[cfg(unix)]
pub fn send_mpv_ipc(socket: &Path, command: &[Value]) -> NukaResult<Value> {
    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::net::UnixStream;
    use std::time::Duration;

    let mut stream = UnixStream::connect(socket)
        .map_err(|e| NukaError::Io(format!("mpv ipc connect {}: {e}", socket.display())))?;
    let _ = stream.set_read_timeout(Some(Duration::from_millis(600)));
    let _ = stream.set_write_timeout(Some(Duration::from_millis(400)));

    let payload = format_mpv_ipc_payload(command);
    stream.write_all(payload.as_bytes())?;
    stream.flush()?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    for _ in 0..32 {
        line.clear();
        let n = reader.read_line(&mut line)?;
        if n == 0 {
            break;
        }
        if let Ok(val) = serde_json::from_str::<Value>(&line)
            && val.get("error").is_some()
        {
            return Ok(val);
        }
    }
    Err(NukaError::Io("no reply from mpv ipc".into()))
}

#[cfg(not(unix))]
pub fn send_mpv_ipc(_socket: &Path, _command: &[Value]) -> NukaResult<Value> {
    Err(NukaError::Io(
        "mpv Unix IPC socket is only available on Unix platforms".into(),
    ))
}

#[must_use]
pub fn query_live_status(socket: &Path) -> LivePlaybackStatus {
    let mut st = LivePlaybackStatus::default();
    let get = |prop: &str| -> Option<Value> {
        let resp = send_mpv_ipc(socket, &[json!("get_property"), json!(prop)]).ok()?;
        if resp.get("error").and_then(Value::as_str) == Some("success") {
            resp.get("data").cloned()
        } else {
            None
        }
    };
    let Some(paused) = get("pause").and_then(|v| v.as_bool()) else {
        return st;
    };
    st.running = true;
    st.paused = paused;
    st.target = get("path")
        .and_then(|v| v.as_str().map(str::to_owned))
        .unwrap_or_default();
    st.title = get("media-title")
        .and_then(|v| v.as_str().map(str::to_owned))
        .unwrap_or_default();
    st.position_secs = get("time-pos").and_then(|v| v.as_f64()).unwrap_or(0.0);
    st.duration_secs = get("duration").and_then(|v| v.as_f64()).unwrap_or(0.0);
    st.volume = get("volume").and_then(|v| v.as_f64()).unwrap_or(85.0);
    st.muted = get("mute").and_then(|v| v.as_bool()).unwrap_or(false);
    st.speed = get("speed").and_then(|v| v.as_f64()).unwrap_or(1.0);
    st.hwdec = get("hwdec-current")
        .and_then(|v| v.as_str().map(str::to_owned))
        .unwrap_or_else(|| "sw".into());
    st
}

/// Launch or drive an active `mpv` (or `vlc` fallback) playback session cleanly.
pub fn play_target(
    target: &str,
    socket: &Path,
    hwdec: &str,
    start_secs: f64,
    audio_only: bool,
    is_vm: bool,
) -> NukaResult<String> {
    if let Some(parent) = socket.parent() {
        let _ = std::fs::create_dir_all(parent);
    }

    // If an mpv IPC instance is already active, configure start offset first so loadfile opens
    // directly at the resume position without racing an asynchronous post-load seek.
    let start_prop = if start_secs.is_finite() && start_secs >= 1.0 {
        format!("{start_secs:.1}")
    } else {
        "none".into()
    };
    if send_mpv_ipc(
        socket,
        &[json!("set_property"), json!("start"), json!(start_prop)],
    )
    .is_ok()
        && send_mpv_ipc(
            socket,
            &[json!("loadfile"), json!(target), json!("replace")],
        )
        .is_ok()
    {
        let _ = send_mpv_ipc(
            socket,
            &[json!("set_property"), json!("pause"), json!(false)],
        );
        return Ok("mpv-ipc".into());
    }

    let avail = detect_backends();
    if avail.mpv {
        let args = build_mpv_args(target, socket, hwdec, start_secs, audio_only, is_vm);
        Command::new("mpv")
            .args(&args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|e| NukaError::Io(format!("spawn mpv: {e}")))?;
        return Ok("mpv".into());
    }

    if avail.vlc {
        let mut cmd = Command::new("vlc");
        if audio_only {
            cmd.arg("--no-video");
        }
        if start_secs >= 1.0 {
            cmd.arg(format!("--start-time={start_secs:.0}"));
        }
        cmd.arg("--")
            .arg(target)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|e| NukaError::Io(format!("spawn vlc: {e}")))?;
        return Ok("vlc".into());
    }

    Err(NukaError::NotFound(
        "neither `mpv` nor `vlc` is installed on PATH".into(),
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn builds_wayland_and_vm_safe_mpv_launch_arguments() {
        let sock = PathBuf::from("/run/user/1000/nuka/player.sock");
        let gpu_args = build_mpv_args("/vids/demo.mkv", &sock, "vaapi", 42.5, false, false);
        assert!(gpu_args.iter().any(|a| a == "--vo=gpu-next"));
        assert!(gpu_args.iter().any(|a| a == "--gpu-context=wayland"));
        assert!(gpu_args.iter().any(|a| a == "--hwdec=vaapi"));
        assert!(gpu_args.iter().any(|a| a == "--start=42.50"));

        let vm_args = build_mpv_args("/vids/demo.mkv", &sock, "no", 0.0, true, true);
        assert!(vm_args.iter().any(|a| a == "--vo=gpu"));
        assert!(vm_args.iter().any(|a| a == "--no-video"));
        assert!(vm_args.iter().any(|a| a == "--hwdec=no"));

        let payload = format_mpv_ipc_payload(&[json!("cycle"), json!("pause")]);
        assert!(payload.ends_with('\n'));
        assert!(payload.contains("\"cycle\""));
    }
}
