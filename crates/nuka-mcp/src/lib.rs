//! NukaOS AI-Native Stdio JSON-RPC 2.0 MCP Server.
//!
//! Owns `stdin`/`stdout` exclusively for newline-delimited MCP JSON-RPC 2.0
//! messages (`2024-11-05`), routes diagnostics strictly to `stderr`, and
//! protects mutating operations behind Write-Guard `dry_run` previews,
//! `PrivacyGuard` mail inspection, and `nuka-guardd` policy validation.

pub mod server;
pub mod tools;

pub use server::{JsonRpcError, JsonRpcRequest, JsonRpcResponse, McpServer, PROTOCOL_VERSION};
pub use tools::{McpContext, ToolDescriptor, ToolDispatch, call_tool, list_tools};
