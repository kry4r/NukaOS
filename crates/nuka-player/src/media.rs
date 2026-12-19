use std::cmp::Ordering;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use serde_json::Value;

const VIDEO_EXTS: &[&str] = &[
    "mp4", "mkv", "webm", "mov", "avi", "flv", "ts", "m2ts", "m4v", "wmv", "mpg", "mpeg", "ogv",
    "3gp", "vob", "rmvb",
];
const AUDIO_EXTS: &[&str] = &[
    "flac", "mp3", "ogg", "opus", "wav", "m4a", "aac", "ape", "wma", "alac", "aiff", "dsf", "wv",
];
const PLAYLIST_EXTS: &[&str] = &["m3u", "m3u8", "pls"];
const SUBTITLE_EXTS: &[&str] = &["srt", "ass", "ssa", "vtt", "sub", "idx"];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum MediaKind {
    Video,
    Audio,
    Stream,
    Playlist,
    Unknown,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SubtitleFile {
    pub path: PathBuf,
    pub label: String,
    pub language: String,
    pub format: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MediaTrack {
    pub id: u32,
    pub kind: String,
    pub codec: String,
    pub language: String,
    pub title: String,
    pub channels: Option<u32>,
    pub default: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MediaChapter {
    pub index: usize,
    pub title: String,
    pub start_secs: f64,
    pub end_secs: f64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct MediaProbe {
    pub target: String,
    pub title: String,
    pub kind: MediaKind,
    pub duration_secs: f64,
    pub width: u32,
    pub height: u32,
    pub fps: f64,
    pub video_codec: String,
    pub audio_codec: String,
    pub bit_depth: u32,
    pub bitrate_kbps: u64,
    pub artist: String,
    pub album: String,
    pub audio_tracks: Vec<MediaTrack>,
    pub subtitle_tracks: Vec<MediaTrack>,
    pub external_subtitles: Vec<SubtitleFile>,
    pub chapters: Vec<MediaChapter>,
    pub probed_with_ffprobe: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PlaylistEntry {
    pub target: String,
    pub title: String,
    pub kind: MediaKind,
    pub duration_secs: f64,
}

#[must_use]
pub fn is_stream_url(target: &str) -> bool {
    let lower = target.trim().to_ascii_lowercase();
    lower.starts_with("http://")
        || lower.starts_with("https://")
        || lower.starts_with("rtsp://")
        || lower.starts_with("rtmp://")
        || lower.starts_with("udp://")
        || lower.starts_with("smb://")
}

#[must_use]
pub fn classify_media(target: &str) -> MediaKind {
    if is_stream_url(target) {
        return MediaKind::Stream;
    }
    let ext = Path::new(target)
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    if VIDEO_EXTS.contains(&ext.as_str()) {
        MediaKind::Video
    } else if AUDIO_EXTS.contains(&ext.as_str()) {
        MediaKind::Audio
    } else if PLAYLIST_EXTS.contains(&ext.as_str()) {
        MediaKind::Playlist
    } else {
        MediaKind::Unknown
    }
}

/// Natural alphanumeric comparator so `Episode 2` sorts cleanly before `Episode 10`.
#[must_use]
pub fn natural_cmp(a: &str, b: &str) -> Ordering {
    let mut ai = a.chars().peekable();
    let mut bi = b.chars().peekable();
    loop {
        match (ai.peek(), bi.peek()) {
            (None, None) => return Ordering::Equal,
            (None, Some(_)) => return Ordering::Less,
            (Some(_), None) => return Ordering::Greater,
            (Some(ac), Some(bc)) if ac.is_ascii_digit() && bc.is_ascii_digit() => {
                let mut an = String::new();
                while let Some(&c) = ai.peek() {
                    if c.is_ascii_digit() {
                        an.push(c);
                        ai.next();
                    } else {
                        break;
                    }
                }
                let mut bn = String::new();
                while let Some(&c) = bi.peek() {
                    if c.is_ascii_digit() {
                        bn.push(c);
                        bi.next();
                    } else {
                        break;
                    }
                }
                let av = an.parse::<u128>().unwrap_or(0);
                let bv = bn.parse::<u128>().unwrap_or(0);
                let ord = av.cmp(&bv).then_with(|| an.len().cmp(&bn.len()));
                if ord != Ordering::Equal {
                    return ord;
                }
            }
            (Some(ac), Some(bc)) => {
                let ord = ac.to_ascii_lowercase().cmp(&bc.to_ascii_lowercase());
                if ord != Ordering::Equal {
                    return ord;
                }
                ai.next();
                bi.next();
            }
        }
    }
}

/// Discover all playable sibling media files in the same folder in natural episode order.
#[must_use]
pub fn discover_folder_queue(target: &Path) -> Vec<PlaylistEntry> {
    let dir = if target.is_dir() {
        target
    } else {
        let Some(p) = target.parent() else {
            return Vec::new();
        };
        p
    };
    let Ok(rd) = fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut items: Vec<PathBuf> = rd
        .flatten()
        .map(|e| e.path())
        .filter(|p| {
            p.is_file()
                && matches!(
                    classify_media(&p.to_string_lossy()),
                    MediaKind::Video | MediaKind::Audio
                )
        })
        .collect();
    items.sort_by(|a, b| {
        let an = a.file_name().and_then(|n| n.to_str()).unwrap_or("");
        let bn = b.file_name().and_then(|n| n.to_str()).unwrap_or("");
        natural_cmp(an, bn)
    });
    items
        .into_iter()
        .map(|p| {
            let s = p.to_string_lossy().into_owned();
            let title = p
                .file_stem()
                .and_then(|n| n.to_str())
                .unwrap_or("Media")
                .to_owned();
            let kind = classify_media(&s);
            PlaylistEntry {
                target: s,
                title,
                kind,
                duration_secs: 0.0,
            }
        })
        .collect()
}

fn infer_sub_language(stem: &str) -> String {
    let lower = stem.to_ascii_lowercase();
    for (needle, label) in [
        ("chs", "ZH-CN"),
        ("sc", "ZH-CN"),
        ("zh-cn", "ZH-CN"),
        ("zh", "ZH"),
        ("cht", "ZH-TW"),
        ("tc", "ZH-TW"),
        ("bilingual", "ZH+EN"),
        ("en", "EN"),
        ("eng", "EN"),
        ("ja", "JA"),
        ("jpn", "JA"),
        ("ko", "KO"),
    ] {
        if lower.ends_with(&format!(".{needle}")) || lower.ends_with(&format!("_{needle}")) {
            return label.to_owned();
        }
    }
    "Auto".to_owned()
}

/// Automatically match external subtitle files (`.srt/.ass/.ssa/.vtt`) alongside a video or inside `Subs/`.
#[must_use]
pub fn discover_external_subtitles(video_path: &Path) -> Vec<SubtitleFile> {
    let Some(parent) = video_path.parent() else {
        return Vec::new();
    };
    let stem = video_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    if stem.is_empty() {
        return Vec::new();
    }

    let mut seen_dirs = std::collections::HashSet::new();
    let mut dirs = Vec::new();
    for cand in [
        parent.to_path_buf(),
        parent.join("Subs"),
        parent.join("subs"),
        parent.join("Subtitles"),
        parent.join("subtitles"),
    ] {
        if cand.is_dir() {
            let key = fs::canonicalize(&cand).unwrap_or_else(|_| cand.clone());
            if seen_dirs.insert(key) {
                dirs.push(cand);
            }
        }
    }

    let mut seen_files = std::collections::HashSet::new();
    let mut out = Vec::new();
    for dir in dirs {
        let Ok(rd) = fs::read_dir(&dir) else {
            continue;
        };
        for entry in rd.flatten() {
            let p = entry.path();
            if !p.is_file() {
                continue;
            }
            let fkey = fs::canonicalize(&p).unwrap_or_else(|_| p.clone());
            if !seen_files.insert(fkey) {
                continue;
            }
            let ext = p
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("")
                .to_ascii_lowercase();
            if !SUBTITLE_EXTS.contains(&ext.as_str()) {
                continue;
            }
            let sub_stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or("");
            let sub_lower = sub_stem.to_ascii_lowercase();
            let same_dir = dir == parent;
            if !same_dir
                || sub_lower == stem
                || sub_lower.starts_with(&format!("{stem}."))
                || sub_lower.starts_with(&format!("{stem}_"))
            {
                let lang = infer_sub_language(sub_stem);
                let label = p
                    .file_name()
                    .and_then(|n| n.to_str())
                    .unwrap_or("Subtitle")
                    .to_owned();
                out.push(SubtitleFile {
                    path: p,
                    label,
                    language: lang,
                    format: ext.to_ascii_uppercase(),
                });
            }
        }
    }
    out.sort_by(|a, b| a.label.cmp(&b.label));
    out
}

/// Parse `.m3u`, `.m3u8`, or `.pls` playlists into structured `PlaylistEntry` items.
pub fn parse_playlist(path: &Path) -> NukaResult<Vec<PlaylistEntry>> {
    let raw = fs::read_to_string(path)?;
    let base_dir = path.parent().unwrap_or_else(|| Path::new("."));
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();

    if ext == "pls" {
        return Ok(parse_pls(&raw, base_dir));
    }
    Ok(parse_m3u(&raw, base_dir))
}

fn resolve_entry_target(raw: &str, base_dir: &Path) -> String {
    let trimmed = raw.trim();
    if is_stream_url(trimmed) || Path::new(trimmed).is_absolute() {
        trimmed.to_owned()
    } else {
        base_dir.join(trimmed).to_string_lossy().into_owned()
    }
}

fn parse_m3u(raw: &str, base_dir: &Path) -> Vec<PlaylistEntry> {
    let mut entries = Vec::new();
    let mut pending_title: Option<String> = None;
    let mut pending_dur: f64 = 0.0;
    for line in raw.lines() {
        let s = line.trim();
        if s.is_empty() {
            continue;
        }
        if let Some(rest) = s.strip_prefix("#EXTINF:") {
            if let Some((dur_part, title_part)) = rest.split_once(',') {
                pending_dur = dur_part.trim().parse::<f64>().unwrap_or(0.0).max(0.0);
                let t = title_part.trim();
                if !t.is_empty() {
                    pending_title = Some(t.to_owned());
                }
            }
            continue;
        }
        if s.starts_with('#') {
            continue;
        }
        let target = resolve_entry_target(s, base_dir);
        let title = pending_title.take().unwrap_or_else(|| {
            Path::new(&target)
                .file_stem()
                .and_then(|n| n.to_str())
                .unwrap_or(&target)
                .to_owned()
        });
        let kind = classify_media(&target);
        entries.push(PlaylistEntry {
            target,
            title,
            kind,
            duration_secs: pending_dur,
        });
        pending_dur = 0.0;
    }
    entries
}

fn parse_pls(raw: &str, base_dir: &Path) -> Vec<PlaylistEntry> {
    let mut files: Vec<(usize, String)> = Vec::new();
    let mut titles: std::collections::HashMap<usize, String> = std::collections::HashMap::new();
    let mut lengths: std::collections::HashMap<usize, f64> = std::collections::HashMap::new();

    for line in raw.lines() {
        let s = line.trim();
        if let Some((k, v)) = s.split_once('=') {
            let kl = k.trim().to_ascii_lowercase();
            if let Some(num) = kl
                .strip_prefix("file")
                .and_then(|n| n.parse::<usize>().ok())
            {
                files.push((num, resolve_entry_target(v, base_dir)));
            } else if let Some(num) = kl
                .strip_prefix("title")
                .and_then(|n| n.parse::<usize>().ok())
            {
                titles.insert(num, v.trim().to_owned());
            } else if let Some(num) = kl
                .strip_prefix("length")
                .and_then(|n| n.parse::<usize>().ok())
            {
                let d = v.trim().parse::<f64>().unwrap_or(0.0).max(0.0);
                lengths.insert(num, d);
            }
        }
    }
    files.sort_by_key(|(idx, _)| *idx);
    files
        .into_iter()
        .map(|(idx, target)| {
            let title = titles.remove(&idx).unwrap_or_else(|| {
                Path::new(&target)
                    .file_stem()
                    .and_then(|n| n.to_str())
                    .unwrap_or(&target)
                    .to_owned()
            });
            let kind = classify_media(&target);
            PlaylistEntry {
                target,
                title,
                kind,
                duration_secs: lengths.get(&idx).copied().unwrap_or(0.0),
            }
        })
        .collect()
}

pub fn write_m3u8(path: &Path, entries: &[PlaylistEntry]) -> NukaResult<()> {
    use std::fmt::Write as _;

    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut buf = String::from("#EXTM3U\n");
    for e in entries {
        #[allow(clippy::cast_possible_truncation)]
        let dur_i = e.duration_secs.round() as i64;
        let _ = writeln!(buf, "#EXTINF:{dur_i},{}\n{}", e.title, e.target);
    }
    fs::write(path, buf).map_err(|err| NukaError::Io(format!("write playlist: {err}")))
}

fn parse_fps(raw: &str) -> f64 {
    if let Some((num, den)) = raw.split_once('/') {
        let n = num.parse::<f64>().unwrap_or(0.0);
        let d = den.parse::<f64>().unwrap_or(1.0);
        if d > 0.0 {
            return (n / d * 100.0).round() / 100.0;
        }
    }
    raw.parse::<f64>().unwrap_or(0.0)
}

/// Probe media streams, codecs, chapters, and sibling subtitles using `ffprobe` (graceful fallback if absent).
#[must_use]
pub fn probe_media(target: &str) -> MediaProbe {
    let kind = classify_media(target);
    let path = Path::new(target);
    let fallback_title = if is_stream_url(target) {
        target.to_owned()
    } else {
        path.file_name()
            .and_then(|n| n.to_str())
            .unwrap_or(target)
            .to_owned()
    };
    let external_subtitles = if !is_stream_url(target) && path.is_file() {
        discover_external_subtitles(path)
    } else {
        Vec::new()
    };

    let mut probe = MediaProbe {
        target: target.to_owned(),
        title: fallback_title,
        kind,
        duration_secs: 0.0,
        width: 0,
        height: 0,
        fps: 0.0,
        video_codec: String::new(),
        audio_codec: String::new(),
        bit_depth: 8,
        bitrate_kbps: 0,
        artist: String::new(),
        album: String::new(),
        audio_tracks: Vec::new(),
        subtitle_tracks: Vec::new(),
        external_subtitles,
        chapters: Vec::new(),
        probed_with_ffprobe: false,
    };

    let Ok(out) = Command::new("ffprobe")
        .args([
            "-v",
            "quiet",
            "-print_format",
            "json",
            "-show_format",
            "-show_streams",
            "-show_chapters",
            "--",
            target,
        ])
        .output()
    else {
        return probe;
    };

    if !out.status.success() || out.stdout.is_empty() {
        return probe;
    }
    let Ok(val) = serde_json::from_slice::<Value>(&out.stdout) else {
        return probe;
    };
    probe.probed_with_ffprobe = true;
    apply_ffprobe_format(&val, &mut probe);
    apply_ffprobe_streams(&val, &mut probe);
    apply_ffprobe_chapters(&val, &mut probe);
    probe
}

fn apply_ffprobe_format(val: &Value, probe: &mut MediaProbe) {
    let Some(fmt) = val.get("format") else {
        return;
    };
    if let Some(dur) = fmt.get("duration").and_then(Value::as_str) {
        probe.duration_secs = dur.parse::<f64>().unwrap_or(0.0);
    }
    if let Some(br) = fmt.get("bit_rate").and_then(Value::as_str) {
        probe.bitrate_kbps = br.parse::<u64>().unwrap_or(0) / 1000;
    }
    if let Some(tags) = fmt.get("tags") {
        if let Some(t) = tags.get("title").and_then(Value::as_str)
            && !t.trim().is_empty()
        {
            t.trim().clone_into(&mut probe.title);
        }
        if let Some(a) = tags.get("artist").and_then(Value::as_str) {
            a.trim().clone_into(&mut probe.artist);
        }
        if let Some(al) = tags.get("album").and_then(Value::as_str) {
            al.trim().clone_into(&mut probe.album);
        }
    }
}

fn apply_ffprobe_streams(val: &Value, probe: &mut MediaProbe) {
    let Some(streams) = val.get("streams").and_then(Value::as_array) else {
        return;
    };
    let mut aid: u32 = 1;
    let mut sid: u32 = 1;
    for st in streams {
        let ctype = st.get("codec_type").and_then(Value::as_str).unwrap_or("");
        let cname = st
            .get("codec_name")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_ascii_uppercase();
        let lang = st
            .pointer("/tags/language")
            .and_then(Value::as_str)
            .unwrap_or("und")
            .to_ascii_uppercase();
        let title = st
            .pointer("/tags/title")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let is_default = st
            .pointer("/disposition/default")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            == 1;

        match ctype {
            "video" if probe.video_codec.is_empty() => {
                probe.video_codec = cname;
                probe.width = u32::try_from(st.get("width").and_then(Value::as_u64).unwrap_or(0))
                    .unwrap_or(0);
                probe.height = u32::try_from(st.get("height").and_then(Value::as_u64).unwrap_or(0))
                    .unwrap_or(0);
                probe.fps = parse_fps(
                    st.get("avg_frame_rate")
                        .and_then(Value::as_str)
                        .unwrap_or("0/1"),
                );
                let pix = st.get("pix_fmt").and_then(Value::as_str).unwrap_or("");
                if pix.contains("10") {
                    probe.bit_depth = 10;
                } else if pix.contains("12") {
                    probe.bit_depth = 12;
                }
            }
            "audio" => {
                if probe.audio_codec.is_empty() {
                    probe.audio_codec.clone_from(&cname);
                }
                let ch = st
                    .get("channels")
                    .and_then(Value::as_u64)
                    .and_then(|c| u32::try_from(c).ok());
                probe.audio_tracks.push(MediaTrack {
                    id: aid,
                    kind: "audio".into(),
                    codec: cname,
                    language: lang,
                    title,
                    channels: ch,
                    default: is_default,
                });
                aid += 1;
            }
            "subtitle" => {
                probe.subtitle_tracks.push(MediaTrack {
                    id: sid,
                    kind: "sub".into(),
                    codec: cname,
                    language: lang,
                    title,
                    channels: None,
                    default: is_default,
                });
                sid += 1;
            }
            _ => {}
        }
    }
}

fn apply_ffprobe_chapters(val: &Value, probe: &mut MediaProbe) {
    let Some(chaps) = val.get("chapters").and_then(Value::as_array) else {
        return;
    };
    for (i, ch) in chaps.iter().enumerate() {
        let start = ch
            .get("start_time")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<f64>().ok())
            .unwrap_or(0.0);
        let end = ch
            .get("end_time")
            .and_then(Value::as_str)
            .and_then(|s| s.parse::<f64>().ok())
            .unwrap_or(start);
        let title = ch
            .pointer("/tags/title")
            .and_then(Value::as_str)
            .filter(|s| !s.trim().is_empty())
            .map_or_else(|| format!("Chapter {:02}", i + 1), str::to_owned);
        probe.chapters.push(MediaChapter {
            index: i,
            title,
            start_secs: start,
            end_secs: end,
        });
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn natural_queue_and_external_subtitle_discovery_work() {
        let dir = tempdir().expect("tempdir");
        for name in ["Ep10.mkv", "Ep2.mkv", "Ep1.mkv", "readme.txt"] {
            fs::write(dir.path().join(name), b"stub").expect("write");
        }
        fs::write(dir.path().join("Ep1.zh.ass"), b"[Script Info]").expect("sub1");
        fs::create_dir_all(dir.path().join("Subs")).expect("subs dir");
        fs::write(
            dir.path().join("Subs/Ep1.en.srt"),
            b"1\n00:00:00,000 --> 00:00:02,000\nHi\n",
        )
        .expect("sub2");

        let queue = discover_folder_queue(&dir.path().join("Ep1.mkv"));
        let titles: Vec<&str> = queue.iter().map(|e| e.title.as_str()).collect();
        assert_eq!(titles, vec!["Ep1", "Ep2", "Ep10"]);

        let subs = discover_external_subtitles(&dir.path().join("Ep1.mkv"));
        assert_eq!(subs.len(), 2);
        assert!(subs.iter().any(|s| s.language == "ZH" && s.format == "ASS"));
        assert!(subs.iter().any(|s| s.language == "EN" && s.format == "SRT"));
    }

    #[test]
    fn parses_m3u8_and_pls_playlists_cleanly() {
        let dir = tempdir().expect("tempdir");
        let m3u = dir.path().join("cinema.m3u8");
        let entries = vec![
            PlaylistEntry {
                target: "https://example.invalid/live.m3u8".into(),
                title: "4K Stream".into(),
                kind: MediaKind::Stream,
                duration_secs: 0.0,
            },
            PlaylistEntry {
                target: dir.path().join("track.flac").to_string_lossy().into_owned(),
                title: "Lossless Track".into(),
                kind: MediaKind::Audio,
                duration_secs: 245.0,
            },
        ];
        write_m3u8(&m3u, &entries).expect("write m3u8");
        let parsed = parse_playlist(&m3u).expect("parse m3u8");
        assert_eq!(parsed.len(), 2);
        assert_eq!(parsed[0].kind, MediaKind::Stream);
        assert_eq!(parsed[1].title, "Lossless Track");
        assert!((parsed[1].duration_secs - 245.0).abs() < 0.01);

        let pls = dir.path().join("radio.pls");
        fs::write(
            &pls,
            "[playlist]\nFile1=https://stream.example.invalid/fm\nTitle1=Ambient FM\nLength1=-1\nNumberOfEntries=1\n",
        )
        .expect("write pls");
        let parsed_pls = parse_playlist(&pls).expect("parse pls");
        assert_eq!(parsed_pls.len(), 1);
        assert_eq!(parsed_pls[0].title, "Ambient FM");
    }
}
