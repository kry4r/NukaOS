use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use minijinja::Environment;
use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tempfile::NamedTempFile;

use crate::tokens::{ThemeMode, ThemeTokens, to_bare_hex, to_hypr_rgba};
use crate::wcag::validate_tokens_contrast;

/// Descriptor for each of the 10 target surfaces rendered by `nuka-theme`.
#[derive(Debug, Clone, Copy)]
pub struct TargetSpec {
    pub id: &'static str,
    pub template_file: &'static str,
    pub output_rel_path: &'static str,
    pub reload_hint: &'static str,
}

/// Complete registry of user-session and staged system theme targets.
pub const TARGET_SPECS: &[TargetSpec] = &[
    TargetSpec {
        id: "hyprland",
        template_file: "hypr-colors.conf.j2",
        output_rel_path: ".config/hypr/generated/colors.conf",
        reload_hint: "hyprctl reload",
    },
    TargetSpec {
        id: "hyprland-lua",
        template_file: "hypr-colors.lua.j2",
        output_rel_path: ".config/hypr/generated/colors.lua",
        reload_hint: "hyprctl reload",
    },
    TargetSpec {
        id: "hyprlock",
        template_file: "hyprlock.conf.j2",
        output_rel_path: ".config/hypr/hyprlock.conf",
        reload_hint: "next hyprlock invocation",
    },
    TargetSpec {
        id: "swaync",
        template_file: "swaync-style.css.j2",
        output_rel_path: ".config/swaync/style.css",
        reload_hint: "swaync-client -rs",
    },
    TargetSpec {
        id: "btop",
        template_file: "btop-nuka.theme.j2",
        output_rel_path: ".config/btop/themes/nuka.theme",
        reload_hint: "next btop launch",
    },
    TargetSpec {
        id: "zen-chrome",
        template_file: "zen-userChrome.css.j2",
        output_rel_path: ".config/nuka/browser/userChrome.css",
        reload_hint: "nuka-browser-sync",
    },
    TargetSpec {
        id: "zen-content",
        template_file: "zen-userContent.css.j2",
        output_rel_path: ".config/nuka/browser/userContent.css",
        reload_hint: "nuka-browser-sync",
    },
    TargetSpec {
        id: "zed-theme",
        template_file: "zed-theme.json.j2",
        output_rel_path: ".config/zed/themes/nuka-obsidian-alabaster.json",
        reload_hint: "zed auto-watch",
    },
    TargetSpec {
        id: "nvim-palette",
        template_file: "nvim-palette.lua.j2",
        output_rel_path: ".config/nvim/lua/nuka_palette.lua",
        reload_hint: "next nvim launch",
    },
    TargetSpec {
        id: "vscode-nuka",
        template_file: "vscode-nuka.json.j2",
        output_rel_path: ".config/nuka/editor/vscode-theme.json",
        reload_hint: "editor theme sync",
    },
    TargetSpec {
        id: "quickshell",
        template_file: "quickshell-palette.qml.j2",
        output_rel_path: ".config/quickshell/nuka/theme/Palette.qml",
        reload_hint: "quickshell FileView auto-watch",
    },
    TargetSpec {
        id: "gpui",
        template_file: "gpui-theme.json.j2",
        output_rel_path: ".config/nuka/gpui-theme.json",
        reload_hint: "nuka-ui notify watcher",
    },
    TargetSpec {
        id: "walker",
        template_file: "walker-style.css.j2",
        output_rel_path: ".config/walker/themes/nuka/style.css",
        reload_hint: "walker --reload",
    },
    TargetSpec {
        id: "rofi",
        template_file: "rofi-nuka.rasi.j2",
        output_rel_path: ".config/rofi/nuka.rasi",
        reload_hint: "next rofi invocation",
    },
    TargetSpec {
        id: "theme-state",
        template_file: "theme-state.toml.j2",
        output_rel_path: ".config/nuka/theme-state.toml",
        reload_hint: "reactive state marker",
    },
    TargetSpec {
        id: "ghostty",
        template_file: "ghostty-theme.j2",
        output_rel_path: ".config/ghostty/themes/nuka",
        reload_hint: "pkill -USR2 ghostty",
    },
    TargetSpec {
        id: "starship",
        template_file: "starship.toml.j2",
        output_rel_path: ".config/starship.toml",
        reload_hint: "next shell prompt",
    },
    TargetSpec {
        id: "gtk3",
        template_file: "gtk.css.j2",
        output_rel_path: ".config/gtk-3.0/gtk.css",
        reload_hint: "gsettings color-scheme",
    },
    TargetSpec {
        id: "gtk3-settings",
        template_file: "gtk-settings.ini.j2",
        output_rel_path: ".config/gtk-3.0/settings.ini",
        reload_hint: "gsettings color-scheme",
    },
    TargetSpec {
        id: "gtk4",
        template_file: "gtk.css.j2",
        output_rel_path: ".config/gtk-4.0/gtk.css",
        reload_hint: "gsettings color-scheme",
    },
    TargetSpec {
        id: "gtk4-settings",
        template_file: "gtk-settings.ini.j2",
        output_rel_path: ".config/gtk-4.0/settings.ini",
        reload_hint: "gsettings color-scheme",
    },
    TargetSpec {
        id: "qt6ct",
        template_file: "qt6ct-colors.conf.j2",
        output_rel_path: ".config/qt6ct/colors/nuka.conf",
        reload_hint: "next Qt6 process",
    },
    TargetSpec {
        id: "qt6ct-conf",
        template_file: "qt6ct.conf.j2",
        output_rel_path: ".config/qt6ct/qt6ct.conf",
        reload_hint: "next Qt6 process",
    },
    TargetSpec {
        id: "kvantum",
        template_file: "kvantum.kvconfig.j2",
        output_rel_path: ".config/Kvantum/NukaGold/NukaGold.kvconfig",
        reload_hint: "kvantummanager theme switch",
    },
    TargetSpec {
        id: "fcitx5-panel",
        template_file: "fcitx5-panel.svg.j2",
        output_rel_path: ".local/share/fcitx5/themes/nuka-gold/panel.svg",
        reload_hint: "fcitx5-remote -r",
    },
    TargetSpec {
        id: "fcitx5-highlight",
        template_file: "fcitx5-highlight.svg.j2",
        output_rel_path: ".local/share/fcitx5/themes/nuka-gold/highlight.svg",
        reload_hint: "fcitx5-remote -r",
    },
    TargetSpec {
        id: "fcitx5-prev",
        template_file: "fcitx5-prev.svg.j2",
        output_rel_path: ".local/share/fcitx5/themes/nuka-gold/prev.svg",
        reload_hint: "fcitx5-remote -r",
    },
    TargetSpec {
        id: "fcitx5-next",
        template_file: "fcitx5-next.svg.j2",
        output_rel_path: ".local/share/fcitx5/themes/nuka-gold/next.svg",
        reload_hint: "fcitx5-remote -r",
    },
    TargetSpec {
        id: "fcitx5",
        template_file: "fcitx5-theme.conf.j2",
        output_rel_path: ".local/share/fcitx5/themes/nuka-gold/theme.conf",
        reload_hint: "fcitx5-remote -r",
    },
    TargetSpec {
        id: "sddm-staged",
        template_file: "system-sddm.conf.j2",
        output_rel_path: ".local/state/nuka/system-theme/sddm-theme.conf.user",
        reload_hint: "nuka-theme sync-system (via nuka-guardd)",
    },
    TargetSpec {
        id: "limine-staged",
        template_file: "system-limine-colors.conf.j2",
        output_rel_path: ".local/state/nuka/system-theme/limine-colors.conf",
        reload_hint: "nuka-theme sync-system (via nuka-guardd)",
    },
];

#[derive(Debug, Clone)]
pub struct ApplyOptions {
    pub output_root: PathBuf,
    pub mode_override: Option<ThemeMode>,
    pub strict_wcag: bool,
    pub dry_run: bool,
    pub reload: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CompiledArtifact {
    pub target_id: String,
    pub output_path: PathBuf,
    pub sha256: String,
    pub content: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum WriteAction {
    Written,
    UnchangedSkipped,
    DryRunPending,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct TargetApplyOutcome {
    pub target_id: String,
    pub output_path: PathBuf,
    pub sha256: String,
    pub action: WriteAction,
    pub reloaded: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ApplyReport {
    pub mode: ThemeMode,
    pub outcomes: Vec<TargetApplyOutcome>,
}

pub struct ThemeCompiler {
    templates_dir: PathBuf,
}

impl ThemeCompiler {
    #[must_use]
    pub fn new(templates_dir: impl Into<PathBuf>) -> Self {
        Self {
            templates_dir: templates_dir.into(),
        }
    }

    /// Compile all target files in memory without touching disk.
    pub fn compile_all(
        &self,
        tokens: &ThemeTokens,
        mode: ThemeMode,
        output_root: &Path,
    ) -> NukaResult<Vec<CompiledArtifact>> {
        let p = tokens.palette(mode);
        let ctx = build_template_context(tokens, mode, output_root)?;

        let mut env = Environment::new();
        for spec in TARGET_SPECS {
            let tpl_path = self.templates_dir.join(spec.template_file);
            let src = fs::read_to_string(&tpl_path).map_err(|e| {
                NukaError::NotFound(format!("template '{}': {e}", tpl_path.display()))
            })?;
            env.add_template_owned(spec.id.to_owned(), src)
                .map_err(|e| NukaError::ValidationFailed(format!("template '{}': {e}", spec.id)))?;
        }

        let _ = p; // Palette already validated via ThemeTokens
        let mut artifacts = Vec::with_capacity(TARGET_SPECS.len());
        for spec in TARGET_SPECS {
            let tmpl = env
                .get_template(spec.id)
                .map_err(|e| NukaError::ValidationFailed(e.to_string()))?;
            let rendered = tmpl
                .render(&ctx)
                .map_err(|e| NukaError::ValidationFailed(format!("render '{}': {e}", spec.id)))?;
            let hash = sha256_hex(rendered.as_bytes());
            artifacts.push(CompiledArtifact {
                target_id: spec.id.to_owned(),
                output_path: output_root.join(spec.output_rel_path),
                sha256: hash,
                content: rendered,
            });
        }
        Ok(artifacts)
    }

    /// Validate, compile, atomically write changed targets (skipping identical hashes), and reload.
    pub fn apply(&self, tokens: &ThemeTokens, opts: &ApplyOptions) -> NukaResult<ApplyReport> {
        let wcag = validate_tokens_contrast(tokens)?;
        if opts.strict_wcag && !wcag.all_passed() {
            let summary = wcag
                .failures()
                .iter()
                .map(|f| {
                    format!(
                        "{:?}:{} ({:.2}:1 < {:.1}:1)",
                        f.mode, f.label, f.ratio, f.minimum
                    )
                })
                .collect::<Vec<_>>()
                .join("; ");
            return Err(NukaError::ValidationFailed(format!(
                "WCAG AA contrast check failed: {summary}"
            )));
        }

        let mode = opts.mode_override.unwrap_or(tokens.active_mode);
        let artifacts = self.compile_all(tokens, mode, &opts.output_root)?;
        let mut outcomes = Vec::with_capacity(artifacts.len());

        let mut hyprland_reloaded = false;
        let mut wallpaper_synced = false;
        for art in artifacts {
            let existing_hash = fs::read(&art.output_path).ok().map(|b| sha256_hex(&b));
            let action = if existing_hash.as_deref() == Some(art.sha256.as_str()) {
                WriteAction::UnchangedSkipped
            } else if opts.dry_run {
                WriteAction::DryRunPending
            } else {
                atomic_write(&art.output_path, art.content.as_bytes())?;
                WriteAction::Written
            };

            let reloaded = if opts.reload && action == WriteAction::Written {
                if matches!(art.target_id.as_str(), "hyprland" | "hyprland-lua") {
                    if hyprland_reloaded {
                        true
                    } else {
                        let ok = trigger_reload(&art.target_id, mode);
                        if ok {
                            hyprland_reloaded = true;
                        }
                        ok
                    }
                } else {
                    let ok = trigger_reload(&art.target_id, mode);
                    if art.target_id == "theme-state" && ok {
                        wallpaper_synced = true;
                    }
                    ok
                }
            } else {
                false
            };

            outcomes.push(TargetApplyOutcome {
                target_id: art.target_id,
                output_path: art.output_path,
                sha256: art.sha256,
                action,
                reloaded,
            });
        }

        if opts.reload && !opts.dry_run {
            let staged_dir = opts.output_root.join(".local/state/nuka/system-theme");
            trigger_post_apply_hooks(mode, &staged_dir, wallpaper_synced);
        }

        Ok(ApplyReport { mode, outcomes })
    }
}

/// User accessibility preferences persisted at `~/.config/nuka/accessibility.toml`
/// and compiled synchronously across Hyprland, Quickshell, GTK, Qt, and GPUI targets.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct AccessibilityConfig {
    #[serde(default = "default_font_scale")]
    pub font_scale: f32,
    #[serde(default)]
    pub high_contrast: bool,
    #[serde(default)]
    pub reduce_motion: bool,
    #[serde(default)]
    pub screen_reader: bool,
    #[serde(default = "default_font_scale")]
    pub magnifier_zoom: f32,
}

const fn default_font_scale() -> f32 {
    1.0
}

impl Default for AccessibilityConfig {
    fn default() -> Self {
        Self {
            font_scale: 1.0,
            high_contrast: false,
            reduce_motion: false,
            screen_reader: false,
            magnifier_zoom: 1.0,
        }
    }
}

impl AccessibilityConfig {
    #[must_use]
    pub fn load_or_default(output_root: &Path) -> Self {
        let path = output_root.join(".config/nuka/accessibility.toml");
        let Ok(raw) = fs::read_to_string(path) else {
            return Self::default();
        };
        let mut cfg: Self = toml::from_str(&raw).unwrap_or_default();
        cfg.font_scale = cfg.font_scale.clamp(0.85, 1.60);
        cfg.magnifier_zoom = cfg.magnifier_zoom.clamp(1.0, 4.0);
        cfg
    }
}

fn apply_high_contrast_aaa(p: &mut crate::tokens::ModePalette, is_dark: bool) {
    if is_dark {
        p.bg_start = "#000000".into();
        p.bg_mid = "#050508".into();
        p.bg_end = "#0A0A0F".into();
        p.surface_0 = "#0E0E14".into();
        p.surface_1 = "#15151E".into();
        p.surface_2 = "#1E1E2A".into();
        p.edge_highlight = "#6E6E82".into();
        p.text_primary = "#FFFFFF".into();
        p.text_secondary = "#E8E8F2".into();
        p.text_muted = "#C4C4D4".into();
    } else {
        p.bg_start = "#FFFFFF".into();
        p.bg_mid = "#FAFAFC".into();
        p.bg_end = "#F2F2F6".into();
        p.surface_0 = "#FFFFFF".into();
        p.surface_1 = "#F4F4F8".into();
        p.surface_2 = "#E6E6EE".into();
        p.edge_highlight = "#4A4A5C".into();
        p.text_primary = "#000000".into();
        p.text_secondary = "#14141C".into();
        p.text_muted = "#2E2E3B".into();
    }
}

fn build_template_context(
    tokens: &ThemeTokens,
    mode: ThemeMode,
    output_root: &Path,
) -> NukaResult<serde_json::Value> {
    let a11y = AccessibilityConfig::load_or_default(output_root);
    let mut p = tokens.palette(mode).clone();
    if a11y.high_contrast {
        apply_high_contrast_aaa(&mut p, mode == ThemeMode::Dark);
    }
    let mut meta = tokens.meta.clone();
    if a11y.reduce_motion {
        meta.anim_duration_ms = 0;
    }
    let gtk_font_pt = format!("{:.1}", 10.5 * f64::from(a11y.font_scale));
    let mut hypr = BTreeMap::new();
    for (k, v) in [
        ("bg_start", &p.bg_start),
        ("bg_mid", &p.bg_mid),
        ("bg_end", &p.bg_end),
        ("surface_0", &p.surface_0),
        ("surface_1", &p.surface_1),
        ("surface_2", &p.surface_2),
        ("edge_highlight", &p.edge_highlight),
        ("gold_primary", &p.gold_primary),
        ("gold_low", &p.gold_low),
        ("gold_mid", &p.gold_mid),
        ("gold_high", &p.gold_high),
        ("text_primary", &p.text_primary),
        ("text_muted", &p.text_muted),
        ("status_ok", &p.status_ok),
        ("status_warn", &p.status_warn),
        ("status_danger", &p.status_danger),
    ] {
        hypr.insert(k, to_hypr_rgba(v, 0xff)?);
    }
    hypr.insert("inactive_border_a", to_hypr_rgba(&p.edge_highlight, 0x24)?);
    hypr.insert("inactive_border_b", to_hypr_rgba(&p.bg_end, 0x33)?);

    let mut limine = BTreeMap::new();
    for (k, v) in [
        ("bg_start", &p.bg_start),
        ("surface_2", &p.surface_2),
        ("gold_primary", &p.gold_primary),
        ("gold_high", &p.gold_high),
        ("text_primary", &p.text_primary),
        ("text_secondary", &p.text_secondary),
        ("status_ok", &p.status_ok),
        ("status_danger", &p.status_danger),
    ] {
        limine.insert(k, to_bare_hex(v)?);
    }

    Ok(serde_json::json!({
        "mode": mode.as_str(),
        "is_dark": mode == ThemeMode::Dark,
        "home_dir": output_root.to_string_lossy(),
        "meta": meta,
        "p": p,
        "hypr": hypr,
        "limine": limine,
        "a11y": {
            "font_scale": a11y.font_scale,
            "high_contrast": a11y.high_contrast,
            "reduce_motion": a11y.reduce_motion,
            "screen_reader": a11y.screen_reader,
            "magnifier_zoom": a11y.magnifier_zoom,
            "gtk_font_pt": gtk_font_pt,
        },
    }))
}

fn sha256_hex(bytes: &[u8]) -> String {
    let digest = Sha256::digest(bytes);
    let mut out = String::with_capacity(64);
    for b in digest {
        use std::fmt::Write as _;
        let _ = write!(&mut out, "{b:02x}");
    }
    out
}

/// Write bytes atomically via a temporary file in the destination directory (`write + sync_all + persist`).
fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = tmp
            .as_file()
            .set_permissions(fs::Permissions::from_mode(0o644));
    }
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("atomic persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

/// Best-effort live reload hooks on Linux Wayland sessions (no-op on non-Linux hosts).
#[cfg(target_os = "linux")]
fn trigger_reload(target_id: &str, mode: ThemeMode) -> bool {
    use std::process::{Command, Stdio};

    let run = |prog: &str, args: &[&str]| -> bool {
        // Never inherit parent stdin/stdout/stderr: `hyprctl reload` prints `ok\n`, which would
        // corrupt `nuka-theme apply --json` and `nuka-mcp` JSON-RPC framing over stdout.
        // Wrap with a hard 3-second `timeout` so D-Bus clients (`swaync-client`, `fcitx5-remote`)
        // can never hang `nuka-theme apply` or `pacman` post-transaction hooks when idle.
        let mut cmd = Command::new("timeout");
        cmd.arg("3")
            .arg(prog)
            .args(args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        match cmd.status() {
            Ok(s) => s.success(),
            Err(_) => Command::new(prog)
                .args(args)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .is_ok_and(|s| s.success()),
        }
    };

    match target_id {
        "hyprland" | "hyprland-lua" => run("hyprctl", &["reload"]),
        // Only invoke `swaync-client -rs` when `swaync` is actually running; Quickshell HUD is
        // the default notification daemon and calling `swaync-client` without `swaync` blocks on D-Bus.
        "swaync" => run("pgrep", &["-x", "swaync"]) && run("swaync-client", &["-rs"]),
        "zen-chrome" => run("nuka-browser-sync", &[]),
        "theme-state" => run("nuka-wallpaper-sync", &["--mode", mode.as_str()]),
        "ghostty" => run("pkill", &["-USR2", "ghostty"]),
        "fcitx5" => run("fcitx5-remote", &["-r"]),
        "gtk4" => {
            let (scheme, gtk_theme, icon_theme, cursor_theme) = match mode {
                ThemeMode::Dark => (
                    "prefer-dark",
                    "Adwaita-dark",
                    "Papirus-Dark",
                    "Nuka-Alabaster",
                ),
                ThemeMode::Light => ("prefer-light", "Adwaita", "Papirus-Light", "Nuka-Obsidian"),
            };
            let ok_scheme = run(
                "gsettings",
                &["set", "org.gnome.desktop.interface", "color-scheme", scheme],
            );
            let _ = run(
                "gsettings",
                &["set", "org.gnome.desktop.interface", "gtk-theme", gtk_theme],
            );
            let _ = run(
                "gsettings",
                &[
                    "set",
                    "org.gnome.desktop.interface",
                    "icon-theme",
                    icon_theme,
                ],
            );
            let resolved_cursor = resolve_user_cursor_override(cursor_theme);
            let _ = run(
                "gsettings",
                &[
                    "set",
                    "org.gnome.desktop.interface",
                    "cursor-theme",
                    &resolved_cursor,
                ],
            );
            let _ = run("hyprctl", &["setcursor", &resolved_cursor, "24"]);
            ok_scheme
        }
        "quickshell" | "gpui" | "starship" => true, // File-watcher / next-prompt reactive targets
        _ => false,
    }
}

#[cfg(target_os = "linux")]
fn resolve_user_cursor_override(default_theme: &str) -> String {
    let cfg = nuka_core::NukaPaths::standard()
        .user_config_dir
        .join("cursor.json");
    if let Ok(raw) = fs::read_to_string(cfg)
        && let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw)
        && val.get("mode").and_then(serde_json::Value::as_str) != Some("auto")
        && let Some(theme) = val.get("theme").and_then(serde_json::Value::as_str)
        && !theme.is_empty()
    {
        return theme.to_owned();
    }
    default_theme.to_owned()
}

#[cfg(target_os = "linux")]
fn trigger_post_apply_hooks(mode: ThemeMode, staged_system_dir: &Path, wallpaper_synced: bool) {
    use std::ffi::OsStr;
    use std::process::{Command, Stdio};

    let run_bounded = |secs: &str, prog: &OsStr, args: &[&OsStr]| {
        let mut cmd = Command::new("timeout");
        cmd.arg(secs)
            .arg(prog)
            .args(args)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        if cmd.status().is_err() {
            let _ = Command::new(prog)
                .args(args)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
    };

    // Synchronize desktop wallpaper if `theme-state` hash was unchanged and did not already trigger it.
    if !wallpaper_synced {
        run_bounded(
            "3",
            OsStr::new("nuka-wallpaper-sync"),
            &[OsStr::new("--mode"), OsStr::new(mode.as_str())],
        );
    }

    // Sync validated SDDM theme.conf.user so login screen polarity matches desktop on reboot
    if staged_system_dir.join("sddm-theme.conf.user").is_file() {
        let helper = Path::new("/usr/lib/nuka/nuka-sync-sddm-theme");
        if helper.is_file() {
            run_bounded(
                "5",
                OsStr::new("pkexec"),
                &[
                    OsStr::new("--disable-internal-agent"),
                    helper.as_os_str(),
                    staged_system_dir.as_os_str(),
                ],
            );
        }
    }
}

#[cfg(not(target_os = "linux"))]
fn trigger_post_apply_hooks(_mode: ThemeMode, _staged_system_dir: &Path, _wallpaper_synced: bool) {}

#[cfg(not(target_os = "linux"))]
fn trigger_reload(_target_id: &str, _mode: ThemeMode) -> bool {
    false
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn compiles_all_targets_and_skips_unchanged_on_second_run() {
        let repo_root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..").join("..");
        let tokens = ThemeTokens::load_with_overrides(repo_root.join("theme/tokens.toml"), None)
            .expect("load tokens");
        let compiler = ThemeCompiler::new(repo_root.join("theme/templates"));
        let out_dir = tempdir().expect("tempdir");

        let opts = ApplyOptions {
            output_root: out_dir.path().to_path_buf(),
            mode_override: None,
            strict_wcag: true,
            dry_run: false,
            reload: false,
        };

        let first = compiler.apply(&tokens, &opts).expect("first apply");
        assert_eq!(first.outcomes.len(), TARGET_SPECS.len());
        assert!(
            first
                .outcomes
                .iter()
                .all(|o| o.action == WriteAction::Written && o.output_path.exists())
        );

        // Verify generated GPUI JSON parses cleanly
        let gpui_raw = fs::read_to_string(out_dir.path().join(".config/nuka/gpui-theme.json"))
            .expect("read gpui json");
        let gpui_val: serde_json::Value = serde_json::from_str(&gpui_raw).expect("valid json");
        assert_eq!(gpui_val["mode"], "dark");
        assert_eq!(gpui_val["colors"]["gold_primary"], "#D4AF37");

        // Second run must hash-skip every single target
        let second = compiler.apply(&tokens, &opts).expect("second apply");
        assert!(
            second
                .outcomes
                .iter()
                .all(|o| o.action == WriteAction::UnchangedSkipped)
        );

        // Switching to Light mode must rewrite every target
        let light_opts = ApplyOptions {
            mode_override: Some(ThemeMode::Light),
            ..opts
        };
        let third = compiler.apply(&tokens, &light_opts).expect("light apply");
        assert!(
            third
                .outcomes
                .iter()
                .all(|o| o.action == WriteAction::Written)
        );
    }

    #[test]
    fn compiles_accessibility_overrides_into_all_targets() {
        let repo_root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..").join("..");
        let tokens = ThemeTokens::load_with_overrides(repo_root.join("theme/tokens.toml"), None)
            .expect("load tokens");
        let compiler = ThemeCompiler::new(repo_root.join("theme/templates"));
        let out_dir = tempdir().expect("tempdir");

        let a11y_path = out_dir.path().join(".config/nuka/accessibility.toml");
        fs::create_dir_all(a11y_path.parent().expect("parent")).expect("mkdir");
        fs::write(
            &a11y_path,
            "high_contrast = true\nreduce_motion = true\nfont_scale = 1.25\nscreen_reader = true\nmagnifier_zoom = 1.5\n",
        )
        .expect("write accessibility.toml");

        let opts = ApplyOptions {
            output_root: out_dir.path().to_path_buf(),
            mode_override: Some(ThemeMode::Dark),
            strict_wcag: true,
            dry_run: false,
            reload: false,
        };
        compiler.apply(&tokens, &opts).expect("apply with a11y");

        let hypr_lua = fs::read_to_string(out_dir.path().join(".config/hypr/generated/colors.lua"))
            .expect("read hypr colors.lua");
        assert!(hypr_lua.contains("enabled = false"));

        let qs_palette = fs::read_to_string(
            out_dir
                .path()
                .join(".config/quickshell/nuka/theme/Palette.qml"),
        )
        .expect("read Palette.qml");
        assert!(qs_palette.contains("readonly property bool reduceMotion: true"));
        assert!(qs_palette.contains("readonly property bool highContrast: true"));
        assert!(qs_palette.contains("readonly property real fontScale: 1.25"));

        let gtk3 = fs::read_to_string(out_dir.path().join(".config/gtk-3.0/settings.ini"))
            .expect("read gtk3 settings.ini");
        assert!(gtk3.contains("gtk-enable-animations=0"));
        assert!(gtk3.contains("13.1"));

        let gpui_raw = fs::read_to_string(out_dir.path().join(".config/nuka/gpui-theme.json"))
            .expect("read gpui json");
        let gpui_val: serde_json::Value = serde_json::from_str(&gpui_raw).expect("valid json");
        assert_eq!(gpui_val["accessibility"]["high_contrast"], true);
        assert_eq!(gpui_val["accessibility"]["reduce_motion"], true);
        assert_eq!(gpui_val["accessibility"]["font_scale"], 1.25);
        assert_eq!(gpui_val["colors"]["bg_start"], "#000000");
        assert_eq!(gpui_val["colors"]["text_primary"], "#FFFFFF");
    }
}
