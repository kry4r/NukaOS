use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand, ValueEnum};
use nuka_core::{NukaPaths, export_json_schema};
use nuka_theme::{ApplyOptions, ThemeCompiler, ThemeMode, ThemeTokens, validate_tokens_contrast};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-theme",
    version,
    about = "NukaOS single-source Obsidian-Alabaster-Gold theme compiler & hot reloader"
)]
struct Cli {
    /// Path to base tokens.toml (defaults to `NukaPaths` layered resolution)
    #[arg(long, global = true)]
    tokens: Option<PathBuf>,

    /// Path to user override TOML (defaults to ~/.config/nuka/theme-overrides.toml)
    #[arg(long, global = true)]
    overrides: Option<PathBuf>,

    /// Directory containing .j2 target templates
    #[arg(long, global = true)]
    templates: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Clone, Copy, ValueEnum)]
enum CliMode {
    Dark,
    Light,
}

impl From<CliMode> for ThemeMode {
    fn from(value: CliMode) -> Self {
        match value {
            CliMode::Dark => Self::Dark,
            CliMode::Light => Self::Light,
        }
    }
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Validate tokens.toml syntax, color formats, and WCAG 2.1 AA contrast ratios
    Validate {
        #[arg(long)]
        json: bool,
    },
    /// Compile all theme targets atomically and optionally trigger live reloads
    Apply {
        #[arg(long)]
        mode: Option<CliMode>,
        /// Toggle between dark and light polarity based on ~/.config/nuka/theme-state.toml
        #[arg(long)]
        toggle: bool,
        #[arg(long)]
        output_root: Option<PathBuf>,
        #[arg(long)]
        dry_run: bool,
        #[arg(long)]
        no_reload: bool,
        #[arg(long)]
        allow_low_contrast: bool,
        #[arg(long)]
        json: bool,
    },
    /// Show which target files would change compared to disk
    Diff {
        #[arg(long)]
        mode: Option<CliMode>,
        #[arg(long)]
        output_root: Option<PathBuf>,
    },
    /// Export JSON Schema for theme/tokens.toml
    Schema,
}

fn resolve_inputs(cli: &Cli) -> (PathBuf, Option<PathBuf>, PathBuf) {
    let paths = NukaPaths::standard();
    let tokens = cli.tokens.clone().unwrap_or_else(|| {
        let local = PathBuf::from("theme/tokens.toml");
        if local.exists() {
            local
        } else {
            paths.resolve_config("tokens.toml")
        }
    });
    let overrides = cli
        .overrides
        .clone()
        .or_else(|| Some(paths.theme_overrides_toml()));
    let templates = cli.templates.clone().unwrap_or_else(|| {
        let local = PathBuf::from("theme/templates");
        if local.exists() {
            local
        } else {
            paths.defaults_dir.join("theme/templates")
        }
    });
    (tokens, overrides, templates)
}

fn default_home_root() -> PathBuf {
    NukaPaths::home_dir()
}

fn read_mode_from_toml(path: &std::path::Path) -> Option<ThemeMode> {
    let raw = std::fs::read_to_string(path).ok()?;
    let val: toml::Value = toml::from_str(&raw).ok()?;
    let mode_str = val
        .get("active_mode")
        .or_else(|| val.get("mode"))
        .and_then(toml::Value::as_str)?;
    if mode_str.eq_ignore_ascii_case("light") {
        Some(ThemeMode::Light)
    } else if mode_str.eq_ignore_ascii_case("dark") {
        Some(ThemeMode::Dark)
    } else {
        None
    }
}

fn resolve_apply_mode(
    mode: Option<CliMode>,
    toggle: bool,
    out_root: &std::path::Path,
    overrides_path: Option<&std::path::Path>,
    default_mode: ThemeMode,
) -> Option<ThemeMode> {
    if let Some(explicit) = mode {
        return Some(explicit.into());
    }
    let state_file = out_root.join(".config/nuka/theme-state.toml");
    let state_mode = read_mode_from_toml(&state_file);
    if toggle {
        let currently_light = state_mode.unwrap_or(default_mode) == ThemeMode::Light;
        return Some(if currently_light {
            ThemeMode::Dark
        } else {
            ThemeMode::Light
        });
    }
    // Honor an explicit `active_mode` inside `~/.config/nuka/theme-overrides.toml` over cached state.
    if let Some(ov_mode) = overrides_path.and_then(read_mode_from_toml) {
        return Some(ov_mode);
    }
    state_mode
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let (tokens_path, overrides_path, templates_dir) = resolve_inputs(&cli);

    match cli.command {
        Command::Schema => {
            println!("{}", export_json_schema::<ThemeTokens>()?);
        }
        Command::Validate { json } => {
            let tokens = ThemeTokens::load_with_overrides(&tokens_path, overrides_path.as_deref())?;
            let report = validate_tokens_contrast(&tokens)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&report)?);
            } else {
                for c in &report.checks {
                    let badge = if c.passed { "PASS" } else { "FAIL" };
                    println!(
                        "[{badge}] {:<5} {:<30} {:>5.2}:1 (min {:.1}:1)",
                        c.mode.as_str(),
                        c.label,
                        c.ratio,
                        c.minimum
                    );
                }
            }
            if !report.all_passed() {
                return Err("WCAG AA contrast validation failed".into());
            }
        }
        Command::Apply {
            mode,
            toggle,
            output_root,
            dry_run,
            no_reload,
            allow_low_contrast,
            json,
        } => {
            let tokens = ThemeTokens::load_with_overrides(&tokens_path, overrides_path.as_deref())?;
            let out_root = output_root.unwrap_or_else(default_home_root);
            let mode_override = resolve_apply_mode(
                mode,
                toggle,
                &out_root,
                overrides_path.as_deref(),
                tokens.active_mode,
            );
            let compiler = ThemeCompiler::new(templates_dir);
            let opts = ApplyOptions {
                output_root: out_root,
                mode_override,
                strict_wcag: !allow_low_contrast,
                dry_run,
                reload: !no_reload,
            };
            let report = compiler.apply(&tokens, &opts)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&report)?);
            } else {
                println!("Applied NukaOS theme (mode={}):", report.mode.as_str());
                for o in &report.outcomes {
                    println!(
                        "  - {:<14} {:?} -> {} (reloaded={})",
                        o.target_id,
                        o.action,
                        o.output_path.display(),
                        o.reloaded
                    );
                }
            }
        }
        Command::Diff { mode, output_root } => {
            let tokens = ThemeTokens::load_with_overrides(&tokens_path, overrides_path.as_deref())?;
            let out_root = output_root.unwrap_or_else(default_home_root);
            let mode_override = resolve_apply_mode(
                mode,
                false,
                &out_root,
                overrides_path.as_deref(),
                tokens.active_mode,
            );
            let compiler = ThemeCompiler::new(templates_dir);
            let opts = ApplyOptions {
                output_root: out_root,
                mode_override,
                strict_wcag: false,
                dry_run: true,
                reload: false,
            };
            let report = compiler.apply(&tokens, &opts)?;
            for o in &report.outcomes {
                println!(
                    "{:<14} {:?}  {}",
                    o.target_id,
                    o.action,
                    o.output_path.display()
                );
            }
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_writer(std::io::stderr)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn")),
        )
        .init();

    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-theme error: {err}");
            ExitCode::FAILURE
        }
    }
}
