//! NukaOS unified Secret Service client and SSH/GPG keyring manager.
//!
//! Uses `org.freedesktop.secrets` via `secret-tool` on Linux desktop sessions when
//! unlocked, falling back cleanly to a restricted-mode (`0600`) local JSON vault store
//! for headless Linux, non-Linux hosts, and deterministic testing.

pub mod keys;
pub mod secrets;

pub use keys::{
    GpgKeyInfo, SshKeyInfo, compute_openssh_sha256_fingerprint, default_ssh_dir,
    generate_ed25519_key, list_gpg_secret_keys, parse_gpg_colons, parse_ssh_public_key_line,
    scan_ssh_dir,
};
pub use secrets::{
    KNOWN_NAMESPACES, LocalFileBackend, NS_AI_HUB, NS_CUSTOM, NS_MAIL, SecretBackend,
    SecretMetadata, VaultClient, default_fallback_store_path, validate_identifier,
};
