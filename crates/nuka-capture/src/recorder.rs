use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;

use clap::ValueEnum;
use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

use crate::capture::{
    CaptureTarget, bin_exists, default_recording_path, notify_desktop, play_nuka_sound,
    probe_capabilities, unix_timestamp_secs,
};
use crate::geometry::{
    CaptureRect, query_hyprland_active_window_rect, query_hyprland_focused_output,
    select_region_interactive,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum VideoFormat {
    Mp4,
    Webm,
    Gif,
}

impl VideoFormat {
    #[must_use]
    pub const fn ext(self) -> &'static str {
        match self {
            Self::Mp4 => "mp4",
            Self::Webm => "webm",
            Self::Gif => "gif",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum AudioSource {
    None,
    System,
    Mic,
    Both,
}

#[derive(Debug, Clone)]
pub struct RecordStartRequest {
    pub target: CaptureTarget,
    pub geometry: Option<CaptureRect>,
    pub fps: u32,
    pub format: VideoFormat,
    pub audio: AudioSource,
    pub output: Option<PathBuf>,
    pub play_sound: bool,
}

/// Live recording state persisted to `$XDG_RUNTIME_DIR/nuka/capture-recording.json`
/// and watched directly by `nuka-shell` Top Bar REC capsule.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct RecordingState {
    pub active: bool,
    pub pid: Option<u32>,
    pub backend: String,
    pub started_unix: u64,
    pub elapsed_secs: u64,
    pub output_path: PathBuf,
    pub raw_capture_path: Option<PathBuf>,
    pub format: VideoFormat,
    pub fps: u32,
    pub audio: AudioSource,
    pub geometry: Option<CaptureRect>,
}

#[must_use]
pub fn recording_state_path() -> PathBuf {
    NukaPaths::standard()
        .user_runtime_dir
        .join("capture-recording.json")
}

/// Read current recording status, automatically cleaning up stale PIDs.
#[must_use]
pub fn read_recording_status(state_file: &Path) -> RecordingState {
    let inactive = RecordingState {
        active: false,
        pid: None,
        backend: String::new(),
        started_unix: 0,
        elapsed_secs: 0,
        output_path: PathBuf::new(),
        raw_capture_path: None,
        format: VideoFormat::Mp4,
        fps: 60,
        audio: AudioSource::None,
        geometry: None,
    };

    let Ok(raw) = fs::read_to_string(state_file) else {
        return inactive;
    };
    let Ok(mut st) = serde_json::from_str::<RecordingState>(&raw) else {
        return inactive;
    };
    if !st.active {
        return st;
    }
    let alive = st.pid.is_some_and(process_is_alive);
    if !alive {
        st.active = false;
        st.pid = None;
        let _ = write_recording_state(state_file, &st);
        return st;
    }
    let now = unix_timestamp_secs();
    st.elapsed_secs = now.saturating_sub(st.started_unix);
    st
}

/// Start a hardware-accelerated (or VM software-fallback) Wayland screen recording.
pub fn start_recording(req: &RecordStartRequest, state_file: &Path) -> NukaResult<RecordingState> {
    let existing = read_recording_status(state_file);
    if existing.active {
        return Err(NukaError::BusyLock(format!(
            "recording already active (pid {})",
            existing.pid.unwrap_or(0)
        )));
    }

    let caps = probe_capabilities();
    let backend = caps.preferred_recorder.clone().ok_or_else(|| {
        NukaError::DaemonUnavailable(
            "no Wayland recorder found (install wl-screenrec, wf-recorder, or gpu-screen-recorder)"
                .to_owned(),
        )
    })?;

    let resolved_rect = match req.target {
        CaptureTarget::Region => {
            if let Some(r) = req.geometry {
                Some(r.align_even())
            } else {
                match select_region_interactive()? {
                    Some(r) => Some(r.align_even()),
                    None => {
                        return Err(NukaError::ValidationFailed(
                            "region selection cancelled".to_owned(),
                        ));
                    }
                }
            }
        }
        CaptureTarget::Window => Some(query_hyprland_active_window_rect()?.align_even()),
        CaptureTarget::Screen | CaptureTarget::All => None,
    };

    let final_output = req
        .output
        .clone()
        .unwrap_or_else(|| default_recording_path(req.format.ext()));
    if let Some(parent) = final_output.parent() {
        fs::create_dir_all(parent)?;
    }

    // For GIF target, record crisp lossless/fast MP4 first, then convert via 2-pass palettegen on stop
    let capture_path = if req.format == VideoFormat::Gif {
        final_output.with_extension("tmp.mp4")
    } else {
        final_output.clone()
    };

    let output_name = if req.target == CaptureTarget::Screen {
        query_hyprland_focused_output().ok()
    } else {
        None
    };

    let args = build_recorder_args(
        &backend,
        &capture_path,
        resolved_rect,
        output_name.as_deref(),
        req.fps.clamp(10, 120),
        req.audio,
        req.format,
        caps.vaapi_device.as_deref(),
    );

    if req.play_sound {
        play_nuka_sound("record-start");
    }

    let child = Command::new(&backend)
        .args(&args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| NukaError::DaemonUnavailable(format!("spawn {backend}: {e}")))?;

    let state = RecordingState {
        active: true,
        pid: Some(child.id()),
        backend,
        started_unix: unix_timestamp_secs(),
        elapsed_secs: 0,
        output_path: final_output,
        raw_capture_path: (req.format == VideoFormat::Gif).then_some(capture_path),
        format: req.format,
        fps: req.fps.clamp(10, 120),
        audio: req.audio,
        geometry: resolved_rect,
    };
    write_recording_state(state_file, &state)?;
    Ok(state)
}

/// Gracefully finalize the active screen recording (SIGINT ensures clean container trailers).
pub fn stop_recording(state_file: &Path, play_sound: bool) -> NukaResult<RecordingState> {
    let mut state = read_recording_status(state_file);
    if !state.active {
        return Ok(state);
    }

    if let Some(pid) = state.pid {
        send_sigint(pid);
        for _ in 0..40 {
            if !process_is_alive(pid) {
                break;
            }
            thread::sleep(Duration::from_millis(100));
        }
        if process_is_alive(pid) {
            send_sigterm(pid);
        }
    }

    // Optional high-palette GIF post-processing via ffmpeg
    if state.format == VideoFormat::Gif
        && let Some(raw_mp4) = &state.raw_capture_path
        && raw_mp4.is_file()
        && bin_exists("ffmpeg")
    {
        let _ = convert_mp4_to_gif(raw_mp4, &state.output_path, state.fps.min(20));
        let _ = fs::remove_file(raw_mp4);
    }

    state.active = false;
    state.pid = None;
    state.elapsed_secs = unix_timestamp_secs().saturating_sub(state.started_unix);
    write_recording_state(state_file, &state)?;

    if play_sound {
        play_nuka_sound("record-stop");
    }
    notify_desktop(
        "Recording Saved",
        &state.output_path.to_string_lossy(),
        None,
    );
    Ok(state)
}

/// Construct optimal command arguments for `wl-screenrec`, `gpu-screen-recorder`, or `wf-recorder`.
#[must_use]
#[allow(clippy::too_many_arguments)]
pub fn build_recorder_args(
    backend: &str,
    out_path: &Path,
    rect: Option<CaptureRect>,
    output_name: Option<&str>,
    fps: u32,
    audio: AudioSource,
    format: VideoFormat,
    vaapi_device: Option<&Path>,
) -> Vec<String> {
    let mut args = Vec::new();
    match backend {
        "wl-screenrec" => {
            if let Some(r) = rect {
                args.extend(["-g".to_owned(), r.to_slurp_string()]);
            } else if let Some(out) = output_name {
                args.extend(["-o".to_owned(), out.to_owned()]);
            }
            args.extend(["--max-fps".to_owned(), fps.to_string()]);
            if !matches!(audio, AudioSource::None) {
                args.push("--audio".to_owned());
            }
            if format == VideoFormat::Webm {
                args.extend(["--codec".to_owned(), "vp9".to_owned()]);
            }
            args.extend(["-f".to_owned(), out_path.to_string_lossy().into_owned()]);
        }
        "gpu-screen-recorder" => {
            let win = output_name.unwrap_or("screen");
            args.extend(["-w".to_owned(), win.to_owned()]);
            args.extend(["-f".to_owned(), fps.to_string()]);
            if !matches!(audio, AudioSource::None) {
                args.extend(["-a".to_owned(), "default_output".to_owned()]);
            }
            args.extend(["-o".to_owned(), out_path.to_string_lossy().into_owned()]);
        }
        _ => {
            // `wf-recorder`: widely available on Arch Linux; auto-uses VAAPI if present, else ultrafast x264
            if let Some(r) = rect {
                args.extend(["-g".to_owned(), r.to_slurp_string()]);
            } else if let Some(out) = output_name {
                args.extend(["-o".to_owned(), out.to_owned()]);
            }
            args.extend(["-r".to_owned(), fps.to_string()]);
            if let Some(dev) = vaapi_device {
                let codec = if format == VideoFormat::Webm {
                    "vp9_vaapi"
                } else {
                    "h264_vaapi"
                };
                args.extend(["-c".to_owned(), codec.to_owned()]);
                args.extend(["-d".to_owned(), dev.to_string_lossy().into_owned()]);
            } else if format == VideoFormat::Webm {
                args.extend(["-c".to_owned(), "libvpx".to_owned()]);
            } else {
                args.extend([
                    "-c".to_owned(),
                    "libx264".to_owned(),
                    "-p".to_owned(),
                    "preset=ultrafast".to_owned(),
                ]);
            }
            if !matches!(audio, AudioSource::None) {
                args.push("--audio".to_owned());
            }
            args.extend(["-f".to_owned(), out_path.to_string_lossy().into_owned()]);
        }
    }
    args
}

fn convert_mp4_to_gif(src: &Path, dst: &Path, fps: u32) -> NukaResult<()> {
    let filter = format!(
        "fps={fps},scale=min(1280\\,iw):-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer"
    );
    let status = Command::new("ffmpeg")
        .args(["-y", "-i"])
        .arg(src)
        .args(["-vf", &filter])
        .arg(dst)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()?;
    if !status.success() {
        return Err(NukaError::Io("ffmpeg gif conversion failed".to_owned()));
    }
    Ok(())
}

fn write_recording_state(path: &Path, state: &RecordingState) -> NukaResult<()> {
    let parent = path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let json = serde_json::to_string_pretty(state)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(json.as_bytes())?;
    tmp.write_all(b"\n")?;
    tmp.as_file().sync_all()?;
    tmp.persist(path)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", path.display(), e.error)))?;
    Ok(())
}

#[cfg(target_os = "linux")]
fn process_is_alive(pid: u32) -> bool {
    Path::new(&format!("/proc/{pid}")).exists()
}

#[cfg(not(target_os = "linux"))]
fn process_is_alive(_pid: u32) -> bool {
    false
}

#[cfg(target_os = "linux")]
fn send_sigint(pid: u32) {
    let _ = Command::new("kill")
        .args(["-INT", &pid.to_string()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

#[cfg(not(target_os = "linux"))]
fn send_sigint(_pid: u32) {}

#[cfg(target_os = "linux")]
fn send_sigterm(pid: u32) {
    let _ = Command::new("kill")
        .args(["-TERM", &pid.to_string()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

#[cfg(not(target_os = "linux"))]
fn send_sigterm(_pid: u32) {}
