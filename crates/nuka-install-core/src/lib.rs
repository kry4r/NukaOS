//! Deterministic 10-stage installation backend for NukaOS.
//!
//! Decoupled from any TUI/GUI frontend so installation plans can be validated,
//! diffed, serialized as JSON, and executed in `--dry-run` mode on Windows or
//! in live mode on the NukaOS Arch Linux installation ISO.

pub mod config_gen;
pub mod executor;
pub mod plan;
pub mod probe;

pub use config_gen::{
    render_hardware_hyprland_conf, render_limine_conf, render_limine_defaults,
    render_mkinitcpio_conf, render_snapper_root_overrides, render_zram_generator_conf,
};
pub use executor::{
    CommandSpec, ExecutionEvent, ExecutionReport, InstallStage, StageAction, StagePlan,
    build_execution_plan, execute_plan,
};
pub use plan::{
    BTRFS_MOUNT_OPTS, BtrfsSubvolumeSpec, DEFAULT_ESP_MIB, DiskCandidate, EncryptionConfig,
    ExtraMountSpec, InstallPlan, KernelSelection, MIN_DISK_BYTES, PartitionMode,
    RECOMMENDED_MIN_REUSED_ESP_MIB, SwapConfig, UserSpec, canonical_btrfs_subvolumes,
    partition_device_path,
};
pub use probe::{
    SystemPreflight, check_network_online, check_uefi_mode, discover_disks, probe_host_hardware,
    run_preflight,
};
