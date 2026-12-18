use std::io::{self, Read};
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_vault::{
    VaultClient, default_ssh_dir, generate_ed25519_key, list_gpg_secret_keys, scan_ssh_dir,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-vault",
    version,
    about = "NukaOS unified Secret Service & SSH/GPG keyring CLI"
)]
struct Cli {
    /// Force local 0600 fallback vault store path (ideal for headless/testing)
    #[arg(long, global = true)]
    store_path: Option<PathBuf>,

    /// Override ~/.ssh directory for SSH commands
    #[arg(long, global = true)]
    ssh_dir: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List stored secret metadata (never prints secret values)
    List {
        #[arg(long)]
        namespace: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Store or update a secret (reads value from --value or stdin)
    Set {
        #[arg(long)]
        namespace: String,
        #[arg(long)]
        key: String,
        #[arg(long)]
        label: String,
        #[arg(long)]
        value: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Retrieve a secret value by namespace and key
    Get {
        #[arg(long)]
        namespace: String,
        #[arg(long)]
        key: String,
        #[arg(long)]
        json: bool,
    },
    /// Delete a secret by namespace and key
    Delete {
        #[arg(long)]
        namespace: String,
        #[arg(long)]
        key: String,
        #[arg(long)]
        json: bool,
    },
    /// List SSH public keys and fingerprints in ~/.ssh
    SshList {
        #[arg(long)]
        json: bool,
    },
    /// List GPG secret keys (best-effort)
    GpgList {
        #[arg(long)]
        json: bool,
    },
    /// Generate a new Ed25519 SSH key pair via ssh-keygen
    SshGenerate {
        #[arg(long)]
        name: String,
        #[arg(long)]
        comment: String,
        #[arg(long)]
        json: bool,
    },
}

fn build_client(cli: &Cli) -> VaultClient {
    cli.store_path
        .as_ref()
        .map_or_else(VaultClient::discover, |p| VaultClient::local(p.clone()))
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let ssh_dir = cli.ssh_dir.clone().unwrap_or_else(default_ssh_dir);

    match &cli.command {
        Command::List { namespace, json } => {
            let client = build_client(&cli);
            let items = client.list(namespace.as_deref())?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&items)?);
            } else if items.is_empty() {
                println!("No secrets stored (backend: {}).", client.backend_name());
            } else {
                for item in items {
                    println!(
                        "{}/{} — {} [{}]",
                        item.namespace, item.key, item.label, item.backend
                    );
                }
            }
        }
        Command::Set {
            namespace,
            key,
            label,
            value,
            json,
        } => cmd_set(
            &build_client(&cli),
            namespace,
            key,
            label,
            value.as_deref(),
            *json,
        )?,
        Command::Get {
            namespace,
            key,
            json,
        } => {
            let secret = build_client(&cli).get(namespace, key)?;
            if *json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "namespace": namespace,
                        "key": key,
                        "value": secret,
                    }))?
                );
            } else {
                println!("{secret}");
            }
        }
        Command::Delete {
            namespace,
            key,
            json,
        } => {
            let deleted = build_client(&cli).delete(namespace, key)?;
            if *json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "namespace": namespace,
                        "key": key,
                        "deleted": deleted,
                    }))?
                );
            } else {
                println!("deleted={deleted}");
            }
        }
        Command::SshList { json } => cmd_ssh_list(&ssh_dir, *json)?,
        Command::GpgList { json } => cmd_gpg_list(*json)?,
        Command::SshGenerate {
            name,
            comment,
            json,
        } => {
            let info = generate_ed25519_key(&ssh_dir, name, comment)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&info)?);
            } else {
                println!(
                    "Generated {} ({}) at {}",
                    info.name,
                    info.fingerprint,
                    info.public_key_path.display()
                );
            }
        }
    }

    Ok(())
}

fn cmd_set(
    client: &VaultClient,
    namespace: &str,
    key: &str,
    label: &str,
    value: Option<&str>,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let secret = if let Some(v) = value {
        v.to_owned()
    } else {
        let mut buf = String::new();
        io::stdin().read_to_string(&mut buf)?;
        buf.trim_end_matches(['\r', '\n']).to_owned()
    };
    let meta = client.set(namespace, key, label, &secret)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&meta)?);
    } else {
        println!(
            "Stored {}/{} ({}) via {}",
            meta.namespace, meta.key, meta.label, meta.backend
        );
    }
    Ok(())
}

fn cmd_ssh_list(ssh_dir: &std::path::Path, json: bool) -> Result<(), Box<dyn std::error::Error>> {
    let keys = scan_ssh_dir(ssh_dir)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&keys)?);
    } else if keys.is_empty() {
        println!("No SSH public keys found in {}.", ssh_dir.display());
    } else {
        for k in keys {
            println!(
                "{} ({}) {} {}",
                k.name, k.key_type, k.fingerprint, k.comment
            );
        }
    }
    Ok(())
}

fn cmd_gpg_list(json: bool) -> Result<(), Box<dyn std::error::Error>> {
    let keys = list_gpg_secret_keys();
    if json {
        println!("{}", serde_json::to_string_pretty(&keys)?);
    } else if keys.is_empty() {
        println!("No GPG secret keys found.");
    } else {
        for k in keys {
            println!("{} ({}) {}", k.key_id, k.algorithm, k.uids.join(", "));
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
            eprintln!("nuka-vault error: {err}");
            ExitCode::FAILURE
        }
    }
}
