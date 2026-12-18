use std::collections::BTreeMap;
use std::path::Path;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::error::{NukaError, NukaResult};

/// Canonical hardware profile identifiers supported by NukaOS.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum HardwareProfileId {
    /// P0: Intel Lunar Lake (Core Ultra 200V) & Panther Lake (Core Ultra 300) using `xe` DRM driver.
    IntelXe,
    /// P1: AMD Ryzen 7 H 255 / Ryzen 200 Hawk Point Refresh / 8000 / 7040 (Zen 4 + RDNA 3 `amdgpu`).
    AmdRdna,
    /// Development and CI QEMU/KVM VirtIO profile.
    VmQemu,
    /// P1+: Discrete NVIDIA Turing+ overlay profile (`nvidia-open-dkms`).
    NvidiaOpen,
}

/// Whether a profile acts as a primary base platform or a composable GPU overlay.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum HardwareProfileKind {
    Base,
    Overlay,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum CpuVendor {
    Intel,
    Amd,
    Virtual,
    Any,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum GpuVendor {
    Intel,
    Amd,
    Nvidia,
    Virtio,
    Any,
}

/// Declarative PCI/CPU/DMI matching rules for automatic profile detection during installation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HardwareMatch {
    pub cpu_vendor: CpuVendor,
    pub gpu_vendor: GpuVendor,
    #[serde(default)]
    pub pci_vendor_ids: Vec<String>,
    #[serde(default)]
    pub dmi_keywords: Vec<String>,
}

/// Declarative hardware profile loaded from `profiles/*.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HardwareProfile {
    pub schema_version: u16,
    pub id: HardwareProfileId,
    pub name: String,
    pub kind: HardwareProfileKind,
    pub tier: String,
    pub description: String,
    #[serde(rename = "match")]
    pub match_rules: HardwareMatch,
    /// Arch packages installed via `pacstrap` for this profile.
    pub packages: Vec<String>,
    /// Packages explicitly forbidden (e.g. `tlp`, `tuned-ppd`, `amdvlk`, or `thermald` on AMD).
    #[serde(default)]
    pub forbidden_packages: Vec<String>,
    /// Early KMS kernel modules appended to `/etc/mkinitcpio.conf` `MODULES=(...)`.
    #[serde(default)]
    pub mkinitcpio_modules: Vec<String>,
    /// Extra kernel command-line parameters appended to `/boot/limine.conf`.
    #[serde(default)]
    pub kernel_params: Vec<String>,
    /// Optional troubleshooting kernel params exposed as UI toggles (not enabled by default).
    #[serde(default)]
    pub optional_kernel_params: BTreeMap<String, String>,
    /// Profile-specific systemd services enabled during installation (e.g. `thermald` for Intel only).
    #[serde(default)]
    pub systemd_services: Vec<String>,
    /// Environment variables rendered into `~/.config/hypr/generated/hardware.conf`.
    #[serde(default)]
    pub hyprland_env: BTreeMap<String, String>,
}

/// Snapshot of host hardware telemetry used to select matching profiles.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HostHardwareProbe {
    pub cpu_vendor: CpuVendor,
    pub gpu_vendors: Vec<GpuVendor>,
    pub pci_vendor_ids: Vec<String>,
    pub dmi_product: String,
}

impl HardwareProfile {
    pub fn load_from_file(path: impl AsRef<Path>) -> NukaResult<Self> {
        let raw = std::fs::read_to_string(path.as_ref())?;
        let profile: Self = toml::from_str(&raw)?;
        profile.validate()?;
        Ok(profile)
    }

    pub fn validate(&self) -> NukaResult<()> {
        if self.schema_version != 1 {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported hardware profile schema_version: {}",
                self.schema_version
            )));
        }
        if self.packages.is_empty() {
            return Err(NukaError::ValidationFailed(format!(
                "hardware profile '{}' must declare at least one package",
                self.name
            )));
        }
        for forbidden in &self.forbidden_packages {
            if self.packages.iter().any(|p| p == forbidden) {
                return Err(NukaError::ValidationFailed(format!(
                    "hardware profile '{}' includes forbidden package '{forbidden}'",
                    self.name
                )));
            }
        }
        Ok(())
    }

    #[must_use]
    pub fn matches(&self, probe: &HostHardwareProbe) -> bool {
        if !self.match_rules.dmi_keywords.is_empty() {
            let prod_lower = probe.dmi_product.to_ascii_lowercase();
            let dmi_hit = self
                .match_rules
                .dmi_keywords
                .iter()
                .any(|kw| prod_lower.contains(&kw.to_ascii_lowercase()));
            if !dmi_hit {
                return false;
            }
        }

        let cpu_ok = matches!(self.match_rules.cpu_vendor, CpuVendor::Any)
            || self.match_rules.cpu_vendor == probe.cpu_vendor;
        if !cpu_ok {
            return false;
        }

        let gpu_ok = matches!(self.match_rules.gpu_vendor, GpuVendor::Any)
            || probe.gpu_vendors.contains(&self.match_rules.gpu_vendor);
        if !gpu_ok {
            return false;
        }

        if !self.match_rules.pci_vendor_ids.is_empty() {
            let pci_hit = self.match_rules.pci_vendor_ids.iter().any(|want| {
                probe
                    .pci_vendor_ids
                    .iter()
                    .any(|got| got.eq_ignore_ascii_case(want))
            });
            if !pci_hit {
                return false;
            }
        }

        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detects_amd_rdna_and_rejects_forbidden_package_collision() {
        let raw = r#"
schema_version = 1
id = "amd-rdna"
name = "AMD Ryzen 7 H 255 / RDNA 3"
kind = "base"
tier = "P1"
description = "Zen 4 + Radeon 780M"
packages = ["amd-ucode", "vulkan-radeon", "power-profiles-daemon"]
forbidden_packages = ["thermald", "tlp", "amdvlk"]
mkinitcpio_modules = ["amdgpu"]
kernel_params = ["amd_pstate=active", "mem_sleep_default=s2idle"]
systemd_services = []

[match]
cpu_vendor = "amd"
gpu_vendor = "amd"
pci_vendor_ids = ["0x1002"]
"#;
        let profile: HardwareProfile = toml::from_str(raw).expect("parse toml");
        profile.validate().expect("valid");

        let amd_probe = HostHardwareProbe {
            cpu_vendor: CpuVendor::Amd,
            gpu_vendors: vec![GpuVendor::Amd],
            pci_vendor_ids: vec!["0x1002".into()],
            dmi_product: "ThinkBook 14+ G7 AHP".into(),
        };
        assert!(profile.matches(&amd_probe));

        let intel_probe = HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            gpu_vendors: vec![GpuVendor::Intel],
            pci_vendor_ids: vec!["0x8086".into()],
            dmi_product: "ThinkPad X1 Carbon Gen 13".into(),
        };
        assert!(!profile.matches(&intel_probe));
    }

    #[test]
    fn all_repo_hardware_profiles_are_valid() {
        let profiles_dir = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("profiles");
        let expected = [
            "intel-xe.toml",
            "amd-rdna.toml",
            "vm-qemu.toml",
            "nvidia-open.toml",
        ];
        for file in expected {
            let p = HardwareProfile::load_from_file(profiles_dir.join(file))
                .unwrap_or_else(|e| panic!("failed to validate {file}: {e}"));
            assert_eq!(p.schema_version, 1);
        }
    }
}
