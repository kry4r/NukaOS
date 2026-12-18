use std::path::PathBuf;

use nuka_core::{HardwarePlan, NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Recommended default EFI System Partition size (2 GiB: accommodates dual kernels + snapshots).
pub const DEFAULT_ESP_MIB: u32 = 2048;

/// Minimum allowed target disk size (40 GiB).
pub const MIN_DISK_BYTES: u64 = 40 * 1024 * 1024 * 1024;

/// Standard Btrfs mount options shared across all NukaOS subvolumes.
pub const BTRFS_MOUNT_OPTS: &str = "rw,noatime,compress=zstd:1,ssd,discard=async,space_cache=v2";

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
        #[serde(skip_serializing)]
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
    #[serde(skip_serializing)]
    pub password: String,
    pub groups: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct PartitionSummary {
    pub name: String,
    pub size_bytes: u64,
    pub fstype: Option<String>,
    pub label: Option<String>,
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
    pub dry_run: bool,
}

impl InstallPlan {
    /// Validate safety invariants before touching any disk or invoking privileged commands.
    pub fn validate(&self) -> NukaResult<()> {
        let disk_str = self.target_disk.to_string_lossy();
        if disk_str.trim().is_empty() {
            return Err(NukaError::ValidationFailed(
                "target_disk must not be empty".into(),
            ));
        }
        if disk_str.contains("loop") || disk_str.contains("sr0") || disk_str.contains("zram") {
            return Err(NukaError::ValidationFailed(format!(
                "refusing to install onto non-persistent or optical device '{disk_str}'"
            )));
        }
        if let Some(sz) = self.target_disk_size_bytes
            && sz < MIN_DISK_BYTES
        {
            #[allow(clippy::cast_precision_loss)]
            let gib = sz as f64 / (1024.0 * 1024.0 * 1024.0);
            return Err(NukaError::ValidationFailed(format!(
                "target disk '{disk_str}' ({gib:.1} GiB) is smaller than required 40 GiB minimum"
            )));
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
        if !is_valid_username(&self.user.username) {
            return Err(NukaError::ValidationFailed(format!(
                "invalid username '{}': must start with lowercase letter and contain [a-z0-9_-]",
                self.user.username
            )));
        }
        if self.user.password.len() < 4 && !self.dry_run {
            return Err(NukaError::ValidationFailed(
                "user password must be at least 4 characters for live installation".into(),
            ));
        }
        if let EncryptionConfig::Luks2 { passphrase, .. } = &self.encryption
            && passphrase.len() < 6
            && !self.dry_run
        {
            return Err(NukaError::ValidationFailed(
                "LUKS2 passphrase must be at least 6 characters for live installation".into(),
            ));
        }
        if !self.hardware_plan.packages.contains("linux") {
            return Err(NukaError::ValidationFailed(
                "hardware_plan.packages must include the base 'linux' kernel".into(),
            ));
        }
        Ok(())
    }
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
}
