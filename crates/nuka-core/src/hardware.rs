use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::error::{NukaError, NukaResult};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum CpuVendor {
    Intel,
    Amd,
    Unknown,
}

/// Detected CPU microarchitecture / generation family (derived orthogonally from
/// `/proc/cpuinfo` `cpu family`, `model`, and `model name` — zero laptop-model hardcoding).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema, Default)]
#[serde(rename_all = "kebab-case")]
pub enum CpuGeneration {
    IntelLunarLake,
    IntelPantherLake,
    IntelWildcatLake,
    IntelMeteorArrowLake,
    IntelGen12To14Hybrid,
    IntelGen10To11,
    IntelOther,
    AmdRyzenAiZen5,
    AmdRyzenZen4,
    AmdRyzenZen2To3,
    AmdOther,
    #[default]
    Unknown,
}

impl CpuGeneration {
    /// Classify CPU generation from vendor, x86 family/model IDs, and model name string.
    #[must_use]
    pub fn detect(
        vendor: CpuVendor,
        family: Option<u32>,
        model: Option<u32>,
        model_name: &str,
    ) -> Self {
        let lower = model_name.to_ascii_lowercase();
        match vendor {
            CpuVendor::Intel => {
                if family == Some(6)
                    && let Some(m) = model
                {
                    match m {
                        // INTEL_LUNARLAKE_M (Core Ultra 200V, Lion Cove + Skymont + Xe2)
                        0xBD => return Self::IntelLunarLake,
                        // INTEL_PANTHERLAKE_L (Core Ultra Series 3, Cougar Cove + Darkmont + Xe3)
                        0xCC => return Self::IntelPantherLake,
                        // INTEL_WILDCATLAKE_L (Core Series 3 entry SoC, Cougar Cove + Darkmont + Xe3, no NPU)
                        0xD5 => return Self::IntelWildcatLake,
                        // Meteor Lake (0xAA/0xAC) & Arrow Lake (0xB5/0xC5/0xC6)
                        0xAA | 0xAC | 0xB5 | 0xC5 | 0xC6 => return Self::IntelMeteorArrowLake,
                        // 12th–14th Gen Hybrid: Alder Lake (0x97/0x9A/0xBE) & Raptor Lake / Refresh (0xB7/0xBA/0xBF)
                        0x97 | 0x9A | 0xB7 | 0xBA | 0xBE | 0xBF => {
                            return Self::IntelGen12To14Hybrid;
                        }
                        // 10th–11th Gen: Ice Lake (0x7E), Tiger Lake (0x8C/0x8D), Comet Lake (0xA5/0xA6), Rocket Lake (0xA7)
                        0x7E | 0x8C | 0x8D | 0xA5 | 0xA6 | 0xA7 => return Self::IntelGen10To11,
                        _ => {}
                    }
                }
                if lower.contains("lunar lake")
                    || lower.contains("ultra") && lower.contains('2') && lower.ends_with('v')
                {
                    Self::IntelLunarLake
                } else if lower.contains("panther lake") {
                    Self::IntelPantherLake
                } else if lower.contains("wildcat lake") {
                    Self::IntelWildcatLake
                } else if lower.contains("ultra") {
                    Self::IntelMeteorArrowLake
                } else if lower.contains("-14") || lower.contains("-13") || lower.contains("-12") {
                    Self::IntelGen12To14Hybrid
                } else if lower.contains("-11") || lower.contains("-10") {
                    Self::IntelGen10To11
                } else {
                    Self::IntelOther
                }
            }
            CpuVendor::Amd => {
                if let Some(fam) = family {
                    match fam {
                        // Family 0x1A (26): Zen 5 / Ryzen AI 300 (Strix Point/Halo/Krackan) & Ryzen 9000 (Granite Ridge)
                        0x1A => return Self::AmdRyzenAiZen5,
                        // Family 0x19 (25): Zen 4 (Raphael 0x61, Phoenix/Hawk Point/Ryzen 200 0x74/0x75/0x78/0x7C) vs Zen 3
                        0x19 => {
                            if let Some(m) = model {
                                if matches!(m, 0x61 | 0x74 | 0x75 | 0x78 | 0x7C) {
                                    return Self::AmdRyzenZen4;
                                }
                                if matches!(m, 0x21 | 0x44 | 0x50) {
                                    return Self::AmdRyzenZen2To3;
                                }
                            }
                            if lower.contains("ryzen ai") {
                                return Self::AmdRyzenAiZen5;
                            }
                            if has_ryzen_series_digit(&lower, &['7', '8'])
                                || lower.contains("h 255")
                                || lower.contains("h 260")
                                || lower.contains("h 270")
                            {
                                return Self::AmdRyzenZen4;
                            }
                            return Self::AmdRyzenZen2To3;
                        }
                        // Family 0x17 (23): Zen / Zen+ / Zen 2 (Matisse/Renoir/Lucienne)
                        0x17 => return Self::AmdRyzenZen2To3,
                        _ => {}
                    }
                }
                if lower.contains("ryzen ai") || has_ryzen_series_digit(&lower, &['9']) {
                    Self::AmdRyzenAiZen5
                } else if lower.contains("h 255")
                    || lower.contains("h 260")
                    || lower.contains("h 270")
                    || has_ryzen_series_digit(&lower, &['7', '8'])
                {
                    Self::AmdRyzenZen4
                } else if lower.contains("ryzen") {
                    Self::AmdRyzenZen2To3
                } else {
                    Self::AmdOther
                }
            }
            CpuVendor::Unknown => Self::Unknown,
        }
    }

    /// Parse `(cpu_family, cpu_model, cpu_model_name)` from `/proc/cpuinfo`.
    #[must_use]
    pub fn parse_cpuinfo(cpuinfo: &str) -> (Option<u32>, Option<u32>, String) {
        let mut family = None;
        let mut model = None;
        let mut name = String::new();
        for line in cpuinfo.lines() {
            let Some((lhs, rhs)) = line.split_once(':') else {
                continue;
            };
            let key = lhs.trim();
            let val = rhs.trim();
            if key == "cpu family" && family.is_none() {
                family = val.parse::<u32>().ok();
            } else if key == "model" && model.is_none() {
                model = val.parse::<u32>().ok();
            } else if key == "model name" && name.is_empty() {
                val.clone_into(&mut name);
            }
            if family.is_some() && model.is_some() && !name.is_empty() {
                break;
            }
        }
        (family, model, name)
    }

    #[must_use]
    pub const fn display_name(self) -> &'static str {
        match self {
            Self::IntelLunarLake => "Intel Lunar Lake (Xe2)",
            Self::IntelPantherLake => "Intel Panther Lake (Xe3)",
            Self::IntelWildcatLake => "Intel Wildcat Lake (Xe3)",
            Self::IntelMeteorArrowLake => "Intel Meteor / Arrow Lake",
            Self::IntelGen12To14Hybrid => "Intel 12th–14th Gen Hybrid",
            Self::IntelGen10To11 => "Intel 10th–11th Gen Core",
            Self::IntelOther => "Intel x86_64",
            Self::AmdRyzenAiZen5 => "AMD Ryzen AI / Zen 5",
            Self::AmdRyzenZen4 => "AMD Ryzen Zen 4",
            Self::AmdRyzenZen2To3 => "AMD Ryzen Zen 2 / Zen 3",
            Self::AmdOther => "AMD x86_64",
            Self::Unknown => "Generic x86_64",
        }
    }
}

/// x86-64 microarchitecture ISA tier (intentionally capped at `x86-64-v3`; NO `v4` because
/// Intel Lunar Lake / Panther Lake lack AVX-512 and `v3` covers all modern Intel + AMD CPUs safely).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema, Default)]
#[serde(rename_all = "kebab-case")]
pub enum CpuIsaLevel {
    #[default]
    Baseline,
    X86_64V3,
}

impl CpuIsaLevel {
    /// Detect `x86-64-v3` capability from `/proc/cpuinfo` flags (`avx2`, `bmi1`, `bmi2`, `fma`, `movbe`, `f16c`, `xsave`).
    #[must_use]
    pub fn from_cpuinfo_flags(cpuinfo: &str) -> Self {
        let Some(flags_line) = cpuinfo
            .lines()
            .find(|line| line.starts_with("flags") && line.contains(':'))
        else {
            return Self::Baseline;
        };
        let flags: BTreeSet<&str> = flags_line
            .split_once(':')
            .map_or("", |(_, rhs)| rhs)
            .split_whitespace()
            .collect();
        let required = ["avx2", "bmi1", "bmi2", "fma", "movbe", "f16c", "xsave"];
        let has_lzcnt = flags.contains("abm") || flags.contains("lzcnt");
        if has_lzcnt && required.iter().all(|f| flags.contains(f)) {
            Self::X86_64V3
        } else {
            Self::Baseline
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum GpuVendor {
    Intel,
    Amd,
    Nvidia,
    Virtio,
    Vmware,
    Unknown,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, JsonSchema, Default)]
#[serde(rename_all = "kebab-case")]
pub enum HypervisorKind {
    #[default]
    None,
    QemuKvm,
    Vmware,
    VirtualBox,
    HyperV,
    Other,
}

impl GpuVendor {
    #[must_use]
    pub fn from_pci_vendor_id(vendor_hex: &str) -> Self {
        match vendor_hex.trim().to_ascii_lowercase().as_str() {
            "0x8086" | "8086" => Self::Intel,
            "0x1002" | "1002" => Self::Amd,
            "0x10de" | "10de" => Self::Nvidia,
            "0x15ad" | "15ad" => Self::Vmware,
            "0x1af4" | "1af4" | "0x1234" | "1234" => Self::Virtio,
            _ => Self::Unknown,
        }
    }
}

/// Live PCI display device discovered from `/sys/class/drm/card*/device` or `/sys/bus/pci/devices/*`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct GpuDevice {
    pub vendor: GpuVendor,
    pub pci_vendor_id: String,
    pub pci_device_id: String,
    /// Active kernel DRM driver bound by the live kernel (e.g. `xe`, `i915`, `amdgpu`, `virtio_gpu`, `nouveau`).
    pub kernel_driver: Option<String>,
    pub is_boot_vga: bool,
    /// True when discovered via `/sys/bus/pci/devices/*` display-class fallback (e.g. `nomodeset` or unbound driver).
    #[serde(default)]
    pub detected_via_pci_fallback: bool,
}

impl GpuDevice {
    /// Detect NVIDIA `GeForce` RTX 50-series / RTX PRO Blackwell GPUs (GB202-GB207, PCI ID `0x2b00..=0x2fff`).
    /// Blackwell strictly requires the open kernel module (`nvidia-open-dkms`) and GSP firmware.
    #[must_use]
    pub fn is_nvidia_blackwell(&self) -> bool {
        if self.vendor != GpuVendor::Nvidia {
            return false;
        }
        let hex = self
            .pci_device_id
            .trim()
            .trim_start_matches("0x")
            .trim_start_matches("0X");
        u16::from_str_radix(hex, 16).is_ok_and(|id| (0x2b00..=0x2fff).contains(&id))
    }

    /// Returns true if a PCI class code (`0x0300xx` VGA, `0x0302xx` 3D Controller, `0x0380xx` Display Controller)
    /// represents a display/GPU controller.
    #[must_use]
    pub fn is_pci_display_class(raw_class: &str) -> bool {
        let hex = raw_class
            .trim()
            .trim_start_matches("0x")
            .trim_start_matches("0X");
        let Ok(val) = u32::from_str_radix(hex, 16) else {
            return false;
        };
        let base_class = (val >> 16) & 0xff;
        let sub_class = (val >> 8) & 0xff;
        base_class == 0x03 && matches!(sub_class, 0x00 | 0x02 | 0x80)
    }
}

/// Scan `/sys/class/drm` and fall back to `/sys/bus/pci/devices` display-class controllers
/// (`0x0300xx` VGA, `0x0302xx` 3D, `0x0380xx` Display) so GPUs under `nomodeset` or without a
/// live DRM driver (e.g. RTX 50 Blackwell before `nvidia-open` is installed) are still detected.
#[must_use]
pub fn probe_gpus_from_sysfs_roots(drm_root: &Path, pci_root: &Path) -> Vec<GpuDevice> {
    let mut gpus: Vec<GpuDevice> = Vec::new();
    let mut seen_slots: BTreeSet<String> = BTreeSet::new();
    let mut seen_ids: BTreeSet<(String, String)> = BTreeSet::new();

    if let Ok(entries) = std::fs::read_dir(drm_root) {
        let mut sorted_entries: Vec<_> = entries.flatten().collect();
        sorted_entries.sort_by_key(std::fs::DirEntry::file_name);
        for entry in sorted_entries {
            let name = entry.file_name().to_string_lossy().into_owned();
            // Match primary DRM cards (`card0`, `card1`), skipping connector subdirs like `card0-DP-1`
            if !name.starts_with("card") || name.contains('-') {
                continue;
            }
            let dev_dir = entry.path().join("device");
            let pci_vendor_id = std::fs::read_to_string(dev_dir.join("vendor"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            if pci_vendor_id.is_empty() {
                continue;
            }
            let pci_device_id = std::fs::read_to_string(dev_dir.join("device"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            let kernel_driver = std::fs::read_link(dev_dir.join("driver"))
                .ok()
                .and_then(|p| p.file_name().map(|s| s.to_string_lossy().into_owned()));
            let is_boot_vga = std::fs::read_to_string(dev_dir.join("boot_vga"))
                .unwrap_or_default()
                .trim()
                == "1";
            if let Ok(slot_target) = std::fs::read_link(&dev_dir)
                && let Some(slot) = slot_target.file_name()
            {
                seen_slots.insert(slot.to_string_lossy().to_ascii_lowercase());
            } else if let Ok(canon) = std::fs::canonicalize(&dev_dir)
                && let Some(slot) = canon.file_name()
            {
                let slot_s = slot.to_string_lossy().to_ascii_lowercase();
                if slot_s.contains(':') {
                    seen_slots.insert(slot_s);
                }
            }
            seen_ids.insert((pci_vendor_id.clone(), pci_device_id.clone()));
            gpus.push(GpuDevice {
                vendor: GpuVendor::from_pci_vendor_id(&pci_vendor_id),
                pci_vendor_id,
                pci_device_id,
                kernel_driver,
                is_boot_vga,
                detected_via_pci_fallback: false,
            });
        }
    }

    if let Ok(entries) = std::fs::read_dir(pci_root) {
        let mut sorted_entries: Vec<_> = entries.flatten().collect();
        sorted_entries.sort_by_key(std::fs::DirEntry::file_name);
        for entry in sorted_entries {
            let dev_dir = entry.path();
            let class_raw = std::fs::read_to_string(dev_dir.join("class")).unwrap_or_default();
            if !GpuDevice::is_pci_display_class(&class_raw) {
                continue;
            }
            let pci_vendor_id = std::fs::read_to_string(dev_dir.join("vendor"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            if pci_vendor_id.is_empty() {
                continue;
            }
            let pci_device_id = std::fs::read_to_string(dev_dir.join("device"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            let slot = entry.file_name().to_string_lossy().to_ascii_lowercase();
            if seen_slots.contains(&slot)
                || seen_ids.contains(&(pci_vendor_id.clone(), pci_device_id.clone()))
            {
                continue;
            }
            let kernel_driver = std::fs::read_link(dev_dir.join("driver"))
                .ok()
                .and_then(|p| p.file_name().map(|s| s.to_string_lossy().into_owned()));
            let is_boot_vga = std::fs::read_to_string(dev_dir.join("boot_vga"))
                .unwrap_or_default()
                .trim()
                == "1";
            seen_slots.insert(slot);
            seen_ids.insert((pci_vendor_id.clone(), pci_device_id.clone()));
            gpus.push(GpuDevice {
                vendor: GpuVendor::from_pci_vendor_id(&pci_vendor_id),
                pci_vendor_id,
                pci_device_id,
                kernel_driver,
                is_boot_vga,
                detected_via_pci_fallback: true,
            });
        }
    }

    gpus
}

/// Live hardware capability probe collected from `/proc/cpuinfo` and `/sys` (no static machine enumeration).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HostHardwareProbe {
    pub cpu_vendor: CpuVendor,
    /// x86 CPU family ID parsed from `/proc/cpuinfo` (`cpu family`).
    #[serde(default)]
    pub cpu_family: Option<u32>,
    /// x86 CPU model ID parsed from `/proc/cpuinfo` (`model`).
    #[serde(default)]
    pub cpu_model: Option<u32>,
    /// Raw CPU brand string parsed from `/proc/cpuinfo` (`model name`).
    #[serde(default)]
    pub cpu_model_name: String,
    /// Detected x86-64 ISA capability tier (`baseline` or `x86-64-v3`; intentionally never `v4`).
    #[serde(default)]
    pub isa_level: CpuIsaLevel,
    pub gpus: Vec<GpuDevice>,
    pub has_battery: bool,
    pub is_vm: bool,
    #[serde(default)]
    pub hypervisor: HypervisorKind,
    pub dmi_vendor: String,
    pub dmi_product: String,
    /// Lowercase PCI vendor IDs probed from `/sys/bus/pci/devices/*/vendor` (e.g. `0x8086`, `0x14c3`, `0x10ec`)
    /// used to select exact split `linux-firmware-*` packages instead of downloading the entire ~550 MiB meta-bundle.
    #[serde(default)]
    pub pci_vendors: BTreeSet<String>,
}

impl HostHardwareProbe {
    #[must_use]
    pub fn cpu_generation(&self) -> CpuGeneration {
        CpuGeneration::detect(
            self.cpu_vendor,
            self.cpu_family,
            self.cpu_model,
            &self.cpu_model_name,
        )
    }

    #[must_use]
    pub fn is_amd_x3d(&self) -> bool {
        self.cpu_vendor == CpuVendor::Amd
            && self.cpu_model_name.to_ascii_lowercase().contains("x3d")
    }
}

/// Hardware-specific opt-in optimization pack surfaced to the user during installation.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HardwareOptimization {
    pub id: String,
    pub category: String,
    pub title_en: String,
    pub title_zh: String,
    pub summary_en: String,
    pub summary_zh: String,
    pub recommended: bool,
    #[serde(default)]
    pub packages: Vec<String>,
    #[serde(default)]
    pub kernel_params: Vec<String>,
    #[serde(default)]
    pub systemd_services: Vec<String>,
    #[serde(default)]
    pub hyprland_env: BTreeMap<String, String>,
}

/// Optional board/panel quirk entry loaded from `hardware/quirks.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HardwareQuirk {
    pub id: String,
    pub description: String,
    #[serde(default)]
    pub enabled_by_default: bool,
    pub match_cpu_vendor: Option<CpuVendor>,
    pub match_gpu_driver: Option<String>,
    #[serde(default)]
    pub match_dmi_keywords: Vec<String>,
    #[serde(default)]
    pub extra_packages: Vec<String>,
    #[serde(default)]
    pub kernel_params: Vec<String>,
    #[serde(default)]
    pub systemd_services: Vec<String>,
    #[serde(default)]
    pub hyprland_env: BTreeMap<String, String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct QuirksRegistry {
    pub schema_version: u16,
    #[serde(default)]
    pub quirks: Vec<HardwareQuirk>,
}

impl QuirksRegistry {
    pub fn load_from_file(path: impl AsRef<Path>) -> NukaResult<Self> {
        let raw = std::fs::read_to_string(path.as_ref())?;
        let reg: Self = toml::from_str(&raw)?;
        if reg.schema_version != 1 {
            return Err(NukaError::ValidationFailed(format!(
                "unsupported quirks schema_version: {}",
                reg.schema_version
            )));
        }
        Ok(reg)
    }

    #[must_use]
    pub const fn empty() -> Self {
        Self {
            schema_version: 1,
            quirks: Vec::new(),
        }
    }
}

/// Composed, deterministic hardware installation plan synthesized dynamically from capabilities.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct HardwarePlan {
    pub packages: BTreeSet<String>,
    pub forbidden_packages: BTreeSet<String>,
    pub mkinitcpio_modules: Vec<String>,
    pub kernel_params: Vec<String>,
    pub systemd_services: Vec<String>,
    pub hyprland_env: BTreeMap<String, String>,
    pub applied_quirks: Vec<String>,
    /// Opt-in hardware optimization pack IDs enabled for this installation.
    #[serde(default)]
    pub applied_optimizations: Vec<String>,
    /// Classified CPU generation used to select optimization recommendations.
    #[serde(default)]
    pub detected_cpu_generation: CpuGeneration,
    /// True on bare-metal `x86-64-v3` hosts where `[cachyos-v3]` + `linux-cachyos` + `scx-scheds` are enabled.
    #[serde(default)]
    pub enable_cachyos_v3: bool,
}

/// Recommend hardware-specific opt-in optimization packs based on detected CPU generation,
/// GPU architecture, chassis form factor, and virtualization state.
#[must_use]
#[allow(clippy::too_many_lines)]
pub fn recommend_hardware_optimizations(probe: &HostHardwareProbe) -> Vec<HardwareOptimization> {
    let hypervisor = detect_effective_hypervisor(probe);
    let is_vm = probe.is_vm || hypervisor != HypervisorKind::None;
    let cpu_gen = probe.cpu_generation();
    let has_intel_gpu = probe.gpus.iter().any(|g| g.vendor == GpuVendor::Intel);
    let has_intel_i915 = probe
        .gpus
        .iter()
        .any(|g| g.vendor == GpuVendor::Intel && g.kernel_driver.as_deref() == Some("i915"));
    let has_intel_xe = probe
        .gpus
        .iter()
        .any(|g| g.vendor == GpuVendor::Intel && g.kernel_driver.as_deref() == Some("xe"));
    let has_nvidia = probe.gpus.iter().any(|g| g.vendor == GpuVendor::Nvidia);
    let has_blackwell = probe.gpus.iter().any(GpuDevice::is_nvidia_blackwell);

    let mut opts = Vec::new();

    if is_vm {
        opts.push(HardwareOptimization {
            id: "opt-vm-guest-tuning".into(),
            category: "vm".into(),
            title_en: "Virtual Machine Safe Display".into(),
            title_zh: "虚拟机显示兼容模式".into(),
            summary_en: "Software Qt/GTK rasterization (`QT_QUICK_BACKEND=software`, `GSK_RENDERER=cairo`) and non-atomic DRM fallback. Disable for accelerated virtual GPUs.".into(),
            summary_zh: "启用 Qt/GTK 软件光栅与非原子 DRM 回退。虚拟显卡支持硬件加速时可以关闭。".into(),
            recommended: true,
            packages: vec![],
            kernel_params: vec![],
            systemd_services: vec![],
            hyprland_env: BTreeMap::from([
                ("WLR_NO_HARDWARE_CURSORS".into(), "1".into()),
                ("WLR_RENDERER_ALLOW_SOFTWARE".into(), "1".into()),
                ("LIBGL_ALWAYS_SOFTWARE".into(), "1".into()),
                ("QT_QUICK_BACKEND".into(), "software".into()),
                ("GSK_RENDERER".into(), "cairo".into()),
                ("AQ_NO_ATOMIC".into(), "1".into()),
            ]),
        });
        append_workstation_workload_packs(&mut opts, has_nvidia);
        return opts;
    }

    // 1. Intel generation-specific optimization packs
    match cpu_gen {
        CpuGeneration::IntelLunarLake
        | CpuGeneration::IntelPantherLake
        | CpuGeneration::IntelWildcatLake => {
            let mut kparams = vec!["intel_pstate=active".into()];
            if has_intel_xe || has_intel_gpu {
                kparams.push("xe.enable_guc=1".into());
            }
            let title_en = match cpu_gen {
                CpuGeneration::IntelLunarLake => "Intel Lunar Lake (Xe2) Power & Media Pack",
                CpuGeneration::IntelPantherLake => "Intel Panther Lake (Xe3) Power & Media Pack",
                _ => "Intel Wildcat Lake (Xe3) Power & Media Pack",
            };
            let title_zh = match cpu_gen {
                CpuGeneration::IntelLunarLake => "Intel Lunar Lake (Xe2) 能效与媒体优化包",
                CpuGeneration::IntelPantherLake => "Intel Panther Lake (Xe3) 能效与媒体优化包",
                _ => "Intel Wildcat Lake (Xe3) 能效与媒体优化包",
            };
            let mut pkgs = Vec::new();
            if has_intel_gpu {
                pkgs.extend([
                    "vpl-gpu-rt".into(),
                    "intel-media-driver".into(),
                    "libva-utils".into(),
                ]);
            }
            let mut svcs = Vec::new();
            // Wildcat Lake is a lower-power non-Ultra SoC where thermald 2.5.11+ PTC is safe on laptops;
            // Lunar Lake & Panther Lake intentionally skip thermald by default to avoid OEM DPTF 400 MHz clamping.
            if cpu_gen == CpuGeneration::IntelWildcatLake && probe.has_battery {
                pkgs.push("thermald".into());
                svcs.push("thermald".into());
            }
            opts.push(HardwareOptimization {
                id: "opt-intel-xe2-xe3-soc".into(),
                category: "cpu".into(),
                title_en: title_en.into(),
                title_zh: title_zh.into(),
                summary_en: "Enables `xe.enable_guc=1` (RC6/media power states), `intel_pstate=active`, and oneVPL (`vpl-gpu-rt`) + `intel-media-driver` AV1/HEVC hardware decode/encode.".into(),
                summary_zh: "启用 `xe.enable_guc=1` 节能调度、`intel_pstate=active` 与 oneVPL (`vpl-gpu-rt`) AV1/HEVC 硬件编解码，规避 DPTF 400MHz 锁频。".into(),
                recommended: true,
                packages: pkgs,
                kernel_params: kparams,
                systemd_services: svcs,
                hyprland_env: BTreeMap::new(),
            });

            // Lunar Lake & Panther Lake ship Intel AI Boost NPU (`ivpu`); Wildcat Lake omits the NPU.
            if cpu_gen != CpuGeneration::IntelWildcatLake {
                opts.push(HardwareOptimization {
                    id: "opt-intel-ai-npu".into(),
                    category: "npu".into(),
                    title_en: "Intel AI Boost NPU & Xe Compute Runtime".into(),
                    title_zh: "Intel AI Boost NPU 与 Xe 计算加速运行时".into(),
                    summary_en: "Installs `intel-compute-runtime` and `level-zero-loader` for local OpenCL / Level Zero / `ivpu` NPU inference workloads.".into(),
                    summary_zh: "安装 `intel-compute-runtime` 与 `level-zero-loader`，为本地 AI 推理与 Xe GPU/NPU 计算提供运行时支持。".into(),
                    recommended: false,
                    packages: vec![
                        "intel-compute-runtime".into(),
                        "level-zero-loader".into(),
                    ],
                    kernel_params: vec![],
                    systemd_services: vec![],
                    hyprland_env: BTreeMap::new(),
                });
            }
        }
        CpuGeneration::IntelMeteorArrowLake => {
            let mut kparams = vec!["intel_pstate=active".into()];
            if has_intel_xe {
                kparams.push("xe.enable_guc=1".into());
            } else if has_intel_i915 {
                kparams.push("i915.enable_guc=3".into());
            }
            let mut pkgs = Vec::new();
            let mut svcs = Vec::new();
            if probe.has_battery {
                pkgs.push("thermald".into());
                svcs.push("thermald".into());
            }
            if has_intel_gpu {
                pkgs.extend([
                    "vpl-gpu-rt".into(),
                    "intel-media-driver".into(),
                    "libva-utils".into(),
                ]);
            }
            opts.push(HardwareOptimization {
                id: "opt-intel-meteor-arrow-lake".into(),
                category: "cpu".into(),
                title_en: "Intel Meteor / Arrow Lake Hybrid & Media Pack".into(),
                title_zh: "Intel Meteor / Arrow Lake 混合架构与媒体优化包".into(),
                summary_en: if has_intel_gpu && probe.has_battery {
                    "Configures `intel_pstate=active`, GuC/HuC media offload, `vpl-gpu-rt`, and `thermald` thermal management.".into()
                } else {
                    "Configures `intel_pstate=active` hybrid core frequency scaling (skips mobile `thermald` and iGPU codecs when absent).".into()
                },
                summary_zh: if has_intel_gpu && probe.has_battery {
                    "启用 `intel_pstate=active`、GuC/HuC 媒体卸载、`vpl-gpu-rt` 与 `thermald` 温控管理。".into()
                } else {
                    "启用 `intel_pstate=active` 混合架构调度（桌面/无核显自动跳过移动端 `thermald` 与核显编解码）。".into()
                },
                recommended: true,
                packages: pkgs,
                kernel_params: kparams,
                systemd_services: svcs,
                hyprland_env: BTreeMap::new(),
            });
            opts.push(HardwareOptimization {
                id: "opt-intel-ai-npu".into(),
                category: "npu".into(),
                title_en: "Intel AI Boost NPU & OpenCL Compute Runtime".into(),
                title_zh: "Intel AI Boost NPU 与 OpenCL 计算运行时".into(),
                summary_en: "Installs `intel-compute-runtime` and `level-zero-loader` for local NPU/GPU compute workloads.".into(),
                summary_zh: "安装 `intel-compute-runtime` 与 `level-zero-loader`，用于本地 NPU/GPU 计算加速。".into(),
                recommended: false,
                packages: vec![
                    "intel-compute-runtime".into(),
                    "level-zero-loader".into(),
                ],
                kernel_params: vec![],
                systemd_services: vec![],
                hyprland_env: BTreeMap::new(),
            });
        }
        CpuGeneration::IntelGen12To14Hybrid => {
            let mut kparams = vec!["intel_pstate=active".into()];
            if has_intel_i915 {
                kparams.push("i915.enable_guc=3".into());
            }
            let mut pkgs = Vec::new();
            let mut svcs = Vec::new();
            if probe.has_battery {
                pkgs.push("thermald".into());
                svcs.push("thermald".into());
            }
            if has_intel_gpu {
                pkgs.extend([
                    "vpl-gpu-rt".into(),
                    "intel-media-driver".into(),
                    "libva-utils".into(),
                ]);
            }
            opts.push(HardwareOptimization {
                id: "opt-intel-gen12-14-hybrid".into(),
                category: "cpu".into(),
                title_en: "Intel 12th–14th Gen Hybrid (Alder/Raptor Lake) Pack".into(),
                title_zh: "Intel 12–14 代混合架构 (Alder/Raptor Lake) 优化包".into(),
                summary_en: if has_intel_gpu && probe.has_battery {
                    "Enables `thermald` PL1/PL2 thermal tuning, `intel_pstate=active`, `i915.enable_guc=3` (GuC+HuC), and `vpl-gpu-rt` oneVPL AV1/HEVC acceleration.".into()
                } else {
                    "Enables `intel_pstate=active` hybrid P/E-core frequency scaling (omits iGPU media codecs on F/KF CPUs and mobile `thermald` on desktops).".into()
                },
                summary_zh: if has_intel_gpu && probe.has_battery {
                    "启用 `thermald` 功耗温控、`intel_pstate=active`、`i915.enable_guc=3` 核显硬解调度与 `vpl-gpu-rt` 视频加速。".into()
                } else {
                    "启用 `intel_pstate=active` 大小核调度（无核显 F/KF 与台式机自动跳过核显硬解包与移动端 `thermald`）。".into()
                },
                recommended: true,
                packages: pkgs,
                kernel_params: kparams,
                systemd_services: svcs,
                hyprland_env: BTreeMap::new(),
            });
        }
        CpuGeneration::IntelGen10To11 => {
            let mut kparams = vec!["intel_pstate=active".into()];
            if has_intel_i915 {
                // Mode 2 (HuC + GuC safe) avoids Gen10 Comet/Ice Lake GuC submission hangs while enabling HEVC HuC
                kparams.push("i915.enable_guc=2".into());
            }
            let mut pkgs = Vec::new();
            let mut svcs = Vec::new();
            if probe.has_battery {
                pkgs.push("thermald".into());
                svcs.push("thermald".into());
            }
            if has_intel_gpu {
                pkgs.extend(["intel-media-driver".into(), "libva-utils".into()]);
                if matches!(probe.cpu_model, Some(0x8C | 0x8D | 0xA7))
                    || probe.cpu_model_name.contains("-11")
                {
                    pkgs.push("vpl-gpu-rt".into());
                }
            }
            opts.push(HardwareOptimization {
                id: "opt-intel-gen10-11-core".into(),
                category: "cpu".into(),
                title_en: "Intel 10th–11th Gen Core Power & Media Pack".into(),
                title_zh: "Intel 10–11 代酷睿温控与核显媒体优化包".into(),
                summary_en: "Enables `intel_pstate=active`, plus `thermald` on laptops and VA-API / oneVPL offload when Intel iGPU is present.".into(),
                summary_zh: "启用 `intel_pstate=active`，笔记本启用 `thermald` 温控，具备 Intel 核显时启用 VA-API/oneVPL 媒体硬解。".into(),
                recommended: true,
                packages: pkgs,
                kernel_params: kparams,
                systemd_services: svcs,
                hyprland_env: BTreeMap::new(),
            });
        }
        // 2. AMD multi-series Ryzen optimization packs
        CpuGeneration::AmdRyzenAiZen5 => {
            opts.push(HardwareOptimization {
                id: "opt-amd-zen5-ryzen-ai".into(),
                category: "cpu".into(),
                title_en: "AMD Ryzen AI / Zen 5 (Strix & 9000 Series) Pack".into(),
                title_zh: "AMD Ryzen AI / Zen 5 (Strix 与 9000 系列) 优化包".into(),
                summary_en: "Configures `amd_pstate=active` CPPC EPP scaling, `iommu=pt` low-overhead DMA for RDNA3.5/XDNA NPU, and RADV/VA-API tooling.".into(),
                summary_zh: "启用 `amd_pstate=active` CPPC 能效调度、`iommu=pt` 低开销 DMA 与 RDNA3.5 / XDNA 固件媒体工具链。".into(),
                recommended: true,
                packages: vec!["libva-utils".into(), "mesa-utils".into()],
                kernel_params: vec!["amd_pstate=active".into(), "iommu=pt".into()],
                systemd_services: vec![],
                hyprland_env: BTreeMap::new(),
            });
        }
        CpuGeneration::AmdRyzenZen4 => {
            opts.push(HardwareOptimization {
                id: "opt-amd-zen4-ryzen".into(),
                category: "cpu".into(),
                title_en: "AMD Ryzen Zen 4 (7000 / 8000 / H 255) Pack".into(),
                title_zh: "AMD Ryzen Zen 4 (7000 / 8000 / H 255 系列) 优化包".into(),
                summary_en: "Configures `amd_pstate=active` autonomous EPP scaling, `iommu=pt` DMA passthrough, and RDNA3 VA-API/Vulkan verification tools.".into(),
                summary_zh: "启用 `amd_pstate=active` 自主能效调节、`iommu=pt` 与 RDNA3 核显 VA-API/Vulkan 优化栈。".into(),
                recommended: true,
                packages: vec!["libva-utils".into(), "mesa-utils".into()],
                kernel_params: vec!["amd_pstate=active".into(), "iommu=pt".into()],
                systemd_services: vec![],
                hyprland_env: BTreeMap::new(),
            });
        }
        CpuGeneration::AmdRyzenZen2To3 => {
            opts.push(HardwareOptimization {
                id: "opt-amd-zen2-3-ryzen".into(),
                category: "cpu".into(),
                title_en: "AMD Ryzen Zen 2 / Zen 3 (3000–6000 Series) Pack".into(),
                title_zh: "AMD Ryzen Zen 2 / Zen 3 (3000–6000 系列) 优化包".into(),
                summary_en: "Replaces legacy `acpi-cpufreq` with `amd_pstate=active` CPPC EPP frequency scaling for snappier boosts and lower idle draw.".into(),
                summary_zh: "以 `amd_pstate=active` CPPC 调度替代传统 acpi-cpufreq，降低待机功耗并提升单核睿频响应。".into(),
                recommended: true,
                packages: vec!["libva-utils".into()],
                kernel_params: vec!["amd_pstate=active".into()],
                systemd_services: vec![],
                hyprland_env: BTreeMap::new(),
            });
        }
        CpuGeneration::IntelOther | CpuGeneration::AmdOther | CpuGeneration::Unknown => {}
    }

    // 3. Orthogonal AMD 3D V-Cache (X3D) pack (stacks cleanly on top of Zen 3/4/5)
    if probe.is_amd_x3d() {
        let mut env = BTreeMap::new();
        env.insert("NUKA_AMD_X3D".into(), "1".into());
        opts.push(HardwareOptimization {
            id: "opt-amd-x3d-vcache".into(),
            category: "cpu".into(),
            title_en: "AMD 3D V-Cache (X3D) Gaming & CCD Scheduler Pack".into(),
            title_zh: "AMD 3D V-Cache (X3D) 缓存偏好与游戏调度优化".into(),
            summary_en: "Installs `gamemode` and configures X3D cache-aware scheduling hints (`amd_x3d_vcache` + `scx` support) for X3D processors.".into(),
            summary_zh: "安装 `gamemode` 并启用 X3D 3D 缓存 CCD 调度优化标记，提升缓存敏感型游戏与应用帧率。".into(),
            recommended: true,
            packages: vec!["gamemode".into()],
            kernel_params: vec!["amd_pstate=active".into()],
            systemd_services: vec![],
            hyprland_env: env,
        });
    }

    // 4. Orthogonal NVIDIA RTX 50-Series Blackwell pack
    if has_blackwell {
        let mut env = BTreeMap::new();
        env.insert("NUKA_NVIDIA_BLACKWELL".into(), "1".into());
        env.insert("__GL_MaxFramesAllowed".into(), "1".into());
        opts.push(HardwareOptimization {
            id: "opt-nvidia-blackwell-50".into(),
            category: "gpu".into(),
            title_en: "NVIDIA RTX 50-Series (Blackwell) Wayland Optimization".into(),
            title_zh: "NVIDIA RTX 50 系 (Blackwell) Wayland 专属优化包".into(),
            summary_en: "Enables Resizable BAR, GSP firmware, PAT memory mapping, and low-latency Wayland explicit-sync presentation for Blackwell GPUs.".into(),
            summary_zh: "为 RTX 50 系显卡启用 Resizable BAR、GSP 固件、PAT 内存映射与低延迟 Wayland 显式同步。".into(),
            recommended: true,
            packages: vec![],
            kernel_params: vec!["nvidia.NVreg_EnableResizableBar=1".into()],
            systemd_services: vec![],
            hyprland_env: env,
        });
    }

    // 5. Bare-metal x86-64-v3 CachyOS Kernel + scx BPF Scheduler Pack (opt-in toggle)
    if probe.isa_level == CpuIsaLevel::X86_64V3 {
        opts.push(HardwareOptimization {
            id: "opt-cachyos-v3-scx".into(),
            category: "kernel".into(),
            title_en: "CachyOS x86-64-v3 Kernel & scx BPF Scheduler".into(),
            title_zh: "CachyOS x86-64-v3 性能内核与 scx 调度器".into(),
            summary_en: "Installs `linux-cachyos` + `scx-scheds` (`scx_loader`) compiled for x86-64-v3 (safe on Lunar/Panther Lake & Ryzen; stock `linux` + `linux-lts` kept as fallbacks).".into(),
            summary_zh: "安装针对 x86-64-v3 优化的 `linux-cachyos` 内核与 `scx-scheds` 调度器（保留原版 `linux` 与 `linux-lts` 兜底启动项）。".into(),
            recommended: true,
            packages: vec![
                "cachyos-keyring".into(),
                "linux-cachyos".into(),
                "scx-scheds".into(),
                "scx-tools".into(),
            ],
            kernel_params: vec![],
            systemd_services: vec!["scx_loader".into()],
            hyprland_env: BTreeMap::new(),
        });
    }

    append_workstation_workload_packs(&mut opts, has_nvidia);

    opts
}

/// Append opt-in developer & GPU compute workstation packs (disabled by default to keep base image lean).
fn append_workstation_workload_packs(opts: &mut Vec<HardwareOptimization>, has_nvidia: bool) {
    opts.push(HardwareOptimization {
        id: "opt-workstation-containers".into(),
        category: "workstation".into(),
        title_en: "Container & Compatibility Pack (Docker / Distrobox)".into(),
        title_zh: "容器与开发兼容包（Docker / Distrobox / 编译工具链）".into(),
        summary_en: "Installs `base-devel`, `cmake`, `ninja`, `docker`, `docker-compose`, `distrobox`; enables `docker.service` and adds primary user to `docker` group.".into(),
        summary_zh: "安装 `base-devel`、`cmake`、`ninja`、`docker`、`docker-compose`、`distrobox`，自动启用 `docker.service` 并将主用户加入 `docker` 组。".into(),
        recommended: false,
        packages: vec![
            "base-devel".into(),
            "cmake".into(),
            "ninja".into(),
            "docker".into(),
            "docker-compose".into(),
            "distrobox".into(),
        ],
        kernel_params: vec![],
        systemd_services: vec!["docker".into()],
        hyprland_env: BTreeMap::new(),
    });

    if has_nvidia {
        opts.push(HardwareOptimization {
            id: "opt-nvidia-cuda-compute".into(),
            category: "workstation".into(),
            title_en: "NVIDIA CUDA & AI Compute Pack (CDI / GPU Containers)".into(),
            title_zh: "NVIDIA CUDA 与 AI 算力包（容器 GPU 透传）".into(),
            summary_en: "Installs `cuda`, `cudnn`, `nvidia-container-toolkit` and generates `/etc/cdi/nvidia.yaml` for `docker --gpus all` & `distrobox create --nvidia`.".into(),
            summary_zh: "安装 `cuda`、`cudnn`、`nvidia-container-toolkit` 并自动生成 CDI 配置，开箱支持 `docker --gpus all` 与 `distrobox --nvidia` 算力隔离。".into(),
            recommended: false,
            packages: vec![
                "cuda".into(),
                "cudnn".into(),
                "nvidia-container-toolkit".into(),
            ],
            kernel_params: vec![],
            systemd_services: vec![],
            hyprland_env: BTreeMap::new(),
        });
    }
}

/// Resolve a complete hardware plan from orthogonal capabilities (CPU vendor, live DRM GPUs,
/// chassis form factor, VM detection, and optional enabled quirks). Applies all recommended
/// hardware optimizations by default; use [`resolve_hardware_plan_with_optimizations`] when
/// the user explicitly selects/deselects optimization packs during installation.
#[must_use]
pub fn resolve_hardware_plan(
    probe: &HostHardwareProbe,
    quirks: &QuirksRegistry,
    explicitly_enabled_quirks: &[&str],
) -> HardwarePlan {
    resolve_hardware_plan_with_optimizations(probe, quirks, explicitly_enabled_quirks, None)
}

/// Resolve a complete hardware plan with explicit user selection of hardware optimization packs.
/// When `explicitly_enabled_optimizations` is `None`, all packs marked `recommended: true` for
/// the detected hardware are enabled automatically; when `Some(ids)`, only those pack IDs are applied.
#[must_use]
pub fn resolve_hardware_plan_with_optimizations(
    probe: &HostHardwareProbe,
    quirks: &QuirksRegistry,
    explicitly_enabled_quirks: &[&str],
    explicitly_enabled_optimizations: Option<&[&str]>,
) -> HardwarePlan {
    let mut plan = HardwarePlan {
        packages: [
            // Lean 64-bit workstation base: dual kernel on bare-metal (`linux-lts` trimmed on VMs),
            // audio + wireless + power (`linux-firmware-*` split packages selected orthogonally).
            "linux",
            "linux-lts",
            "sof-firmware",
            "alsa-ucm-conf",
            "mesa",
            "iwd",
            "networkmanager",
            "bluez",
            "bluez-utils",
            "power-profiles-daemon",
        ]
        .into_iter()
        .map(str::to_owned)
        .collect(),
        forbidden_packages: ["tlp", "tuned-ppd", "amdvlk"]
            .into_iter()
            .map(str::to_owned)
            .collect(),
        mkinitcpio_modules: Vec::new(),
        kernel_params: vec!["quiet".into(), "splash".into()],
        systemd_services: Vec::new(),
        hyprland_env: BTreeMap::new(),
        applied_quirks: Vec::new(),
        applied_optimizations: Vec::new(),
        detected_cpu_generation: probe.cpu_generation(),
        enable_cachyos_v3: false,
    };

    apply_cpu_capabilities(probe, &mut plan);
    apply_gpu_capabilities(&probe.gpus, probe.has_battery, &mut plan);
    apply_firmware_capabilities(probe, &mut plan);
    apply_form_factor_capabilities(probe, &mut plan);
    apply_hardware_optimizations(probe, explicitly_enabled_optimizations, &mut plan);
    apply_quirks(probe, quirks, explicitly_enabled_quirks, &mut plan);

    plan
}

fn apply_firmware_capabilities(probe: &HostHardwareProbe, plan: &mut HardwarePlan) {
    let hypervisor = detect_effective_hypervisor(probe);
    if probe.is_vm || hypervisor != HypervisorKind::None {
        // Virtual machines use emulated display/NIC/audio and need zero bare-metal firmware blobs.
        plan.packages.remove("linux-firmware");
        plan.packages.remove("sof-firmware");
        return;
    }

    let mut matched = false;
    match probe.cpu_vendor {
        CpuVendor::Intel => {
            plan.packages.insert("linux-firmware-intel".into());
            // Modern Intel Lunar Lake / Panther Lake laptops mount Cirrus SoundWire smart amps
            // (CS35L56 / CS42L43) on the ACPI SoundWire bus rather than PCI; bundle firmware directly.
            if probe.has_battery {
                plan.packages.insert("linux-firmware-cirrus".into());
            }
            matched = true;
        }
        CpuVendor::Amd => {
            plan.packages.insert("linux-firmware-amd".into());
            matched = true;
        }
        CpuVendor::Unknown => {}
    }

    for gpu in &probe.gpus {
        match gpu.vendor {
            GpuVendor::Intel => {
                plan.packages.insert("linux-firmware-intel".into());
                matched = true;
            }
            GpuVendor::Amd => {
                plan.packages.insert("linux-firmware-amd".into());
                plan.packages.insert("linux-firmware-amdgpu".into());
                matched = true;
            }
            GpuVendor::Nvidia => {
                plan.packages.insert("linux-firmware-nvidia".into());
                matched = true;
            }
            GpuVendor::Virtio | GpuVendor::Vmware | GpuVendor::Unknown => {}
        }
    }

    for raw_vendor in &probe.pci_vendors {
        let v = raw_vendor.trim().to_ascii_lowercase();
        let pkg = match v.as_str() {
            "0x8086" | "8086" => Some("linux-firmware-intel"),
            "0x1022" | "1022" => Some("linux-firmware-amd"),
            "0x1002" | "1002" => {
                plan.packages.insert("linux-firmware-amd".into());
                Some("linux-firmware-amdgpu")
            }
            "0x10de" | "10de" => Some("linux-firmware-nvidia"),
            "0x14c3" | "14c3" => Some("linux-firmware-mediatek"),
            "0x10ec" | "10ec" => Some("linux-firmware-realtek"),
            "0x168c" | "168c" | "0x17cb" | "17cb" => Some("linux-firmware-atheros"),
            "0x14e4" | "14e4" => Some("linux-firmware-broadcom"),
            "0x1013" | "1013" => Some("linux-firmware-cirrus"),
            "0x104c" | "104c" => Some("linux-firmware-ti"),
            _ => None,
        };
        if let Some(p) = pkg {
            plan.packages.insert(p.into());
            matched = true;
        }
    }

    if !matched {
        plan.packages.insert("linux-firmware".into());
    }
}

fn apply_cpu_capabilities(probe: &HostHardwareProbe, plan: &mut HardwarePlan) {
    let hypervisor = detect_effective_hypervisor(probe);
    let is_vm = probe.is_vm || hypervisor != HypervisorKind::None;
    let uses_modern_intel_xe = probe
        .gpus
        .iter()
        .any(|g| g.vendor == GpuVendor::Intel && g.kernel_driver.as_deref() == Some("xe"));
    match probe.cpu_vendor {
        CpuVendor::Intel => {
            plan.packages.insert("intel-ucode".into());
            // On Lunar Lake / Panther Lake (`xe` driver), `thermald --adaptive` has known OEM DPTF
            // clamping bugs (dropping PL1 / 400 MHz lockups) while hardware HWP + kernel 6.18+ SoC
            // power slider + `power-profiles-daemon` EPP handle thermals cleanly. Desktops without a
            // battery (`has_battery == false`) also lack OEM DPTF tables and can conflict with BIOS
            // power limits. Only auto-enable `thermald` on older legacy `i915` bare-metal laptops.
            if !is_vm && !uses_modern_intel_xe && probe.has_battery {
                plan.packages.insert("thermald".into());
                push_unique(&mut plan.systemd_services, "thermald");
            }
        }
        CpuVendor::Amd => {
            plan.packages.insert("amd-ucode".into());
            plan.forbidden_packages.insert("thermald".into());
            push_unique(&mut plan.kernel_params, "amd_pstate=active");
        }
        CpuVendor::Unknown => {
            plan.packages.insert("intel-ucode".into());
            plan.packages.insert("amd-ucode".into());
        }
    }
}

/// Apply user-selected (or default recommended) hardware optimization packs cleanly.
fn apply_hardware_optimizations(
    probe: &HostHardwareProbe,
    explicitly_enabled: Option<&[&str]>,
    plan: &mut HardwarePlan,
) {
    let recommended = recommend_hardware_optimizations(probe);
    for opt in &recommended {
        let active = match explicitly_enabled {
            Some(ids) => ids.contains(&opt.id.as_str()),
            None => opt.recommended,
        };
        if !active {
            continue;
        }
        for pkg in &opt.packages {
            if !plan.forbidden_packages.contains(pkg) {
                plan.packages.insert(pkg.clone());
            }
        }
        for param in &opt.kernel_params {
            push_unique(&mut plan.kernel_params, param);
        }
        for svc in &opt.systemd_services {
            push_unique(&mut plan.systemd_services, svc);
        }
        for (k, v) in &opt.hyprland_env {
            plan.hyprland_env.insert(k.clone(), v.clone());
        }
        if opt.id == "opt-cachyos-v3-scx" {
            plan.enable_cachyos_v3 = true;
            if plan.packages.contains("nvidia-open-dkms") {
                plan.packages.insert("linux-cachyos-headers".into());
            }
        }
        plan.applied_optimizations.push(opt.id.clone());
    }
}

#[allow(clippy::too_many_lines)]
fn apply_gpu_capabilities(gpus: &[GpuDevice], has_battery: bool, plan: &mut HardwarePlan) {
    let mut has_igpu = false;
    let mut has_nvidia = false;
    let mut has_blackwell = false;

    for gpu in gpus {
        match gpu.vendor {
            GpuVendor::Intel => {
                has_igpu = true;
                plan.packages.insert("vulkan-intel".into());
                plan.packages.insert("intel-media-driver".into());
                let drm = gpu
                    .kernel_driver
                    .as_deref()
                    .filter(|d| matches!(*d, "xe" | "i915"))
                    .unwrap_or("xe");
                push_unique(&mut plan.mkinitcpio_modules, drm);
            }
            GpuVendor::Amd => {
                has_igpu = true;
                plan.packages.insert("vulkan-radeon".into());
                plan.packages.insert("libva-utils".into());
                push_unique(&mut plan.mkinitcpio_modules, "amdgpu");
            }
            GpuVendor::Nvidia => {
                has_nvidia = true;
                if gpu.is_nvidia_blackwell() {
                    has_blackwell = true;
                }
                // Enforce open kernel module (mandatory for RTX 50-series Blackwell & preferred for Turing+).
                plan.forbidden_packages.insert("nvidia".into());
                plan.forbidden_packages.insert("nvidia-dkms".into());
                for pkg in [
                    "linux-headers",
                    "linux-lts-headers",
                    "nvidia-open-dkms",
                    "nvidia-utils",
                    "nvidia-settings",
                    "opencl-nvidia",
                    "vulkan-icd-loader",
                    "libva-nvidia-driver",
                    "egl-wayland",
                    "egl-gbm",
                ] {
                    plan.packages.insert(pkg.into());
                }
                for m in ["nvidia", "nvidia_modeset", "nvidia_uvm", "nvidia_drm"] {
                    push_unique(&mut plan.mkinitcpio_modules, m);
                }
                for param in [
                    "nvidia_drm.modeset=1",
                    "nvidia_drm.fbdev=1",
                    "nvidia.NVreg_PreserveVideoMemoryAllocations=1",
                    "nvidia.NVreg_TemporaryFilePath=/var/tmp",
                    "nvidia.NVreg_EnableGpuFirmware=1",
                    "nvidia.NVreg_UsePageAttributeTable=1",
                ] {
                    push_unique(&mut plan.kernel_params, param);
                }
                for svc in ["nvidia-suspend", "nvidia-hibernate", "nvidia-resume"] {
                    push_unique(&mut plan.systemd_services, svc);
                }
            }
            GpuVendor::Virtio => {
                plan.packages.insert("vulkan-virtio".into());
                plan.packages.insert("vulkan-swrast".into());
                push_unique(&mut plan.mkinitcpio_modules, "virtio_gpu");
            }
            GpuVendor::Vmware => {
                plan.packages.insert("vulkan-icd-loader".into());
                plan.packages.insert("vulkan-swrast".into());
                push_unique(&mut plan.mkinitcpio_modules, "vmwgfx");
            }
            GpuVendor::Unknown => {}
        }
    }

    if has_nvidia {
        plan.hyprland_env
            .insert("NVD_BACKEND".into(), "direct".into());
        if has_battery {
            push_unique(&mut plan.systemd_services, "nvidia-powerd");
        }
        if has_blackwell {
            // Core Blackwell open-module flags are applied automatically; full tuning pack
            // (`opt-nvidia-blackwell-50`) also surfaces cleanly in installer-gui for user control.
        }
        if has_igpu {
            // Hybrid laptops keep desktop & video decode on the power-efficient iGPU so RTD3
            // D3cold can sleep the NVIDIA dGPU; games/CUDA offload explicitly via `prime-run`.
            plan.packages.insert("nvidia-prime".into());
            plan.hyprland_env
                .insert("NUKA_HYBRID_GPU".into(), "1".into());
        } else {
            plan.hyprland_env
                .insert("LIBVA_DRIVER_NAME".into(), "nvidia".into());
            plan.hyprland_env
                .insert("GBM_BACKEND".into(), "nvidia-drm".into());
            plan.hyprland_env
                .insert("__GLX_VENDOR_LIBRARY_NAME".into(), "nvidia".into());
            plan.hyprland_env
                .insert("__GL_GSYNC_ALLOWED".into(), "1".into());
            plan.hyprland_env
                .insert("__GL_VRR_ALLOWED".into(), "1".into());
        }
    }
}

fn apply_form_factor_capabilities(probe: &HostHardwareProbe, plan: &mut HardwarePlan) {
    if probe.has_battery {
        push_unique(&mut plan.kernel_params, "mem_sleep_default=s2idle");
    }
    let hypervisor = detect_effective_hypervisor(probe);
    if probe.is_vm || hypervisor != HypervisorKind::None {
        // VMs use emulated graphics/NIC/audio and do not need bare-metal firmware blobs or a second LTS kernel.
        plan.packages.remove("linux-firmware");
        plan.packages.remove("sof-firmware");
        plan.packages.remove("linux-lts");
        plan.packages.remove("linux-lts-headers");
        plan.packages.insert("vulkan-swrast".into());
        plan.hyprland_env.insert("NUKA_VM_MODE".into(), "1".into());
        push_unique(&mut plan.kernel_params, "video=1920x1080");
        push_unique(&mut plan.systemd_services, "nuka-vm-nic-offload");
        match hypervisor {
            HypervisorKind::Vmware => {
                plan.packages.insert("open-vm-tools".into());
                push_unique(&mut plan.systemd_services, "vmtoolsd");
                push_unique(&mut plan.systemd_services, "vmware-vmblock-fuse");
            }
            HypervisorKind::QemuKvm => {
                plan.packages.insert("qemu-guest-agent".into());
                plan.packages.insert("spice-vdagent".into());
                push_unique(&mut plan.systemd_services, "qemu-guest-agent");
            }
            HypervisorKind::VirtualBox
            | HypervisorKind::HyperV
            | HypervisorKind::Other
            | HypervisorKind::None => {}
        }
    }
}

fn detect_effective_hypervisor(probe: &HostHardwareProbe) -> HypervisorKind {
    if probe.hypervisor != HypervisorKind::None {
        return probe.hypervisor;
    }
    let hay = format!("{} {}", probe.dmi_vendor, probe.dmi_product).to_ascii_lowercase();
    if hay.contains("vmware") || probe.gpus.iter().any(|g| g.vendor == GpuVendor::Vmware) {
        HypervisorKind::Vmware
    } else if hay.contains("qemu")
        || hay.contains("kvm")
        || probe.gpus.iter().any(|g| g.vendor == GpuVendor::Virtio)
    {
        HypervisorKind::QemuKvm
    } else if hay.contains("virtualbox") {
        HypervisorKind::VirtualBox
    } else if hay.contains("microsoft corporation") && hay.contains("virtual") {
        HypervisorKind::HyperV
    } else if probe.is_vm {
        HypervisorKind::Other
    } else {
        HypervisorKind::None
    }
}

fn apply_quirks(
    probe: &HostHardwareProbe,
    quirks: &QuirksRegistry,
    explicitly_enabled_quirks: &[&str],
    plan: &mut HardwarePlan,
) {
    for q in &quirks.quirks {
        let requested = explicitly_enabled_quirks.contains(&q.id.as_str());
        if !q.enabled_by_default && !requested {
            continue;
        }
        if !quirk_matches(q, probe) {
            continue;
        }
        for pkg in &q.extra_packages {
            plan.packages.insert(pkg.clone());
        }
        for param in &q.kernel_params {
            push_unique(&mut plan.kernel_params, param);
        }
        for svc in &q.systemd_services {
            push_unique(&mut plan.systemd_services, svc);
        }
        for (k, v) in &q.hyprland_env {
            plan.hyprland_env.insert(k.clone(), v.clone());
        }
        plan.applied_quirks.push(q.id.clone());
    }
}

fn quirk_matches(q: &HardwareQuirk, probe: &HostHardwareProbe) -> bool {
    if let Some(want_cpu) = q.match_cpu_vendor
        && want_cpu != probe.cpu_vendor
    {
        return false;
    }
    if let Some(want_drv) = &q.match_gpu_driver {
        let hit = probe
            .gpus
            .iter()
            .any(|g| g.kernel_driver.as_deref() == Some(want_drv.as_str()));
        if !hit {
            return false;
        }
    }
    if !q.match_dmi_keywords.is_empty() {
        let hay = format!("{} {}", probe.dmi_vendor, probe.dmi_product).to_ascii_lowercase();
        if !q
            .match_dmi_keywords
            .iter()
            .any(|kw| hay.contains(&kw.to_ascii_lowercase()))
        {
            return false;
        }
    }
    true
}

fn has_ryzen_series_digit(lower_model: &str, leading_digits: &[char]) -> bool {
    lower_model.split_whitespace().any(|tok| {
        let mut chars = tok.chars();
        let Some(first) = chars.next() else {
            return false;
        };
        if !leading_digits.contains(&first) {
            return false;
        }
        // Match 4-digit Ryzen SKU tokens like `7840hs`, `8845hs`, `9950x3d` (never tier digits like `7` in `Ryzen 7`).
        let digits = tok.chars().take_while(char::is_ascii_digit).count();
        digits == 4
    })
}

fn push_unique(list: &mut Vec<String>, item: &str) {
    if !list.iter().any(|existing| existing == item) {
        list.push(item.to_owned());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_intel_lunar_lake_and_legacy_i915_without_static_profiles() {
        let quirks = QuirksRegistry::empty();

        let lnl = HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            cpu_family: Some(6),
            cpu_model: Some(0xBD),
            cpu_model_name: "Intel(R) Core(TM) Ultra 7 258V".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Intel,
                pci_vendor_id: "0x8086".into(),
                pci_device_id: "0x64a0".into(),
                kernel_driver: Some("xe".into()),
                is_boot_vga: true,
                detected_via_pci_fallback: false,
            }],
            has_battery: true,
            is_vm: false,
            hypervisor: HypervisorKind::None,
            dmi_vendor: "LENOVO".into(),
            dmi_product: "ThinkPad X1 Carbon Gen 13".into(),
            pci_vendors: ["0x8086".into()].into_iter().collect(),
        };
        let plan = resolve_hardware_plan(&lnl, &quirks, &[]);
        assert!(plan.packages.contains("intel-ucode"));
        assert!(plan.packages.contains("linux-firmware-intel"));
        assert!(plan.packages.contains("linux-firmware-cirrus"));
        assert!(!plan.packages.contains("linux-firmware-nvidia"));
        assert!(!plan.packages.contains("linux-firmware-amdgpu"));
        assert!(plan.packages.contains("vulkan-intel"));
        assert!(plan.packages.contains("intel-media-driver"));
        assert!(plan.packages.contains("sof-firmware"));
        assert!(plan.enable_cachyos_v3);
        assert!(plan.packages.contains("linux-cachyos"));
        assert!(plan.packages.contains("scx-scheds"));
        assert!(plan.packages.contains("scx-tools"));
        assert!(plan.packages.contains("linux-lts"));
        assert!(plan.systemd_services.contains(&"scx_loader".into()));
        // Modern Intel `xe` platforms (Lunar Lake / Panther Lake) skip `thermald` by default
        assert!(!plan.systemd_services.contains(&"thermald".into()));
        assert_eq!(plan.mkinitcpio_modules, vec!["xe"]);
        assert!(
            plan.kernel_params
                .contains(&"mem_sleep_default=s2idle".into())
        );

        // Legacy Intel automatically follows bound `i915` driver and retains `thermald`
        let older_intel = HostHardwareProbe {
            cpu_model: Some(0x9A),
            cpu_model_name: "12th Gen Intel(R) Core(TM) i7-12700H".into(),
            gpus: vec![GpuDevice {
                kernel_driver: Some("i915".into()),
                ..lnl.gpus[0].clone()
            }],
            ..lnl
        };
        let older_plan = resolve_hardware_plan(&older_intel, &quirks, &[]);
        assert_eq!(older_plan.mkinitcpio_modules, vec!["i915"]);
        assert!(older_plan.systemd_services.contains(&"thermald".into()));

        // Verify x86-64-v3 CPU flags parser (rejects AVX-only legacy CPUs, accepts Lunar/Panther Lake)
        assert_eq!(
            CpuIsaLevel::from_cpuinfo_flags(
                "flags\t\t: fpu vme avx avx2 bmi1 bmi2 fma movbe f16c abm xsave\n"
            ),
            CpuIsaLevel::X86_64V3
        );
        assert_eq!(
            CpuIsaLevel::from_cpuinfo_flags("flags\t\t: fpu vme sse4_2 avx xsave\n"),
            CpuIsaLevel::Baseline
        );
    }

    #[test]
    #[allow(clippy::too_many_lines)]
    fn resolves_amd_ryzen_7_h255_and_hybrid_nvidia_compositely() {
        let quirks_path = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("hardware")
            .join("quirks.toml");
        let quirks = QuirksRegistry::load_from_file(&quirks_path).expect("load quirks.toml");

        let amd_h255 = HostHardwareProbe {
            cpu_vendor: CpuVendor::Amd,
            cpu_family: Some(0x19),
            cpu_model: Some(0x75),
            cpu_model_name: "AMD Ryzen 7 H 255 w/ Radeon 780M Graphics".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Amd,
                pci_vendor_id: "0x1002".into(),
                pci_device_id: "0x15bf".into(),
                kernel_driver: Some("amdgpu".into()),
                is_boot_vga: true,
                detected_via_pci_fallback: false,
            }],
            has_battery: true,
            is_vm: false,
            hypervisor: HypervisorKind::None,
            dmi_vendor: "LENOVO".into(),
            dmi_product: "ThinkBook 14+ AHP".into(),
            pci_vendors: ["0x1022".into(), "0x1002".into(), "0x14c3".into()]
                .into_iter()
                .collect(),
        };
        let plan = resolve_hardware_plan(&amd_h255, &quirks, &[]);
        assert!(plan.packages.contains("amd-ucode"));
        assert!(plan.packages.contains("linux-firmware-amdgpu"));
        assert!(plan.packages.contains("linux-firmware-mediatek"));
        assert!(!plan.packages.contains("linux-firmware-intel"));
        assert!(!plan.packages.contains("linux-firmware-nvidia"));
        assert!(plan.packages.contains("vulkan-radeon"));
        assert!(!plan.packages.contains("thermald"));
        assert!(plan.forbidden_packages.contains("thermald"));
        assert_eq!(plan.mkinitcpio_modules, vec!["amdgpu"]);
        assert!(plan.kernel_params.contains(&"amd_pstate=active".into()));
        assert!(
            !plan
                .kernel_params
                .contains(&"amdgpu.dcdebugmask=0x10".into())
        );

        // Explicitly enabling the optional PSR quirk appends its kernel param cleanly
        let plan_with_quirk = resolve_hardware_plan(&amd_h255, &quirks, &["amd-edp-psr-flicker"]);
        assert!(
            plan_with_quirk
                .kernel_params
                .contains(&"amdgpu.dcdebugmask=0x10".into())
        );
        assert_eq!(plan_with_quirk.applied_quirks, vec!["amd-edp-psr-flicker"]);

        // Composing AMD iGPU + NVIDIA dGPU works automatically with zero combinatorial profile explosion
        let mut hybrid = amd_h255;
        hybrid.gpus.push(GpuDevice {
            vendor: GpuVendor::Nvidia,
            pci_vendor_id: "0x10de".into(),
            pci_device_id: "0x28e0".into(),
            kernel_driver: Some("nouveau".into()),
            is_boot_vga: false,
            detected_via_pci_fallback: false,
        });
        let hybrid_plan = resolve_hardware_plan(&hybrid, &quirks, &[]);
        assert!(hybrid_plan.packages.contains("amd-ucode"));
        assert!(hybrid_plan.packages.contains("vulkan-radeon"));
        assert!(hybrid_plan.packages.contains("nvidia-open-dkms"));
        assert_eq!(
            hybrid_plan
                .hyprland_env
                .get("NUKA_HYBRID_GPU")
                .map(String::as_str),
            Some("1")
        );

        // VMware Workstation guest automatically gets open-vm-tools + vmwgfx + vulkan-swrast for GPUI
        let vmware = HostHardwareProbe {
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
            pci_vendors: ["0x15ad".into()].into_iter().collect(),
        };
        let vm_plan = resolve_hardware_plan(&vmware, &quirks, &[]);
        let accelerated =
            resolve_hardware_plan_with_optimizations(&vmware, &quirks, &[], Some(&[]));
        assert!(
            !accelerated
                .hyprland_env
                .contains_key("LIBGL_ALWAYS_SOFTWARE")
        );
        assert!(!accelerated.hyprland_env.contains_key("QT_QUICK_BACKEND"));
        assert!(accelerated.hyprland_env.contains_key("NUKA_VM_MODE"));
        assert!(
            accelerated
                .kernel_params
                .contains(&"video=1920x1080".into())
        );
        assert!(vm_plan.packages.contains("open-vm-tools"));
        assert!(vm_plan.packages.contains("vulkan-swrast"));
        assert!(!vm_plan.packages.contains("linux-firmware"));
        assert!(!vm_plan.packages.contains("linux-firmware-intel"));
        assert!(!vm_plan.packages.contains("sof-firmware"));
        assert!(!vm_plan.packages.contains("linux-lts"));
        assert!(!vm_plan.enable_cachyos_v3);
        assert!(!vm_plan.packages.contains("linux-cachyos"));
        assert!(!vm_plan.packages.contains("lib32-mesa"));
        assert!(!vm_plan.packages.contains("gtkmm3"));
        assert_eq!(vm_plan.mkinitcpio_modules, vec!["vmwgfx"]);
        assert!(vm_plan.systemd_services.contains(&"vmtoolsd".into()));
        assert_eq!(
            vm_plan
                .hyprland_env
                .get("QT_QUICK_BACKEND")
                .map(String::as_str),
            Some("software")
        );
    }

    #[test]
    #[allow(clippy::too_many_lines)]
    fn resolves_nvidia_rtx_50_blackwell_desktop_and_hybrid_laptop() {
        let quirks = QuirksRegistry::empty();
        let rtx5090_desktop = HostHardwareProbe {
            cpu_vendor: CpuVendor::Amd,
            cpu_family: Some(0x1A),
            cpu_model: Some(0x44),
            cpu_model_name: "AMD Ryzen 9 9950X3D".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Nvidia,
                pci_vendor_id: "0x10de".into(),
                pci_device_id: "0x2b85".into(), // RTX 5090 (GB202 Blackwell)
                kernel_driver: Some("nvidia".into()),
                is_boot_vga: true,
                detected_via_pci_fallback: false,
            }],
            has_battery: false,
            is_vm: false,
            hypervisor: HypervisorKind::None,
            dmi_vendor: "ASUS".into(),
            dmi_product: "ROG Crosshair".into(),
            pci_vendors: ["0x10de".into()].into_iter().collect(),
        };

        let desk_plan = resolve_hardware_plan(&rtx5090_desktop, &quirks, &[]);
        assert!(desk_plan.packages.contains("nvidia-open-dkms"));
        assert!(desk_plan.packages.contains("linux-cachyos-headers"));
        assert!(desk_plan.packages.contains("egl-gbm"));
        assert!(desk_plan.packages.contains("egl-wayland"));
        assert!(desk_plan.packages.contains("libva-nvidia-driver"));
        assert!(desk_plan.packages.contains("nvidia-settings"));
        assert!(desk_plan.packages.contains("opencl-nvidia"));
        assert!(desk_plan.forbidden_packages.contains("nvidia"));
        assert!(desk_plan.forbidden_packages.contains("nvidia-dkms"));
        assert!(
            desk_plan
                .kernel_params
                .contains(&"nvidia.NVreg_PreserveVideoMemoryAllocations=1".into())
        );
        assert!(
            desk_plan
                .kernel_params
                .contains(&"nvidia.NVreg_TemporaryFilePath=/var/tmp".into())
        );
        assert!(
            desk_plan
                .kernel_params
                .contains(&"nvidia.NVreg_EnableResizableBar=1".into())
        );
        assert_eq!(
            desk_plan
                .hyprland_env
                .get("NUKA_NVIDIA_BLACKWELL")
                .map(String::as_str),
            Some("1")
        );
        assert_eq!(
            desk_plan
                .hyprland_env
                .get("GBM_BACKEND")
                .map(String::as_str),
            Some("nvidia-drm")
        );
        assert!(!desk_plan.packages.contains("nvidia-prime"));

        // Hybrid RTX 5070 Ti laptop gets nvidia-prime + nvidia-powerd + keeps desktop on iGPU
        let rtx50_laptop = HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            cpu_family: Some(6),
            cpu_model: Some(0xCC),
            cpu_model_name: "Intel(R) Core(TM) Ultra 9 388H".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![
                GpuDevice {
                    vendor: GpuVendor::Intel,
                    pci_vendor_id: "0x8086".into(),
                    pci_device_id: "0x64a0".into(),
                    kernel_driver: Some("xe".into()),
                    is_boot_vga: true,
                    detected_via_pci_fallback: false,
                },
                GpuDevice {
                    vendor: GpuVendor::Nvidia,
                    pci_vendor_id: "0x10de".into(),
                    pci_device_id: "0x2c05".into(), // RTX 5070 Ti Blackwell
                    kernel_driver: Some("nvidia".into()),
                    is_boot_vga: false,
                    detected_via_pci_fallback: false,
                },
            ],
            has_battery: true,
            is_vm: false,
            hypervisor: HypervisorKind::None,
            dmi_vendor: "Lenovo".into(),
            dmi_product: "Legion Pro".into(),
            pci_vendors: ["0x8086".into(), "0x10de".into()].into_iter().collect(),
        };
        let lap_plan = resolve_hardware_plan(&rtx50_laptop, &quirks, &[]);
        assert!(lap_plan.packages.contains("nvidia-prime"));
        assert!(lap_plan.systemd_services.contains(&"nvidia-powerd".into()));
        assert_eq!(
            lap_plan
                .hyprland_env
                .get("NUKA_HYBRID_GPU")
                .map(String::as_str),
            Some("1")
        );
        assert!(!lap_plan.hyprland_env.contains_key("GBM_BACKEND"));
    }

    #[test]
    #[allow(clippy::too_many_lines)]
    fn recommends_and_applies_generation_specific_intel_and_amd_optimizations_with_opt_out() {
        let quirks = QuirksRegistry::empty();

        let make_bare_probe =
            |vendor, fam, model, name: &str, gpu_vendor, drv: &str| HostHardwareProbe {
                cpu_vendor: vendor,
                cpu_family: Some(fam),
                cpu_model: Some(model),
                cpu_model_name: name.into(),
                isa_level: CpuIsaLevel::X86_64V3,
                gpus: vec![GpuDevice {
                    vendor: gpu_vendor,
                    pci_vendor_id: if gpu_vendor == GpuVendor::Intel {
                        "0x8086".into()
                    } else {
                        "0x1002".into()
                    },
                    pci_device_id: "0x0001".into(),
                    kernel_driver: Some(drv.into()),
                    is_boot_vga: true,
                    detected_via_pci_fallback: false,
                }],
                has_battery: true,
                is_vm: false,
                hypervisor: HypervisorKind::None,
                dmi_vendor: "OEM".into(),
                dmi_product: "Laptop".into(),
                pci_vendors: BTreeSet::new(),
            };

        // 1. Intel Lunar Lake (0xBD), Panther Lake (0xCC), Wildcat Lake (0xD5)
        let lnl = make_bare_probe(
            CpuVendor::Intel,
            6,
            0xBD,
            "Intel Core Ultra 7 258V",
            GpuVendor::Intel,
            "xe",
        );
        assert_eq!(lnl.cpu_generation(), CpuGeneration::IntelLunarLake);
        let lnl_opts = recommend_hardware_optimizations(&lnl);
        assert!(
            lnl_opts
                .iter()
                .any(|o| o.id == "opt-intel-xe2-xe3-soc" && o.recommended)
        );
        assert!(
            lnl_opts
                .iter()
                .any(|o| o.id == "opt-intel-ai-npu" && !o.recommended)
        );
        let lnl_plan = resolve_hardware_plan(&lnl, &quirks, &[]);
        assert!(lnl_plan.kernel_params.contains(&"xe.enable_guc=1".into()));
        assert!(lnl_plan.packages.contains("vpl-gpu-rt"));
        assert!(!lnl_plan.packages.contains("intel-compute-runtime")); // NPU is opt-in

        let ptl = make_bare_probe(
            CpuVendor::Intel,
            6,
            0xCC,
            "Intel Core Ultra 7 358H",
            GpuVendor::Intel,
            "xe",
        );
        assert_eq!(ptl.cpu_generation(), CpuGeneration::IntelPantherLake);
        let ptl_opts = recommend_hardware_optimizations(&ptl);
        assert!(ptl_opts.iter().any(|o| o.id == "opt-intel-xe2-xe3-soc"));
        assert!(ptl_opts.iter().any(|o| o.id == "opt-intel-ai-npu"));

        let wcl = make_bare_probe(
            CpuVendor::Intel,
            6,
            0xD5,
            "Intel Core 3 310U",
            GpuVendor::Intel,
            "xe",
        );
        assert_eq!(wcl.cpu_generation(), CpuGeneration::IntelWildcatLake);
        let wcl_opts = recommend_hardware_optimizations(&wcl);
        assert!(wcl_opts.iter().any(|o| o.id == "opt-intel-xe2-xe3-soc"));
        // Wildcat Lake omits the NPU -> must NOT advertise NPU pack
        assert!(!wcl_opts.iter().any(|o| o.id == "opt-intel-ai-npu"));

        // 2. Intel 10th–11th Gen & 12th–14th Gen Hybrid
        let gen10 = make_bare_probe(
            CpuVendor::Intel,
            6,
            0xA5,
            "Intel Core i7-10710U",
            GpuVendor::Intel,
            "i915",
        );
        assert_eq!(gen10.cpu_generation(), CpuGeneration::IntelGen10To11);
        let gen10_plan = resolve_hardware_plan(&gen10, &quirks, &[]);
        assert!(
            gen10_plan
                .kernel_params
                .contains(&"i915.enable_guc=2".into())
        );
        assert!(gen10_plan.systemd_services.contains(&"thermald".into()));

        let gen14 = make_bare_probe(
            CpuVendor::Intel,
            6,
            0xB7,
            "Intel Core i9-14900HX",
            GpuVendor::Intel,
            "i915",
        );
        assert_eq!(gen14.cpu_generation(), CpuGeneration::IntelGen12To14Hybrid);
        let gen14_plan = resolve_hardware_plan(&gen14, &quirks, &[]);
        assert!(
            gen14_plan
                .kernel_params
                .contains(&"i915.enable_guc=3".into())
        );
        assert!(gen14_plan.packages.contains("vpl-gpu-rt"));

        // 3. AMD Multi-Series: Zen 5 / Ryzen AI 300, Zen 4 / H 255, Zen 3, and X3D stacking
        let zen5_ai = make_bare_probe(
            CpuVendor::Amd,
            0x1A,
            0x24,
            "AMD Ryzen AI 9 HX 370",
            GpuVendor::Amd,
            "amdgpu",
        );
        assert_eq!(zen5_ai.cpu_generation(), CpuGeneration::AmdRyzenAiZen5);
        let zen5_plan = resolve_hardware_plan(&zen5_ai, &quirks, &[]);
        assert!(
            zen5_plan
                .applied_optimizations
                .contains(&"opt-amd-zen5-ryzen-ai".into())
        );
        assert!(zen5_plan.kernel_params.contains(&"iommu=pt".into()));

        let zen3 = make_bare_probe(
            CpuVendor::Amd,
            0x19,
            0x21,
            "AMD Ryzen 7 5800X3D",
            GpuVendor::Amd,
            "amdgpu",
        );
        assert_eq!(zen3.cpu_generation(), CpuGeneration::AmdRyzenZen2To3);
        assert!(zen3.is_amd_x3d());
        let zen3_plan = resolve_hardware_plan(&zen3, &quirks, &[]);
        assert!(
            zen3_plan
                .applied_optimizations
                .contains(&"opt-amd-zen2-3-ryzen".into())
        );
        assert!(
            zen3_plan
                .applied_optimizations
                .contains(&"opt-amd-x3d-vcache".into())
        );
        assert!(zen3_plan.packages.contains("gamemode"));

        // 4. User explicitly opts OUT of ALL optimization packs during install
        let opt_out = resolve_hardware_plan_with_optimizations(&gen14, &quirks, &[], Some(&[]));
        assert_eq!(opt_out.applied_optimizations, Vec::<String>::new());
        assert!(!opt_out.enable_cachyos_v3);
        assert!(!opt_out.packages.contains("linux-cachyos"));
        assert!(!opt_out.kernel_params.contains(&"i915.enable_guc=3".into()));
    }

    #[test]
    fn resolves_intel_kf_desktop_without_igpu_codecs_or_mobile_thermald() {
        let quirks = QuirksRegistry::empty();
        // Issue #5: i5-14600KF (no iGPU) + RTX 5060 Ti Blackwell (0x2d04), desktop (`has_battery: false`)
        let kf_desktop = HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            cpu_family: Some(6),
            cpu_model: Some(0xBF),
            cpu_model_name: "Intel(R) Core(TM) i5-14600KF".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Nvidia,
                pci_vendor_id: "0x10de".into(),
                pci_device_id: "0x2d04".into(),
                kernel_driver: None, // e.g. Live ISO nomodeset PCI fallback
                is_boot_vga: true,
                detected_via_pci_fallback: true,
            }],
            has_battery: false,
            is_vm: false,
            hypervisor: HypervisorKind::None,
            dmi_vendor: "MSI".into(),
            dmi_product: "PRO B760M-A".into(),
            pci_vendors: ["0x8086".into(), "0x10de".into()].into_iter().collect(),
        };

        let plan = resolve_hardware_plan(&kf_desktop, &quirks, &[]);
        // Must NOT install Intel iGPU media codecs or mobile thermald on a KF desktop
        assert!(!plan.packages.contains("vpl-gpu-rt"));
        assert!(!plan.packages.contains("intel-media-driver"));
        assert!(!plan.packages.contains("libva-utils"));
        assert!(!plan.packages.contains("thermald"));
        assert!(!plan.systemd_services.contains(&"thermald".into()));
        // Must install full RTX 50 Blackwell stack + headers
        assert!(plan.packages.contains("nvidia-open-dkms"));
        assert!(plan.packages.contains("linux-headers"));
        assert!(plan.packages.contains("linux-lts-headers"));
        assert!(plan.packages.contains("linux-cachyos-headers"));
        assert!(
            plan.applied_optimizations
                .contains(&"opt-nvidia-blackwell-50".into())
        );
        assert!(plan.kernel_params.contains(&"intel_pstate=active".into()));
        assert!(!plan.kernel_params.contains(&"i915.enable_guc=3".into()));

        // Optional workstation packs (Issue #7) are offered, OFF by default, and work when opted in
        let opts = recommend_hardware_optimizations(&kf_desktop);
        assert!(
            opts.iter()
                .any(|o| o.id == "opt-workstation-containers" && !o.recommended)
        );
        assert!(
            opts.iter()
                .any(|o| o.id == "opt-nvidia-cuda-compute" && !o.recommended)
        );
        assert!(!plan.packages.contains("docker"));
        assert!(!plan.packages.contains("cuda"));

        let compute_plan = resolve_hardware_plan_with_optimizations(
            &kf_desktop,
            &quirks,
            &[],
            Some(&[
                "opt-nvidia-blackwell-50",
                "opt-workstation-containers",
                "opt-nvidia-cuda-compute",
            ]),
        );
        assert!(compute_plan.packages.contains("docker"));
        assert!(compute_plan.packages.contains("distrobox"));
        assert!(compute_plan.packages.contains("cuda"));
        assert!(compute_plan.packages.contains("cudnn"));
        assert!(compute_plan.packages.contains("nvidia-container-toolkit"));
        assert!(compute_plan.systemd_services.contains(&"docker".into()));
    }
}
