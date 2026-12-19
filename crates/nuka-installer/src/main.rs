mod api;
mod app;
mod ui;

use std::io;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Duration;

use clap::{Parser, Subcommand};
use crossterm::event::{self, Event};
use crossterm::execute;
use crossterm::terminal::{
    EnterAlternateScreen, LeaveAlternateScreen, disable_raw_mode, enable_raw_mode,
};
use nuka_core::QuirksRegistry;
use nuka_install_core::execute_plan;
use ratatui::Terminal;
use ratatui::backend::CrosstermBackend;

use crate::api::{ApiCommand, run_api};
use crate::app::InstallerApp;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-installer",
    version,
    about = "NukaOS installation backend API & fallback ratatui TUI wizard"
)]
struct Cli {
    /// Simulate all 10 stages without touching disks (always safe on Windows/dev hosts)
    #[arg(long, global = true)]
    dry_run: bool,

    /// Non-interactive dry-run validation mode for CI smoke checks
    #[arg(long)]
    headless_dry_run: bool,

    /// Optional path to hardware/quirks.toml
    #[arg(long, global = true)]
    quirks: Option<PathBuf>,

    /// Optional file path to dump the generated `InstallPlan` JSON
    #[arg(long)]
    plan_out: Option<PathBuf>,

    #[command(subcommand)]
    command: Option<RootCommand>,
}

#[derive(Debug, Subcommand)]
enum RootCommand {
    /// Structured JSON/NDJSON IPC commands used by `nuka-installer-gui`
    Api {
        #[command(subcommand)]
        sub: ApiCommand,
    },
}

fn load_quirks(custom: Option<&PathBuf>) -> Result<QuirksRegistry, String> {
    if let Some(p) = custom {
        return QuirksRegistry::load_from_file(p)
            .map_err(|err| format!("failed to load quirks file '{}': {err}", p.display()));
    }
    for candidate in [
        PathBuf::from("/usr/share/nuka/hardware/quirks.toml"),
        PathBuf::from("hardware/quirks.toml"),
    ] {
        if candidate.exists()
            && let Ok(reg) = QuirksRegistry::load_from_file(&candidate)
        {
            return Ok(reg);
        }
    }
    Ok(QuirksRegistry::empty())
}

fn run_tui(app: &mut InstallerApp) -> io::Result<()> {
    enable_raw_mode()?;
    let mut stdout = io::stdout();
    if let Err(err) = execute!(stdout, EnterAlternateScreen) {
        let _ = disable_raw_mode();
        return Err(err);
    }
    let backend = CrosstermBackend::new(stdout);
    let mut terminal = match Terminal::new(backend) {
        Ok(term) => term,
        Err(err) => {
            let _ = execute!(io::stdout(), LeaveAlternateScreen);
            let _ = disable_raw_mode();
            return Err(err);
        }
    };

    let res = (|| -> io::Result<()> {
        while !app.should_quit {
            app.poll_execution();
            terminal.draw(|frame| ui::render(frame, app))?;
            if event::poll(Duration::from_millis(120))?
                && let Event::Key(key) = event::read()?
            {
                app.handle_key(key);
            }
        }
        Ok(())
    })();

    let _ = disable_raw_mode();
    let _ = execute!(terminal.backend_mut(), LeaveAlternateScreen);
    let _ = terminal.show_cursor();
    res
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let quirks = match load_quirks(cli.quirks.as_ref()) {
        Ok(reg) => reg,
        Err(err) => {
            eprintln!("nuka-installer error: {err}");
            return ExitCode::FAILURE;
        }
    };

    if let Some(RootCommand::Api { sub }) = cli.command {
        return match run_api(sub, &quirks) {
            Ok(()) => ExitCode::SUCCESS,
            Err(err) => {
                eprintln!("nuka-installer api error: {err}");
                ExitCode::FAILURE
            }
        };
    }

    let effective_dry_run = cli.dry_run || cli.headless_dry_run || !cfg!(target_os = "linux");
    let mut app = InstallerApp::new(effective_dry_run, quirks);

    if cli.headless_dry_run {
        let plan = app.build_plan();
        if let Some(out_path) = &cli.plan_out
            && let Ok(json) = serde_json::to_string_pretty(&plan)
            && let Err(e) = std::fs::write(out_path, json)
        {
            eprintln!("failed to write plan: {e}");
            return ExitCode::FAILURE;
        }
        match execute_plan(&plan, |ev| println!("{}", ev.message)) {
            Ok(report) => {
                println!(
                    "nuka-installer headless dry-run PASS ({} stages)",
                    report.stages_completed
                );
                return ExitCode::SUCCESS;
            }
            Err(e) => {
                eprintln!("nuka-installer headless dry-run FAILED: {e}");
                return ExitCode::FAILURE;
            }
        }
    }

    match run_tui(&mut app) {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-installer TUI error: {err}");
            ExitCode::FAILURE
        }
    }
}
