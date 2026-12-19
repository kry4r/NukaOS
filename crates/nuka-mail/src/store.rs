use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use tempfile::NamedTempFile;

use crate::providers::infer_provider_for_email;
use crate::security::{DmarcSummary, parse_dmarc_header};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum MailFolder {
    Inbox,
    Starred,
    Sent,
    Drafts,
    Archive,
    Trash,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MailAccount {
    pub id: String,
    pub email: String,
    pub display_name: String,
    pub provider_id: String,
    pub imap_host: String,
    pub imap_port: u16,
    pub smtp_host: String,
    pub smtp_port: u16,
    pub requires_rfc2971_id: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct MailMessage {
    pub id: String,
    pub thread_id: String,
    pub account_id: String,
    pub folder: MailFolder,
    pub from: String,
    pub to: Vec<String>,
    pub subject: String,
    pub date_iso: String,
    pub snippet: String,
    pub body_plain: String,
    pub body_html: Option<String>,
    pub unread: bool,
    pub starred: bool,
    pub cas_sha256: String,
    pub dmarc: DmarcSummary,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DraftMessage {
    pub id: String,
    pub account_id: String,
    pub to: Vec<String>,
    pub subject: String,
    pub body_plain: String,
    pub in_reply_to: Option<String>,
}

#[derive(Debug, Default, Serialize, Deserialize)]
struct StoreData {
    accounts: Vec<MailAccount>,
    messages: Vec<MailMessage>,
    drafts: Vec<DraftMessage>,
}

/// Local-first multi-profile mail store with content-addressed raw `.eml` storage (`cas/`).
#[derive(Debug, Clone)]
pub struct MailStore {
    root: PathBuf,
}

impl MailStore {
    pub fn open(root: impl Into<PathBuf>) -> NukaResult<Self> {
        let root = root.into();
        fs::create_dir_all(root.join("cas"))?;
        Ok(Self { root })
    }

    fn index_path(&self) -> PathBuf {
        self.root.join("mail-index.json")
    }

    fn load_data(&self) -> NukaResult<StoreData> {
        let path = self.index_path();
        if !path.exists() {
            return Ok(StoreData::default());
        }
        let raw = fs::read_to_string(path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    fn save_data(&self, data: &StoreData) -> NukaResult<()> {
        let bytes = serde_json::to_vec_pretty(data)?;
        let mut tmp = NamedTempFile::new_in(&self.root)?;
        tmp.write_all(&bytes)?;
        tmp.as_file().sync_all()?;
        tmp.persist(self.index_path())
            .map_err(|e| NukaError::Io(format!("persist mail index: {}", e.error)))?;
        Ok(())
    }

    pub fn add_account(&self, email: &str, display_name: &str) -> NukaResult<MailAccount> {
        let clean_email = email.trim();
        let preset = infer_provider_for_email(clean_email);
        let acct = MailAccount {
            id: clean_email.to_ascii_lowercase(),
            email: clean_email.to_owned(),
            display_name: display_name.trim().to_owned(),
            provider_id: preset.id.to_owned(),
            imap_host: preset.imap_host.to_owned(),
            imap_port: preset.imap_port,
            smtp_host: preset.smtp_host.to_owned(),
            smtp_port: preset.smtp_port,
            requires_rfc2971_id: preset.requires_rfc2971_id,
        };
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        data.accounts.retain(|a| a.id != acct.id);
        data.accounts.push(acct.clone());
        self.save_data(&data)?;
        Ok(acct)
    }

    /// Ingest a raw RFC-5322 `.eml` message into content-addressed storage (`cas/<sha256>.eml`)
    /// and index it locally for instant search.
    pub fn ingest_raw_eml(
        &self,
        account_id: &str,
        folder: MailFolder,
        raw_eml: &[u8],
    ) -> NukaResult<MailMessage> {
        let mut hasher = Sha256::new();
        hasher.update(raw_eml);
        let sha = format!("{:x}", hasher.finalize());

        let cas_path = self.root.join("cas").join(format!("{sha}.eml"));
        if !cas_path.exists() {
            fs::write(&cas_path, raw_eml)?;
        }

        let text = String::from_utf8_lossy(raw_eml);
        let crlf = text.find("\r\n\r\n").map(|pos| (pos, 4usize));
        let lf = text.find("\n\n").map(|pos| (pos, 2usize));
        let (headers_raw, body_raw) = [crlf, lf]
            .into_iter()
            .flatten()
            .min_by_key(|&(pos, _)| pos)
            .map_or(("", text.as_ref()), |(pos, sep)| {
                (&text[..pos], &text[pos + sep..])
            });

        // Unfold RFC 5322 multi-line folded headers (CRLF/LF followed by SP or HTAB)
        let mut unfolded_headers: Vec<String> = Vec::new();
        for line in headers_raw.lines() {
            let line = line.trim_end_matches('\r');
            if line.starts_with([' ', '\t']) {
                if let Some(last) = unfolded_headers.last_mut() {
                    last.push(' ');
                    last.push_str(line.trim());
                }
            } else {
                unfolded_headers.push(line.to_owned());
            }
        }
        let header = |key: &str| -> String {
            let prefix = format!("{}:", key.to_ascii_lowercase());
            unfolded_headers
                .iter()
                .find(|l| l.to_ascii_lowercase().starts_with(&prefix))
                .map_or_else(String::new, |l| l[prefix.len()..].trim().to_owned())
        };

        let subject = {
            let s = header("Subject");
            if s.is_empty() {
                "(No Subject)".into()
            } else {
                s
            }
        };
        let from = header("From");
        let to_raw = header("To");
        let to: Vec<String> = to_raw
            .split(',')
            .map(|s| s.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect();
        let date_iso = header("Date");
        let auth_results = header("Authentication-Results");
        let dmarc = parse_dmarc_header(&auth_results);
        let thread_key = subject
            .trim_start_matches("Re:")
            .trim_start_matches("RE:")
            .trim()
            .to_ascii_lowercase();

        let body_plain = body_raw.trim().to_owned();
        let snippet = body_plain.chars().take(140).collect::<String>();

        // Scope message ID per (account_id, cas_sha256) so identical .eml ingested under two accounts do not collide.
        let mut id_hasher = Sha256::new();
        id_hasher.update(account_id.as_bytes());
        id_hasher.update(b"\0");
        id_hasher.update(sha.as_bytes());
        let scoped_id = format!("{:x}", id_hasher.finalize())[..16].to_owned();

        let msg = MailMessage {
            id: scoped_id,
            thread_id: format!("thr-{:x}", Sha256::digest(thread_key.as_bytes()))[..16].to_owned(),
            account_id: account_id.to_owned(),
            folder,
            from,
            to,
            subject,
            date_iso,
            snippet,
            body_plain,
            body_html: None,
            unread: true,
            starred: folder == MailFolder::Starred,
            cas_sha256: sha,
            dmarc,
        };

        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        data.messages
            .retain(|m| !(m.cas_sha256 == msg.cas_sha256 && m.account_id == msg.account_id));
        data.messages.push(msg.clone());
        self.save_data(&data)?;
        Ok(msg)
    }

    pub fn list_accounts(&self) -> NukaResult<Vec<MailAccount>> {
        Ok(self.load_data()?.accounts)
    }

    pub fn remove_account(&self, account_id: &str) -> NukaResult<bool> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        let before = data.accounts.len();
        data.accounts.retain(|a| a.id != account_id);
        let removed = data.accounts.len() < before;
        if removed {
            data.messages.retain(|m| m.account_id != account_id);
            data.drafts.retain(|d| d.account_id != account_id);
            self.save_data(&data)?;
        }
        Ok(removed)
    }

    pub fn list_folder(&self, folder: MailFolder) -> NukaResult<Vec<MailMessage>> {
        let data = self.load_data()?;
        Ok(data
            .messages
            .into_iter()
            .filter(|m| m.folder == folder || (folder == MailFolder::Starred && m.starred))
            .collect())
    }

    pub fn move_to_folder(&self, message_id: &str, target: MailFolder) -> NukaResult<MailMessage> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        let msg = data
            .messages
            .iter_mut()
            .find(|m| m.id == message_id)
            .ok_or_else(|| NukaError::NotFound(format!("message '{message_id}' not found")))?;
        msg.folder = target;
        if target == MailFolder::Starred {
            msg.starred = true;
        }
        let cloned = msg.clone();
        self.save_data(&data)?;
        Ok(cloned)
    }

    pub fn set_starred(&self, message_id: &str, starred: bool) -> NukaResult<MailMessage> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        let msg = data
            .messages
            .iter_mut()
            .find(|m| m.id == message_id)
            .ok_or_else(|| NukaError::NotFound(format!("message '{message_id}' not found")))?;
        msg.starred = starred;
        let cloned = msg.clone();
        self.save_data(&data)?;
        Ok(cloned)
    }

    pub fn set_unread(&self, message_id: &str, unread: bool) -> NukaResult<MailMessage> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        let msg = data
            .messages
            .iter_mut()
            .find(|m| m.id == message_id)
            .ok_or_else(|| NukaError::NotFound(format!("message '{message_id}' not found")))?;
        msg.unread = unread;
        let cloned = msg.clone();
        self.save_data(&data)?;
        Ok(cloned)
    }

    /// Full-text search across subject, sender, and body (never uploads anything off-device).
    pub fn search(&self, query: &str, limit: usize) -> NukaResult<Vec<MailMessage>> {
        let q = query.trim().to_ascii_lowercase();
        let data = self.load_data()?;
        let mut hits: Vec<MailMessage> = data
            .messages
            .into_iter()
            .filter(|m| {
                q.is_empty()
                    || m.subject.to_ascii_lowercase().contains(&q)
                    || m.from.to_ascii_lowercase().contains(&q)
                    || m.body_plain.to_ascii_lowercase().contains(&q)
            })
            .collect();
        hits.truncate(limit.clamp(1, 200));
        Ok(hits)
    }

    /// Create a local draft (safe for `nuka-mcp`: NEVER auto-sends!).
    pub fn create_draft(&self, draft: DraftMessage) -> NukaResult<DraftMessage> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        data.drafts.retain(|d| d.id != draft.id);
        data.drafts.push(draft.clone());
        self.save_data(&data)?;
        Ok(draft)
    }

    pub fn list_drafts(&self) -> NukaResult<Vec<DraftMessage>> {
        Ok(self.load_data()?.drafts)
    }

    pub fn delete_draft(&self, draft_id: &str) -> NukaResult<bool> {
        let _lock = MailLockGuard::acquire(&self.root)?;
        let mut data = self.load_data()?;
        let before = data.drafts.len();
        data.drafts.retain(|d| d.id != draft_id);
        let removed = data.drafts.len() < before;
        if removed {
            self.save_data(&data)?;
        }
        Ok(removed)
    }

    #[must_use]
    pub fn root(&self) -> &Path {
        &self.root
    }
}

struct MailLockGuard {
    path: PathBuf,
}

impl MailLockGuard {
    fn acquire(dir: &Path) -> NukaResult<Self> {
        fs::create_dir_all(dir)?;
        let lock_path = dir.join(".mail-index.lock");
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(5);
        loop {
            match fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&lock_path)
            {
                Ok(_) => return Ok(Self { path: lock_path }),
                Err(err) if err.kind() == std::io::ErrorKind::AlreadyExists => {
                    if let Ok(meta) = fs::metadata(&lock_path)
                        && let Ok(modified) = meta.modified()
                        && modified.elapsed().is_ok_and(|age| age.as_secs() >= 30)
                    {
                        let _ = fs::remove_file(&lock_path);
                        continue;
                    }
                    if std::time::Instant::now() >= deadline {
                        return Err(NukaError::Io(format!(
                            "timed out waiting for mail store lock {}",
                            lock_path.display()
                        )));
                    }
                    std::thread::sleep(std::time::Duration::from_millis(15));
                }
                Err(err) => return Err(err.into()),
            }
        }
    }
}

impl Drop for MailLockGuard {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn infers_provider_ingests_eml_checks_dmarc_and_searches_locally() {
        let dir = tempdir().expect("tempdir");
        let store = MailStore::open(dir.path()).expect("open store");

        let acct = store
            .add_account("dev@163.com", "Nuka Dev")
            .expect("add 163 account");
        assert_eq!(acct.provider_id, "netease-163");
        assert!(acct.requires_rfc2971_id);
        assert_eq!(store.list_accounts().expect("accts").len(), 1);

        let eml = concat!(
            "From: releases@linux.do\r\n",
            "To: dev@163.com\r\n",
            "Subject: NukaOS Phase 3 Milestone\r\n",
            "Date: Fri, 18 Dec 2026 14:30:00 +0800\r\n",
            "Authentication-Results: mx.nukaos.dev; spf=pass; dkim=pass; dmarc=pass\r\n",
            "\r\n",
            "Local-first mail engine is live with CAS deduplication.\r\n"
        );
        let msg = store
            .ingest_raw_eml(&acct.id, MailFolder::Inbox, eml.as_bytes())
            .expect("ingest");
        assert!(msg.dmarc.trusted);
        assert!(
            dir.path()
                .join("cas")
                .join(format!("{}.eml", msg.cas_sha256))
                .exists()
        );

        let hits = store.search("deduplication", 10).expect("search");
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].subject, "NukaOS Phase 3 Milestone");

        // Verify star, read, archive, and draft lifecycle
        let starred = store.set_starred(&msg.id, true).expect("star");
        assert!(starred.starred);
        assert_eq!(
            store
                .list_folder(MailFolder::Starred)
                .expect("starred")
                .len(),
            1
        );

        let read = store.set_unread(&msg.id, false).expect("read");
        assert!(!read.unread);

        let archived = store
            .move_to_folder(&msg.id, MailFolder::Archive)
            .expect("archive");
        assert_eq!(archived.folder, MailFolder::Archive);
        assert_eq!(
            store.list_folder(MailFolder::Inbox).expect("inbox").len(),
            0
        );

        let draft = store
            .create_draft(DraftMessage {
                id: "draft-1".into(),
                account_id: acct.id.clone(),
                to: vec!["team@nukaos.dev".into()],
                subject: "Reply".into(),
                body_plain: "Looks good!".into(),
                in_reply_to: Some(msg.id.clone()),
            })
            .expect("draft");
        assert_eq!(store.list_drafts().expect("drafts").len(), 1);
        assert!(store.delete_draft(&draft.id).expect("del draft"));
        assert_eq!(store.list_drafts().expect("empty drafts").len(), 0);
    }

    #[test]
    fn scopes_message_ids_per_account_and_splits_earliest_header_boundary() {
        let dir = tempdir().expect("tempdir");
        let store = MailStore::open(dir.path()).expect("open store");
        let a1 = store.add_account(" a@nukaos.dev ", "A").expect("a1");
        let a2 = store.add_account("b@nukaos.dev", "B").expect("a2");
        assert_eq!(a1.id, "a@nukaos.dev");

        // LF-delimited headers whose body later contains CRLF blank lines.
        let eml =
            b"From: bot@nukaos.dev\nSubject: LF Header Test\n\nBody line 1\r\n\r\nBody line 2\n";
        let m1 = store
            .ingest_raw_eml(&a1.id, MailFolder::Inbox, eml)
            .expect("m1");
        let m2 = store
            .ingest_raw_eml(&a2.id, MailFolder::Inbox, eml)
            .expect("m2");
        assert_eq!(m1.subject, "LF Header Test");
        assert_ne!(m1.id, m2.id);

        let moved = store
            .move_to_folder(&m1.id, MailFolder::Starred)
            .expect("move starred");
        assert!(moved.starred);
    }
}
