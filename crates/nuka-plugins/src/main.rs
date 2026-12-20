use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::export_json_schema;
use nuka_plugins::{PluginManifest, PluginRegistry, ScaffoldTemplate, scaffold_plugin};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-plugin",
    version,
    about = "NukaOS v3.0 system plugin manager, validator, compiler, and scaffolder"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List all discovered system & user plugins.
    List {
        #[arg(long)]
        json: bool,
    },
    /// Inspect a single plugin manifest & runtime metadata.
    Inspect {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Validate a specific plugin directory or all discovered plugins.
    Validate {
        path: Option<PathBuf>,
        #[arg(long)]
        json: bool,
    },
    /// Enable a plugin and recompile live shell/Hyprland registries.
    Enable {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Disable a plugin and recompile live shell/Hyprland registries.
    Disable {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Install a validated plugin directory into `~/.local/share/nuka/plugins/`.
    Install {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Remove a user-installed plugin.
    Uninstall {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Compile enabled plugins into Quickshell registry, Hyprland keybinds, and MCP tools.
    Compile {
        #[arg(long)]
        json: bool,
    },
    /// Generate a ready-to-run plugin template directory.
    Scaffold {
        id: String,
        #[arg(long)]
        name: Option<String>,
        #[arg(long, value_enum, default_value_t = ScaffoldTemplate::BarPanel)]
        template: ScaffoldTemplate,
        #[arg(long)]
        dir: Option<PathBuf>,
    },
    /// Emit JSON Schema for `plugin.toml` (for IDE & AI authoring).
    Schema,
}

#[allow(clippy::too_many_lines)]
fn main() -> ExitCode {
    let cli = Cli::parse();
    let reg = PluginRegistry::discover_default();

    let res: Result<(), String> = match cli.command {
        Command::List { json } => reg.list().map_err(|e| e.to_string()).and_then(|plugins| {
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&plugins).map_err(|e| e.to_string())?
                );
            } else {
                for p in plugins {
                    let status = if p.enabled { "enabled " } else { "disabled" };
                    let slots: Vec<&str> =
                        p.manifest.mounts.iter().map(|m| m.slot.as_str()).collect();
                    println!(
                        "{:<22} {:<8} v{:<7} [{}] {}",
                        p.id,
                        status,
                        p.manifest.plugin.version,
                        slots.join(","),
                        p.manifest.plugin.name
                    );
                }
            }
            Ok(())
        }),
        Command::Inspect { id, json } => {
            reg.list().map_err(|e| e.to_string()).and_then(|plugins| {
                let found = plugins
                    .into_iter()
                    .find(|p| p.id == id)
                    .ok_or_else(|| format!("plugin '{id}' not found"))?;
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&found).map_err(|e| e.to_string())?
                    );
                } else {
                    println!(
                        "{} v{} ({:?}) enabled={} risk_tier={}",
                        found.manifest.plugin.name,
                        found.manifest.plugin.version,
                        found.origin,
                        found.enabled,
                        found.risk_tier
                    );
                    println!("root: {}", found.root_dir.display());
                }
                Ok(())
            })
        }
        Command::Validate { path, json } => {
            if let Some(dir) = path {
                PluginManifest::load_from_dir(&dir)
                    .map_err(|e| e.to_string())
                    .and_then(|m| {
                        if json {
                            println!(
                                "{}",
                                serde_json::to_string_pretty(&m).map_err(|e| e.to_string())?
                            );
                        } else {
                            println!("[OK] {} v{}", m.plugin.id, m.plugin.version);
                        }
                        Ok(())
                    })
            } else {
                reg.list().map_err(|e| e.to_string()).map(|list| {
                    if json {
                        println!(
                            "{}",
                            serde_json::json!({ "ok": true, "validated": list.len() })
                        );
                    } else {
                        println!("[OK] Validated {} plugin manifests.", list.len());
                    }
                })
            }
        }
        Command::Enable { id, json } => reg
            .set_enabled(&id, true)
            .map_err(|e| e.to_string())
            .and_then(|rep| print_compile(&rep, json)),
        Command::Disable { id, json } => reg
            .set_enabled(&id, false)
            .map_err(|e| e.to_string())
            .and_then(|rep| print_compile(&rep, json)),
        Command::Install { path, json } => reg
            .install_from_dir(&path)
            .map_err(|e| e.to_string())
            .and_then(|p| {
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&p).map_err(|e| e.to_string())?
                    );
                } else {
                    println!("[OK] Installed '{}' -> {}", p.id, p.root_dir.display());
                }
                Ok(())
            }),
        Command::Uninstall { id, json } => reg
            .uninstall_user_plugin(&id)
            .map_err(|e| e.to_string())
            .and_then(|rep| print_compile(&rep, json)),
        Command::Compile { json } => reg
            .compile()
            .map_err(|e| e.to_string())
            .and_then(|rep| print_compile(&rep, json)),
        Command::Scaffold {
            id,
            name,
            template,
            dir,
        } => {
            let parent = dir.unwrap_or_else(|| reg.user_dir.clone());
            let title = name.unwrap_or_else(|| id.clone());
            scaffold_plugin(&parent, &id, &title, template)
                .map_err(|e| e.to_string())
                .map(|created| {
                    println!("[OK] Scaffolded plugin at {}", created.display());
                })
        }
        Command::Schema => export_json_schema::<PluginManifest>()
            .map_err(|e| e.to_string())
            .map(|s| println!("{s}")),
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => {
            eprintln!("nuka-plugin: {msg}");
            ExitCode::FAILURE
        }
    }
}

fn print_compile(rep: &nuka_plugins::CompileReport, json: bool) -> Result<(), String> {
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(rep).map_err(|e| e.to_string())?
        );
    } else {
        println!(
            "[OK] Compiled {}/{} plugins ({} mounts, {} keybinds, {} mcp tools) -> {}",
            rep.enabled_plugins,
            rep.total_plugins,
            rep.compiled_mounts,
            rep.compiled_keybinds,
            rep.compiled_mcp_tools,
            rep.registry_path.display()
        );
    }
    Ok(())
}
