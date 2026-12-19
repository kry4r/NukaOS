use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_player::{
    PlayerStateStore, default_ipc_socket, detect_backends, discover_external_subtitles,
    discover_folder_queue, parse_playlist, play_target, probe_media, query_live_status,
    recommend_hwdec, send_mpv_ipc,
};
use serde_json::json;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-player",
    version,
    about = "NukaOS native Rust media player engine (mpv IPC, VLC fallback, ffprobe, playlists, resume)"
)]
struct Cli {
    #[arg(long, global = true)]
    socket: Option<PathBuf>,

    #[arg(long, global = true)]
    state_file: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Detect available codec engines (`mpv`, `vlc`, `ffprobe`, `yt-dlp`)
    Backends {
        #[arg(long)]
        json: bool,
    },
    /// Probe metadata, video/audio codecs, subtitle tracks, chapters, and external subtitles
    Probe {
        target: String,
        #[arg(long)]
        json: bool,
    },
    /// Launch or load a media file or stream URL into `mpv` (or `vlc` fallback)
    Play {
        target: String,
        #[arg(long)]
        start: Option<f64>,
        #[arg(long)]
        audio_only: bool,
        #[arg(long)]
        hwdec: Option<String>,
        #[arg(long)]
        no_resume: bool,
    },
    /// Query live playback state from the active `mpv` IPC socket
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Send a real-time playback control command to active `mpv` IPC
    Control {
        /// toggle | play | pause | stop | fullscreen | seek | seek-to | speed | volume | mute | sub | audio | ab-loop | screenshot
        action: String,
        value: Option<String>,
    },
    /// Discover naturally ordered sibling playback queue for a file or folder
    Queue {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Match external subtitle files alongside a video
    Subtitles {
        video: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Parse an .m3u / .m3u8 / .pls playlist file
    Playlist {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Show recent playback history & saved resume positions
    Recent {
        #[arg(long)]
        json: bool,
    },
    /// Save resume position for a media target
    SaveProgress {
        target: String,
        #[arg(long, default_value = "")]
        title: String,
        position_secs: f64,
        duration_secs: f64,
    },
}

fn detect_is_vm() -> bool {
    let env_vm = std::env::var("NUKA_VM_MODE").as_deref() == Ok("1");
    #[cfg(target_os = "linux")]
    {
        if env_vm {
            return true;
        }
        let vendor = std::fs::read_to_string("/sys/class/dmi/id/sys_vendor").unwrap_or_default();
        let prod = std::fs::read_to_string("/sys/class/dmi/id/product_name").unwrap_or_default();
        let low = format!("{vendor} {prod}").to_ascii_lowercase();
        [
            "vmware",
            "qemu",
            "kvm",
            "virtualbox",
            "parallels",
            "hyper-v",
        ]
        .iter()
        .any(|m| low.contains(m))
    }
    #[cfg(not(target_os = "linux"))]
    {
        env_vm
    }
}

#[allow(clippy::too_many_lines)]
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let sock = cli.socket.unwrap_or_else(default_ipc_socket);
    let store = PlayerStateStore::open(
        cli.state_file
            .unwrap_or_else(PlayerStateStore::default_path),
    );

    match cli.command {
        Command::Backends { json } => {
            let b = detect_backends();
            if json {
                println!("{}", serde_json::to_string_pretty(&b)?);
            } else {
                println!(
                    "recommended={} mpv={} vlc={} ffprobe={} yt-dlp={}",
                    b.recommended, b.mpv, b.vlc, b.ffprobe, b.yt_dlp
                );
            }
        }
        Command::Probe { target, json } => {
            let p = probe_media(&target);
            if json {
                println!("{}", serde_json::to_string_pretty(&p)?);
            } else {
                println!(
                    "{} ({:?}) {}x{} {:.2}fps video={} audio={} dur={:.1}s subs={}",
                    p.title,
                    p.kind,
                    p.width,
                    p.height,
                    p.fps,
                    p.video_codec,
                    p.audio_codec,
                    p.duration_secs,
                    p.subtitle_tracks.len() + p.external_subtitles.len()
                );
            }
        }
        Command::Play {
            target,
            start,
            audio_only,
            hwdec,
            no_resume,
        } => {
            let is_vm = detect_is_vm();
            let start_pos = if let Some(s) = start {
                s
            } else if no_resume {
                0.0
            } else {
                store.resume_position(&target).unwrap_or(0.0)
            };
            let hw = hwdec.unwrap_or_else(|| recommend_hwdec(is_vm, "").to_owned());
            let engine = play_target(&target, &sock, &hw, start_pos, audio_only, is_vm)?;
            println!("{{\"ok\":true,\"engine\":\"{engine}\",\"start_secs\":{start_pos:.2}}}");
        }
        Command::Status { json } => {
            let st = query_live_status(&sock);
            if json {
                println!("{}", serde_json::to_string_pretty(&st)?);
            } else if st.running {
                println!(
                    "[{}] {} ({:.1}s / {:.1}s) vol={:.0}% speed={:.2}x",
                    if st.paused { "PAUSED" } else { "PLAY" },
                    st.title,
                    st.position_secs,
                    st.duration_secs,
                    st.volume,
                    st.speed
                );
            } else {
                println!("idle");
            }
        }
        Command::Control { action, value } => {
            let cmd = match action.to_ascii_lowercase().as_str() {
                "toggle" => vec![json!("cycle"), json!("pause")],
                "play" => vec![json!("set_property"), json!("pause"), json!(false)],
                "pause" => vec![json!("set_property"), json!("pause"), json!(true)],
                "stop" => vec![json!("stop")],
                "fullscreen" => vec![json!("cycle"), json!("fullscreen")],
                "seek-to" => {
                    let position = value
                        .as_deref()
                        .ok_or("missing seek position")?
                        .parse::<f64>()?;
                    if !position.is_finite() || position < 0.0 {
                        return Err("seek-to position must be a finite non-negative number".into());
                    }
                    vec![json!("seek"), json!(position), json!("absolute")]
                }
                "mute" => vec![json!("cycle"), json!("mute")],
                "ab-loop" => vec![json!("ab-loop")],
                "screenshot" => vec![json!("screenshot")],
                "seek" => {
                    let delta = value
                        .as_deref()
                        .and_then(|v| v.parse::<f64>().ok())
                        .filter(|v| v.is_finite())
                        .unwrap_or(10.0);
                    vec![json!("seek"), json!(delta), json!("relative")]
                }
                "speed" => {
                    let spd = value
                        .as_deref()
                        .and_then(|v| v.parse::<f64>().ok())
                        .filter(|v| v.is_finite())
                        .unwrap_or(1.0)
                        .clamp(0.25, 4.0);
                    vec![json!("set_property"), json!("speed"), json!(spd)]
                }
                "volume" => {
                    let vol = value
                        .as_deref()
                        .and_then(|v| v.parse::<f64>().ok())
                        .filter(|v| v.is_finite())
                        .unwrap_or(85.0)
                        .clamp(0.0, 150.0);
                    vec![json!("set_property"), json!("volume"), json!(vol)]
                }
                "sub" => match value.as_deref().map(str::trim) {
                    None | Some("" | "cycle" | "next") => vec![json!("cycle"), json!("sid")],
                    Some(v) => vec![json!("set_property"), json!("sid"), json!(v)],
                },
                "audio" => match value.as_deref().map(str::trim) {
                    None | Some("" | "cycle" | "next") => vec![json!("cycle"), json!("aid")],
                    Some(v) => vec![json!("set_property"), json!("aid"), json!(v)],
                },
                other => return Err(format!("unknown control action '{other}'").into()),
            };
            let reply = send_mpv_ipc(&sock, &cmd)?;
            println!("{}", serde_json::to_string_pretty(&reply)?);
        }
        Command::Queue { path, json } => {
            let q = discover_folder_queue(&path);
            if json {
                println!("{}", serde_json::to_string_pretty(&q)?);
            } else {
                for item in &q {
                    println!("{}  [{}]", item.title, item.target);
                }
            }
        }
        Command::Subtitles { video, json } => {
            let subs = discover_external_subtitles(&video);
            if json {
                println!("{}", serde_json::to_string_pretty(&subs)?);
            } else {
                for s in &subs {
                    println!("[{}] {} -> {}", s.language, s.format, s.path.display());
                }
            }
        }
        Command::Playlist { path, json } => {
            let items = parse_playlist(&path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&items)?);
            } else {
                for item in &items {
                    println!(
                        "{} ({:.0}s) — {}",
                        item.title, item.duration_secs, item.target
                    );
                }
            }
        }
        Command::Recent { json } => {
            let data = store.load()?;
            if json {
                println!("{}", serde_json::to_string_pretty(&data.recent)?);
            } else {
                for r in &data.recent {
                    println!(
                        "{} ({:.0}s / {:.0}s) — {}",
                        r.title, r.position_secs, r.duration_secs, r.target
                    );
                }
            }
        }
        Command::SaveProgress {
            target,
            title,
            position_secs,
            duration_secs,
        } => {
            let data = store.record_progress(&target, &title, position_secs, duration_secs)?;
            println!("{}", serde_json::to_string_pretty(&data.recent)?);
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-player error: {err}");
            ExitCode::FAILURE
        }
    }
}
