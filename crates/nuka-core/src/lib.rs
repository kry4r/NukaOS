//! Core shared contracts for all NukaOS crates.
//!
//! This crate intentionally stays free of GUI, D-Bus, and Linux-only crates so
//! every consumer can share schemas, path resolution, IPC framing, and error
//! types across Windows, WSL2, and native Arch Linux environments.

pub mod audit;
pub mod error;
pub mod hardware;
pub mod ipc;
pub mod paths;
pub mod schema;

pub use audit::{AuditRecord, AuditStatus};
pub use error::{NukaError, NukaResult};
pub use hardware::{
    CpuIsaLevel, CpuVendor, GpuDevice, GpuVendor, HardwarePlan, HardwareQuirk, HostHardwareProbe,
    HypervisorKind, QuirksRegistry, resolve_hardware_plan,
};
pub use ipc::{IPC_PROTOCOL_VERSION, IpcEnvelope, MAX_IPC_FRAME_BYTES, decode_frame, encode_frame};
pub use paths::NukaPaths;
pub use schema::export_json_schema;
