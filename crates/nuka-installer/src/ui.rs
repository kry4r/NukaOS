use ratatui::Frame;
use ratatui::layout::{Constraint, Direction, Layout, Rect};
use ratatui::style::{Color, Modifier, Style};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Borders, Gauge, List, ListItem, Paragraph, Tabs, Wrap};

use crate::app::{InstallerApp, WizardStep};

// Obsidian-Alabaster-Gold TrueColor palette matching `theme/tokens.toml`
const BG_OBSIDIAN: Color = Color::Rgb(8, 8, 10);
const SURFACE_GRAPHITE: Color = Color::Rgb(24, 24, 29);
const EDGE_SILVER: Color = Color::Rgb(74, 74, 86);
const GOLD_PRIMARY: Color = Color::Rgb(212, 175, 55);
const GOLD_HIGH: Color = Color::Rgb(247, 229, 168);
const TEXT_IVORY: Color = Color::Rgb(242, 242, 244);
const TEXT_MUTED: Color = Color::Rgb(154, 154, 166);
const STATUS_OK: Color = Color::Rgb(127, 184, 138);
const STATUS_DANGER: Color = Color::Rgb(217, 107, 107);

pub fn render(frame: &mut Frame, app: &InstallerApp) {
    let area = frame.area();
    frame.render_widget(
        Block::default().style(Style::default().bg(BG_OBSIDIAN).fg(TEXT_IVORY)),
        area,
    );

    let chunks = Layout::default()
        .direction(Direction::Vertical)
        .margin(1)
        .constraints([
            Constraint::Length(3), // Header & step tabs
            Constraint::Min(10),   // Active step content
            Constraint::Length(3), // Status & keybinds footer
        ])
        .split(area);

    render_header(frame, chunks[0], app);
    match app.step {
        WizardStep::Welcome => render_welcome(frame, chunks[1], app),
        WizardStep::Hardware => render_hardware(frame, chunks[1], app),
        WizardStep::DiskAndLuks => render_disk(frame, chunks[1], app),
        WizardStep::Identity => render_identity(frame, chunks[1], app),
        WizardStep::Options => render_options(frame, chunks[1], app),
        WizardStep::Review => render_review(frame, chunks[1], app),
        WizardStep::Execute => render_execute(frame, chunks[1], app),
    }
    render_footer(frame, chunks[2], app);
}

fn card_block(title: &str, focused: bool) -> Block<'_> {
    let border_col = if focused { GOLD_PRIMARY } else { EDGE_SILVER };
    let title_col = if focused { GOLD_HIGH } else { TEXT_IVORY };
    Block::default()
        .title(Span::styled(
            format!(" {title} "),
            Style::default().fg(title_col).add_modifier(Modifier::BOLD),
        ))
        .borders(Borders::ALL)
        .border_style(Style::default().fg(border_col))
        .style(Style::default().bg(SURFACE_GRAPHITE).fg(TEXT_IVORY))
}

fn render_header(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let titles: Vec<Line> = WizardStep::ALL
        .iter()
        .map(|s| Line::from(s.title()))
        .collect();
    let mode_badge = if app.dry_run {
        " NukaOS Installer · DRY-RUN "
    } else {
        " NukaOS Installer · LIVE "
    };
    let tabs = Tabs::new(titles)
        .block(card_block(mode_badge, true))
        .select(app.step as usize)
        .style(Style::default().fg(TEXT_MUTED))
        .highlight_style(
            Style::default()
                .fg(GOLD_PRIMARY)
                .add_modifier(Modifier::BOLD | Modifier::UNDERLINED),
        );
    frame.render_widget(tabs, area);
}

fn render_welcome(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let badge = |ok: bool, yes: &str, no: &str| -> Span<'static> {
        if ok {
            Span::styled(
                yes.to_owned(),
                Style::default().fg(STATUS_OK).add_modifier(Modifier::BOLD),
            )
        } else {
            Span::styled(
                no.to_owned(),
                Style::default()
                    .fg(STATUS_DANGER)
                    .add_modifier(Modifier::BOLD),
            )
        }
    };

    let lines = vec![
        Line::from(Span::styled(
            "  NUKAOS  //  Obsidian · Alabaster · Champagne Gold",
            Style::default().fg(GOLD_HIGH).add_modifier(Modifier::BOLD),
        )),
        Line::from(""),
        Line::from(vec![
            Span::styled("  UEFI Firmware   : ", Style::default().fg(TEXT_MUTED)),
            badge(app.preflight.is_uefi, "DETECTED (Ready)", "NOT DETECTED"),
        ]),
        Line::from(vec![
            Span::styled("  Network Access  : ", Style::default().fg(TEXT_MUTED)),
            badge(
                app.preflight.network_online,
                "ONLINE",
                "OFFLINE (connect with iwctl)",
            ),
        ]),
        Line::from(vec![
            Span::styled("  Execution Mode  : ", Style::default().fg(TEXT_MUTED)),
            if app.dry_run {
                Span::styled(
                    "DRY-RUN (safe simulation, no disk writes)",
                    Style::default().fg(GOLD_PRIMARY),
                )
            } else {
                Span::styled(
                    "LIVE INSTALL (will partition selected disk)",
                    Style::default().fg(STATUS_DANGER),
                )
            },
        ]),
        Line::from(vec![
            Span::styled("  Candidate Disks : ", Style::default().fg(TEXT_MUTED)),
            Span::raw(format!(
                "{} eligible block device(s) (>= 40 GiB)",
                app.preflight.disks.len()
            )),
        ]),
        Line::from(""),
        Line::from(Span::styled(
            "  Press [Enter] to inspect detected hardware capabilities, or [d] to toggle Dry-Run.",
            Style::default().fg(TEXT_MUTED),
        )),
    ];

    frame.render_widget(
        Paragraph::new(lines)
            .block(card_block("Welcome & System Preflight", true))
            .wrap(Wrap { trim: false }),
        area,
    );
}

fn render_hardware(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let cols = Layout::default()
        .direction(Direction::Horizontal)
        .constraints([Constraint::Percentage(55), Constraint::Percentage(45)])
        .split(area);

    let hw = &app.preflight.hardware;
    let plan = app.resolved_hardware_plan();
    let gpu_lines: Vec<String> = hw
        .gpus
        .iter()
        .map(|g| {
            format!(
                "{:?} ({}:{}, driver={})",
                g.vendor,
                g.pci_vendor_id,
                g.pci_device_id,
                g.kernel_driver.as_deref().unwrap_or("none")
            )
        })
        .collect();

    let summary = vec![
        Line::from(format!("CPU Vendor    : {:?}", hw.cpu_vendor)),
        Line::from(format!("Hypervisor    : {:?}", hw.hypervisor)),
        Line::from(format!(
            "Form Factor   : {}",
            if hw.has_battery {
                "Laptop (Battery -> s2idle)"
            } else {
                "Desktop / VM"
            }
        )),
        Line::from(format!(
            "DMI Product   : {} {}",
            hw.dmi_vendor, hw.dmi_product
        )),
        Line::from(format!(
            "GPUs          : {}",
            if gpu_lines.is_empty() {
                "None".into()
            } else {
                gpu_lines.join(", ")
            }
        )),
        Line::from(""),
        Line::from(Span::styled(
            "Dynamically Resolved Plan (Zero Static Profiles):",
            Style::default()
                .fg(GOLD_PRIMARY)
                .add_modifier(Modifier::BOLD),
        )),
        Line::from(format!(
            "  Early KMS   : MODULES=({})",
            plan.mkinitcpio_modules.join(" ")
        )),
        Line::from(format!("  Kernel Args : {}", plan.kernel_params.join(" "))),
        Line::from(format!(
            "  Services    : {}",
            if plan.systemd_services.is_empty() {
                "(common defaults)".into()
            } else {
                plan.systemd_services.join(", ")
            }
        )),
        Line::from(format!(
            "  Packages    : {} packages resolved",
            plan.packages.len()
        )),
    ];
    frame.render_widget(
        Paragraph::new(summary)
            .block(card_block("Live Hardware Capability Synthesis", false))
            .wrap(Wrap { trim: false }),
        cols[0],
    );

    let quirk_items: Vec<ListItem> = if app.quirks.quirks.is_empty() {
        vec![ListItem::new("No optional hardware quirks loaded.")]
    } else {
        app.quirks
            .quirks
            .iter()
            .enumerate()
            .map(|(i, q)| {
                let on = app.enabled_quirk_flags.get(i).copied().unwrap_or(false);
                let mark = if on { "[x]" } else { "[ ]" };
                let style = if i == app.selected_quirk_idx {
                    Style::default().fg(GOLD_HIGH).add_modifier(Modifier::BOLD)
                } else {
                    Style::default().fg(TEXT_IVORY)
                };
                ListItem::new(format!("{mark} {} — {}", q.id, q.description)).style(style)
            })
            .collect()
    };
    frame.render_widget(
        List::new(quirk_items).block(card_block("Optional Quirks (Space to toggle)", true)),
        cols[1],
    );
}

fn render_disk(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let rows = Layout::default()
        .direction(Direction::Vertical)
        .constraints([
            Constraint::Min(6),
            Constraint::Length(3),
            Constraint::Length(3),
            Constraint::Length(3),
        ])
        .split(area);

    let items: Vec<ListItem> = app
        .preflight
        .disks
        .iter()
        .enumerate()
        .map(|(i, d)| {
            let prefix = if i == app.selected_disk_idx {
                "❯"
            } else {
                " "
            };
            let live_tag = if d.is_live_media { " [LIVE MEDIA]" } else { "" };
            let text = format!(
                "{prefix} {}  ({:.1} GiB · {} · {}){live_tag}",
                d.path.display(),
                d.size_gib(),
                d.transport,
                d.model
            );
            let style = if i == app.selected_disk_idx {
                Style::default()
                    .fg(GOLD_PRIMARY)
                    .add_modifier(Modifier::BOLD)
            } else {
                Style::default().fg(TEXT_IVORY)
            };
            ListItem::new(text).style(style)
        })
        .collect();
    frame.render_widget(
        List::new(items).block(card_block(
            "Target Disk (↑/↓ select · Tab switch field)",
            app.disk_focus == 0,
        )),
        rows[0],
    );

    let enc_text = if app.encrypt_enabled {
        "[x] Enable LUKS2 Full-Disk Encryption (aes-xts-plain64 + argon2id)"
    } else {
        "[ ] Unencrypted Btrfs Root (press Space to enable LUKS2)"
    };
    frame.render_widget(
        Paragraph::new(enc_text).block(card_block("Encryption", app.disk_focus == 1)),
        rows[1],
    );

    let masked = "*".repeat(app.luks_passphrase.len());
    frame.render_widget(
        Paragraph::new(if app.encrypt_enabled {
            masked
        } else {
            "(disabled)".into()
        })
        .block(card_block("LUKS2 Passphrase", app.disk_focus == 2)),
        rows[2],
    );

    let expected = app.selected_disk_basename();
    let confirm_title = format!("Destructive Confirm (type '{expected}' for Live Install)");
    frame.render_widget(
        Paragraph::new(app.disk_confirm_input.as_str())
            .block(card_block(&confirm_title, app.disk_focus == 3)),
        rows[3],
    );
}

fn render_identity(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let rows = Layout::default()
        .direction(Direction::Vertical)
        .constraints([
            Constraint::Length(3),
            Constraint::Length(3),
            Constraint::Length(3),
            Constraint::Length(3),
            Constraint::Length(3),
        ])
        .split(area);

    let fields = [
        ("Hostname", app.hostname.as_str()),
        (
            "Primary Username (wheel + nuka-proxy)",
            app.username.as_str(),
        ),
        ("User Password (masked)", ""),
        ("Timezone", app.timezone.as_str()),
        ("Locale", app.locale.as_str()),
    ];
    let masked_pw = "*".repeat(app.password.len());
    for (idx, (label, val)) in fields.iter().enumerate() {
        let shown = if idx == 2 { masked_pw.as_str() } else { val };
        frame.render_widget(
            Paragraph::new(shown).block(card_block(label, app.identity_focus == idx)),
            rows[idx],
        );
    }
}

fn render_options(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let items = [
        format!(
            "EFI System Partition Size   : {} MiB (Space toggles 2048 / 4096)",
            app.esp_size_mib
        ),
        format!(
            "ZRAM Compressed Swap (zstd) : {}",
            if app.zram_enabled {
                "Enabled (50% RAM, max 16 GiB)"
            } else {
                "Disabled"
            }
        ),
        format!("Pacman Mirror Region        : {}", app.mirror_country),
        format!(
            "Limine Snapshot Boot Hook   : {}",
            if app.limine_overlay_enabled {
                "sd-btrfs-overlayfs Enabled"
            } else {
                "Disabled"
            }
        ),
    ];
    let list_items: Vec<ListItem> = items
        .iter()
        .enumerate()
        .map(|(i, text)| {
            let style = if i == app.options_focus {
                Style::default()
                    .fg(GOLD_PRIMARY)
                    .add_modifier(Modifier::BOLD)
            } else {
                Style::default().fg(TEXT_IVORY)
            };
            ListItem::new(format!("  {text}")).style(style)
        })
        .collect();
    frame.render_widget(
        List::new(list_items).block(card_block(
            "Storage, Swap & Boot Options (Space to toggle)",
            true,
        )),
        area,
    );
}

fn render_review(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let plan = app.build_plan();
    let json = serde_json::to_string_pretty(&plan).unwrap_or_else(|e| e.to_string());
    frame.render_widget(
        Paragraph::new(json)
            .block(card_block(
                "InstallPlan JSON Review (Enter to Execute · d toggle Dry-Run)",
                true,
            ))
            .wrap(Wrap { trim: false }),
        area,
    );
}

fn render_execute(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let rows = Layout::default()
        .direction(Direction::Vertical)
        .constraints([Constraint::Length(3), Constraint::Min(6)])
        .split(area);

    let label = if let Some(err) = &app.execution_failed {
        format!("FAILED: {err}")
    } else if app.execution_done {
        if app.dry_run {
            "DRY-RUN COMPLETE (10/10 stages simulated — press Enter/q to exit)".into()
        } else {
            "INSTALLATION COMPLETE (10/10 stages succeeded — ready to reboot)".into()
        }
    } else {
        format!("Installing... {}%", app.execution_progress_pct)
    };

    let gauge_col = if app.execution_failed.is_some() {
        STATUS_DANGER
    } else if app.execution_done {
        STATUS_OK
    } else {
        GOLD_PRIMARY
    };
    let gauge = Gauge::default()
        .block(card_block("10-Stage Execution Progress", true))
        .gauge_style(Style::default().fg(gauge_col).bg(BG_OBSIDIAN))
        .percent(app.execution_progress_pct)
        .label(label);
    frame.render_widget(gauge, rows[0]);

    let log_text = app.execution_logs.join("\n");
    frame.render_widget(
        Paragraph::new(log_text)
            .block(card_block("Live Execution Log (↑/↓ scroll)", false))
            .scroll((app.log_scroll, 0))
            .wrap(Wrap { trim: false }),
        rows[1],
    );
}

fn render_footer(frame: &mut Frame, area: Rect, app: &InstallerApp) {
    let text = if let Some(banner) = &app.status_banner {
        Line::from(Span::styled(
            format!("  ! {banner}"),
            Style::default()
                .fg(STATUS_DANGER)
                .add_modifier(Modifier::BOLD),
        ))
    } else {
        Line::from(Span::styled(
            "  [↑/↓] Navigate  [Tab] Next Field  [Space] Toggle  [Enter] Confirm  [Esc] Back  [Ctrl+C] Quit",
            Style::default().fg(TEXT_MUTED),
        ))
    };
    frame.render_widget(
        Paragraph::new(text).block(card_block("Controls", false)),
        area,
    );
}
