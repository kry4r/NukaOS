use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_mail::{
    DraftMessage, MailFolder, MailStore, all_presets, check_privacy_guard,
    infer_provider_for_email, parse_autoconfig_xml,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-mail",
    version,
    about = "NukaOS local-first unified mail Rust engine (ISPDB, CAS store, DMARC, PrivacyGuard, drafts)"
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
    /// Parse a Thunderbird ISPDB / RFC Autoconfig XML file
    ParseAutoconfig { domain: String, xml_path: PathBuf },
    /// List configured accounts
    Accounts,
    /// Add an email account to the local store
    AddAccount {
        email: String,
        #[arg(long, default_value = "")]
        name: String,
    },
    /// Remove an email account and its cached index entries
    RemoveAccount { account_id: String },
    /// Ingest a local .eml file into CAS storage
    Ingest {
        account_id: String,
        eml_path: PathBuf,
    },
    /// List messages in a folder (inbox|starred|sent|drafts|archive|trash)
    List {
        #[arg(default_value = "inbox")]
        folder: String,
    },
    /// Move a message to another folder (inbox|archive|trash)
    Move { message_id: String, folder: String },
    /// Star or unstar a message
    Star {
        message_id: String,
        #[arg(long)]
        off: bool,
    },
    /// Mark a message read or unread
    Read {
        message_id: String,
        #[arg(long)]
        unread: bool,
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
    /// List saved drafts
    Drafts,
}

fn parse_folder(name: &str) -> Result<MailFolder, String> {
    match name.trim().to_ascii_lowercase().as_str() {
        "inbox" => Ok(MailFolder::Inbox),
        "starred" => Ok(MailFolder::Starred),
        "sent" => Ok(MailFolder::Sent),
        "drafts" => Ok(MailFolder::Drafts),
        "archive" => Ok(MailFolder::Archive),
        "trash" => Ok(MailFolder::Trash),
        other => Err(format!(
            "unknown mail folder '{other}' (expected inbox, starred, sent, drafts, archive, or trash)"
        )),
    }
}

#[allow(clippy::too_many_lines)]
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
        Command::ParseAutoconfig { domain, xml_path } => {
            let xml = std::fs::read_to_string(&xml_path)?;
            let parsed = parse_autoconfig_xml(&domain, &xml);
            println!("{}", serde_json::to_string_pretty(&parsed)?);
        }
        Command::Accounts => {
            println!("{}", serde_json::to_string_pretty(&store.list_accounts()?)?);
        }
        Command::AddAccount { email, name } => {
            let label = if name.is_empty() { &email } else { &name };
            let acct = store.add_account(&email, label)?;
            println!("{}", serde_json::to_string_pretty(&acct)?);
        }
        Command::RemoveAccount { account_id } => {
            let removed = store.remove_account(&account_id)?;
            println!("{{\"removed\":{removed}}}");
        }
        Command::Ingest {
            account_id,
            eml_path,
        } => {
            let raw = std::fs::read(&eml_path)?;
            let msg = store.ingest_raw_eml(&account_id, MailFolder::Inbox, &raw)?;
            println!("{}", serde_json::to_string_pretty(&msg)?);
        }
        Command::List { folder } => {
            let list = store.list_folder(parse_folder(&folder)?)?;
            println!("{}", serde_json::to_string_pretty(&list)?);
        }
        Command::Move { message_id, folder } => {
            let moved = store.move_to_folder(&message_id, parse_folder(&folder)?)?;
            println!("{}", serde_json::to_string_pretty(&moved)?);
        }
        Command::Star { message_id, off } => {
            let updated = store.set_starred(&message_id, !off)?;
            println!("{}", serde_json::to_string_pretty(&updated)?);
        }
        Command::Read { message_id, unread } => {
            let updated = store.set_unread(&message_id, unread)?;
            println!("{}", serde_json::to_string_pretty(&updated)?);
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
            let nanos = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |d| d.as_nanos());
            let draft = store.create_draft(DraftMessage {
                id: format!("draft-{:x}", nanos & 0xFFFF_FFFF_FFFF),
                account_id,
                to: vec![to],
                subject,
                body_plain: body,
                in_reply_to: None,
            })?;
            println!("{}", serde_json::to_string_pretty(&draft)?);
        }
        Command::Drafts => {
            println!("{}", serde_json::to_string_pretty(&store.list_drafts()?)?);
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
