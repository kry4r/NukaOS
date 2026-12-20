use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_wallpaper::{FitMode, TransitionKind, WallpaperManager, WallpaperPolarity};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-wallpaper",
    version,
    about = "Unified NukaOS desktop wallpaper studio, polarity pairing & switcher"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List all managed wallpapers with resolution & bindings.
    List {
        #[arg(long)]
        json: bool,
    },
    /// Import an image file into `~/Pictures/Wallpapers`.
    Import {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Add a watched wallpaper folder.
    AddFolder { path: PathBuf },
    /// Bind & apply a wallpaper for Dark, Light, or Both polarities (or specific monitor).
    Apply {
        path: PathBuf,
        #[arg(long, value_enum, default_value_t = WallpaperPolarity::Both)]
        mode: WallpaperPolarity,
        #[arg(long)]
        monitor: Option<String>,
        #[arg(long)]
        no_live: bool,
        #[arg(long)]
        json: bool,
    },
    /// Update fit mode, transition animation, or lockscreen sync preference.
    Prefs {
        #[arg(long, value_enum)]
        fit: Option<FitMode>,
        #[arg(long, value_enum)]
        transition: Option<TransitionKind>,
        #[arg(long)]
        sync_lockscreen: Option<bool>,
    },
    /// Toggle favorite status on a wallpaper.
    Favorite {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Switch to the next (or random) wallpaper in the collection.
    Next {
        #[arg(long, value_enum, default_value_t = WallpaperPolarity::Dark)]
        mode: WallpaperPolarity,
        #[arg(long)]
        random: bool,
        #[arg(long)]
        no_live: bool,
    },
    /// Configure slideshow interval (`0` disables slideshow).
    Slideshow {
        #[arg(long)]
        enable: Option<bool>,
        #[arg(long)]
        interval_mins: Option<u32>,
        #[arg(long)]
        shuffle: Option<bool>,
        #[arg(long)]
        json: bool,
    },
}

#[allow(clippy::too_many_lines)]
fn main() -> ExitCode {
    let cli = Cli::parse();
    let mgr = WallpaperManager::standard();

    let res: Result<(), String> = match cli.command {
        Command::List { json } => mgr.catalog().map_err(|e| e.to_string()).and_then(|snap| {
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&snap).map_err(|e| e.to_string())?
                );
            } else {
                for e in &snap.entries {
                    let fav = if e.favorite { "*" } else { " " };
                    println!(
                        "{fav} [{:<8}/{:<5}] {}x{:<4} {} ({})",
                        e.collection,
                        e.tone,
                        e.width,
                        e.height,
                        e.name,
                        e.path.display()
                    );
                }
            }
            Ok(())
        }),
        Command::Import { path, json } => {
            mgr.import_image(&path)
                .map_err(|e| e.to_string())
                .map(|dest| {
                    if json {
                        println!("{}", serde_json::json!({ "imported": dest }));
                    } else {
                        println!("[OK] Imported -> {}", dest.display());
                    }
                })
        }
        Command::AddFolder { path } => mgr
            .add_directory(&path)
            .map_err(|e| e.to_string())
            .map(|_| println!("[OK] Added folder {}", path.display())),
        Command::Apply {
            path,
            mode,
            monitor,
            no_live,
            json,
        } => mgr
            .apply(&path, mode, monitor.as_deref(), !no_live)
            .map_err(|e| e.to_string())
            .and_then(|cfg| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&cfg).map_err(|e| e.to_string())?
                    );
                } else {
                    println!("[OK] Applied {} ({mode:?})", path.display());
                }
                Ok(())
            }),
        Command::Prefs {
            fit,
            transition,
            sync_lockscreen,
        } => mgr
            .update_preferences(fit, transition, sync_lockscreen)
            .map_err(|e| e.to_string())
            .map(|_| println!("[OK] Updated wallpaper preferences")),
        Command::Favorite { path, json } => mgr
            .toggle_favorite(&path)
            .map_err(|e| e.to_string())
            .map(|fav| {
                if json {
                    println!("{}", serde_json::json!({ "favorite": fav }));
                } else {
                    println!("[OK] favorite={fav}");
                }
            }),
        Command::Next {
            mode,
            random,
            no_live,
        } => mgr
            .cycle_next(mode, random, !no_live)
            .map_err(|e| e.to_string())
            .map(|p| println!("[OK] Next wallpaper -> {}", p.display())),
        Command::Slideshow {
            enable,
            interval_mins,
            shuffle,
            json,
        } => mgr
            .load_config()
            .map_err(|e| e.to_string())
            .and_then(|mut cfg| {
                if let Some(en) = enable {
                    cfg.slideshow.enabled = en;
                }
                if let Some(mins) = interval_mins {
                    cfg.slideshow.interval_mins = mins.max(1);
                    cfg.slideshow.enabled = mins > 0;
                }
                if let Some(sh) = shuffle {
                    cfg.slideshow.shuffle = sh;
                }
                mgr.save_config(&cfg).map_err(|e| e.to_string())?;
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&cfg.slideshow).map_err(|e| e.to_string())?
                    );
                } else {
                    println!(
                        "[OK] Slideshow enabled={} interval={}m shuffle={}",
                        cfg.slideshow.enabled, cfg.slideshow.interval_mins, cfg.slideshow.shuffle
                    );
                }
                Ok(())
            }),
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => {
            eprintln!("nuka-wallpaper: {msg}");
            ExitCode::FAILURE
        }
    }
}
