use std::path::PathBuf;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::config_gen::{
    render_cachyos_mirrorlist, render_cachyos_pacman_snippet, render_hardware_hyprland_conf,
    render_hardware_hyprland_lua, render_hardware_system_env, render_limine_defaults,
    render_mkinitcpio_conf, render_nuka_mirrorlist, render_nuka_pacman_snippet,
    render_zram_generator_conf,
};
use crate::plan::{
    BTRFS_MOUNT_OPTS, EncryptionConfig, InstallPlan, KernelSelection, PartitionMode,
    RECOMMENDED_MIN_REUSED_ESP_MIB, canonical_btrfs_subvolumes, partition_device_path,
};

/// Canonical 10 deterministic installation stages matching `docs/ARCHITECTURE.md` §4.3.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum InstallStage {
    Stage1Preflight,
    Stage2PartitionGpt,
    Stage3Luks2Encrypt,
    Stage4BtrfsSubvolumes,
    Stage5Pacstrap,
    Stage6FstabAndBaseConfig,
    Stage7UserAndDotfiles,
    Stage8InitramfsPlymouthLimine,
    Stage9SnapperAndServices,
    Stage10VerifyAndUnmount,
}

impl InstallStage {
    #[must_use]
    pub const fn title(self) -> &'static str {
        match self {
            Self::Stage1Preflight => "Stage 1: Pre-flight Guard & Time Sync",
            Self::Stage2PartitionGpt => "Stage 2: GPT Partitioning (2 GiB ESP + Root)",
            Self::Stage3Luks2Encrypt => "Stage 3: Optional LUKS2 Disk Encryption",
            Self::Stage4BtrfsSubvolumes => "Stage 4: Btrfs Formatting & 5 Flat Subvolumes",
            Self::Stage5Pacstrap => "Stage 5: Pacstrap Base + Dynamic Hardware Plan",
            Self::Stage6FstabAndBaseConfig => "Stage 6: fstab, Locale, Hostname & ZRAM",
            Self::Stage7UserAndDotfiles => "Stage 7: User Account, Groups & OOBE Marker",
            Self::Stage8InitramfsPlymouthLimine => "Stage 8: mkinitcpio, Plymouth & Limine EFI",
            Self::Stage9SnapperAndServices => "Stage 9: Snapper Baseline & Systemd Services",
            Self::Stage10VerifyAndUnmount => "Stage 10: Final Sanity Verification & Clean Unmount",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CommandSpec {
    pub program: String,
    pub args: Vec<String>,
    pub description: String,
    #[serde(skip_serializing)]
    pub stdin_secret: Option<String>,
}

impl CommandSpec {
    fn new(program: &str, args: &[&str], description: &str) -> Self {
        Self {
            program: program.to_owned(),
            args: args.iter().map(|s| (*s).to_owned()).collect(),
            description: description.to_owned(),
            stdin_secret: None,
        }
    }

    fn with_secret(mut self, secret: impl Into<String>) -> Self {
        self.stdin_secret = Some(secret.into());
        self
    }

    #[must_use]
    pub fn display_command(&self) -> String {
        if self.args.is_empty() {
            self.program.clone()
        } else {
            format!("{} {}", self.program, self.args.join(" "))
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum StageAction {
    RunCommand(CommandSpec),
    WriteFile {
        path: PathBuf,
        content: String,
        description: String,
    },
    ChrootCommand {
        script: String,
        description: String,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct StagePlan {
    pub stage: InstallStage,
    pub actions: Vec<StageAction>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExecutionEvent {
    pub stage: InstallStage,
    pub stage_index: usize,
    pub total_stages: usize,
    pub message: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExecutionReport {
    pub dry_run: bool,
    pub stages_completed: usize,
    pub log_lines: Vec<String>,
}

/// Compile a validated `InstallPlan` into all 10 deterministic stages with exact commands & files.
pub fn build_execution_plan(plan: &InstallPlan) -> NukaResult<Vec<StagePlan>> {
    plan.validate()?;

    let disk = plan.target_disk.to_string_lossy().into_owned();
    let (esp_part, root_part, home_part, format_efi) = match &plan.partition_mode {
        PartitionMode::WipeAndInstall => (
            partition_device_path(&plan.target_disk, 1),
            partition_device_path(&plan.target_disk, 2),
            None,
            true,
        ),
        PartitionMode::ReuseEfiAndFreeSpace { efi_partition } => (
            efi_partition.as_ref().map_or_else(
                || partition_device_path(&plan.target_disk, 1),
                |p| p.to_string_lossy().into_owned(),
            ),
            // Dual-boot free-space mode creates a brand-new GPT partition labeled NUKA_ROOT
            // in unallocated space and NEVER touches existing partition #2 (e.g. Windows MSR/C:).
            "/dev/disk/by-partlabel/NUKA_ROOT".to_owned(),
            None,
            false,
        ),
        PartitionMode::CustomPartitions {
            efi_partition,
            root_partition,
            home_partition,
            format_efi,
        } => (
            efi_partition.to_string_lossy().into_owned(),
            root_partition.to_string_lossy().into_owned(),
            home_partition
                .as_ref()
                .map(|p| p.to_string_lossy().into_owned()),
            *format_efi,
        ),
    };
    let root_block = if plan.encryption.is_encrypted() {
        "/dev/mapper/cryptroot".to_owned()
    } else {
        root_part.clone()
    };

    let stages = vec![
        build_stage1(),
        build_stage2(plan, &disk),
        build_stage3(plan, &root_part),
        build_stage4(
            plan,
            &esp_part,
            &root_block,
            home_part.as_deref(),
            format_efi,
        ),
        build_stage5(plan),
        build_stage6(plan),
        build_stage7(plan, home_part.is_some()),
        build_stage8(plan, &disk, &esp_part, &root_part, format_efi),
        build_stage9(plan),
        build_stage10(plan),
    ];
    Ok(stages)
}

fn build_stage1() -> StagePlan {
    StagePlan {
        stage: InstallStage::Stage1Preflight,
        actions: vec![
            StageAction::RunCommand(CommandSpec::new(
                "timedatectl",
                &["set-ntp", "true"],
                "Synchronize system clock via NTP",
            )),
            StageAction::RunCommand(CommandSpec::new(
                "test",
                &["-d", "/sys/firmware/efi/efivars"],
                "Assert UEFI boot mode is active",
            )),
        ],
    }
}

#[allow(clippy::too_many_lines)]
fn build_stage2(plan: &InstallPlan, disk: &str) -> StagePlan {
    let mut actions = Vec::new();
    match &plan.partition_mode {
        PartitionMode::WipeAndInstall => {
            let root_code = if plan.encryption.is_encrypted() {
                "2:8309"
            } else {
                "2:8300"
            };
            let esp_spec = format!("1:0:+{}M", plan.esp_size_mib);
            actions.push(StageAction::RunCommand(CommandSpec::new(
                "wipefs",
                &["-af", disk],
                "Wipe existing filesystem signatures",
            )));
            actions.push(StageAction::RunCommand(CommandSpec::new(
                "sgdisk",
                &[
                    "--zap-all",
                    "-n",
                    &esp_spec,
                    "-t",
                    "1:ef00",
                    "-c",
                    "1:NUKA_ESP",
                    "-n",
                    "2:0:0",
                    "-t",
                    root_code,
                    "-c",
                    "2:NUKA_ROOT",
                    disk,
                ],
                "Create GPT table with 2 GiB ESP and Btrfs root partition",
            )));
            actions.push(StageAction::RunCommand(CommandSpec::new(
                "partprobe",
                &[disk],
                "Reload kernel partition table",
            )));
            actions.push(StageAction::RunCommand(CommandSpec::new(
                "udevadm",
                &["settle", "--timeout=15"],
                "Wait for kernel partition device nodes",
            )));
        }
        PartitionMode::ReuseEfiAndFreeSpace { .. } => {
            let root_type = if plan.encryption.is_encrypted() {
                "8309"
            } else {
                "8300"
            };
            actions.push(StageAction::RunCommand(CommandSpec {
                program: "bash".into(),
                args: vec![
                    "-euo".into(),
                    "pipefail".into(),
                    "-c".into(),
                    "disk=\"$1\"; rtype=\"$2\"; \
                     if [[ -e /dev/disk/by-partlabel/NUKA_ROOT ]]; then \
                       echo 'Refusing dual-boot free-space install: partition labeled NUKA_ROOT already exists' >&2; exit 1; \
                     fi; \
                     before=$(sgdisk -p \"$disk\" | awk '/^[[:space:]]+[0-9]+/{print $1}' | sort -n); \
                     sgdisk --largest-new=0 \"$disk\"; \
                     after=$(sgdisk -p \"$disk\" | awk '/^[[:space:]]+[0-9]+/{print $1}' | sort -n); \
                     new_part=$(comm -13 <(printf '%s\\n' \"$before\") <(printf '%s\\n' \"$after\") | tail -n 1); \
                     if [[ -z \"$new_part\" ]]; then \
                       echo 'Failed to allocate new partition in free space' >&2; exit 1; \
                     fi; \
                     sgdisk -t \"${new_part}:${rtype}\" -c \"${new_part}:NUKA_ROOT\" \"$disk\"; \
                     partprobe \"$disk\"; \
                     udevadm settle --timeout=15; \
                     test -b /dev/disk/by-partlabel/NUKA_ROOT"
                        .into(),
                    "_".into(),
                    disk.to_owned(),
                    root_type.to_owned(),
                ],
                description:
                    "Allocate new NUKA_ROOT GPT partition in largest unallocated free space"
                        .into(),
                stdin_secret: None,
            }));
        }
        PartitionMode::CustomPartitions {
            efi_partition,
            root_partition,
            ..
        } => {
            actions.push(StageAction::RunCommand(CommandSpec::new(
                "lsblk",
                &[
                    "-o",
                    "NAME,SIZE,FSTYPE,PARTLABEL",
                    &efi_partition.to_string_lossy(),
                    &root_partition.to_string_lossy(),
                ],
                "Verify user-selected EFI and root partitions before formatting",
            )));
        }
    }
    StagePlan {
        stage: InstallStage::Stage2PartitionGpt,
        actions,
    }
}

fn build_stage3(plan: &InstallPlan, root_part: &str) -> StagePlan {
    let mut actions = Vec::new();
    if let EncryptionConfig::Luks2 {
        cipher,
        pbkdf,
        passphrase,
    } = &plan.encryption
    {
        actions.push(StageAction::RunCommand(
            CommandSpec::new(
                "cryptsetup",
                &[
                    "luksFormat",
                    "--type",
                    "luks2",
                    "--cipher",
                    cipher,
                    "--key-size",
                    "512",
                    "--hash",
                    "sha512",
                    "--pbkdf",
                    pbkdf,
                    "--batch-mode",
                    "--key-file=-",
                    root_part,
                ],
                "Format root partition with LUKS2 encryption",
            )
            .with_secret(passphrase.clone()),
        ));
        actions.push(StageAction::RunCommand(
            CommandSpec::new(
                "cryptsetup",
                &[
                    "open",
                    "--allow-discards",
                    "--perf-no_read_workqueue",
                    "--perf-no_write_workqueue",
                    "--key-file=-",
                    root_part,
                    "cryptroot",
                ],
                "Unlock LUKS2 container at /dev/mapper/cryptroot",
            )
            .with_secret(passphrase.clone()),
        ));
    }
    StagePlan {
        stage: InstallStage::Stage3Luks2Encrypt,
        actions,
    }
}

#[allow(clippy::too_many_lines)]
fn build_stage4(
    plan: &InstallPlan,
    esp_part: &str,
    root_block: &str,
    home_part: Option<&str>,
    format_efi: bool,
) -> StagePlan {
    let mut actions = Vec::new();
    if format_efi {
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "mkfs.fat",
            &["-F32", "-n", "NUKA_ESP", esp_part],
            "Format EFI System Partition as FAT32",
        )));
    }
    actions.extend([
        StageAction::RunCommand(CommandSpec::new(
            "mkfs.btrfs",
            &["-f", "-L", "NUKA_ROOT", root_block],
            "Format root block device as Btrfs",
        )),
        StageAction::RunCommand(CommandSpec::new(
            "mount",
            &[root_block, "/mnt"],
            "Mount top-level Btrfs volume to create flat subvolumes",
        )),
    ]);

    for sv in canonical_btrfs_subvolumes() {
        if home_part.is_some() && sv.subvol == "@home" {
            continue;
        }
        let target = format!("/mnt/{}", sv.subvol);
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "btrfs",
            &["subvolume", "create", &target],
            sv.purpose,
        )));
    }
    actions.push(StageAction::RunCommand(CommandSpec::new(
        "umount",
        &["/mnt"],
        "Unmount top-level Btrfs volume before subvolume mount",
    )));

    // Mount `@` first, then create directories and mount remaining subvolumes + optional `/home` + `/boot`
    let root_opts = format!("{BTRFS_MOUNT_OPTS},subvol=@");
    actions.push(StageAction::RunCommand(CommandSpec::new(
        "mount",
        &["-o", &root_opts, root_block, "/mnt"],
        "Mount @ subvolume as /mnt",
    )));
    actions.push(StageAction::RunCommand(CommandSpec::new(
        "mkdir",
        &[
            "-p",
            "/mnt/boot",
            "/mnt/home",
            "/mnt/.snapshots",
            "/mnt/var/cache/pacman/pkg",
            "/mnt/var/log",
        ],
        "Create subvolume and ESP mountpoints",
    )));
    for sv in canonical_btrfs_subvolumes().into_iter().skip(1) {
        if home_part.is_some() && sv.subvol == "@home" {
            continue;
        }
        let opts = format!("{BTRFS_MOUNT_OPTS},subvol={}", sv.subvol);
        let dest = format!("/mnt{}", sv.mountpoint);
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "mount",
            &["-o", &opts, root_block, &dest],
            sv.purpose,
        )));
    }
    if let Some(hp) = home_part {
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "mount",
            &[hp, "/mnt/home"],
            "Mount user-selected dedicated /home partition",
        )));
    }
    actions.push(StageAction::RunCommand(CommandSpec::new(
        "mount",
        &["-o", "umask=0077", esp_part, "/mnt/boot"],
        "Mount ESP at /mnt/boot with strict 0077 umask",
    )));

    if !format_efi {
        let min_kib = u64::from(RECOMMENDED_MIN_REUSED_ESP_MIB) * 1024;
        let single_kernel_flag = matches!(plan.kernel_selection, KernelSelection::SingleMainOnly);
        let warn_script = format!(
            "avail_kib=$(df -Pk /mnt/boot | awk 'NR==2 {{print $4}}'); \
             avail_mib=$(( ${{avail_kib:-0}} / 1024 )); \
             echo \"[nuka-install] Reused ESP free space: ${{avail_mib}} MiB\"; \
             if [[ \"${{avail_kib:-0}}\" -lt {min_kib} ]]; then \
               echo \"[nuka-install] WARNING: Reused ESP has ${{avail_mib}} MiB free (< {RECOMMENDED_MIN_REUSED_ESP_MIB} MiB recommended for multi-kernel + snapshots).\" >&2; \
               if [[ \"{single_kernel_flag}\" != \"true\" && \"${{avail_kib:-0}}\" -lt 614400 ]]; then \
                 echo \"[nuka-install] ERROR: Reused ESP free space (${{avail_mib}} MiB) is critically low (< 600 MiB). Select single-kernel mode or free space on ESP.\" >&2; exit 1; \
               fi; \
             fi"
        );
        actions.push(StageAction::RunCommand(CommandSpec {
            program: "bash".into(),
            args: vec!["-euo".into(), "pipefail".into(), "-c".into(), warn_script],
            description: "Verify reused EFI System Partition free space before pacstrap".into(),
            stdin_secret: None,
        }));
    }

    StagePlan {
        stage: InstallStage::Stage4BtrfsSubvolumes,
        actions,
    }
}

fn render_mirrorlist_for_country(country: &str) -> String {
    match country.to_ascii_uppercase().as_str() {
        "CN" => [
            "## NukaOS curated Arch Linux mirrors (China — fast CDN first)",
            "Server = https://mirrors.aliyun.com/archlinux/$repo/os/$arch",
            "Server = https://mirrors.ustc.edu.cn/archlinux/$repo/os/$arch",
            "Server = https://mirrors.nju.edu.cn/archlinux/$repo/os/$arch",
            "Server = https://mirrors.tuna.tsinghua.edu.cn/archlinux/$repo/os/$arch",
            "Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch",
            "",
        ]
        .join("\n"),
        "JP" => [
            "## NukaOS curated Arch Linux mirrors (Japan)",
            "Server = https://ftp.jaist.ac.jp/pub/Linux/ArchLinux/$repo/os/$arch",
            "Server = https://ftp.tsukuba.wide.ad.jp/Linux/archlinux/$repo/os/$arch",
            "Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch",
            "",
        ]
        .join("\n"),
        "US" => [
            "## NukaOS curated Arch Linux mirrors (United States)",
            "Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch",
            "Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch",
            "Server = https://mirrors.kernel.org/archlinux/$repo/os/$arch",
            "",
        ]
        .join("\n"),
        "DE" => [
            "## NukaOS curated Arch Linux mirrors (Germany)",
            "Server = https://ftp.fau.de/archlinux/$repo/os/$arch",
            "Server = https://mirror.23m.com/archlinux/$repo/os/$arch",
            "Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch",
            "",
        ]
        .join("\n"),
        _ => [
            "## NukaOS curated Arch Linux mirrors (Global)",
            "Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch",
            "Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch",
            "Server = https://ftp.fau.de/archlinux/$repo/os/$arch",
            "",
        ]
        .join("\n"),
    }
}

const BASE_WORKSTATION_PACKAGES: &[&str] = &[
    "base",
    "btrfs-progs",
    "dosfstools",
    "efibootmgr",
    "lvm2",
    "ntfs-3g",
    "exfatprogs",
    "limine",
    "snapper",
    "snap-pac",
    "plymouth",
    "sddm",
    "xorg-server",
    "xorg-xrandr",
    "qt6-declarative",
    "qt6-svg",
    "qt6-wayland",
    "pyside6",
    "python-gobject",
    "hyprland",
    "uwsm",
    "hyprlock",
    "hypridle",
    "hyprsunset",
    "quickshell",
    "libnotify",
    "ghostty",
    "rofi",
    "swaybg",
    "grim",
    "slurp",
    "satty",
    "tesseract",
    "tesseract-data-eng",
    "tesseract-data-chi_sim",
    "poppler",
    "libsecret",
    "gnome-keyring",
    "accountsservice",
    "fprintd",
    "sbctl",
    "socat",
    "udiskie",
    "gvfs",
    "gvfs-mtp",
    "gvfs-smb",
    "gvfs-dnssd",
    "avahi",
    "nss-mdns",
    "cups",
    "bolt",
    "colord",
    "flatpak",
    "fwupd",
    "fuse2",
    "p7zip",
    "github-cli",
    "pacman-contrib",
    "wl-clipboard",
    "wl-clip-persist",
    "cliphist",
    "btop",
    "pipewire",
    "pipewire-pulse",
    "pipewire-alsa",
    "pipewire-jack",
    "wireplumber",
    "gst-plugins-base",
    "gst-plugins-good",
    "pavucontrol-qt",
    "nwg-displays",
    "brightnessctl",
    "xdg-desktop-portal-hyprland",
    "xdg-desktop-portal-gtk",
    "imv",
    "zathura",
    "zathura-pdf-mupdf",
    "gnome-text-editor",
    "nftables",
    "fcitx5",
    "fcitx5-chinese-addons",
    "fcitx5-rime",
    "fcitx5-qt",
    "fcitx5-gtk",
    "fcitx5-configtool",
    "starship",
    "eza",
    "bat",
    "zoxide",
    "ripgrep",
    "fd",
    "inter-font",
    "ttf-jetbrains-mono-nerd",
    "adobe-source-han-sans-cn-fonts",
    "wqy-microhei",
    "noto-fonts-emoji",
    "papirus-icon-theme",
    "fastfetch",
    "zsh",
    "sudo",
    "git",
    "zram-generator",
    "mpv",
    "ffmpeg",
    "qt6-multimedia",
    "qt6-multimedia-ffmpeg",
    "mihomo-bin",
    "zen-browser-bin",
    "orca-bin",
    "nuka-keyring",
    "nuka-branding",
    "nuka-boot-themes",
    "nuka-cli-suite",
    "nuka-dotfiles",
    "nuka-shell",
    "nuka-system-services",
    "nuka-gui-suite",
];

fn build_stage5(plan: &InstallPlan) -> StagePlan {
    let mut pkgs: Vec<String> = BASE_WORKSTATION_PACKAGES
        .iter()
        .map(|s| (*s).to_owned())
        .collect();

    let skip_pkg = |name: &str| match plan.kernel_selection {
        KernelSelection::AllRecommended => false,
        KernelSelection::DualMainAndLts => {
            matches!(name, "linux-cachyos" | "linux-cachyos-headers")
        }
        KernelSelection::SingleMainOnly => matches!(
            name,
            "linux-cachyos" | "linux-cachyos-headers" | "linux-lts" | "linux-lts-headers"
        ),
    };

    for p in &plan.hardware_plan.packages {
        if !skip_pkg(p) && !pkgs.contains(p) {
            pkgs.push(p.clone());
        }
    }

    // When `[cachyos-v3]` is enabled, omit `-K` so pacstrap inherits the live host keyring that
    // already trusts the CachyOS signing key (re-populated cleanly inside chroot in Stage 6).
    let mut args = if plan.hardware_plan.enable_cachyos_v3 {
        vec!["/mnt".to_owned()]
    } else {
        vec!["-K".to_owned(), "/mnt".to_owned()]
    };
    args.extend(pkgs);

    let mirrorlist = render_mirrorlist_for_country(&plan.mirror_country);
    let mut actions = vec![
        StageAction::RunCommand(CommandSpec::new(
            "sh",
            &[
                "-c",
                "if ! pacman-key --list-keys 2>/dev/null | grep -q '@archlinux.org'; then pacman-key --init && pacman-key --populate archlinux; fi",
            ],
            "Ensure live host Arch Linux PGP keyring is initialized before pacstrap",
        )),
        StageAction::WriteFile {
            path: PathBuf::from("/etc/pacman.d/mirrorlist"),
            content: mirrorlist,
            description: format!(
                "Configure fast {} Arch Linux mirrorlist before pacstrap",
                plan.mirror_country
            ),
        },
    ];

    if plan.hardware_plan.enable_cachyos_v3 {
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/etc/pacman.d/cachyos-v3-mirrorlist"),
            content: render_cachyos_mirrorlist(&plan.mirror_country, true),
            description: "Write CachyOS x86-64-v3 mirrorlist (strictly no v4)".into(),
        });
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/etc/pacman.d/cachyos-mirrorlist"),
            content: render_cachyos_mirrorlist(&plan.mirror_country, false),
            description: "Write CachyOS base mirrorlist".into(),
        });
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/etc/pacman.d/nuka-cachyos-v3.conf"),
            content: render_cachyos_pacman_snippet().to_owned(),
            description: "Write CachyOS x86-64-v3 pacman include snippet".into(),
        });
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "bash",
            &[
                "-euo",
                "pipefail",
                "-c",
                "pacman-key --recv-keys F3B607488DB35A47 --keyserver keyserver.ubuntu.com \
                   || pacman-key --recv-keys F3B607488DB35A47 --keyserver hkps://keys.openpgp.org; \
                 pacman-key --lsign-key F3B607488DB35A47; \
                 sed -i 's/^Architecture = .*/Architecture = x86_64 x86_64_v3/' /etc/pacman.conf; \
                 grep -q 'nuka-cachyos-v3.conf' /etc/pacman.conf || sed -i '/^\\[core\\]/i Include = /etc/pacman.d/nuka-cachyos-v3.conf\\n' /etc/pacman.conf",
            ],
            "Trust CachyOS signing key, set Architecture=x86_64 x86_64_v3, and enable [cachyos-v3]",
        )));
    }

    actions.push(StageAction::RunCommand(CommandSpec {
        program: "pacstrap".into(),
        args,
        description: "Install NukaOS base, boot stack, and resolved hardware packages".into(),
        stdin_secret: None,
    }));

    StagePlan {
        stage: InstallStage::Stage5Pacstrap,
        actions,
    }
}

#[allow(clippy::too_many_lines)]
fn build_stage6(plan: &InstallPlan) -> StagePlan {
    let mut actions = vec![
        StageAction::RunCommand(CommandSpec::new(
            "sh",
            &[
                "-c",
                // Strip pinned `subvolid=` tokens so Snapper / `limine-snapper-restore` rollbacks
                // always mount the active `@` subvolume name rather than an obsolete subvolid.
                "genfstab -U /mnt | sed -E 's/subvolid=[0-9]+,//g; s/,subvolid=[0-9]+//g' >> /mnt/etc/fstab",
            ],
            "Generate persistent UUID fstab (subvolid-free for Snapper rollback safety)",
        )),
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/hostname"),
            content: format!("{}\n", plan.hostname),
            description: "Write system hostname".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/hosts"),
            content: format!(
                "127.0.0.1 localhost\n::1 localhost\n127.0.1.1 {0}.localdomain {0}\n",
                plan.hostname
            ),
            description: "Write /etc/hosts".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/locale.conf"),
            content: format!("LANG={}\n", plan.locale),
            description: "Write system locale".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/vconsole.conf"),
            content: "KEYMAP=us\n".into(),
            description: "Write virtual console keymap for sd-vconsole initramfs hook".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/mirrorlist"),
            content: render_mirrorlist_for_country(&plan.mirror_country),
            description: "Persist curated Arch Linux mirrorlist in target system".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/nuka-mirrorlist"),
            content: render_nuka_mirrorlist().to_owned(),
            description: "Persist rolling [nuka] OTA mirrorlist in target system".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/nuka-repo.conf"),
            content: render_nuka_pacman_snippet().to_owned(),
            description: "Persist [nuka] pacman repo include snippet in target system".into(),
        },
        StageAction::ChrootCommand {
            script: "grep -q 'nuka-repo.conf' /etc/pacman.conf || sed -i '/^\\[core\\]/i Include = /etc/pacman.d/nuka-repo.conf\\n' /etc/pacman.conf; \
                     grep -q 'nuka-pacman-xfer' /etc/pacman.conf || sed -i '/^\\[options\\]/a XferCommand = /usr/lib/nuka/nuka-pacman-xfer %u %o' /etc/pacman.conf; \
                     ([[ -s /usr/share/pacman/keyrings/nuka.gpg ]] && pacman-key --populate nuka >/dev/null 2>&1 || true)".into(),
            description: "Activate GPG-verified [nuka] OTA repository, populate nuka-keyring, and enable transparent XferCommand".into(),
        },
        StageAction::ChrootCommand {
            script: format!(
                "ln -sf /usr/share/zoneinfo/{tz} /etc/localtime && hwclock --systohc && \
                 for loc in '{loc}' en_US.UTF-8 zh_CN.UTF-8 zh_TW.UTF-8 ja_JP.UTF-8 ko_KR.UTF-8 de_DE.UTF-8 fr_FR.UTF-8 es_ES.UTF-8; do \
                   sed -i \"s/^#\\(${{loc}}\\)/\\1/\" /etc/locale.gen; \
                 done && locale-gen",
                tz = plan.timezone,
                loc = plan.locale,
            ),
            description:
                "Configure timezone, hardware clock, and generate multi-language UTF-8 locales"
                    .into(),
        },
    ];

    if plan.hardware_plan.enable_cachyos_v3 {
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/cachyos-v3-mirrorlist"),
            content: render_cachyos_mirrorlist(&plan.mirror_country, true),
            description: "Persist CachyOS x86-64-v3 mirrorlist in target system".into(),
        });
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/cachyos-mirrorlist"),
            content: render_cachyos_mirrorlist(&plan.mirror_country, false),
            description: "Persist CachyOS base mirrorlist in target system".into(),
        });
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/pacman.d/nuka-cachyos-v3.conf"),
            content: render_cachyos_pacman_snippet().to_owned(),
            description: "Persist CachyOS x86-64-v3 pacman include snippet in target system".into(),
        });
        actions.push(StageAction::ChrootCommand {
            script: "sed -i 's/^Architecture = .*/Architecture = x86_64 x86_64_v3/' /etc/pacman.conf; \
                     grep -q 'nuka-cachyos-v3.conf' /etc/pacman.conf || sed -i '/^\\[core\\]/i Include = /etc/pacman.d/nuka-cachyos-v3.conf\\n' /etc/pacman.conf; \
                     (pacman-key --populate archlinux cachyos >/dev/null 2>&1 || true)"
                .into(),
            description: "Activate [cachyos-v3] repo, Architecture=x86_64 x86_64_v3, and populate cachyos keyring in target system"
                .into(),
        });
    }

    if let Some(zram_conf) = render_zram_generator_conf(plan) {
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/systemd/zram-generator.conf"),
            content: zram_conf,
            description: "Configure zstd ZRAM swap".into(),
        });
    }

    // Issue #4: Append optional non-formatted additional data disks to /etc/fstab with mandatory
    // `nofail,x-systemd.device-timeout=5s` so unplugging a secondary drive never stalls boot.
    for em in &plan.extra_mounts {
        let dev = em.device.to_string_lossy();
        let target_dir = format!("/mnt{}", em.mountpoint);
        let merged_opts = merge_extra_mount_options(&em.options);
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "mkdir",
            &["-p", &target_dir],
            &format!(
                "Create mountpoint for preserved data volume {}",
                em.mountpoint
            ),
        )));
        actions.push(StageAction::RunCommand(CommandSpec {
            program: "bash".into(),
            args: vec![
                "-euo".into(),
                "pipefail".into(),
                "-c".into(),
                "dev=\"$1\"; mp=\"$2\"; fstype=\"$3\"; opts=\"$4\"; \
                 uuid=$(blkid -s UUID -o value \"$dev\" 2>/dev/null || true); \
                 spec=\"${uuid:+UUID=$uuid}\"; spec=\"${spec:-$dev}\"; \
                 printf '\\n# NukaOS preserved data volume (%s)\\n%s %s %s %s 0 0\\n' \"$dev\" \"$spec\" \"$mp\" \"$fstype\" \"$opts\" >> /mnt/etc/fstab"
                    .to_owned(),
                "_".into(),
                dev.into_owned(),
                em.mountpoint.clone(),
                em.fstype.clone(),
                merged_opts,
            ],
            description: format!(
                "Add preserved data volume {} -> {} (nofail) to /etc/fstab",
                em.device.display(),
                em.mountpoint
            ),
            stdin_secret: None,
        }));
    }

    StagePlan {
        stage: InstallStage::Stage6FstabAndBaseConfig,
        actions,
    }
}

fn merge_extra_mount_options(extra: &str) -> String {
    let mut parts: Vec<String> = extra
        .split(',')
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    if parts.is_empty() {
        parts.push("defaults".into());
    }
    if !parts.iter().any(|p| p == "nofail") {
        parts.push("nofail".into());
    }
    if !parts
        .iter()
        .any(|p| p.starts_with("x-systemd.device-timeout="))
    {
        parts.push("x-systemd.device-timeout=5s".into());
    }
    parts.join(",")
}

#[allow(clippy::too_many_lines)]
fn build_stage7(plan: &InstallPlan, reusing_home_partition: bool) -> StagePlan {
    let mut group_list = plan.user.groups.clone();
    for required in ["render", "nuka-proxy"] {
        if !group_list.iter().any(|g| g == required) {
            group_list.push(required.to_owned());
        }
    }
    if plan.hardware_plan.packages.contains("docker") && !group_list.iter().any(|g| g == "docker") {
        group_list.push("docker".to_owned());
    }
    let groups = group_list.join(",");
    let hw_hypr = render_hardware_hyprland_conf(plan);
    let hw_hypr_lua = render_hardware_hyprland_lua(plan);
    let mut actions = vec![
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/sudoers.d/10-wheel"),
            content: "%wheel ALL=(ALL:ALL) ALL\n".into(),
            description: "Grant wheel group standard password-verified sudo".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/skel/.config/hypr/generated/hardware.conf"),
            content: hw_hypr,
            description: "Write dynamically resolved Hyprland hardware environment (legacy)".into(),
        },
        StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/skel/.config/hypr/generated/hardware.lua"),
            content: hw_hypr_lua,
            description: "Write dynamically resolved Hyprland 0.57+ Lua hardware environment"
                .into(),
        },
    ];
    if let Some(sys_env) = render_hardware_system_env(plan) {
        actions.push(StageAction::WriteFile {
            path: PathBuf::from("/mnt/etc/environment.d/50-nuka-hardware.conf"),
            content: sys_env,
            description:
                "Persist pre-compositor hardware environment drop-in (VM software EGL / NVIDIA)"
                    .into(),
        });
    }
    let docker_group_cmd = if plan.hardware_plan.packages.contains("docker") {
        "groupadd -f docker && "
    } else {
        ""
    };
    let home_setup_script = if reusing_home_partition {
        // Issue #4: When reusing an existing /home partition with pre-existing data, avoid
        // violent recursive `chown -R /home/{user}` (which can break permissions or hang on huge
        // dataset/container dirs); back up conflicting NukaOS config dirs and chown only NukaOS paths.
        format!(
            "chmod 440 /etc/sudoers.d/10-wheel && \
             groupadd -f nuka-proxy && {docker_group_cmd}\
             if [[ -d /home/{user} && -n \"$(ls -A /home/{user} 2>/dev/null)\" ]]; then \
               useradd -M -d /home/{user} -G {groups} -s /usr/bin/zsh {user}; \
               bkp=\"/home/{user}/.local/state/nuka/pre-install-backup-$(date +%Y%m%d%H%M%S)\"; \
               mkdir -p \"$bkp\" /home/{user}/.config /home/{user}/.local/state/nuka; \
               for cfg in hypr quickshell nuka gtk-3.0 gtk-4.0; do \
                 if [[ -e \"/home/{user}/.config/$cfg\" ]]; then cp -a \"/home/{user}/.config/$cfg\" \"$bkp/\"; fi; \
               done; \
               cp -an /etc/skel/. /home/{user}/ 2>/dev/null || true; \
               touch /home/{user}/.local/state/nuka/oobe.pending; \
               nuka-theme apply --mode dark --no-reload --output-root /home/{user}; \
               chown {user}:{user} /home/{user}; \
               chown -R {user}:{user} /home/{user}/.config /home/{user}/.local/state/nuka; \
               [[ -f /home/{user}/.zshrc ]] && chown {user}:{user} /home/{user}/.zshrc || true; \
             else \
               useradd -m -G {groups} -s /usr/bin/zsh {user}; \
               mkdir -p /home/{user}/.local/state/nuka; \
               touch /home/{user}/.local/state/nuka/oobe.pending; \
               nuka-theme apply --mode dark --no-reload --output-root /home/{user}; \
               chown -R {user}:{user} /home/{user}; \
             fi",
            groups = groups,
            user = plan.user.username,
        )
    } else {
        format!(
            "chmod 440 /etc/sudoers.d/10-wheel && \
             groupadd -f nuka-proxy && {docker_group_cmd}\
             useradd -m -G {groups} -s /usr/bin/zsh {user} && \
             mkdir -p /home/{user}/.local/state/nuka && \
             touch /home/{user}/.local/state/nuka/oobe.pending && \
             nuka-theme apply --mode dark --no-reload --output-root /home/{user} && \
             chown -R {user}:{user} /home/{user}",
            groups = groups,
            user = plan.user.username,
        )
    };
    actions.extend([
        StageAction::ChrootCommand {
            script: home_setup_script,
            description:
                "Create primary user account, pre-compile Obsidian theme, and mark OOBE pending"
                    .into(),
        },
        StageAction::RunCommand(
            CommandSpec::new(
                "arch-chroot",
                &["/mnt", "chpasswd"],
                "Set encrypted password for primary user",
            )
            .with_secret(format!("{}:{}\n", plan.user.username, plan.user.password)),
        ),
    ]);
    StagePlan {
        stage: InstallStage::Stage7UserAndDotfiles,
        actions,
    }
}

fn build_stage8(
    plan: &InstallPlan,
    disk: &str,
    esp_part: &str,
    root_part: &str,
    format_efi: bool,
) -> StagePlan {
    let mkinit = render_mkinitcpio_conf(plan);
    let limine_defaults = render_limine_defaults(plan);
    let extra_params = plan.hardware_plan.kernel_params.join(" ");
    let display = if plan.hardware_plan.hyprland_env.contains_key("NUKA_VM_MODE") {
        "vm"
    } else {
        "native"
    };
    let encrypted_flag = if plan.encryption.is_encrypted() {
        "1"
    } else {
        "0"
    };
    // Issue #4: Only write fallback /boot/EFI/BOOT/BOOTX64.EFI when formatting ESP or when missing,
    // so dual-boot / cross-OS migrations never clobber an existing OS's fallback bootloader.
    let fallback_efi_install = if format_efi {
        "install -Dm644 /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI"
    } else {
        "if [[ ! -f /boot/EFI/BOOT/BOOTX64.EFI ]]; then install -Dm644 /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI; fi"
    };

    StagePlan {
        stage: InstallStage::Stage8InitramfsPlymouthLimine,
        actions: vec![
            StageAction::WriteFile {
                path: PathBuf::from("/mnt/etc/mkinitcpio.conf"),
                content: mkinit,
                description: "Write systemd + Plymouth + Early KMS + sd-btrfs-overlayfs mkinitcpio.conf".into(),
            },
            StageAction::WriteFile {
                path: PathBuf::from("/mnt/etc/default/limine"),
                content: limine_defaults,
                description: "Write /etc/default/limine snapshot sync defaults".into(),
            },
            StageAction::ChrootCommand {
                script: format!(
                    "systemd-machine-id-setup && \
                     if [[ ! -f /usr/lib/initcpio/install/sd-btrfs-overlayfs ]]; then sed -i 's/ sd-btrfs-overlayfs//' /etc/mkinitcpio.conf; fi && \
                     plymouth-set-default-theme -R nuka-gold && \
                     install -Dm644 /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/BOOTX64.EFI && \
                     {fallback_efi_install} && \
                     install -Dm644 /usr/share/nuka/limine/nuka-bg-1920x1080.png /boot/limine/nuka-bg-1920x1080.png && \
                     ESP_PK=$(lsblk -no PKNAME '{esp_part}' 2>/dev/null | head -n 1 || true) && \
                     ESP_PARTN=$(lsblk -no PARTN '{esp_part}' 2>/dev/null | head -n 1 || true) && \
                     ESP_DISK=\"${{ESP_PK:+/dev/$ESP_PK}}\" && ESP_DISK=\"${{ESP_DISK:-{disk}}}\" && \
                     ESP_PARTN=\"${{ESP_PARTN:-1}}\" && \
                     efibootmgr --create --disk \"$ESP_DISK\" --part \"$ESP_PARTN\" --label 'NukaOS (Limine)' --loader '\\EFI\\limine\\BOOTX64.EFI' --unicode && \
                     /usr/lib/nuka/generate-limine-conf.sh '{root_part}' '{encrypted_flag}' '{extra_params}' '{display}'",
                ),
                description: "Build initramfs, install Limine EFI + Obsidian Glass theme, and register UEFI boot entry".into(),
            },
        ],
    }
}

fn build_stage9(plan: &InstallPlan) -> StagePlan {
    let mut services = vec![
        "sddm".to_owned(),
        "NetworkManager".to_owned(),
        "bluetooth".to_owned(),
        "power-profiles-daemon".to_owned(),
        "nftables".to_owned(),
        "systemd-oomd".to_owned(),
        "systemd-timesyncd".to_owned(),
        "fstrim.timer".to_owned(),
        "btrfs-scrub@-.timer".to_owned(),
        "avahi-daemon".to_owned(),
        "cups.socket".to_owned(),
        "bolt".to_owned(),
        "nuka-guardd".to_owned(),
        "nuka-battery-limit".to_owned(),
        "nuka-mihomo".to_owned(),
    ];
    for svc in &plan.hardware_plan.systemd_services {
        if !services.contains(svc) {
            services.push(svc.clone());
        }
    }
    let svc_list = services.join(" ");

    let cdi_setup = if plan
        .hardware_plan
        .packages
        .contains("nvidia-container-toolkit")
    {
        "(command -v nvidia-ctk >/dev/null 2>&1 && mkdir -p /etc/cdi && nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml || true) && "
    } else {
        ""
    };
    let country = &plan.mirror_country;

    StagePlan {
        stage: InstallStage::Stage9SnapperAndServices,
        actions: vec![
            StageAction::ChrootCommand {
                script: format!(
                    "umount /.snapshots || true; rm -rf /.snapshots && \
                     snapper --no-dbus -c root create-config / && \
                     btrfs subvolume delete /.snapshots || true; \
                     mkdir -p /.snapshots && mount -a && chmod 750 /.snapshots && \
                     sed -i 's/^TIMELINE_CREATE=.*/TIMELINE_CREATE=\"no\"/' /etc/snapper/configs/root && \
                     sed -i 's/^TIMELINE_CLEANUP=.*/TIMELINE_CLEANUP=\"no\"/' /etc/snapper/configs/root && \
                     sed -i 's/^NUMBER_LIMIT=.*/NUMBER_LIMIT=\"15\"/' /etc/snapper/configs/root && \
                     sed -i 's/^NUMBER_LIMIT_IMPORTANT=.*/NUMBER_LIMIT_IMPORTANT=\"10\"/' /etc/snapper/configs/root && \
                     sed -i 's/^SPACE_LIMIT=.*/SPACE_LIMIT=\"0.35\"/' /etc/snapper/configs/root && \
                     mkdir -p /etc/nuka/proxy && chown root:nuka-proxy /etc/nuka/proxy && chmod 750 /etc/nuka/proxy && \
                     (command -v nuka-proxy >/dev/null 2>&1 && nuka-proxy compile --policy /etc/nuka/proxy/policy.toml --output /etc/nuka/proxy/runtime.yaml && chown root:nuka-proxy /etc/nuka/proxy/runtime.yaml && chmod 640 /etc/nuka/proxy/runtime.yaml || true) && \
                     (grep -q 'mdns_minimal' /etc/nsswitch.conf || sed -i 's/^hosts:.*/hosts: mymachines mdns_minimal [NOTFOUND=return] resolve [!UNAVAIL=return] files myhostname dns/' /etc/nsswitch.conf) && \
                     (command -v nuka-flatpak-setup >/dev/null 2>&1 && nuka-flatpak-setup --country '{country}' || true) && \
                     {cdi_setup}\
                     snapper --no-dbus -c root create -d 'baseline-fresh-install' --userdata 'important=yes' && \
                     (command -v limine-snapper-sync >/dev/null 2>&1 && limine-snapper-sync && systemctl enable limine-snapper-sync.service || true) && \
                     systemctl enable {svc_list}",
                ),
                description: "Initialize flat @snapshots Snapper config, compile baseline proxy config, create baseline snapshot, and enable services".into(),
            },
        ],
    }
}

fn build_stage10(plan: &InstallPlan) -> StagePlan {
    let mut actions = vec![
        StageAction::ChrootCommand {
            script: "grep -q '^ID=nukaos$' /etc/os-release && test -f /boot/limine.conf && test -f /boot/EFI/limine/BOOTX64.EFI".into(),
            description: "Verify NukaOS branding, Limine EFI binary, and bootloader configuration".into(),
        },
        StageAction::RunCommand(CommandSpec::new(
            "umount",
            &["-R", "/mnt"],
            "Recursively unmount target filesystems",
        )),
    ];
    if plan.encryption.is_encrypted() {
        actions.push(StageAction::RunCommand(CommandSpec::new(
            "cryptsetup",
            &["close", "cryptroot"],
            "Safely close LUKS2 container",
        )));
    }
    StagePlan {
        stage: InstallStage::Stage10VerifyAndUnmount,
        actions,
    }
}

/// Execute (or simulate in `--dry-run`) all 10 deterministic installation stages.
pub fn execute_plan<F>(plan: &InstallPlan, mut on_event: F) -> NukaResult<ExecutionReport>
where
    F: FnMut(ExecutionEvent),
{
    let stages = build_execution_plan(plan)?;
    let total_stages = stages.len();
    let mut log_lines = Vec::new();

    for (idx, stage_plan) in stages.iter().enumerate() {
        let header = format!(
            "[{}/{}] {}",
            idx + 1,
            total_stages,
            stage_plan.stage.title()
        );
        log_lines.push(header.clone());
        on_event(ExecutionEvent {
            stage: stage_plan.stage,
            stage_index: idx + 1,
            total_stages,
            message: header,
        });

        for action in &stage_plan.actions {
            let line = match action {
                StageAction::RunCommand(cmd) => {
                    format!("  $ {}  # {}", cmd.display_command(), cmd.description)
                }
                StageAction::WriteFile {
                    path, description, ..
                } => format!("  [write] {}  # {description}", path.display()),
                StageAction::ChrootCommand {
                    script,
                    description,
                } => format!("  [chroot] {description} :: {script}"),
            };
            log_lines.push(line.clone());
            on_event(ExecutionEvent {
                stage: stage_plan.stage,
                stage_index: idx + 1,
                total_stages,
                message: line,
            });

            if !plan.dry_run {
                run_live_action(action, |child_line| {
                    log_lines.push(child_line.clone());
                    on_event(ExecutionEvent {
                        stage: stage_plan.stage,
                        stage_index: idx + 1,
                        total_stages,
                        message: child_line,
                    });
                })?;
            }
        }
    }

    Ok(ExecutionReport {
        dry_run: plan.dry_run,
        stages_completed: total_stages,
        log_lines,
    })
}

#[cfg(target_os = "linux")]
fn run_streaming_child<F>(
    mut proc_cmd: std::process::Command,
    stdin_secret: Option<&str>,
    label: &str,
    on_line: &mut F,
) -> NukaResult<()>
where
    F: FnMut(String),
{
    use std::io::{BufRead, BufReader, Write};
    use std::process::Stdio;
    use std::sync::mpsc;

    proc_cmd.stdout(Stdio::piped()).stderr(Stdio::piped());
    if stdin_secret.is_some() {
        proc_cmd.stdin(Stdio::piped());
    } else {
        proc_cmd.stdin(Stdio::null());
    }

    let mut child = proc_cmd.spawn()?;
    if let (Some(secret), Some(mut stdin)) = (stdin_secret, child.stdin.take())
        && let Err(err) = stdin.write_all(secret.as_bytes())
    {
        drop(stdin);
        let _ = child.kill();
        let _ = child.wait();
        return Err(err.into());
    }

    let (tx, rx) = mpsc::channel::<String>();
    let mut handles = Vec::new();

    if let Some(stdout) = child.stdout.take() {
        let tx_out = tx.clone();
        handles.push(std::thread::spawn(move || {
            let reader = BufReader::new(stdout);
            for line in reader.lines().map_while(Result::ok) {
                let trimmed = line.trim();
                if !trimmed.is_empty() {
                    let _ = tx_out.send(format!("    {trimmed}"));
                }
            }
        }));
    }
    if let Some(stderr) = child.stderr.take() {
        let tx_err = tx.clone();
        handles.push(std::thread::spawn(move || {
            let reader = BufReader::new(stderr);
            for line in reader.lines().map_while(Result::ok) {
                let trimmed = line.trim();
                if !trimmed.is_empty() {
                    let _ = tx_err.send(format!("    [stderr] {trimmed}"));
                }
            }
        }));
    }
    drop(tx);

    for line in rx {
        on_line(line);
    }
    for h in handles {
        let _ = h.join();
    }

    let status = child.wait()?;
    if !status.success() {
        return Err(NukaError::Io(format!(
            "command '{label}' exited with status {status}"
        )));
    }
    Ok(())
}

#[cfg(target_os = "linux")]
fn run_live_action<F>(action: &StageAction, mut on_line: F) -> NukaResult<()>
where
    F: FnMut(String),
{
    use std::fs;
    use std::process::Command;

    match action {
        StageAction::WriteFile { path, content, .. } => {
            if let Some(parent) = path.parent() {
                fs::create_dir_all(parent)?;
            }
            fs::write(path, content)?;
            Ok(())
        }
        StageAction::RunCommand(cmd) => {
            let mut proc_cmd = Command::new(&cmd.program);
            proc_cmd.args(&cmd.args);
            run_streaming_child(
                proc_cmd,
                cmd.stdin_secret.as_deref(),
                &cmd.display_command(),
                &mut on_line,
            )
        }
        StageAction::ChrootCommand {
            script,
            description,
        } => {
            let mut proc_cmd = Command::new("arch-chroot");
            proc_cmd.args(["/mnt", "/bin/bash", "-euo", "pipefail", "-c", script]);
            run_streaming_child(proc_cmd, None, description, &mut on_line)
        }
    }
}

#[cfg(not(target_os = "linux"))]
fn run_live_action<F>(_action: &StageAction, _on_line: F) -> NukaResult<()>
where
    F: FnMut(String),
{
    Err(NukaError::PermissionDenied(
        "live installation execution is only supported on Linux ISO (use --dry-run on Windows/macOS)".into(),
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::plan::{SwapConfig, UserSpec};
    use nuka_core::{
        CpuIsaLevel, CpuVendor, GpuDevice, GpuVendor, HostHardwareProbe, HypervisorKind,
        QuirksRegistry, resolve_hardware_plan,
    };

    fn make_plan(disk: &str, encrypted: bool) -> InstallPlan {
        let probe = HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            cpu_family: Some(6),
            cpu_model: Some(0xB7),
            cpu_model_name: "Intel(R) Core(TM) i7-14700K".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Vmware,
                pci_vendor_id: "0x15ad".into(),
                pci_device_id: "0x0405".into(),
                kernel_driver: Some("vmwgfx".into()),
                is_boot_vga: true,
                detected_via_pci_fallback: false,
            }],
            has_battery: false,
            is_vm: true,
            hypervisor: HypervisorKind::Vmware,
            dmi_vendor: "VMware, Inc.".into(),
            dmi_product: "VMware20,1".into(),
            pci_vendors: std::collections::BTreeSet::new(),
        };
        InstallPlan {
            target_disk: PathBuf::from(disk),
            target_disk_size_bytes: Some(128 * 1024 * 1024 * 1024),
            partition_mode: PartitionMode::WipeAndInstall,
            esp_size_mib: 2048,
            encryption: if encrypted {
                EncryptionConfig::luks2_default("test-passphrase")
            } else {
                EncryptionConfig::None
            },
            swap: SwapConfig::default(),
            hostname: "nuka-vm".into(),
            timezone: "Asia/Shanghai".into(),
            locale: "en_US.UTF-8".into(),
            mirror_country: "CN".into(),
            user: UserSpec {
                username: "uka".into(),
                password: "password123".into(),
                groups: vec!["wheel".into(), "video".into(), "input".into()],
            },
            hardware_plan: resolve_hardware_plan(&probe, &QuirksRegistry::empty(), &[]),
            enable_limine_snapper_overlay: true,
            extra_mounts: Vec::new(),
            kernel_selection: KernelSelection::AllRecommended,
            dry_run: true,
        }
    }

    #[test]
    fn dry_run_executes_all_10_stages_without_leaking_secrets() {
        let plan = make_plan("/dev/nvme0n1", true);
        let mut events = Vec::new();
        let report = execute_plan(&plan, |ev| events.push(ev)).expect("dry run");
        assert_eq!(report.stages_completed, 10);
        assert!(report.dry_run);
        assert!(report.log_lines.iter().any(|l| l.contains("open-vm-tools")));
        assert!(report.log_lines.iter().any(|l| l.contains("vulkan-swrast")));
        // Passwords and LUKS passphrases must never leak into logs or serialized JSON
        assert!(
            !report
                .log_lines
                .iter()
                .any(|l| l.contains("test-passphrase"))
        );
        assert!(!report.log_lines.iter().any(|l| l.contains("password123")));
        let plan_json = serde_json::to_string(&plan).expect("serialize plan");
        assert!(!plan_json.contains("test-passphrase"));
        assert!(!plan_json.contains("password123"));
    }

    #[test]
    fn refuses_loop_and_undersized_disks() {
        let loop_plan = make_plan("/dev/loop0", false);
        assert!(matches!(
            build_execution_plan(&loop_plan),
            Err(NukaError::ValidationFailed(_))
        ));

        let mut tiny_plan = make_plan("/dev/sda", false);
        tiny_plan.target_disk_size_bytes = Some(16 * 1024 * 1024 * 1024);
        assert!(matches!(
            build_execution_plan(&tiny_plan),
            Err(NukaError::ValidationFailed(_))
        ));
    }

    #[test]
    fn custom_partitions_preserve_efi_fallback_home_data_and_extra_mounts() {
        let mut plan = make_plan("/dev/nvme0n1", false);
        plan.partition_mode = PartitionMode::CustomPartitions {
            efi_partition: PathBuf::from("/dev/nvme0n1p1"),
            root_partition: PathBuf::from("/dev/nvme0n1p3"),
            home_partition: Some(PathBuf::from("/dev/nvme0n1p4")),
            format_efi: false,
        };
        plan.kernel_selection = KernelSelection::SingleMainOnly;
        plan.extra_mounts = vec![crate::plan::ExtraMountSpec {
            device: PathBuf::from("/dev/mapper/ubuntu--vg-data"),
            mountpoint: "/mnt/data".into(),
            fstype: "ext4".into(),
            options: "defaults".into(),
        }];
        let stages = build_execution_plan(&plan).expect("build custom plan");
        let report = execute_plan(&plan, |_| {}).expect("dry run");
        let joined = report.log_lines.join("\n");
        // Must include lvm2 / ntfs-3g / exfatprogs
        assert!(joined.contains("lvm2"));
        assert!(joined.contains("ntfs-3g"));
        assert!(joined.contains("exfatprogs"));
        // Must preserve existing BOOTX64.EFI when format_efi == false
        assert!(joined.contains("if [[ ! -f /boot/EFI/BOOT/BOOTX64.EFI ]]"));
        // Must preserve existing /home data without unconditional recursive chown on huge /home
        assert!(joined.contains("pre-install-backup-"));
        // Must include nofail + x-systemd.device-timeout=5s for extra data mounts
        assert!(joined.contains("nofail,x-systemd.device-timeout=5s"));
        // Single-kernel mode omits linux-lts
        let pacstrap_stage = &stages[4];
        let pacstrap_line = format!("{pacstrap_stage:?}");
        assert!(!pacstrap_line.contains("linux-lts"));
    }
}
