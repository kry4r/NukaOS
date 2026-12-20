//! NukaOS MPRIS2 Music & Video Session Monitor and Controller.
//!
//! Feeds the `nuka-media-island` Dynamic Island plugin with multi-source audio/video
//! playback telemetry (`Spotify`, `Firefox`, `Zen Browser`, `mpv`, `Nuka Player`, etc.).

use std::fs;
use std::path::PathBuf;
use std::process::{Command, Stdio};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum PlaybackStatus {
    Playing,
    Paused,
    Stopped,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum MediaKind {
    Audio,
    Video,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MediaPlayerInfo {
    pub id: String,
    pub app_name: String,
    pub media_kind: MediaKind,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub art_url: String,
    pub status: PlaybackStatus,
    pub position_secs: f64,
    pub duration_secs: f64,
    pub shuffle: bool,
    pub loop_status: String,
    pub can_next: bool,
    pub can_previous: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MediaSnapshot {
    pub active_id: Option<String>,
    pub has_media: bool,
    pub players: Vec<MediaPlayerInfo>,
}

impl MediaSnapshot {
    #[must_use]
    pub fn empty() -> Self {
        Self {
            active_id: None,
            has_media: false,
            players: Vec::new(),
        }
    }

    #[must_use]
    pub fn from_players(players: Vec<MediaPlayerInfo>, preferred_id: Option<&str>) -> Self {
        if players.is_empty() {
            return Self::empty();
        }
        let active_id = preferred_id
            .and_then(|pid| players.iter().find(|p| p.id == pid).map(|p| p.id.clone()))
            .or_else(|| {
                players
                    .iter()
                    .find(|p| p.status == PlaybackStatus::Playing)
                    .map(|p| p.id.clone())
            })
            .or_else(|| players.first().map(|p| p.id.clone()));

        Self {
            active_id,
            has_media: true,
            players,
        }
    }
}

#[must_use]
pub fn focus_state_path() -> PathBuf {
    NukaPaths::standard()
        .user_runtime_dir
        .join("media-island-focus")
}

/// Persist user-selected active media source ID.
pub fn select_player(player_id: &str) -> NukaResult<()> {
    let p = focus_state_path();
    if let Some(parent) = p.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(&p, player_id.trim())?;
    Ok(())
}

#[must_use]
pub fn read_preferred_player() -> Option<String> {
    fs::read_to_string(focus_state_path())
        .ok()
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
}

/// Probe all active MPRIS2 music & video players on the current session.
#[must_use]
pub fn query_media_snapshot() -> MediaSnapshot {
    let preferred = read_preferred_player();
    let mut players = query_via_playerctl();
    if players.is_empty() {
        players = query_via_nuka_player_state();
    }
    MediaSnapshot::from_players(players, preferred.as_deref())
}

/// Parse structured tab-delimited `playerctl metadata --format ...` lines into `MediaPlayerInfo`.
#[must_use]
pub fn parse_playerctl_lines(raw: &str) -> Vec<MediaPlayerInfo> {
    let mut players = Vec::new();
    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let cols: Vec<&str> = trimmed.split('\t').collect();
        if cols.len() < 10 {
            continue;
        }
        let id = cols[0].trim().to_owned();
        if id.is_empty() {
            continue;
        }
        let status = match cols[1].trim().to_ascii_lowercase().as_str() {
            "playing" => PlaybackStatus::Playing,
            "paused" => PlaybackStatus::Paused,
            _ => PlaybackStatus::Stopped,
        };
        let title = cols[2].trim().to_owned();
        let artist = cols[3].trim().to_owned();
        let album = cols[4].trim().to_owned();
        let art_url = cols[5].trim().to_owned();
        let position_us: f64 = cols[6].trim().parse().unwrap_or(0.0);
        let duration_us: f64 = cols[7].trim().parse().unwrap_or(0.0);
        let shuffle = cols[8].trim().eq_ignore_ascii_case("on")
            || cols[8].trim().eq_ignore_ascii_case("true");
        let loop_status = cols[9].trim().to_owned();
        let app_name = pretty_app_name(&id);
        let media_kind = classify_media_kind(&id, &album, &title);

        if title.is_empty() && status == PlaybackStatus::Stopped {
            continue;
        }

        players.push(MediaPlayerInfo {
            id,
            app_name,
            media_kind,
            title: if title.is_empty() {
                "Unknown Media".to_owned()
            } else {
                title
            },
            artist,
            album,
            art_url,
            status,
            position_secs: (position_us / 1_000_000.0).max(0.0),
            duration_secs: (duration_us / 1_000_000.0).max(0.0),
            shuffle,
            loop_status,
            can_next: true,
            can_previous: true,
        });
    }
    players
}

#[must_use]
pub fn pretty_app_name(bus_short: &str) -> String {
    let base = bus_short.split('.').next().unwrap_or(bus_short);
    match base.to_ascii_lowercase().as_str() {
        "spotify" => "Spotify".to_owned(),
        "firefox" => "Firefox".to_owned(),
        "zen" | "zen-browser" => "Zen Browser".to_owned(),
        "chromium" | "chrome" | "google-chrome" => "Chromium".to_owned(),
        "mpv" => "mpv".to_owned(),
        "vlc" => "VLC".to_owned(),
        "nuka-player" | "nuka_player" => "Nuka Player".to_owned(),
        "feishin" => "Feishin".to_owned(),
        "ncspot" => "ncspot".to_owned(),
        other => {
            let mut chars = other.chars();
            match chars.next() {
                Some(first) => first.to_uppercase().collect::<String>() + chars.as_str(),
                None => "Media".to_owned(),
            }
        }
    }
}

#[must_use]
pub fn classify_media_kind(bus_short: &str, album: &str, title: &str) -> MediaKind {
    let lower = bus_short.to_ascii_lowercase();
    if lower.starts_with("mpv") || lower.starts_with("vlc") || lower.starts_with("celluloid") {
        return MediaKind::Video;
    }
    let t_low = title.to_ascii_lowercase();
    if (lower.starts_with("firefox")
        || lower.starts_with("zen")
        || lower.starts_with("chromium")
        || lower.starts_with("chrome"))
        && (album.is_empty()
            || t_low.contains("youtube")
            || t_low.contains("bilibili")
            || t_low.contains("twitch"))
    {
        return MediaKind::Video;
    }
    MediaKind::Audio
}

fn query_via_playerctl() -> Vec<MediaPlayerInfo> {
    let format = "{{playerInstance}}\t{{status}}\t{{title}}\t{{artist}}\t{{album}}\t{{mpris:artUrl}}\t{{position}}\t{{mpris:length}}\t{{shuffle}}\t{{loop}}";
    let Ok(out) = Command::new("playerctl")
        .args(["--all-players", "metadata", "--format", format])
        .stdin(Stdio::null())
        .output()
    else {
        return Vec::new();
    };
    if !out.status.success() {
        return Vec::new();
    }
    parse_playerctl_lines(&String::from_utf8_lossy(&out.stdout))
}

fn query_via_nuka_player_state() -> Vec<MediaPlayerInfo> {
    let state_path = NukaPaths::standard()
        .user_state_dir
        .join("player-now-playing.json");
    let Ok(raw) = fs::read_to_string(state_path) else {
        return Vec::new();
    };
    serde_json::from_str::<MediaPlayerInfo>(&raw)
        .map(|p| vec![p])
        .unwrap_or_default()
}

/// Dispatch an MPRIS transport command to a specific player (or active player).
pub fn control_player(action: &str, player_id: Option<&str>, arg: Option<&str>) -> NukaResult<()> {
    let target = player_id.map(str::to_owned).or_else(read_preferred_player);
    let mut cmd = Command::new("playerctl");
    if let Some(ref p) = target {
        cmd.args(["-p", p]);
    }
    match action {
        "play-pause" | "play" | "pause" | "next" | "previous" | "stop" => {
            cmd.arg(action);
        }
        "shuffle" => {
            cmd.args(["shuffle", arg.unwrap_or("Toggle")]);
        }
        "loop" => {
            cmd.args(["loop", arg.unwrap_or("Playlist")]);
        }
        "position" => {
            let secs = arg.ok_or_else(|| {
                NukaError::ValidationFailed("position requires target seconds".to_owned())
            })?;
            cmd.args(["position", secs]);
        }
        other => {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported media control action '{other}'"
            )));
        }
    }
    let status = cmd
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map_err(|e| NukaError::DaemonUnavailable(format!("playerctl unavailable: {e}")))?;
    if !status.success() {
        return Err(NukaError::Io(format!("playerctl {action} exited {status}")));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_multi_source_audio_and_video_mpris_snapshot() {
        let sample = "\
spotify\tPlaying\tMidnight City\tM83\tHurry Up, We're Dreaming\tfile:///tmp/art.jpg\t102000000\t243000000\tOff\tNone\n\
firefox.instance_42\tPaused\tLate Night Radio — YouTube\tLofi Girl\t\t\t30000000\t3600000000\tOff\tNone\n";
        let players = parse_playerctl_lines(sample);
        assert_eq!(players.len(), 2);
        assert_eq!(players[0].app_name, "Spotify");
        assert_eq!(players[0].media_kind, MediaKind::Audio);
        assert!((players[0].position_secs - 102.0).abs() < 1e-3);
        assert_eq!(players[1].app_name, "Firefox");
        assert_eq!(players[1].media_kind, MediaKind::Video);

        let snap = MediaSnapshot::from_players(players, None);
        assert!(snap.has_media);
        assert_eq!(snap.active_id.as_deref(), Some("spotify"));
    }
}
