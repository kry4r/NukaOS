use std::io::{self, Write};
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_mcp::{McpServer, list_tools};
use tracing::info;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-mcp",
    version,
    about = "NukaOS AI-Native Stdio JSON-RPC 2.0 MCP Server"
)]
struct Cli {
    #[command(subcommand)]
    command: Option<Command>,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Run the Stdio JSON-RPC 2.0 MCP server loop (default when no subcommand is provided)
    Serve,
    /// Print all registered MCP tool names and descriptions
    ListTools {
        /// Emit full tool descriptors including JSON Schemas as pretty-printed JSON
        #[arg(long)]
        json: bool,
    },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    match cli.command.unwrap_or(Command::Serve) {
        Command::Serve => {
            let server = McpServer::discover();
            info!("starting nuka-mcp stdio JSON-RPC 2.0 server");
            server.run_stdio()?;
        }
        Command::ListTools { json } => {
            let tools = list_tools();
            let mut stdout = io::stdout().lock();
            if json {
                writeln!(stdout, "{}", serde_json::to_string_pretty(&tools)?)?;
            } else {
                for tool in tools {
                    writeln!(stdout, "{:<30} {}", tool.name, tool.description)?;
                }
            }
            stdout.flush()?;
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_writer(io::stderr)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn")),
        )
        .init();

    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            let _ = writeln!(io::stderr(), "nuka-mcp error: {err}");
            ExitCode::FAILURE
        }
    }
}
