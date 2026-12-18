mod app;
mod ui;

use std::io;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Duration;

use clap::Parser;
use crossterm::event::{self, Event};
use crossterm::execute;
use crossterm::terminal::{
    EnterAlternateScreen, LeaveAlternateScreen, disable_raw_mode, enable_raw_mode,
};
use nuka_core::QuirksRegistry;
use nuka_install_core::execute_plan;
use ratatui::Terminal;
use ratatui::backend::CrosstermBackend;

use crate::app::InstallerApp;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-installer",
    version,
    about = "NukaOS Obsidian-Alabaster-Gold keyboard installation wizard"
)]
struct Cli {
    /// Simulate all 10 stages without touching disks (always safe on Windows/dev hosts)
    #[arg(long)]
    dry_run: bool,

    /// Non-interactive dry-run validation mode for CI smoke checks
    #[arg(long)]
    headless_dry_run: bool,

    /// Optional path to hardware/quirks.toml
    #[arg(long)]
    quirks: Option<PathBuf>,

    /// Optional file path to dump the generated `InstallPlan` JSON
    #[arg(long)]
    plan_out: Option<PathBuf>,
}

fn load_quirks(custom: Option<&PathBuf>) -> QuirksRegistry {
    if let Some(p) = custom {
        return QuirksRegistry::load_from_file(p).unwrap_or_else(|_| QuirksRegistry::empty());
    }
    for candidate in [
        PathBuf::from("/usr/share/nuka/hardware/quirks.toml"),
        PathBuf::from("hardware/quirks.toml"),
    ] {
        if candidate.exists()
            && let Ok(reg) = QuirksRegistry::load_from_file(&candidate)
        {
            return reg;
        }
    }
    QuirksRegistry::empty()
}

fn run_tui(app: &mut InstallerApp) -> io::Result<()> {
    enable_raw_mode()?;
    let mut stdout = io::stdout();
    execute!(stdout, EnterAlternateScreen)?;
    let backend = CrosstermBackend::new(stdout);
    let mut terminal = Terminal::new(backend)?;

    let res = (|| -> io::Result<()> {
        while !app.should_quit {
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
    let effective_dry_run = cli.dry_run || cli.headless_dry_run || !cfg!(target_os = "linux");
    let quirks = load_quirks(cli.quirks.as_ref());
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
