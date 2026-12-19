use std::collections::HashMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

use crate::media::{MediaKind, classify_media};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema, Default)]
#[serde(rename_all = "kebab-case")]
pub enum RepeatMode {
    #[default]
    Off,
    One,
    All,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PlayerPrefs {
    pub preferred_engine: String,
    pub hwdec: String,
    pub volume: u32,
    pub speed: f64,
    pub repeat_mode: RepeatMode,
    pub shuffle: bool,
    pub subtitle_scale: f64,
}

impl Default for PlayerPrefs {
    fn default() -> Self {
        Self {
            preferred_engine: "mpv".into(),
            hwdec: "auto-safe".into(),
            volume: 85,
            speed: 1.0,
            repeat_mode: RepeatMode::Off,
            shuffle: false,
            subtitle_scale: 1.0,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct RecentItem {
    pub target: String,
    pub title: String,
    pub kind: MediaKind,
    pub position_secs: f64,
    pub duration_secs: f64,
    pub played_at_epoch: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct PlayerStateData {
    pub prefs: PlayerPrefs,
    pub resume_positions: HashMap<String, f64>,
    pub recent: Vec<RecentItem>,
}

/// Recommend optimal hardware decode backend given VM detection & active Linux DRM driver.
#[must_use]
pub fn recommend_hwdec(is_vm: bool, drm_driver: &str) -> &'static str {
    if is_vm {
        return "no";
    }
    match drm_driver.trim().to_ascii_lowercase().as_str() {
        "xe" | "i915" | "amdgpu" => "vaapi",
        "nvidia" => "nvdec",
        _ => "auto-safe",
    }
}

#[derive(Debug, Clone)]
pub struct PlayerStateStore {
    path: PathBuf,
}

impl PlayerStateStore {
    #[must_use]
    pub fn default_path() -> PathBuf {
        NukaPaths::home_dir()
            .join(".local")
            .join("state")
            .join("nuka")
            .join("player-state.json")
    }

    #[must_use]
    pub fn open(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }

    pub fn load(&self) -> NukaResult<PlayerStateData> {
        if !self.path.exists() {
            return Ok(PlayerStateData::default());
        }
        let raw = fs::read_to_string(&self.path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    pub fn save(&self, data: &PlayerStateData) -> NukaResult<()> {
        if let Some(parent) = self.path.parent() {
            fs::create_dir_all(parent)?;
        }
        let bytes = serde_json::to_vec_pretty(data)?;
        let parent = self
            .path
            .parent()
            .ok_or_else(|| NukaError::Io("invalid state path".into()))?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        tmp.write_all(&bytes)?;
        tmp.as_file().sync_all()?;
        tmp.persist(&self.path)
            .map_err(|e| NukaError::Io(format!("persist player state: {}", e.error)))?;
        Ok(())
    }

    /// Record playback progress; automatically clears resume point once watched >95% or <5s.
    pub fn record_progress(
        &self,
        target: &str,
        title: &str,
        position_secs: f64,
        duration_secs: f64,
    ) -> NukaResult<PlayerStateData> {
        let mut data = self.load()?;
        let pos = position_secs.max(0.0);
        let dur = duration_secs.max(0.0);
        let completed = dur > 30.0 && (pos / dur) >= 0.95;

        if completed || pos < 5.0 {
            data.resume_positions.remove(target);
        } else {
            data.resume_positions.insert(target.to_owned(), pos);
        }

        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| d.as_secs());
        let display_title = if title.trim().is_empty() {
            Path::new(target)
                .file_name()
                .and_then(|n| n.to_str())
                .unwrap_or(target)
                .to_owned()
        } else {
            title.trim().to_owned()
        };

        data.recent.retain(|r| r.target != target);
        data.recent.insert(
            0,
            RecentItem {
                target: target.to_owned(),
                title: display_title,
                kind: classify_media(target),
                position_secs: if completed { 0.0 } else { pos },
                duration_secs: dur,
                played_at_epoch: now,
            },
        );
        data.recent.truncate(50);
        self.save(&data)?;
        Ok(data)
    }

    pub fn resume_position(&self, target: &str) -> NukaResult<f64> {
        let data = self.load()?;
        Ok(data.resume_positions.get(target).copied().unwrap_or(0.0))
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn persists_resume_position_and_clears_when_finished() {
        let dir = tempdir().expect("tempdir");
        let store = PlayerStateStore::open(dir.path().join("player-state.json"));

        store
            .record_progress("/videos/movie.mkv", "Movie", 1234.5, 5400.0)
            .expect("save mid");
        assert!((store.resume_position("/videos/movie.mkv").expect("get") - 1234.5).abs() < 0.01);

        // Reaching >95% automatically clears resume point while keeping MRU history
        let after = store
            .record_progress("/videos/movie.mkv", "Movie", 5250.0, 5400.0)
            .expect("save end");
        assert!((store.resume_position("/videos/movie.mkv").expect("cleared")).abs() < 0.01);
        assert_eq!(after.recent.len(), 1);
        assert_eq!(recommend_hwdec(true, "amdgpu"), "no");
        assert_eq!(recommend_hwdec(false, "xe"), "vaapi");
        assert_eq!(recommend_hwdec(false, "nvidia"), "nvdec");
    }
}
