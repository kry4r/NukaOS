//! NukaOS Unified Desktop Wallpaper Studio Engine (`nuka-wallpaper`).
//!
//! Scans official + watched user wallpaper folders, reads true PNG/JPEG/WebP dimensions
//! in pure Rust, manages Obsidian Dark & Alabaster Light polarity bindings, per-monitor
//! assignments, fit modes, transition animations, lockscreen sync, favorites, slideshow
//! rotation, and live Wayland application (`swww` / `swaybg` / `nuka-wallpaper-sync`).

use std::collections::{BTreeMap, BTreeSet};
use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

use clap::ValueEnum;
use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum WallpaperPolarity {
    Dark,
    Light,
    Both,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum FitMode {
    Fill,
    Fit,
    Center,
    Tile,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, ValueEnum, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum TransitionKind {
    Fade,
    Wipe,
    Grow,
    None,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct WallpaperEntry {
    pub path: PathBuf,
    pub name: String,
    pub collection: String,
    pub tone: String,
    pub width: u32,
    pub height: u32,
    pub size_bytes: u64,
    pub favorite: bool,
    pub active_dark: bool,
    pub active_light: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct SlideshowConfig {
    #[serde(default)]
    pub enabled: bool,
    #[serde(default = "default_interval_mins")]
    pub interval_mins: u32,
    #[serde(default)]
    pub shuffle: bool,
    #[serde(default)]
    pub favorites_only: bool,
}

impl Default for SlideshowConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            interval_mins: 30,
            shuffle: false,
            favorites_only: false,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct WallpaperLibraryConfig {
    #[serde(default = "default_schema_version")]
    pub schema_version: u16,
    #[serde(default)]
    pub directories: Vec<PathBuf>,
    #[serde(default)]
    pub dark_wallpaper: Option<PathBuf>,
    #[serde(default)]
    pub light_wallpaper: Option<PathBuf>,
    #[serde(default)]
    pub per_monitor: BTreeMap<String, PathBuf>,
    #[serde(default = "default_fit_mode")]
    pub fit_mode: FitMode,
    #[serde(default = "default_transition")]
    pub transition: TransitionKind,
    #[serde(default = "default_true")]
    pub sync_lockscreen: bool,
    #[serde(default)]
    pub favorites: BTreeSet<PathBuf>,
    #[serde(default)]
    pub slideshow: SlideshowConfig,
}

impl Default for WallpaperLibraryConfig {
    fn default() -> Self {
        let home = NukaPaths::home_dir();
        Self {
            schema_version: 1,
            directories: vec![
                PathBuf::from("/usr/share/nuka/wallpapers"),
                home.join("Pictures").join("Wallpapers"),
            ],
            dark_wallpaper: Some(PathBuf::from(
                "/usr/share/nuka/wallpapers/nuka-obsidian.jpg",
            )),
            light_wallpaper: Some(PathBuf::from(
                "/usr/share/nuka/wallpapers/nuka-alabaster.jpg",
            )),
            per_monitor: BTreeMap::new(),
            fit_mode: FitMode::Fill,
            transition: TransitionKind::Fade,
            sync_lockscreen: true,
            favorites: BTreeSet::new(),
            slideshow: SlideshowConfig::default(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct WallpaperCatalogSnapshot {
    pub dark_wallpaper: Option<PathBuf>,
    pub light_wallpaper: Option<PathBuf>,
    pub fit_mode: FitMode,
    pub transition: TransitionKind,
    pub sync_lockscreen: bool,
    pub monitors: Vec<String>,
    pub directories: Vec<PathBuf>,
    pub slideshow: SlideshowConfig,
    pub total: usize,
    pub entries: Vec<WallpaperEntry>,
}

#[derive(Debug, Clone)]
pub struct WallpaperManager {
    pub config_path: PathBuf,
    pub legacy_sync_json: PathBuf,
    pub user_wallpapers_dir: PathBuf,
}

impl WallpaperManager {
    #[must_use]
    pub fn standard() -> Self {
        let paths = NukaPaths::standard();
        let home = NukaPaths::home_dir();
        Self {
            config_path: paths.user_config_dir.join("wallpapers.toml"),
            legacy_sync_json: paths.user_config_dir.join("wallpaper.json"),
            user_wallpapers_dir: home.join("Pictures").join("Wallpapers"),
        }
    }

    pub fn load_config(&self) -> NukaResult<WallpaperLibraryConfig> {
        if !self.config_path.is_file() {
            return Ok(WallpaperLibraryConfig::default());
        }
        let raw = fs::read_to_string(&self.config_path)?;
        toml::from_str(&raw).map_err(|e| NukaError::ValidationFailed(e.to_string()))
    }

    pub fn save_config(&self, cfg: &WallpaperLibraryConfig) -> NukaResult<()> {
        let body =
            toml::to_string_pretty(cfg).map_err(|e| NukaError::ValidationFailed(e.to_string()))?;
        atomic_write(&self.config_path, body.as_bytes())
    }

    /// Add a watched folder to the wallpaper library.
    pub fn add_directory(&self, dir: &Path) -> NukaResult<WallpaperLibraryConfig> {
        if !dir.is_dir() {
            return Err(NukaError::ValidationFailed(format!(
                "'{}' is not a directory",
                dir.display()
            )));
        }
        let canonical = dir.canonicalize().unwrap_or_else(|_| dir.to_path_buf());
        let mut cfg = self.load_config()?;
        if !cfg.directories.contains(&canonical) {
            cfg.directories.push(canonical);
            self.save_config(&cfg)?;
        }
        Ok(cfg)
    }

    /// Update wallpaper presentation preferences (fit mode, transition, lockscreen sync).
    pub fn update_preferences(
        &self,
        fit_mode: Option<FitMode>,
        transition: Option<TransitionKind>,
        sync_lockscreen: Option<bool>,
    ) -> NukaResult<WallpaperLibraryConfig> {
        let mut cfg = self.load_config()?;
        if let Some(f) = fit_mode {
            cfg.fit_mode = f;
        }
        if let Some(t) = transition {
            cfg.transition = t;
        }
        if let Some(s) = sync_lockscreen {
            cfg.sync_lockscreen = s;
        }
        self.save_config(&cfg)?;
        Ok(cfg)
    }

    /// Scan all configured directories (plus optional repo dev wallpapers) into a unified catalog.
    pub fn catalog(&self) -> NukaResult<WallpaperCatalogSnapshot> {
        let cfg = self.load_config()?;
        let mut seen = BTreeSet::new();
        let mut entries = Vec::new();

        let mut scan_dirs = cfg.directories.clone();
        let dev_wp = PathBuf::from("assets/wallpapers");
        if dev_wp.is_dir() && !scan_dirs.contains(&dev_wp) {
            scan_dirs.push(dev_wp);
        }

        for dir in scan_dirs {
            if !dir.is_dir() {
                continue;
            }
            let collection = if dir.to_string_lossy().contains("nuka")
                || dir.to_string_lossy().contains("assets")
            {
                "official".to_owned()
            } else {
                "custom".to_owned()
            };
            let Ok(rd) = fs::read_dir(&dir) else {
                continue;
            };
            for item in rd.filter_map(Result::ok) {
                let path = item.path();
                if !path.is_file() || !is_image_path(&path) {
                    continue;
                }
                let canonical = path.canonicalize().unwrap_or(path);
                if !seen.insert(canonical.clone()) {
                    continue;
                }
                let name = canonical.file_stem().map_or_else(
                    || "wallpaper".to_owned(),
                    |s| s.to_string_lossy().into_owned(),
                );
                let size_bytes = item.metadata().map_or(0, |m| m.len());
                let (width, height) = probe_image_dimensions(&canonical).unwrap_or((0, 0));
                let tone = classify_tone(&name);
                let favorite = cfg.favorites.contains(&canonical);
                let active_dark = cfg.dark_wallpaper.as_ref() == Some(&canonical);
                let active_light = cfg.light_wallpaper.as_ref() == Some(&canonical);
                entries.push(WallpaperEntry {
                    path: canonical,
                    name,
                    collection: collection.clone(),
                    tone,
                    width,
                    height,
                    size_bytes,
                    favorite,
                    active_dark,
                    active_light,
                });
            }
        }

        entries.sort_by(|a, b| {
            b.favorite
                .cmp(&a.favorite)
                .then(a.collection.cmp(&b.collection))
                .then(a.name.cmp(&b.name))
        });

        Ok(WallpaperCatalogSnapshot {
            dark_wallpaper: cfg.dark_wallpaper,
            light_wallpaper: cfg.light_wallpaper,
            fit_mode: cfg.fit_mode,
            transition: cfg.transition,
            sync_lockscreen: cfg.sync_lockscreen,
            monitors: probe_monitors(),
            directories: cfg.directories,
            slideshow: cfg.slideshow,
            total: entries.len(),
            entries,
        })
    }

    /// Copy an external image into `~/Pictures/Wallpapers` and return the managed path.
    pub fn import_image(&self, source: &Path) -> NukaResult<PathBuf> {
        if !source.is_file() || !is_image_path(source) {
            return Err(NukaError::ValidationFailed(format!(
                "'{}' is not a supported image file",
                source.display()
            )));
        }
        fs::create_dir_all(&self.user_wallpapers_dir)?;
        let fname = source
            .file_name()
            .ok_or_else(|| NukaError::ValidationFailed("missing filename".to_owned()))?;
        let dest = self.user_wallpapers_dir.join(fname);
        if dest != source {
            fs::copy(source, &dest)?;
        }
        let mut cfg = self.load_config()?;
        if !cfg.directories.contains(&self.user_wallpapers_dir) {
            cfg.directories.push(self.user_wallpapers_dir.clone());
            self.save_config(&cfg)?;
        }
        Ok(dest.canonicalize().unwrap_or(dest))
    }

    /// Toggle favorite mark on a wallpaper path.
    pub fn toggle_favorite(&self, path: &Path) -> NukaResult<bool> {
        let canonical = path.canonicalize().unwrap_or_else(|_| path.to_path_buf());
        let mut cfg = self.load_config()?;
        let now_fav = if cfg.favorites.contains(&canonical) {
            cfg.favorites.remove(&canonical);
            false
        } else {
            cfg.favorites.insert(canonical);
            true
        };
        self.save_config(&cfg)?;
        Ok(now_fav)
    }

    /// Bind and live-apply a wallpaper for Dark, Light, or Both polarities (or specific monitor).
    pub fn apply(
        &self,
        path: &Path,
        polarity: WallpaperPolarity,
        monitor: Option<&str>,
        apply_live: bool,
    ) -> NukaResult<WallpaperLibraryConfig> {
        if !path.is_file() {
            return Err(NukaError::ValidationFailed(format!(
                "wallpaper '{}' does not exist",
                path.display()
            )));
        }
        let canonical = path.canonicalize().unwrap_or_else(|_| path.to_path_buf());
        let mut cfg = self.load_config()?;

        if let Some(mon) = monitor.filter(|m| !m.is_empty() && !m.eq_ignore_ascii_case("all")) {
            cfg.per_monitor.insert(mon.to_owned(), canonical.clone());
        } else {
            match polarity {
                WallpaperPolarity::Dark => cfg.dark_wallpaper = Some(canonical.clone()),
                WallpaperPolarity::Light => cfg.light_wallpaper = Some(canonical.clone()),
                WallpaperPolarity::Both => {
                    cfg.dark_wallpaper = Some(canonical.clone());
                    cfg.light_wallpaper = Some(canonical.clone());
                }
            }
        }
        self.save_config(&cfg)?;

        let sync_payload = serde_json::json!({
            "mode": "custom",
            "custom_path": canonical.to_string_lossy(),
            "dark_path": cfg.dark_wallpaper.as_ref().map(|p| p.to_string_lossy().into_owned()),
            "light_path": cfg.light_wallpaper.as_ref().map(|p| p.to_string_lossy().into_owned()),
            "fit_mode": cfg.fit_mode,
            "transition": cfg.transition,
            "sync_lockscreen": cfg.sync_lockscreen,
        });
        let sync_raw = serde_json::to_string_pretty(&sync_payload)?;
        atomic_write(&self.legacy_sync_json, format!("{sync_raw}\n").as_bytes())?;

        if apply_live {
            trigger_live_wallpaper_apply(&canonical, cfg.transition, monitor);
        }
        Ok(cfg)
    }

    /// Advance to the next (or pseudo-random) wallpaper in the library.
    pub fn cycle_next(
        &self,
        polarity: WallpaperPolarity,
        random_pick: bool,
        apply_live: bool,
    ) -> NukaResult<PathBuf> {
        let snap = self.catalog()?;
        let pool: Vec<&WallpaperEntry> = if snap.slideshow.favorites_only {
            snap.entries.iter().filter(|e| e.favorite).collect()
        } else {
            snap.entries.iter().collect()
        };
        if pool.is_empty() {
            return Err(NukaError::ValidationFailed(
                "no wallpapers available to cycle".to_owned(),
            ));
        }
        let current = match polarity {
            WallpaperPolarity::Light => snap.light_wallpaper.as_ref(),
            WallpaperPolarity::Dark | WallpaperPolarity::Both => snap.dark_wallpaper.as_ref(),
        };
        let next_idx = if random_pick && pool.len() > 1 {
            let seed = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map_or(1, |d| d.subsec_nanos() as usize);
            let mut idx = seed % pool.len();
            if current.is_some_and(|c| &pool[idx].path == c) {
                idx = (idx + 1) % pool.len();
            }
            idx
        } else {
            current
                .and_then(|c| pool.iter().position(|e| &e.path == c))
                .map_or(0, |i| (i + 1) % pool.len())
        };
        let chosen = pool[next_idx].path.clone();
        self.apply(&chosen, polarity, None, apply_live)?;
        Ok(chosen)
    }
}

/// Pure-Rust PNG / JPEG / WebP dimension header parser (zero external image-decoding crates).
#[must_use]
pub fn probe_image_dimensions(path: &Path) -> Option<(u32, u32)> {
    let mut file = File::open(path).ok()?;
    let mut buf = vec![0u8; 65536];
    let n = file.read(&mut buf).ok()?;
    let data = &buf[..n];
    parse_png_dims(data)
        .or_else(|| parse_jpeg_dims(data))
        .or_else(|| parse_webp_dims(data))
}

fn parse_png_dims(d: &[u8]) -> Option<(u32, u32)> {
    if d.len() < 24 || &d[0..8] != b"\x89PNG\r\n\x1a\n" {
        return None;
    }
    let w = u32::from_be_bytes([d[16], d[17], d[18], d[19]]);
    let h = u32::from_be_bytes([d[20], d[21], d[22], d[23]]);
    (w > 0 && h > 0).then_some((w, h))
}

fn parse_jpeg_dims(d: &[u8]) -> Option<(u32, u32)> {
    if d.len() < 4 || d[0] != 0xFF || d[1] != 0xD8 {
        return None;
    }
    let mut i = 2usize;
    while i + 9 < d.len() {
        if d[i] != 0xFF {
            i += 1;
            continue;
        }
        while i < d.len() && d[i] == 0xFF {
            i += 1;
        }
        if i >= d.len() {
            break;
        }
        let marker = d[i];
        i += 1;
        if marker == 0xD9 || marker == 0xDA {
            break;
        }
        if i + 2 > d.len() {
            break;
        }
        let seg_len = usize::from(u16::from_be_bytes([d[i], d[i + 1]]));
        if seg_len < 2 || i + seg_len > d.len() {
            break;
        }
        // SOF0 / SOF1 / SOF2 baseline & progressive frames
        if matches!(marker, 0xC0..=0xC3 | 0xC5..=0xC7 | 0xC9..=0xCB) && seg_len >= 7 {
            let h = u32::from(u16::from_be_bytes([d[i + 3], d[i + 4]]));
            let w = u32::from(u16::from_be_bytes([d[i + 5], d[i + 6]]));
            if w > 0 && h > 0 {
                return Some((w, h));
            }
        }
        i += seg_len;
    }
    None
}

fn parse_webp_dims(d: &[u8]) -> Option<(u32, u32)> {
    if d.len() < 30 || &d[0..4] != b"RIFF" || &d[8..12] != b"WEBP" {
        return None;
    }
    match &d[12..16] {
        b"VP8X" => {
            let w = 1 + (u32::from(d[24]) | (u32::from(d[25]) << 8) | (u32::from(d[26]) << 16));
            let h = 1 + (u32::from(d[27]) | (u32::from(d[28]) << 8) | (u32::from(d[29]) << 16));
            Some((w, h))
        }
        b"VP8 " if d.len() >= 30 => {
            let w = u32::from(u16::from_le_bytes([d[26], d[27]]) & 0x3FFF);
            let h = u32::from(u16::from_le_bytes([d[28], d[29]]) & 0x3FFF);
            (w > 0 && h > 0).then_some((w, h))
        }
        _ => None,
    }
}

fn probe_monitors() -> Vec<String> {
    let mut out = vec!["All".to_owned()];
    if let Ok(res) = Command::new("hyprctl")
        .args(["monitors", "-j"])
        .stdin(Stdio::null())
        .output()
        && res.status.success()
        && let Ok(arr) = serde_json::from_slice::<Vec<serde_json::Value>>(&res.stdout)
    {
        for m in arr {
            if let Some(name) = m.get("name").and_then(serde_json::Value::as_str) {
                out.push(name.to_owned());
            }
        }
    }
    out
}

fn trigger_live_wallpaper_apply(path: &Path, transition: TransitionKind, monitor: Option<&str>) {
    // Prefer `swww img` for animated transitions if daemon is running, then bake glass pyramid
    if transition != TransitionKind::None {
        let t_arg = match transition {
            TransitionKind::Fade => "fade",
            TransitionKind::Wipe => "wipe",
            TransitionKind::Grow => "grow",
            TransitionKind::None => "none",
        };
        let mut args = vec![
            "img".to_owned(),
            path.to_string_lossy().into_owned(),
            "--transition-type".to_owned(),
            t_arg.to_owned(),
            "--transition-duration".to_owned(),
            "0.45".to_owned(),
        ];
        if let Some(m) = monitor.filter(|x| !x.is_empty() && !x.eq_ignore_ascii_case("all")) {
            args.push("--outputs".to_owned());
            args.push(m.to_owned());
        }
        if Command::new("swww")
            .args(&args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .is_ok()
        {
            return;
        }
    }
    let _ = Command::new("nuka-wallpaper-sync")
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
}

fn is_image_path(path: &Path) -> bool {
    path.extension()
        .and_then(|e| e.to_str())
        .is_some_and(|ext| {
            matches!(
                ext.to_ascii_lowercase().as_str(),
                "jpg" | "jpeg" | "png" | "webp" | "bmp" | "avif"
            )
        })
}

fn classify_tone(name: &str) -> String {
    let low = name.to_ascii_lowercase();
    if low.contains("light")
        || low.contains("alabaster")
        || low.contains("white")
        || low.contains("snow")
        || low.contains("ivory")
        || low.contains("arches")
        || low.contains("courtyard")
        || low.contains("day")
    {
        "light".to_owned()
    } else {
        "dark".to_owned()
    }
}

fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

const fn default_schema_version() -> u16 {
    1
}

const fn default_interval_mins() -> u32 {
    30
}

const fn default_fit_mode() -> FitMode {
    FitMode::Fill
}

const fn default_transition() -> TransitionKind {
    TransitionKind::Fade
}

const fn default_true() -> bool {
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn scans_favorites_applies_and_cycles_wallpapers() {
        let dir = tempdir().unwrap();
        let wp_dir = dir.path().join("wallpapers");
        fs::create_dir_all(&wp_dir).unwrap();
        let dark_img = wp_dir.join("nuka-obsidian.png");
        let light_img = wp_dir.join("nuka-alabaster.png");
        // Valid minimal PNG IHDR header (2560x1440)
        let mut png_hdr = vec![
            0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, b'I', b'H', b'D', b'R',
        ];
        png_hdr.extend_from_slice(&2560u32.to_be_bytes());
        png_hdr.extend_from_slice(&1440u32.to_be_bytes());
        fs::write(&dark_img, &png_hdr).unwrap();
        fs::write(&light_img, &png_hdr).unwrap();

        let mgr = WallpaperManager {
            config_path: dir.path().join("cfg/wallpapers.toml"),
            legacy_sync_json: dir.path().join("cfg/wallpaper.json"),
            user_wallpapers_dir: wp_dir.clone(),
        };
        let cfg = WallpaperLibraryConfig {
            directories: vec![wp_dir],
            ..WallpaperLibraryConfig::default()
        };
        mgr.save_config(&cfg).unwrap();

        assert!(mgr.toggle_favorite(&dark_img).unwrap());
        mgr.apply(&dark_img, WallpaperPolarity::Dark, None, false)
            .unwrap();
        mgr.apply(&light_img, WallpaperPolarity::Light, None, false)
            .unwrap();

        let cat = mgr.catalog().unwrap();
        assert!(cat.total >= 2);
        let dark_entry = cat
            .entries
            .iter()
            .find(|e| e.favorite && e.active_dark)
            .unwrap();
        assert_eq!((dark_entry.width, dark_entry.height), (2560, 1440));
        assert!(
            cat.entries
                .iter()
                .any(|e| e.active_light && e.tone == "light")
        );

        let next = mgr
            .cycle_next(WallpaperPolarity::Dark, true, false)
            .unwrap();
        assert!(next.is_file());
    }
}
