use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_mail::{
    DraftMessage, MailFolder, MailStore, all_presets, check_privacy_guard, infer_provider_for_email,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-mail",
    version,
    about = "NukaOS local-first unified mail engine (18+ providers, CAS store, DMARC, PrivacyGuard)"
)]
struct Cli {
    #[arg(long, global = true)]
    store_dir: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List all 18+ built-in email provider presets
    Providers {
        #[arg(long)]
        json: bool,
    },
    /// Infer IMAP/SMTP preset from an email address
    Infer { email: String },
    /// Add an email account to the local store
    AddAccount {
        email: String,
        #[arg(long, default_value = "")]
        name: String,
    },
    /// Ingest a local .eml file into CAS storage
    Ingest {
        account_id: String,
        eml_path: PathBuf,
    },
    /// Search local mail index (zero network)
    Search {
        query: String,
        #[arg(long, default_value_t = 30)]
        limit: usize,
        #[arg(long)]
        json: bool,
    },
    /// Run 5-step `PrivacyGuard` check against a subject/body sample
    PrivacyCheck {
        #[arg(long)]
        subject: String,
        #[arg(long)]
        body: String,
    },
    /// Save a draft (never auto-sends)
    CreateDraft {
        #[arg(long)]
        account_id: String,
        #[arg(long)]
        to: String,
        #[arg(long)]
        subject: String,
        #[arg(long)]
        body: String,
    },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let store_dir = cli
        .store_dir
        .unwrap_or_else(|| NukaPaths::home_dir().join(".local/share/nuka/mail"));
    let store = MailStore::open(&store_dir)?;

    match cli.command {
        Command::Providers { json } => {
            let list = all_presets();
            if json {
                println!("{}", serde_json::to_string_pretty(list)?);
            } else {
                for p in list {
                    println!(
                        "{:<18} {:<11} {:<26} rfc2971={}",
                        p.id, p.category, p.imap_host, p.requires_rfc2971_id
                    );
                }
            }
        }
        Command::Infer { email } => {
            let p = infer_provider_for_email(&email);
            println!("{}", serde_json::to_string_pretty(p)?);
        }
        Command::AddAccount { email, name } => {
            let label = if name.is_empty() { &email } else { &name };
            let acct = store.add_account(&email, label)?;
            println!("{}", serde_json::to_string_pretty(&acct)?);
        }
        Command::Ingest {
            account_id,
            eml_path,
        } => {
            let raw = std::fs::read(&eml_path)?;
            let msg = store.ingest_raw_eml(&account_id, MailFolder::Inbox, &raw)?;
            println!("{}", serde_json::to_string_pretty(&msg)?);
        }
        Command::Search { query, limit, json } => {
            let hits = store.search(&query, limit)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&hits)?);
            } else {
                for m in hits {
                    println!("[{}] {} — {}", m.id, m.from, m.subject);
                }
            }
        }
        Command::PrivacyCheck { subject, body } => {
            let decision = check_privacy_guard(&subject, &body, true, true);
            println!("{}", serde_json::to_string_pretty(&decision)?);
        }
        Command::CreateDraft {
            account_id,
            to,
            subject,
            body,
        } => {
            let draft = store.create_draft(DraftMessage {
                id: format!("draft-{}", subject.len()),
                account_id,
                to: vec![to],
                subject,
                body_plain: body,
                in_reply_to: None,
            })?;
            println!("{}", serde_json::to_string_pretty(&draft)?);
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-mail error: {err}");
            ExitCode::FAILURE
        }
    }
}
