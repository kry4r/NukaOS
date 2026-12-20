use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_capture::{
    AudioSource, CaptureRect, CaptureTarget, ImageFormat, RecordStartRequest, ShotRequest,
    VideoFormat, probe_capabilities, read_recording_status, recording_state_path, start_recording,
    stop_recording, take_screenshot,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-capture",
    version,
    about = "Fast native Rust screenshot & screen-recording tool for NukaOS"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Capture a screenshot (region, screen, active window, or all monitors).
    Shot {
        #[arg(value_enum, default_value_t = CaptureTarget::Region)]
        target: CaptureTarget,
        #[arg(long)]
        geometry: Option<String>,
        #[arg(long, value_enum, default_value_t = ImageFormat::Png)]
        format: ImageFormat,
        #[arg(short, long)]
        output: Option<PathBuf>,
        #[arg(long, default_value_t = true)]
        copy: bool,
        #[arg(long, default_value_t = 0)]
        delay_ms: u64,
        #[arg(long)]
        ocr: bool,
        #[arg(long)]
        annotate: bool,
        #[arg(long)]
        ask_ai: bool,
        #[arg(long)]
        bar: bool,
        #[arg(long)]
        silent: bool,
        #[arg(long)]
        json: bool,
    },
    /// Record screen video (MP4 / `WebM` / GIF) with optional audio.
    Record {
        #[command(subcommand)]
        action: RecordAction,
    },
    /// Inspect installed Wayland capture & hardware-encoding backends.
    Probe {
        #[arg(long)]
        json: bool,
    },
}

#[derive(Debug, Subcommand)]
enum RecordAction {
    /// Start recording.
    Start {
        #[arg(value_enum, default_value_t = CaptureTarget::Region)]
        target: CaptureTarget,
        #[arg(long)]
        geometry: Option<String>,
        #[arg(long, default_value_t = 60)]
        fps: u32,
        #[arg(long, value_enum, default_value_t = VideoFormat::Mp4)]
        format: VideoFormat,
        #[arg(long, value_enum, default_value_t = AudioSource::System)]
        audio: AudioSource,
        #[arg(short, long)]
        output: Option<PathBuf>,
        #[arg(long)]
        silent: bool,
        #[arg(long)]
        json: bool,
    },
    /// Stop active recording and finalize container.
    Stop {
        #[arg(long)]
        silent: bool,
        #[arg(long)]
        json: bool,
    },
    /// Toggle recording (stops if active, otherwise starts).
    Toggle {
        #[arg(value_enum, default_value_t = CaptureTarget::Region)]
        target: CaptureTarget,
        #[arg(long, default_value_t = 60)]
        fps: u32,
        #[arg(long, value_enum, default_value_t = VideoFormat::Mp4)]
        format: VideoFormat,
        #[arg(long, value_enum, default_value_t = AudioSource::System)]
        audio: AudioSource,
        #[arg(long)]
        json: bool,
    },
    /// Query live recording status JSON (used by Top Bar REC capsule).
    Status {
        #[arg(long)]
        json: bool,
    },
}

#[allow(clippy::too_many_lines)]
fn main() -> ExitCode {
    let cli = Cli::parse();
    let state_file = recording_state_path();

    let res: Result<(), String> = match cli.command {
        Command::Shot {
            target,
            geometry,
            format,
            output,
            copy,
            delay_ms,
            ocr,
            annotate,
            ask_ai,
            bar,
            silent,
            json,
        } => {
            let rect = match geometry {
                Some(raw) => match CaptureRect::parse(&raw) {
                    Ok(r) => Some(r),
                    Err(e) => return fail(&e.to_string()),
                },
                None => None,
            };
            let req = ShotRequest {
                target,
                geometry: rect,
                format,
                output,
                copy_to_clipboard: copy,
                delay_ms,
                run_ocr: ocr,
                open_annotate: annotate,
                open_ask_ai: ask_ai,
                open_bar: bar,
                play_sound: !silent,
            };
            take_screenshot(&req)
                .map_err(|e| e.to_string())
                .and_then(|out| {
                    if json {
                        println!(
                            "{}",
                            serde_json::to_string_pretty(&out).map_err(|e| e.to_string())?
                        );
                    } else if let Some(p) = &out.output_path {
                        println!("[OK] {} ({} ms)", p.display(), out.elapsed_ms);
                    }
                    Ok(())
                })
        }
        Command::Record { action } => match action {
            RecordAction::Start {
                target,
                geometry,
                fps,
                format,
                audio,
                output,
                silent,
                json,
            } => {
                let rect = match geometry {
                    Some(raw) => match CaptureRect::parse(&raw) {
                        Ok(r) => Some(r),
                        Err(e) => return fail(&e.to_string()),
                    },
                    None => None,
                };
                let req = RecordStartRequest {
                    target,
                    geometry: rect,
                    fps,
                    format,
                    audio,
                    output,
                    play_sound: !silent,
                };
                start_recording(&req, &state_file)
                    .map_err(|e| e.to_string())
                    .and_then(|st| print_rec(&st, json))
            }
            RecordAction::Stop { silent, json } => stop_recording(&state_file, !silent)
                .map_err(|e| e.to_string())
                .and_then(|st| print_rec(&st, json)),
            RecordAction::Toggle {
                target,
                fps,
                format,
                audio,
                json,
            } => {
                let current = read_recording_status(&state_file);
                let op = if current.active {
                    stop_recording(&state_file, true)
                } else {
                    start_recording(
                        &RecordStartRequest {
                            target,
                            geometry: None,
                            fps,
                            format,
                            audio,
                            output: None,
                            play_sound: true,
                        },
                        &state_file,
                    )
                };
                op.map_err(|e| e.to_string())
                    .and_then(|st| print_rec(&st, json))
            }
            RecordAction::Status { json } => {
                let st = read_recording_status(&state_file);
                print_rec(&st, json)
            }
        },
        Command::Probe { json } => {
            let caps = probe_capabilities();
            if json {
                serde_json::to_string_pretty(&caps)
                    .map_err(|e| e.to_string())
                    .map(|s| println!("{s}"))
            } else {
                println!(
                    "grim={} slurp={} wl-copy={} tesseract={} satty={} recorder={:?} vaapi={:?}",
                    caps.grim,
                    caps.slurp,
                    caps.wl_copy,
                    caps.tesseract,
                    caps.satty,
                    caps.preferred_recorder,
                    caps.vaapi_device
                );
                Ok(())
            }
        }
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => fail(&msg),
    }
}

fn print_rec(st: &nuka_capture::RecordingState, json: bool) -> Result<(), String> {
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(st).map_err(|e| e.to_string())?
        );
    } else if st.active {
        println!(
            "REC {} ({}s, {} @ {}fps) -> {}",
            st.backend,
            st.elapsed_secs,
            st.format.ext(),
            st.fps,
            st.output_path.display()
        );
    } else {
        println!("IDLE");
    }
    Ok(())
}

fn fail(msg: &str) -> ExitCode {
    eprintln!("nuka-capture: {msg}");
    ExitCode::FAILURE
}
