use std::path::PathBuf;

use nuka_core::{CpuIsaLevel, CpuVendor, GpuDevice, GpuVendor, HostHardwareProbe, HypervisorKind};
use serde::{Deserialize, Serialize};

#[cfg(target_os = "linux")]
use crate::plan::MIN_DISK_BYTES;
use crate::plan::{DiskCandidate, PartitionSummary};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SystemPreflight {
    pub is_uefi: bool,
    pub network_online: bool,
    pub is_linux_live: bool,
    pub disks: Vec<DiskCandidate>,
    pub hardware: HostHardwareProbe,
}

/// Run non-destructive host telemetry and preflight checks.
#[must_use]
pub fn run_preflight() -> SystemPreflight {
    SystemPreflight {
        is_uefi: check_uefi_mode(),
        network_online: check_network_online(),
        is_linux_live: cfg!(target_os = "linux"),
        disks: discover_disks(),
        hardware: probe_host_hardware(),
    }
}

#[must_use]
pub fn check_uefi_mode() -> bool {
    #[cfg(target_os = "linux")]
    {
        std::path::Path::new("/sys/firmware/efi/efivars").exists()
    }
    #[cfg(not(target_os = "linux"))]
    {
        true
    }
}

#[must_use]
pub fn check_network_online() -> bool {
    #[cfg(target_os = "linux")]
    {
        std::net::TcpStream::connect_timeout(
            &std::net::SocketAddr::from(([1, 1, 1, 1], 443)),
            std::time::Duration::from_secs(2),
        )
        .is_ok()
            || std::net::TcpStream::connect_timeout(
                &std::net::SocketAddr::from(([223, 5, 5, 5], 53)),
                std::time::Duration::from_secs(2),
            )
            .is_ok()
    }
    #[cfg(not(target_os = "linux"))]
    {
        true
    }
}

/// Probe CPU vendor, live kernel DRM drivers from `/sys/class/drm`, battery, and DMI on Linux.
/// On Windows/macOS development hosts, returns a realistic simulated probe for TUI dry-run testing.
#[must_use]
pub fn probe_host_hardware() -> HostHardwareProbe {
    #[cfg(target_os = "linux")]
    {
        probe_linux_sysfs()
    }
    #[cfg(not(target_os = "linux"))]
    {
        HostHardwareProbe {
            cpu_vendor: CpuVendor::Intel,
            cpu_family: Some(6),
            cpu_model: Some(0xBD),
            cpu_model_name: "Intel(R) Core(TM) Ultra 7 258V (Lunar Lake Preview)".into(),
            isa_level: CpuIsaLevel::X86_64V3,
            gpus: vec![GpuDevice {
                vendor: GpuVendor::Vmware,
                pci_vendor_id: "0x15ad".into(),
                pci_device_id: "0x0405".into(),
                kernel_driver: Some("vmwgfx".into()),
                is_boot_vga: true,
            }],
            has_battery: false,
            is_vm: true,
            hypervisor: HypervisorKind::Vmware,
            dmi_vendor: "Windows Dev Host (Simulated Dry-Run)".into(),
            dmi_product: "VMware Workstation Preview".into(),
            pci_vendors: ["0x15ad".into()].into_iter().collect(),
        }
    }
}

#[cfg(target_os = "linux")]
fn probe_linux_sysfs() -> HostHardwareProbe {
    use std::fs;
    use std::path::Path;

    let cpuinfo = fs::read_to_string("/proc/cpuinfo").unwrap_or_default();
    let cpu_vendor = if cpuinfo.contains("GenuineIntel") {
        CpuVendor::Intel
    } else if cpuinfo.contains("AuthenticAMD") {
        CpuVendor::Amd
    } else {
        CpuVendor::Unknown
    };

    let dmi_vendor = fs::read_to_string("/sys/class/dmi/id/sys_vendor")
        .unwrap_or_default()
        .trim()
        .to_owned();
    let dmi_product = fs::read_to_string("/sys/class/dmi/id/product_name")
        .unwrap_or_default()
        .trim()
        .to_owned();

    let mut gpus = Vec::new();
    if let Ok(entries) = fs::read_dir("/sys/class/drm") {
        for entry in entries.flatten() {
            let name = entry.file_name().to_string_lossy().into_owned();
            // Match primary DRM cards (`card0`, `card1`), skipping connector subdirs like `card0-DP-1`
            if !name.starts_with("card") || name.contains('-') {
                continue;
            }
            let dev_dir = entry.path().join("device");
            let pci_vendor_id = fs::read_to_string(dev_dir.join("vendor"))
                .unwrap_or_default()
                .trim()
                .to_owned();
            if pci_vendor_id.is_empty() {
                continue;
            }
            let pci_device_id = fs::read_to_string(dev_dir.join("device"))
                .unwrap_or_default()
                .trim()
                .to_owned();
            let kernel_driver = fs::read_link(dev_dir.join("driver"))
                .ok()
                .and_then(|p| p.file_name().map(|s| s.to_string_lossy().into_owned()));
            let is_boot_vga = fs::read_to_string(dev_dir.join("boot_vga"))
                .unwrap_or_default()
                .trim()
                == "1";
            gpus.push(GpuDevice {
                vendor: GpuVendor::from_pci_vendor_id(&pci_vendor_id),
                pci_vendor_id,
                pci_device_id,
                kernel_driver,
                is_boot_vga,
            });
        }
    }

    let has_battery = fs::read_dir("/sys/class/power_supply").is_ok_and(|rd| {
        rd.flatten().any(|e| {
            let t = fs::read_to_string(e.path().join("type")).unwrap_or_default();
            t.trim().eq_ignore_ascii_case("battery")
        })
    });

    let hay = format!("{dmi_vendor} {dmi_product}").to_ascii_lowercase();
    let hypervisor = if hay.contains("vmware") || gpus.iter().any(|g| g.vendor == GpuVendor::Vmware)
    {
        HypervisorKind::Vmware
    } else if hay.contains("qemu")
        || hay.contains("kvm")
        || gpus.iter().any(|g| g.vendor == GpuVendor::Virtio)
    {
        HypervisorKind::QemuKvm
    } else if hay.contains("virtualbox") {
        HypervisorKind::VirtualBox
    } else if hay.contains("microsoft corporation") && hay.contains("virtual") {
        HypervisorKind::HyperV
    } else if Path::new("/sys/hypervisor/type").exists() || cpuinfo.contains("hypervisor") {
        HypervisorKind::Other
    } else {
        HypervisorKind::None
    };

    let isa_level = CpuIsaLevel::from_cpuinfo_flags(&cpuinfo);
    let (cpu_family, cpu_model, cpu_model_name) = nuka_core::CpuGeneration::parse_cpuinfo(&cpuinfo);

    HostHardwareProbe {
        cpu_vendor,
        cpu_family,
        cpu_model,
        cpu_model_name,
        isa_level,
        gpus,
        has_battery,
        is_vm: hypervisor != HypervisorKind::None,
        hypervisor,
        dmi_vendor,
        dmi_product,
        pci_vendors: probe_pci_vendors(),
    }
}

#[cfg(target_os = "linux")]
fn probe_pci_vendors() -> std::collections::BTreeSet<String> {
    let mut pci_vendors = std::collections::BTreeSet::new();
    if let Ok(entries) = std::fs::read_dir("/sys/bus/pci/devices") {
        for entry in entries.flatten() {
            let v = std::fs::read_to_string(entry.path().join("vendor"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            if !v.is_empty() {
                pci_vendors.insert(v);
            }
        }
    }
    pci_vendors
}

/// Discover candidate installation disks, automatically filtering out loop/optical/live media.
#[must_use]
pub fn discover_disks() -> Vec<DiskCandidate> {
    #[cfg(target_os = "linux")]
    {
        discover_linux_disks()
    }
    #[cfg(not(target_os = "linux"))]
    {
        vec![
            DiskCandidate {
                path: PathBuf::from("/dev/nvme0n1"),
                size_bytes: 128 * 1024 * 1024 * 1024,
                model: "VMware Virtual NVMe Disk (Simulated)".into(),
                transport: "nvme".into(),
                removable: false,
                is_live_media: false,
                partitions: Vec::new(),
            },
            DiskCandidate {
                path: PathBuf::from("/dev/vda"),
                size_bytes: 80 * 1024 * 1024 * 1024,
                model: "QEMU VirtIO Block Disk (Simulated)".into(),
                transport: "virtio".into(),
                removable: false,
                is_live_media: false,
                partitions: vec![
                    PartitionSummary {
                        name: "vda1".into(),
                        size_bytes: 512 * 1024 * 1024,
                        fstype: Some("vfat".into()),
                        label: Some("EFI".into()),
                    },
                    PartitionSummary {
                        name: "vda2".into(),
                        size_bytes: 79 * 1024 * 1024 * 1024,
                        fstype: Some("ext4".into()),
                        label: Some("Linux".into()),
                    },
                ],
            },
        ]
    }
}

#[cfg(target_os = "linux")]
#[allow(clippy::too_many_lines)]
fn discover_linux_disks() -> Vec<DiskCandidate> {
    use std::process::Command;

    #[derive(Deserialize)]
    struct LsblkOut {
        blockdevices: Vec<LsblkDev>,
    }

    #[derive(Deserialize)]
    struct LsblkDev {
        path: String,
        #[serde(rename = "type")]
        dev_type: Option<String>,
        size: Option<u64>,
        model: Option<String>,
        tran: Option<String>,
        rm: Option<bool>,
        ro: Option<bool>,
        mountpoint: Option<String>,
        #[serde(default)]
        mountpoints: Vec<Option<String>>,
        #[serde(default)]
        children: Vec<LsblkChild>,
    }

    #[derive(Deserialize)]
    struct LsblkChild {
        name: Option<String>,
        size: Option<u64>,
        fstype: Option<String>,
        label: Option<String>,
        mountpoint: Option<String>,
        #[serde(default)]
        mountpoints: Vec<Option<String>>,
        #[serde(default)]
        children: Vec<LsblkChild>,
    }

    fn is_live_mountpoint(mp: &str) -> bool {
        mp.contains("/run/archiso") || mp == "/" || mp.starts_with("/lib/live")
    }

    fn child_has_live_mount(c: &LsblkChild) -> bool {
        c.mountpoint.as_deref().is_some_and(is_live_mountpoint)
            || c.mountpoints
                .iter()
                .flatten()
                .any(|m| is_live_mountpoint(m.as_str()))
            || c.children.iter().any(child_has_live_mount)
    }

    let Ok(out) = Command::new("lsblk")
        .args([
            "-J",
            "-b",
            "-o",
            "NAME,PATH,TYPE,SIZE,MODEL,TRAN,RM,RO,FSTYPE,LABEL,MOUNTPOINT,MOUNTPOINTS",
        ])
        .output()
    else {
        return Vec::new();
    };
    if !out.status.success() {
        return Vec::new();
    }
    let Ok(parsed) = serde_json::from_slice::<LsblkOut>(&out.stdout) else {
        return Vec::new();
    };

    parsed
        .blockdevices
        .into_iter()
        .filter(|d| d.dev_type.as_deref() == Some("disk") && d.ro != Some(true))
        .filter_map(|d| {
            let size_bytes = d.size.unwrap_or(0);
            if size_bytes < MIN_DISK_BYTES {
                return None;
            }
            let is_live_media = d.mountpoint.as_deref().is_some_and(is_live_mountpoint)
                || d.mountpoints
                    .iter()
                    .flatten()
                    .any(|m| is_live_mountpoint(m.as_str()))
                || d.children.iter().any(child_has_live_mount);
            // Exclude the active live installation media so users cannot wipe the USB mid-install.
            if is_live_media {
                return None;
            }
            let partitions = d
                .children
                .into_iter()
                .map(|c| PartitionSummary {
                    name: c.name.unwrap_or_default(),
                    size_bytes: c.size.unwrap_or(0),
                    fstype: c.fstype.filter(|s| !s.is_empty()),
                    label: c.label.filter(|s| !s.is_empty()),
                })
                .collect();
            Some(DiskCandidate {
                path: PathBuf::from(d.path),
                size_bytes,
                model: d
                    .model
                    .unwrap_or_else(|| "Unknown Disk".into())
                    .trim()
                    .to_owned(),
                transport: d.tran.unwrap_or_else(|| "block".into()),
                removable: d.rm.unwrap_or(false),
                is_live_media,
                partitions,
            })
        })
        .collect()
}
