use std::path::PathBuf;

use nuka_core::{HardwarePlan, NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Recommended default EFI System Partition size (2 GiB: accommodates dual kernels + snapshots).
pub const DEFAULT_ESP_MIB: u32 = 2048;

/// Minimum allowed target disk size (40 GiB).
pub const MIN_DISK_BYTES: u64 = 40 * 1024 * 1024 * 1024;

/// Recommended minimum free space on a reused EFI System Partition when installing all kernels (1.5 GiB).
pub const RECOMMENDED_MIN_REUSED_ESP_MIB: u32 = 1536;

/// Standard Btrfs mount options shared across all NukaOS subvolumes.
pub const BTRFS_MOUNT_OPTS: &str = "rw,noatime,compress=zstd:1,ssd,discard=async,space_cache=v2";

/// Kernel set to install (allows trimming to dual or single kernel on tight reused ESPs < 1.5 GiB).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum KernelSelection {
    /// Install all resolved kernels (`linux-cachyos` if enabled + `linux` + `linux-lts`).
    #[default]
    AllRecommended,
    /// Install `linux` + `linux-lts` (omits `linux-cachyos` to save ESP space).
    DualMainAndLts,
    /// Install only the primary `linux` kernel (for tight reused ESPs <= 1 GiB).
    SingleMainOnly,
}

fn default_fs_auto() -> String {
    "auto".to_owned()
}

/// Optional existing data partition/volume (ext4/btrfs/LVM/NTFS/exFAT) auto-mounted without formatting.
/// Always written to `/etc/fstab` with `nofail,x-systemd.device-timeout=5s` so unplugging never blocks boot.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ExtraMountSpec {
    pub device: PathBuf,
    pub mountpoint: String,
    #[serde(default = "default_fs_auto")]
    pub fstype: String,
    #[serde(default)]
    pub options: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "mode", rename_all = "kebab-case")]
pub enum PartitionMode {
    /// Wipe target disk cleanly with GPT + ESP + Btrfs root.
    WipeAndInstall,
    /// Dual-boot mode: reuse existing EFI partition and install into unallocated space.
    ReuseEfiAndFreeSpace { efi_partition: Option<PathBuf> },
    /// User-selected explicit partitions (arbitrary drive/partition layout).
    CustomPartitions {
        efi_partition: PathBuf,
        root_partition: PathBuf,
        home_partition: Option<PathBuf>,
        format_efi: bool,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "type", rename_all = "kebab-case")]
pub enum EncryptionConfig {
    None,
    Luks2 {
        cipher: String,
        pbkdf: String,
        /// Passphrase held in memory only for execution; never persisted to disk logs.
        #[serde(skip_serializing, default)]
        passphrase: String,
    },
}

impl EncryptionConfig {
    #[must_use]
    pub fn luks2_default(passphrase: impl Into<String>) -> Self {
        Self::Luks2 {
            cipher: "aes-xts-plain64".into(),
            pbkdf: "argon2id".into(),
            passphrase: passphrase.into(),
        }
    }

    #[must_use]
    pub const fn is_encrypted(&self) -> bool {
        matches!(self, Self::Luks2 { .. })
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "type", rename_all = "kebab-case")]
pub enum SwapConfig {
    None,
    Zram { fraction: f32, max_mib: u32 },
}

impl Default for SwapConfig {
    fn default() -> Self {
        Self::Zram {
            fraction: 0.5,
            max_mib: 16384,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct UserSpec {
    pub username: String,
    /// Cleartext password used transiently with `chpasswd`; never written to plan JSON.
    #[serde(skip_serializing, default)]
    pub password: String,
    pub groups: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PartitionSummary {
    pub name: String,
    pub size_bytes: u64,
    pub fstype: Option<String>,
    pub label: Option<String>,
    #[serde(default)]
    pub free_bytes: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct DiskCandidate {
    pub path: PathBuf,
    pub size_bytes: u64,
    pub model: String,
    pub transport: String,
    pub removable: bool,
    pub is_live_media: bool,
    #[serde(default)]
    pub partitions: Vec<PartitionSummary>,
}

impl DiskCandidate {
    #[must_use]
    pub fn size_gib(&self) -> f64 {
        #[allow(clippy::cast_precision_loss)]
        {
            self.size_bytes as f64 / (1024.0 * 1024.0 * 1024.0)
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct BtrfsSubvolumeSpec {
    pub subvol: &'static str,
    pub mountpoint: &'static str,
    pub purpose: &'static str,
}

/// Canonical 5 flat Btrfs subvolumes aligned with Snapper and `limine-snapper-sync`.
#[must_use]
pub const fn canonical_btrfs_subvolumes() -> [BtrfsSubvolumeSpec; 5] {
    [
        BtrfsSubvolumeSpec {
            subvol: "@",
            mountpoint: "/",
            purpose: "Root filesystem (snapshot & rollback target)",
        },
        BtrfsSubvolumeSpec {
            subvol: "@home",
            mountpoint: "/home",
            purpose: "User personal data preserved across root rollbacks",
        },
        BtrfsSubvolumeSpec {
            subvol: "@snapshots",
            mountpoint: "/.snapshots",
            purpose: "Flat Snapper snapshot store for limine-snapper-sync",
        },
        BtrfsSubvolumeSpec {
            subvol: "@pkg",
            mountpoint: "/var/cache/pacman/pkg",
            purpose: "Pacman package cache excluded from root snapshots",
        },
        BtrfsSubvolumeSpec {
            subvol: "@log",
            mountpoint: "/var/log",
            purpose: "System & AI audit logs preserved across rollbacks",
        },
    ]
}

/// Compute Linux partition block path (`/dev/nvme0n1` -> `/dev/nvme0n1p1`, `/dev/sda` -> `/dev/sda1`).
#[must_use]
pub fn partition_device_path(disk: &std::path::Path, part_num: u8) -> String {
    let raw = disk.to_string_lossy();
    let needs_p = raw.chars().last().is_some_and(|ch| ch.is_ascii_digit());
    if needs_p {
        format!("{raw}p{part_num}")
    } else {
        format!("{raw}{part_num}")
    }
}

/// Complete, serializable installation plan shared between `nuka-installer` TUI and `nuka-install-core`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct InstallPlan {
    pub target_disk: PathBuf,
    pub target_disk_size_bytes: Option<u64>,
    pub partition_mode: PartitionMode,
    pub esp_size_mib: u32,
    pub encryption: EncryptionConfig,
    pub swap: SwapConfig,
    pub hostname: String,
    pub timezone: String,
    pub locale: String,
    pub mirror_country: String,
    pub user: UserSpec,
    pub hardware_plan: HardwarePlan,
    pub enable_limine_snapper_overlay: bool,
    /// Optional existing data disks/LVM/NTFS volumes mounted via fstab (`nofail,x-systemd.device-timeout=5s`).
    #[serde(default)]
    pub extra_mounts: Vec<ExtraMountSpec>,
    /// Optional kernel set trimming for tight reused EFI System Partitions (< 1.5 GiB).
    #[serde(default)]
    pub kernel_selection: KernelSelection,
    pub dry_run: bool,
}

impl InstallPlan {
    /// Validate safety invariants before touching any disk or invoking privileged commands.
    #[allow(clippy::too_many_lines)]
    pub fn validate(&self) -> NukaResult<()> {
        let disk_str = self.target_disk.to_string_lossy();
        validate_block_device_path("target_disk", &disk_str)?;
        if let Some(sz) = self.target_disk_size_bytes
            && sz < MIN_DISK_BYTES
        {
            #[allow(clippy::cast_precision_loss)]
            let gib = sz as f64 / (1024.0 * 1024.0 * 1024.0);
            return Err(NukaError::ValidationFailed(format!(
                "target disk '{disk_str}' ({gib:.1} GiB) is smaller than required 40 GiB minimum"
            )));
        }
        match &self.partition_mode {
            PartitionMode::WipeAndInstall => {}
            PartitionMode::ReuseEfiAndFreeSpace { efi_partition } => {
                if let Some(efi) = efi_partition {
                    validate_block_device_path("efi_partition", &efi.to_string_lossy())?;
                }
            }
            PartitionMode::CustomPartitions {
                efi_partition,
                root_partition,
                home_partition,
                ..
            } => {
                let efi_s = efi_partition.to_string_lossy();
                let root_s = root_partition.to_string_lossy();
                validate_block_device_path("efi_partition", &efi_s)?;
                validate_block_device_path("root_partition", &root_s)?;
                if efi_s == root_s {
                    return Err(NukaError::ValidationFailed(
                        "efi_partition and root_partition must be distinct block devices".into(),
                    ));
                }
                if let Some(home) = home_partition {
                    let home_s = home.to_string_lossy();
                    validate_block_device_path("home_partition", &home_s)?;
                    if home_s == efi_s || home_s == root_s {
                        return Err(NukaError::ValidationFailed(
                            "home_partition must be distinct from efi_partition and root_partition"
                                .into(),
                        ));
                    }
                }
            }
        }
        if self.esp_size_mib < 1024 {
            return Err(NukaError::ValidationFailed(format!(
                "esp_size_mib {} is below safe minimum 1024 MiB (recommended 2048 MiB)",
                self.esp_size_mib
            )));
        }
        if !is_valid_hostname(&self.hostname) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid hostname '{}': use lowercase letters, digits, or hyphens",
                self.hostname
            )));
        }
        if !is_valid_timezone(&self.timezone) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid timezone '{}': expected Zoneinfo path such as 'Asia/Shanghai'",
                self.timezone
            )));
        }
        if !is_valid_locale(&self.locale) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid locale '{}': expected UTF-8 locale such as 'en_US.UTF-8'",
                self.locale
            )));
        }
        if !is_valid_username(&self.user.username) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid username '{}': must start with lowercase letter and contain [a-z0-9_-]",
                self.user.username
            )));
        }
        for grp in &self.user.groups {
            if !is_valid_group_name(grp) {
                return Err(NukaError::ValidationFailed(format!(
                    "invalid Linux group name '{grp}'"
                )));
            }
        }
        if self.user.password.contains(['\n', '\r', '\0']) {
            return Err(NukaError::ValidationFailed(
                "user password must not contain newline or NUL characters".into(),
            ));
        }
        if self.user.password.len() < 4 && !self.dry_run {
            return Err(NukaError::ValidationFailed(
                "user password must be at least 4 characters for live installation".into(),
            ));
        }
        if let EncryptionConfig::Luks2 { passphrase, .. } = &self.encryption {
            if passphrase.contains(['\n', '\r', '\0']) {
                return Err(NukaError::ValidationFailed(
                    "LUKS2 passphrase must not contain newline or NUL characters".into(),
                ));
            }
            if passphrase.len() < 6 && !self.dry_run {
                return Err(NukaError::ValidationFailed(
                    "LUKS2 passphrase must be at least 6 characters for live installation".into(),
                ));
            }
        }
        if !self.hardware_plan.packages.contains("linux") {
            return Err(NukaError::ValidationFailed(
                "hardware_plan.packages must include the base 'linux' kernel".into(),
            ));
        }
        let mut seen_mounts = std::collections::BTreeSet::new();
        for em in &self.extra_mounts {
            let dev_s = em.device.to_string_lossy();
            validate_block_device_path("extra_mounts.device", &dev_s)?;
            validate_extra_mountpoint(&em.mountpoint)?;
            if !seen_mounts.insert(em.mountpoint.clone()) {
                return Err(NukaError::ValidationFailed(format!(
                    "duplicate extra_mounts mountpoint '{}'",
                    em.mountpoint
                )));
            }
            if !is_valid_fstype(&em.fstype) {
                return Err(NukaError::ValidationFailed(format!(
                    "invalid extra_mounts fstype '{}'",
                    em.fstype
                )));
            }
            if em
                .options
                .chars()
                .any(|c| c.is_whitespace() || matches!(c, '\0' | ';' | '\'' | '"' | '`' | '$'))
            {
                return Err(NukaError::ValidationFailed(format!(
                    "invalid extra_mounts options '{}'",
                    em.options
                )));
            }
        }
        Ok(())
    }
}

fn validate_extra_mountpoint(mp: &str) -> NukaResult<()> {
    let trimmed = mp.trim();
    if !trimmed.starts_with('/')
        || trimmed.contains("..")
        || trimmed
            .chars()
            .any(|c| c.is_whitespace() || matches!(c, '\0' | ';' | '\'' | '"' | '`' | '$'))
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid extra mountpoint '{mp}': must be a clean absolute path"
        )));
    }
    let reserved = [
        "/", "/boot", "/home", "/etc", "/usr", "/var", "/proc", "/sys", "/dev", "/run",
    ];
    if reserved.contains(&trimmed) {
        return Err(NukaError::ValidationFailed(format!(
            "extra mountpoint '{trimmed}' collides with reserved system mountpoint"
        )));
    }
    Ok(())
}

fn is_valid_fstype(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 24
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.'))
}

fn validate_block_device_path(field: &str, path: &str) -> NukaResult<()> {
    let trimmed = path.trim();
    if trimmed.is_empty() {
        return Err(NukaError::ValidationFailed(format!(
            "{field} must not be empty"
        )));
    }
    if !trimmed.starts_with("/dev/")
        || trimmed.contains("..")
        || !trimmed
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'/' | b'_' | b'-' | b'.'))
    {
        return Err(NukaError::ValidationFailed(format!(
            "invalid {field} '{trimmed}': must be a canonical /dev/... path"
        )));
    }
    let base = trimmed.rsplit('/').next().unwrap_or("");
    if trimmed.starts_with("/dev/loop")
        || trimmed.starts_with("/dev/sr")
        || trimmed.starts_with("/dev/zram")
        || trimmed.starts_with("/dev/ram")
        || base.starts_with("loop")
        || base.starts_with("zram")
        || (base.starts_with("sr")
            && base.len() > 2
            && base[2..].bytes().all(|b| b.is_ascii_digit()))
        || (base.starts_with("ram")
            && base.len() > 3
            && base[3..].bytes().all(|b| b.is_ascii_digit()))
    {
        return Err(NukaError::ValidationFailed(format!(
            "refusing to install onto non-persistent or optical device '{trimmed}'"
        )));
    }
    Ok(())
}

fn is_valid_timezone(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 64
        && !s.starts_with('/')
        && !s.ends_with('/')
        && !s.contains("..")
        && s.split('/').all(|seg| {
            !seg.is_empty()
                && seg
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'+' | b'-' | b'.'))
        })
}

fn is_valid_locale(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 48
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-' | b'.' | b'@'))
}

fn is_valid_group_name(s: &str) -> bool {
    let mut bytes = s.bytes();
    let Some(first) = bytes.next() else {
        return false;
    };
    (first.is_ascii_lowercase() || first == b'_')
        && s.len() <= 32
        && bytes.all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_' || b == b'-')
}

fn is_valid_hostname(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 63
        && !s.starts_with('-')
        && !s.ends_with('-')
        && s.bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
}

fn is_valid_username(s: &str) -> bool {
    let mut bytes = s.bytes();
    let Some(first) = bytes.next() else {
        return false;
    };
    if !first.is_ascii_lowercase() && first != b'_' {
        return false;
    }
    s.len() <= 32
        && s != "root"
        && bytes.all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_' || b == b'-')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn formats_nvme_and_sata_partition_paths_correctly() {
        assert_eq!(
            partition_device_path(std::path::Path::new("/dev/nvme0n1"), 1),
            "/dev/nvme0n1p1"
        );
        assert_eq!(
            partition_device_path(std::path::Path::new("/dev/nvme0n1"), 2),
            "/dev/nvme0n1p2"
        );
        assert_eq!(
            partition_device_path(std::path::Path::new("/dev/sda"), 1),
            "/dev/sda1"
        );
        assert_eq!(
            partition_device_path(std::path::Path::new("/dev/vda"), 2),
            "/dev/vda2"
        );
    }

    #[test]
    fn plan_json_roundtrips_with_redacted_secrets_and_allows_by_id_paths() {
        let probe = nuka_core::HostHardwareProbe {
            cpu_vendor: nuka_core::CpuVendor::Unknown,
            cpu_family: None,
            cpu_model: None,
            cpu_model_name: String::new(),
            isa_level: nuka_core::CpuIsaLevel::X86_64V3,
            gpus: Vec::new(),
            has_battery: false,
            is_vm: true,
            hypervisor: nuka_core::HypervisorKind::QemuKvm,
            dmi_vendor: String::new(),
            dmi_product: String::new(),
            pci_vendors: std::collections::BTreeSet::new(),
        };
        let hw = nuka_core::resolve_hardware_plan(&probe, &nuka_core::QuirksRegistry::empty(), &[]);
        let plan = InstallPlan {
            target_disk: PathBuf::from("/dev/disk/by-id/ata-SAMSUNG_SSD_870_PARAM"),
            target_disk_size_bytes: Some(512 * 1024 * 1024 * 1024),
            partition_mode: PartitionMode::WipeAndInstall,
            esp_size_mib: DEFAULT_ESP_MIB,
            encryption: EncryptionConfig::luks2_default("secret-luks-pass"),
            swap: SwapConfig::default(),
            hostname: "nuka-box".into(),
            timezone: "Asia/Shanghai".into(),
            locale: "en_US.UTF-8".into(),
            mirror_country: "CN".into(),
            user: UserSpec {
                username: "nuka".into(),
                password: "secret-user-pass".into(),
                groups: vec!["wheel".into()],
            },
            hardware_plan: hw,
            enable_limine_snapper_overlay: true,
            extra_mounts: vec![ExtraMountSpec {
                device: PathBuf::from("/dev/mapper/ubuntu--vg-ubuntu--lv"),
                mountpoint: "/mnt/ubuntu-data".into(),
                fstype: "ext4".into(),
                options: "ro".into(),
            }],
            kernel_selection: KernelSelection::AllRecommended,
            dry_run: true,
        };
        plan.validate().expect("valid plan with by-id disk path");

        let serialized = serde_json::to_string(&plan).expect("serialize plan");
        assert!(!serialized.contains("secret-luks-pass"));
        assert!(!serialized.contains("secret-user-pass"));
        let decoded: InstallPlan = serde_json::from_str(&serialized).expect("deserialize plan");
        assert_eq!(decoded.user.password, "");
        assert!(matches!(
            decoded.encryption,
            EncryptionConfig::Luks2 { ref passphrase, .. } if passphrase.is_empty()
        ));

        assert!(validate_block_device_path("target_disk", "/dev/ram0").is_err());
        assert!(validate_block_device_path("target_disk", "/dev/zram0").is_err());
        assert!(validate_block_device_path("target_disk", "/dev/loop0").is_err());
    }
}
