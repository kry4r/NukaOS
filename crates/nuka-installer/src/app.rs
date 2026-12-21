use std::path::PathBuf;
use std::sync::mpsc::{self, Receiver};
use std::thread;

use crossterm::event::{KeyCode, KeyEvent, KeyModifiers};
use nuka_core::{HardwarePlan, QuirksRegistry, resolve_hardware_plan};
use nuka_install_core::{
    DEFAULT_ESP_MIB, DiskCandidate, EncryptionConfig, InstallPlan, PartitionMode, SwapConfig,
    SystemPreflight, UserSpec, execute_plan, run_preflight,
};

pub enum ExecMsg {
    Log { pct: u16, line: String },
    Finished(Result<(), String>),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WizardStep {
    Welcome = 0,
    Hardware = 1,
    DiskAndLuks = 2,
    Identity = 3,
    Options = 4,
    Review = 5,
    Execute = 6,
}

impl WizardStep {
    pub const ALL: [Self; 7] = [
        Self::Welcome,
        Self::Hardware,
        Self::DiskAndLuks,
        Self::Identity,
        Self::Options,
        Self::Review,
        Self::Execute,
    ];

    #[must_use]
    pub const fn title(self) -> &'static str {
        match self {
            Self::Welcome => "1. Preflight",
            Self::Hardware => "2. Hardware",
            Self::DiskAndLuks => "3. Disk & LUKS2",
            Self::Identity => "4. Identity",
            Self::Options => "5. Options",
            Self::Review => "6. Plan Review",
            Self::Execute => "7. Install",
        }
    }

    #[must_use]
    pub const fn next(self) -> Self {
        match self {
            Self::Welcome => Self::Hardware,
            Self::Hardware => Self::DiskAndLuks,
            Self::DiskAndLuks => Self::Identity,
            Self::Identity => Self::Options,
            Self::Options => Self::Review,
            Self::Review | Self::Execute => Self::Execute,
        }
    }

    #[must_use]
    pub const fn prev(self) -> Self {
        match self {
            Self::Welcome | Self::Execute | Self::Hardware => Self::Welcome,
            Self::DiskAndLuks => Self::Hardware,
            Self::Identity => Self::DiskAndLuks,
            Self::Options => Self::Identity,
            Self::Review => Self::Options,
        }
    }
}

#[allow(clippy::struct_excessive_bools)]
pub struct InstallerApp {
    pub step: WizardStep,
    pub preflight: SystemPreflight,
    pub quirks: QuirksRegistry,
    pub enabled_quirk_flags: Vec<bool>,
    pub selected_quirk_idx: usize,
    pub selected_disk_idx: usize,
    pub encrypt_enabled: bool,
    pub luks_passphrase: String,
    pub disk_confirm_input: String,
    pub disk_focus: usize, // 0=disk list, 1=LUKS toggle, 2=passphrase, 3=confirm disk name
    pub hostname: String,
    pub username: String,
    pub password: String,
    pub timezone: String,
    pub locale: String,
    pub identity_focus: usize, // 0..=4
    pub esp_size_mib: u32,
    pub zram_enabled: bool,
    pub mirror_country: String,
    pub limine_overlay_enabled: bool,
    pub options_focus: usize, // 0..=3
    pub dry_run: bool,
    pub dry_run_locked: bool,
    pub status_banner: Option<String>,
    pub execution_logs: Vec<String>,
    pub execution_done: bool,
    pub execution_failed: Option<String>,
    pub execution_progress_pct: u16,
    pub log_scroll: u16,
    pub should_quit: bool,
    exec_rx: Option<Receiver<ExecMsg>>,
}

impl InstallerApp {
    #[must_use]
    pub fn new(dry_run: bool, quirks: QuirksRegistry) -> Self {
        let mut preflight = run_preflight();
        let mut virtual_disk_injected = false;
        if dry_run && preflight.disks.is_empty() {
            // Single-disk Linux hosts (e.g. CI runners where `/` occupies the only block device)
            // still need a non-destructive target disk to preview/verify the 10-stage dry-run plan.
            preflight.disks.push(DiskCandidate {
                path: PathBuf::from("/dev/nvme0n1"),
                size_bytes: 512 * 1024 * 1024 * 1024,
                model: "NukaOS Dry-Run Virtual NVMe".into(),
                transport: "nvme".into(),
                removable: false,
                is_live_media: false,
                partitions: Vec::new(),
            });
            virtual_disk_injected = true;
        }
        let dry_run_locked = dry_run || virtual_disk_injected || !cfg!(target_os = "linux");
        let enabled_quirk_flags = quirks.quirks.iter().map(|q| q.enabled_by_default).collect();

        Self {
            step: WizardStep::Welcome,
            preflight,
            quirks,
            enabled_quirk_flags,
            selected_quirk_idx: 0,
            selected_disk_idx: 0,
            encrypt_enabled: false,
            luks_passphrase: String::new(),
            disk_confirm_input: String::new(),
            disk_focus: 0,
            hostname: "nukaos".into(),
            username: "nuka".into(),
            password: String::new(),
            timezone: "Asia/Shanghai".into(),
            locale: "en_US.UTF-8".into(),
            identity_focus: 0,
            esp_size_mib: DEFAULT_ESP_MIB,
            zram_enabled: true,
            mirror_country: "CN".into(),
            limine_overlay_enabled: true,
            options_focus: 0,
            dry_run,
            dry_run_locked,
            status_banner: None,
            execution_logs: Vec::new(),
            execution_done: false,
            execution_failed: None,
            execution_progress_pct: 0,
            log_scroll: 0,
            should_quit: false,
            exec_rx: None,
        }
    }

    /// Drain any background installation log events without blocking the TUI loop.
    pub fn poll_execution(&mut self) {
        let mut finished = false;
        if let Some(rx) = &self.exec_rx {
            loop {
                match rx.try_recv() {
                    Ok(ExecMsg::Log { pct, line }) => {
                        self.execution_progress_pct = pct;
                        self.execution_logs.push(line);
                    }
                    Ok(ExecMsg::Finished(res)) => {
                        if let Err(err) = res {
                            self.execution_failed = Some(err);
                        }
                        self.execution_done = true;
                        finished = true;
                        break;
                    }
                    Err(mpsc::TryRecvError::Empty) => break,
                    Err(mpsc::TryRecvError::Disconnected) => {
                        if !self.execution_done {
                            self.execution_failed = Some(
                                "installer worker terminated unexpectedly before reporting completion"
                                    .into(),
                            );
                            self.execution_done = true;
                        }
                        finished = true;
                        break;
                    }
                }
            }
        }
        if finished {
            self.exec_rx = None;
        }
    }

    #[must_use]
    pub fn resolved_hardware_plan(&self) -> HardwarePlan {
        let enabled: Vec<&str> = self
            .quirks
            .quirks
            .iter()
            .zip(&self.enabled_quirk_flags)
            .filter_map(|(q, on)| on.then_some(q.id.as_str()))
            .collect();
        resolve_hardware_plan(&self.preflight.hardware, &self.quirks, &enabled)
    }

    #[must_use]
    pub fn build_plan(&self) -> InstallPlan {
        let (target_disk, disk_size) = self
            .preflight
            .disks
            .get(self.selected_disk_idx)
            .map_or_else(
                || (PathBuf::new(), None),
                |d| (d.path.clone(), Some(d.size_bytes)),
            );

        InstallPlan {
            target_disk,
            target_disk_size_bytes: disk_size,
            partition_mode: PartitionMode::WipeAndInstall,
            esp_size_mib: self.esp_size_mib,
            encryption: if self.encrypt_enabled {
                EncryptionConfig::luks2_default(self.luks_passphrase.clone())
            } else {
                EncryptionConfig::None
            },
            swap: if self.zram_enabled {
                SwapConfig::default()
            } else {
                SwapConfig::None
            },
            hostname: self.hostname.clone(),
            timezone: self.timezone.clone(),
            locale: self.locale.clone(),
            mirror_country: self.mirror_country.clone(),
            user: UserSpec {
                username: self.username.clone(),
                password: self.password.clone(),
                groups: vec![
                    "wheel".into(),
                    "nuka-proxy".into(),
                    "video".into(),
                    "render".into(),
                    "input".into(),
                ],
            },
            hardware_plan: self.resolved_hardware_plan(),
            enable_limine_snapper_overlay: self.limine_overlay_enabled,
            extra_mounts: Vec::new(),
            kernel_selection: nuka_install_core::KernelSelection::AllRecommended,
            dry_run: self.dry_run,
        }
    }

    #[must_use]
    pub fn selected_disk_basename(&self) -> String {
        self.preflight
            .disks
            .get(self.selected_disk_idx)
            .and_then(|d| d.path.file_name())
            .map_or_else(|| "nvme0n1".into(), |s| s.to_string_lossy().into_owned())
    }

    pub fn handle_key(&mut self, key: KeyEvent) {
        self.status_banner = None;

        if key.modifiers.contains(KeyModifiers::CONTROL) && key.code == KeyCode::Char('c') {
            self.should_quit = true;
            return;
        }

        match self.step {
            WizardStep::Welcome => self.handle_welcome_key(key),
            WizardStep::Hardware => self.handle_hardware_key(key),
            WizardStep::DiskAndLuks => self.handle_disk_key(key),
            WizardStep::Identity => self.handle_identity_key(key),
            WizardStep::Options => self.handle_options_key(key),
            WizardStep::Review => self.handle_review_key(key),
            WizardStep::Execute => self.handle_execute_key(key),
        }
    }

    fn toggle_dry_run(&mut self) {
        if self.dry_run_locked {
            self.status_banner = Some(
                "Dry-run mode is locked for this session (--dry-run / non-Linux / virtual disk)."
                    .into(),
            );
        } else {
            self.dry_run = !self.dry_run;
        }
    }

    fn handle_welcome_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Char('q') | KeyCode::Esc => self.should_quit = true,
            KeyCode::Char('d') => self.toggle_dry_run(),
            KeyCode::Enter => self.step = self.step.next(),
            _ => {}
        }
    }

    fn handle_hardware_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Esc => self.step = self.step.prev(),
            KeyCode::Enter => self.step = self.step.next(),
            KeyCode::Up | KeyCode::Char('k') => {
                self.selected_quirk_idx = self.selected_quirk_idx.saturating_sub(1);
            }
            KeyCode::Down | KeyCode::Char('j') => {
                if self.selected_quirk_idx + 1 < self.enabled_quirk_flags.len() {
                    self.selected_quirk_idx += 1;
                }
            }
            KeyCode::Char(' ') => {
                if let Some(flag) = self.enabled_quirk_flags.get_mut(self.selected_quirk_idx) {
                    *flag = !*flag;
                }
            }
            _ => {}
        }
    }

    fn handle_disk_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Esc => self.step = self.step.prev(),
            KeyCode::Tab => {
                self.disk_focus = (self.disk_focus + 1) % 4;
                if self.disk_focus == 2 && !self.encrypt_enabled {
                    self.disk_focus = 3;
                }
            }
            KeyCode::BackTab => {
                self.disk_focus = (self.disk_focus + 3) % 4;
                if self.disk_focus == 2 && !self.encrypt_enabled {
                    self.disk_focus = 1;
                }
            }
            KeyCode::Enter => {
                let expected = self.selected_disk_basename();
                if !self.dry_run && self.disk_confirm_input.trim() != expected {
                    self.status_banner = Some(format!(
                        "Safety check: type '{expected}' in confirmation box before live wipe (or toggle dry-run)"
                    ));
                    self.disk_focus = 3;
                    return;
                }
                self.step = self.step.next();
            }
            KeyCode::Up if self.disk_focus == 0 => {
                self.selected_disk_idx = self.selected_disk_idx.saturating_sub(1);
            }
            KeyCode::Down if self.disk_focus == 0 => {
                if self.selected_disk_idx + 1 < self.preflight.disks.len() {
                    self.selected_disk_idx += 1;
                }
            }
            KeyCode::Char(' ') if self.disk_focus == 1 => {
                self.encrypt_enabled = !self.encrypt_enabled;
            }
            KeyCode::Backspace if self.disk_focus == 2 && self.encrypt_enabled => {
                self.luks_passphrase.pop();
            }
            KeyCode::Char(c) if self.disk_focus == 2 && self.encrypt_enabled => {
                self.luks_passphrase.push(c);
            }
            KeyCode::Backspace if self.disk_focus == 3 => {
                self.disk_confirm_input.pop();
            }
            KeyCode::Char(c) if self.disk_focus == 3 => {
                self.disk_confirm_input.push(c);
            }
            _ => {}
        }
    }

    fn handle_identity_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Esc => self.step = self.step.prev(),
            KeyCode::Tab | KeyCode::Down => self.identity_focus = (self.identity_focus + 1) % 5,
            KeyCode::BackTab | KeyCode::Up => self.identity_focus = (self.identity_focus + 4) % 5,
            KeyCode::Enter => self.step = self.step.next(),
            KeyCode::Backspace => {
                let field = self.active_identity_field_mut();
                field.pop();
            }
            KeyCode::Char(c) => {
                let field = self.active_identity_field_mut();
                field.push(c);
            }
            _ => {}
        }
    }

    fn active_identity_field_mut(&mut self) -> &mut String {
        match self.identity_focus {
            0 => &mut self.hostname,
            1 => &mut self.username,
            2 => &mut self.password,
            3 => &mut self.timezone,
            _ => &mut self.locale,
        }
    }

    fn handle_options_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Esc => self.step = self.step.prev(),
            KeyCode::Up | KeyCode::Char('k') => {
                self.options_focus = self.options_focus.saturating_sub(1);
            }
            KeyCode::Down | KeyCode::Char('j') | KeyCode::Tab => {
                self.options_focus = (self.options_focus + 1) % 4;
            }
            KeyCode::Char(' ') => match self.options_focus {
                0 => {
                    self.esp_size_mib = if self.esp_size_mib == 2048 {
                        4096
                    } else {
                        2048
                    }
                }
                1 => self.zram_enabled = !self.zram_enabled,
                2 => {
                    self.mirror_country = if self.mirror_country == "CN" {
                        "Auto".into()
                    } else {
                        "CN".into()
                    };
                }
                _ => self.limine_overlay_enabled = !self.limine_overlay_enabled,
            },
            KeyCode::Enter => self.step = self.step.next(),
            _ => {}
        }
    }

    fn handle_review_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Esc => self.step = self.step.prev(),
            KeyCode::Char('d') => self.toggle_dry_run(),
            KeyCode::Enter => {
                if self.preflight.disks.is_empty() {
                    self.status_banner = Some(
                        "No eligible target disks (>= 40 GiB non-live) detected; cannot install."
                            .into(),
                    );
                    return;
                }
                if !self.dry_run {
                    let selected = &self.preflight.disks[self.selected_disk_idx];
                    if selected.is_live_media {
                        self.status_banner = Some(
                            "Safety check: refusing to install onto active live media.".into(),
                        );
                        return;
                    }
                    let expected = self.selected_disk_basename();
                    if self.disk_confirm_input.trim() != expected {
                        self.status_banner = Some(format!(
                            "Safety check: return to Step 3 and type '{expected}' before live wipe"
                        ));
                        return;
                    }
                }
                let plan = self.build_plan();
                if let Err(err) = plan.validate() {
                    self.status_banner = Some(format!("Validation failed: {err}"));
                    return;
                }
                self.step = WizardStep::Execute;
                self.run_installation(&plan);
            }
            _ => {}
        }
    }

    fn handle_execute_key(&mut self, key: KeyEvent) {
        match key.code {
            KeyCode::Char('q') | KeyCode::Enter | KeyCode::Esc if self.execution_done => {
                self.should_quit = true;
            }
            KeyCode::Up | KeyCode::Char('k') => {
                self.log_scroll = self.log_scroll.saturating_sub(1);
            }
            KeyCode::Down | KeyCode::Char('j') => {
                self.log_scroll = self.log_scroll.saturating_add(1);
            }
            _ => {}
        }
    }

    pub fn run_installation(&mut self, plan: &InstallPlan) {
        self.execution_logs.clear();
        self.execution_failed = None;
        self.execution_done = false;
        self.execution_progress_pct = 0;

        if plan.dry_run {
            let mut logs = Vec::new();
            let mut last_pct = 0u16;
            let result = execute_plan(plan, |ev| {
                let pct =
                    u16::try_from((ev.stage_index * 100) / ev.total_stages.max(1)).unwrap_or(100);
                last_pct = pct;
                logs.push(ev.message);
            });

            self.execution_logs = logs;
            self.execution_progress_pct = last_pct;
            self.execution_done = true;

            if let Err(err) = result {
                self.execution_failed = Some(err.to_string());
            }
            return;
        }

        // Live installation runs off-thread so the ratatui loop keeps streaming logs and accepting Ctrl+C.
        let (tx, rx) = mpsc::channel();
        let owned_plan = plan.clone();
        self.exec_rx = Some(rx);
        thread::spawn(move || {
            let res = execute_plan(&owned_plan, |ev| {
                let pct =
                    u16::try_from((ev.stage_index * 100) / ev.total_stages.max(1)).unwrap_or(100);
                let _ = tx.send(ExecMsg::Log {
                    pct,
                    line: ev.message,
                });
            });
            let _ = tx.send(ExecMsg::Finished(
                res.map(|_| ()).map_err(|e| e.to_string()),
            ));
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dry_run_wizard_runs_end_to_end_to_completion() {
        let mut app = InstallerApp::new(true, QuirksRegistry::empty());
        assert_eq!(app.step, WizardStep::Welcome);
        for _ in 0..6 {
            app.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
        }
        assert_eq!(app.step, WizardStep::Execute);
        assert!(app.execution_done);
        assert!(app.execution_failed.is_none());
        assert_eq!(app.execution_progress_pct, 100);
        assert!(app.execution_logs.len() >= 10);
    }
}
