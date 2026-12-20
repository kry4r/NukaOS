use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use clap::ValueEnum;
use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::geometry::{
    CaptureRect, query_hyprland_active_window_rect, query_hyprland_focused_output,
    select_region_interactive,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum CaptureTarget {
    Region,
    Screen,
    Window,
    All,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum ImageFormat {
    Png,
    Jpeg,
    Ppm,
}

impl ImageFormat {
    #[must_use]
    pub const fn ext(self) -> &'static str {
        match self {
            Self::Png => "png",
            Self::Jpeg => "jpg",
            Self::Ppm => "ppm",
        }
    }

    #[must_use]
    pub const fn grim_arg(self) -> &'static str {
        match self {
            Self::Png => "png",
            Self::Jpeg => "jpeg",
            Self::Ppm => "ppm",
        }
    }

    #[must_use]
    pub const fn mime(self) -> &'static str {
        match self {
            Self::Png => "image/png",
            Self::Jpeg => "image/jpeg",
            Self::Ppm => "image/x-portable-pixmap",
        }
    }
}

#[derive(Debug, Clone)]
#[allow(clippy::struct_excessive_bools)]
pub struct ShotRequest {
    pub target: CaptureTarget,
    pub geometry: Option<CaptureRect>,
    pub format: ImageFormat,
    pub output: Option<PathBuf>,
    pub copy_to_clipboard: bool,
    pub delay_ms: u64,
    pub run_ocr: bool,
    pub open_annotate: bool,
    pub open_ask_ai: bool,
    pub open_bar: bool,
    pub play_sound: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ShotResult {
    pub cancelled: bool,
    pub target: CaptureTarget,
    pub output_path: Option<PathBuf>,
    pub geometry: Option<CaptureRect>,
    pub copied_to_clipboard: bool,
    pub ocr_text: Option<String>,
    pub elapsed_ms: u64,
}

/// Probe which Wayland screenshot & recording binaries exist on the host.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
#[allow(clippy::struct_excessive_bools)]
pub struct CaptureCapabilities {
    pub grim: bool,
    pub slurp: bool,
    pub wl_copy: bool,
    pub satty: bool,
    pub tesseract: bool,
    pub wl_screenrec: bool,
    pub gpu_screen_recorder: bool,
    pub wf_recorder: bool,
    pub ffmpeg: bool,
    pub vaapi_device: Option<PathBuf>,
    pub preferred_recorder: Option<String>,
}

#[must_use]
pub fn probe_capabilities() -> CaptureCapabilities {
    let grim = bin_exists("grim");
    let slurp = bin_exists("slurp");
    let wl_copy = bin_exists("wl-copy");
    let satty = bin_exists("satty");
    let tesseract = bin_exists("tesseract");
    let wl_screenrec = bin_exists("wl-screenrec");
    let gpu_screen_recorder = bin_exists("gpu-screen-recorder");
    let wf_recorder = bin_exists("wf-recorder");
    let ffmpeg = bin_exists("ffmpeg");
    let vaapi_device = detect_vaapi_render_node();

    let preferred_recorder = if wl_screenrec {
        Some("wl-screenrec".to_owned())
    } else if gpu_screen_recorder {
        Some("gpu-screen-recorder".to_owned())
    } else if wf_recorder {
        Some("wf-recorder".to_owned())
    } else {
        None
    };

    CaptureCapabilities {
        grim,
        slurp,
        wl_copy,
        satty,
        tesseract,
        wl_screenrec,
        gpu_screen_recorder,
        wf_recorder,
        ffmpeg,
        vaapi_device,
        preferred_recorder,
    }
}

/// Execute a fast native Rust Wayland screenshot pipeline.
#[allow(clippy::too_many_lines)]
pub fn take_screenshot(req: &ShotRequest) -> NukaResult<ShotResult> {
    let t0 = std::time::Instant::now();

    let resolved_rect = match req.target {
        CaptureTarget::Region => {
            if let Some(r) = req.geometry {
                Some(r)
            } else {
                match select_region_interactive()? {
                    Some(r) => Some(r),
                    None => {
                        return Ok(ShotResult {
                            cancelled: true,
                            target: req.target,
                            output_path: None,
                            geometry: None,
                            copied_to_clipboard: false,
                            ocr_text: None,
                            elapsed_ms: elapsed_ms(t0),
                        });
                    }
                }
            }
        }
        CaptureTarget::Window => Some(query_hyprland_active_window_rect()?),
        CaptureTarget::Screen | CaptureTarget::All => None,
    };

    if req.delay_ms > 0 {
        thread::sleep(Duration::from_millis(req.delay_ms));
    }

    let out_path = match &req.output {
        Some(p) => p.clone(),
        None => default_screenshot_path(req.format),
    };
    if let Some(parent) = out_path.parent() {
        fs::create_dir_all(parent)?;
    }

    let mut cmd = Command::new("grim");
    cmd.args(["-t", req.format.grim_arg()]);
    if let Some(rect) = resolved_rect {
        cmd.args(["-g", &rect.to_slurp_string()]);
    } else if req.target == CaptureTarget::Screen
        && let Ok(output_name) = query_hyprland_focused_output()
    {
        cmd.args(["-o", &output_name]);
    }
    cmd.arg(&out_path);

    let status = cmd
        .status()
        .map_err(|e| NukaError::DaemonUnavailable(format!("failed to invoke grim: {e}")))?;
    if !status.success() {
        return Err(NukaError::Io(format!("grim exited with status {status}")));
    }

    if req.play_sound {
        play_nuka_sound("screenshot-shutter");
    }

    let mut copied = false;
    if req.copy_to_clipboard && !req.run_ocr {
        copied = copy_image_to_clipboard(&out_path, req.format.mime());
    }

    let mut ocr_text = None;
    if req.run_ocr || req.open_ask_ai {
        let extracted = run_tesseract_ocr(&out_path);
        if req.run_ocr {
            if let Some(ref txt) = extracted
                && !txt.is_empty()
            {
                copied = copy_text_to_clipboard(txt);
                let preview: String = txt.split_whitespace().collect::<Vec<_>>().join(" ");
                let snippet: String = preview.chars().take(140).collect();
                notify_desktop("Nuka Capture · OCR", &snippet, None);
            } else {
                notify_desktop("Nuka Capture · OCR", "No readable text detected", None);
            }
        }
        ocr_text = extracted;
    }

    if req.open_annotate {
        launch_detached(
            "satty",
            &[
                "--filename",
                &out_path.to_string_lossy(),
                "--output-filename",
                &out_path.to_string_lossy(),
                "--copy-command",
                "wl-copy",
            ],
        );
    } else if req.open_ask_ai {
        let ocr = ocr_text.as_deref().unwrap_or("");
        launch_detached(
            "nuka-ai-drawer",
            &["--image", &out_path.to_string_lossy(), "--ocr", ocr],
        );
    } else if req.open_bar {
        launch_detached("nuka-shot-bar", &[&out_path.to_string_lossy()]);
    } else if copied && !req.run_ocr {
        notify_desktop(
            "Screenshot Captured",
            &out_path
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default(),
            Some(&out_path),
        );
    }

    Ok(ShotResult {
        cancelled: false,
        target: req.target,
        output_path: Some(out_path),
        geometry: resolved_rect,
        copied_to_clipboard: copied,
        ocr_text,
        elapsed_ms: elapsed_ms(t0),
    })
}

#[must_use]
pub fn default_screenshot_path(format: ImageFormat) -> PathBuf {
    let dir = NukaPaths::home_dir().join("Pictures").join("Screenshots");
    let ts = unix_timestamp_secs();
    dir.join(format!("nuka-shot-{ts}.{}", format.ext()))
}

#[must_use]
pub fn default_recording_path(ext: &str) -> PathBuf {
    let dir = NukaPaths::home_dir().join("Videos").join("Recordings");
    let ts = unix_timestamp_secs();
    dir.join(format!("nuka-rec-{ts}.{ext}"))
}

#[must_use]
pub fn unix_timestamp_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[must_use]
pub fn bin_exists(name: &str) -> bool {
    let Some(path_var) = std::env::var_os("PATH") else {
        return false;
    };
    std::env::split_paths(&path_var).any(|dir| {
        let candidate = dir.join(name);
        if candidate.is_file() {
            return true;
        }
        #[cfg(windows)]
        {
            if dir.join(format!("{name}.exe")).is_file() {
                return true;
            }
        }
        false
    })
}

fn detect_vaapi_render_node() -> Option<PathBuf> {
    let node = PathBuf::from("/dev/dri/renderD128");
    if !node.exists() {
        return None;
    }
    // Skip VAAPI in software/VM sessions where llvmpipe/vmwgfx lacks hardware H.264 encode
    if std::env::var("LIBGL_ALWAYS_SOFTWARE").as_deref() == Ok("1")
        || std::env::var("NUKA_VM_MODE").as_deref() == Ok("1")
    {
        return None;
    }
    Some(node)
}

pub fn play_nuka_sound(cue: &str) {
    launch_detached("nuka-sound", &[cue]);
}

pub fn notify_desktop(title: &str, body: &str, icon: Option<&Path>) {
    if !bin_exists("notify-send") {
        return;
    }
    let mut args = vec!["-a".to_owned(), "Nuka Capture".to_owned()];
    if let Some(ic) = icon {
        args.push("-i".to_owned());
        args.push(ic.to_string_lossy().into_owned());
    }
    args.push(title.to_owned());
    args.push(body.to_owned());
    let refs: Vec<&str> = args.iter().map(String::as_str).collect();
    launch_detached("notify-send", &refs);
}

#[must_use]
pub fn copy_image_to_clipboard(path: &Path, mime: &str) -> bool {
    let Ok(bytes) = fs::read(path) else {
        return false;
    };
    let Ok(mut child) = Command::new("wl-copy")
        .args(["--type", mime])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    else {
        return false;
    };
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(&bytes);
    }
    true
}

#[must_use]
pub fn copy_text_to_clipboard(text: &str) -> bool {
    let Ok(mut child) = Command::new("wl-copy")
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
    else {
        return false;
    };
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(text.as_bytes());
    }
    true
}

fn run_tesseract_ocr(img: &Path) -> Option<String> {
    if !bin_exists("tesseract") {
        return None;
    }
    for lang in ["chi_sim+eng", "eng"] {
        if let Ok(out) = Command::new("tesseract")
            .arg(img)
            .args(["stdout", "-l", lang])
            .output()
            && out.status.success()
        {
            return Some(String::from_utf8_lossy(&out.stdout).trim().to_owned());
        }
    }
    None
}

pub fn launch_detached(program: &str, args: &[&str]) {
    let _ = Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

fn elapsed_ms(t0: std::time::Instant) -> u64 {
    u64::try_from(t0.elapsed().as_millis()).unwrap_or(u64::MAX)
}
