use std::fs;
use std::io::{self, BufRead, Write};

use nuka_core::hardware::{
    CpuIsaLevel, CpuVendor, HostHardwareProbe, HypervisorKind, QuirksRegistry,
    resolve_hardware_plan,
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tracing::{debug, warn};

use crate::tools::{McpContext, ToolDispatch, call_tool, list_tools};

/// Supported MCP JSON-RPC protocol version.
pub const PROTOCOL_VERSION: &str = "2024-11-05";

const ERR_PARSE: i32 = -32700;
const ERR_INVALID_REQUEST: i32 = -32600;
const ERR_METHOD_NOT_FOUND: i32 = -32601;
const ERR_INVALID_PARAMS: i32 = -32602;
const ERR_INTERNAL: i32 = -32603;
const ERR_MCP_PAUSED: i32 = -32001;

/// Inbound JSON-RPC 2.0 request or notification frame.
#[derive(Debug, Clone, Deserialize)]
pub struct JsonRpcRequest {
    pub jsonrpc: String,
    #[serde(default)]
    pub id: Option<Value>,
    pub method: String,
    #[serde(default)]
    pub params: Option<Value>,
}

/// Outbound JSON-RPC 2.0 response frame.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct JsonRpcResponse {
    pub jsonrpc: String,
    pub id: Value,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub result: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<JsonRpcError>,
}

/// Structured JSON-RPC 2.0 error object.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct JsonRpcError {
    pub code: i32,
    pub message: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
}

impl JsonRpcResponse {
    #[must_use]
    pub fn ok(id: Value, result: Value) -> Self {
        Self {
            jsonrpc: "2.0".into(),
            id,
            result: Some(result),
            error: None,
        }
    }

    #[must_use]
    pub fn err(id: Value, code: i32, message: impl Into<String>, data: Option<Value>) -> Self {
        Self {
            jsonrpc: "2.0".into(),
            id,
            result: None,
            error: Some(JsonRpcError {
                code,
                message: message.into(),
                data,
            }),
        }
    }
}

#[derive(Debug, Deserialize)]
struct ToolCallParams {
    name: String,
    #[serde(default)]
    arguments: Value,
}

#[derive(Debug, Deserialize)]
struct ResourceReadParams {
    uri: String,
}

/// Synchronous Stdio JSON-RPC 2.0 MCP Server for NukaOS.
#[derive(Debug, Clone)]
pub struct McpServer {
    ctx: McpContext,
}

impl McpServer {
    #[must_use]
    pub const fn new(ctx: McpContext) -> Self {
        Self { ctx }
    }

    #[must_use]
    pub fn discover() -> Self {
        Self::new(McpContext::discover())
    }

    #[must_use]
    pub const fn context(&self) -> &McpContext {
        &self.ctx
    }

    /// Run the newline-delimited JSON-RPC 2.0 loop exclusively on `stdin` / `stdout`.
    pub fn run_stdio(&self) -> io::Result<()> {
        let stdin = io::stdin();
        let stdout = io::stdout();
        self.serve_io(stdin.lock(), stdout.lock())
    }

    /// Process newline-delimited JSON-RPC 2.0 frames from `reader` and emit responses to `writer`.
    pub fn serve_io<R: BufRead, W: Write>(&self, reader: R, mut writer: W) -> io::Result<()> {
        for line_result in reader.lines() {
            let line = line_result?;
            if let Some(response) = self.handle_line(&line) {
                let encoded = serde_json::to_string(&response)
                    .map_err(|err| io::Error::new(io::ErrorKind::InvalidData, err))?;
                writeln!(writer, "{encoded}")?;
                writer.flush()?;
            }
        }
        Ok(())
    }

    /// Parse and handle a single newline-delimited JSON-RPC 2.0 line.
    #[must_use]
    pub fn handle_line(&self, line: &str) -> Option<JsonRpcResponse> {
        let trimmed = line.trim_start_matches('\u{feff}').trim();
        if trimmed.is_empty() {
            return None;
        }
        let request: JsonRpcRequest = match serde_json::from_str(trimmed) {
            Ok(req) => req,
            Err(err) => {
                warn!(error = %err, "failed to parse inbound JSON-RPC line");
                return Some(JsonRpcResponse::err(
                    Value::Null,
                    ERR_PARSE,
                    format!("Parse error: {err}"),
                    None,
                ));
            }
        };
        self.handle_request(&request)
    }

    /// Dispatch a parsed JSON-RPC 2.0 request or notification.
    ///
    /// Returns `None` for notifications (such as `notifications/initialized`) so no frame is emitted.
    #[must_use]
    pub fn handle_request(&self, req: &JsonRpcRequest) -> Option<JsonRpcResponse> {
        if req.jsonrpc != "2.0" {
            let id = req.id.clone().unwrap_or(Value::Null);
            return Some(JsonRpcResponse::err(
                id,
                ERR_INVALID_REQUEST,
                format!("unsupported jsonrpc version '{}'", req.jsonrpc),
                None,
            ));
        }

        if req.method == "notifications/initialized" {
            debug!("MCP client completed initialization handshake");
            return None;
        }

        // JSON-RPC 2.0 notifications omit `id` and must not receive a response.
        let id = req.id.clone()?;
        let params = req.params.clone().unwrap_or(Value::Null);
        debug!(method = %req.method, "handling MCP request");

        Some(match req.method.as_str() {
            "initialize" => handle_initialize(id),
            "ping" => JsonRpcResponse::ok(id, json!({})),
            "tools/list" => handle_tools_list(id),
            "tools/call" => self.handle_tools_call(id, params),
            "resources/list" => handle_resources_list(id),
            "resources/read" => self.handle_resources_read(id, params),
            other => JsonRpcResponse::err(
                id,
                ERR_METHOD_NOT_FOUND,
                format!("Method not found: '{other}'"),
                None,
            ),
        })
    }

    fn handle_tools_call(&self, id: Value, params: Value) -> JsonRpcResponse {
        let parsed: ToolCallParams = match serde_json::from_value(params) {
            Ok(p) => p,
            Err(err) => {
                return JsonRpcResponse::err(
                    id,
                    ERR_INVALID_PARAMS,
                    format!("Invalid tools/call params: {err}"),
                    None,
                );
            }
        };

        match call_tool(&self.ctx, &parsed.name, parsed.arguments) {
            ToolDispatch::Success(payload) => wrap_tool_result(id, &payload, false),
            ToolDispatch::ToolError(err) => {
                let err_payload = json!({
                    "error": err,
                    "message": err.to_string(),
                });
                wrap_tool_result(id, &err_payload, true)
            }
            ToolDispatch::Paused(flag_path) => {
                let err_payload = json!({
                    "code": "MCP_PAUSED_BY_USER",
                    "error": {
                        "code": "MCP_PAUSED_BY_USER",
                        "detail": format!(
                            "MCP tool execution is paused by user toggle '{}'",
                            flag_path.display()
                        ),
                    },
                    "message": "MCP_PAUSED_BY_USER: NukaOS MCP server is paused via Control Center",
                    "flag_path": flag_path,
                });
                wrap_tool_result(id, &err_payload, true)
            }
            ToolDispatch::UnknownTool(unknown) => JsonRpcResponse::err(
                id,
                ERR_INVALID_PARAMS,
                format!("Unknown tool: '{unknown}'"),
                None,
            ),
        }
    }

    fn handle_resources_read(&self, id: Value, params: Value) -> JsonRpcResponse {
        if self.ctx.is_mcp_paused() {
            return JsonRpcResponse::err(
                id,
                ERR_MCP_PAUSED,
                "MCP_PAUSED_BY_USER",
                Some(json!({
                    "code": "MCP_PAUSED_BY_USER",
                    "flag_path": self.ctx.mcp_disabled_flag_path,
                })),
            );
        }

        let parsed: ResourceReadParams = match serde_json::from_value(params) {
            Ok(p) => p,
            Err(err) => {
                return JsonRpcResponse::err(
                    id,
                    ERR_INVALID_PARAMS,
                    format!("Invalid resources/read params: {err}"),
                    None,
                );
            }
        };

        match parsed.uri.as_str() {
            "nuka://agents-contract" => self.read_agents_contract(id),
            "nuka://hardware-plan" => self.read_hardware_plan(id),
            other => JsonRpcResponse::err(
                id,
                ERR_INVALID_PARAMS,
                format!("Unknown resource URI: '{other}'"),
                None,
            ),
        }
    }

    fn read_agents_contract(&self, id: Value) -> JsonRpcResponse {
        match fs::read_to_string(&self.ctx.agents_contract_path) {
            Ok(text) => JsonRpcResponse::ok(
                id,
                json!({
                    "contents": [{
                        "uri": "nuka://agents-contract",
                        "mimeType": "text/markdown",
                        "text": text,
                    }]
                }),
            ),
            Err(err) => JsonRpcResponse::err(
                id,
                ERR_INTERNAL,
                format!(
                    "Failed to read AGENTS contract at '{}': {err}",
                    self.ctx.agents_contract_path.display()
                ),
                None,
            ),
        }
    }

    fn read_hardware_plan(&self, id: Value) -> JsonRpcResponse {
        let probe = probe_host_hardware();
        let quirks = self
            .ctx
            .quirks_path
            .as_deref()
            .and_then(|p| QuirksRegistry::load_from_file(p).ok())
            .unwrap_or_else(QuirksRegistry::empty);
        let plan = resolve_hardware_plan(&probe, &quirks, &[]);

        let body = json!({
            "probe": probe,
            "plan": plan,
        });
        let text = serde_json::to_string_pretty(&body).unwrap_or_else(|_| "{}".into());

        JsonRpcResponse::ok(
            id,
            json!({
                "contents": [{
                    "uri": "nuka://hardware-plan",
                    "mimeType": "application/json",
                    "text": text,
                }]
            }),
        )
    }
}

fn handle_initialize(id: Value) -> JsonRpcResponse {
    JsonRpcResponse::ok(
        id,
        json!({
            "protocolVersion": PROTOCOL_VERSION,
            "capabilities": {
                "tools": {},
                "resources": {},
            },
            "serverInfo": {
                "name": "nuka-mcp",
                "version": env!("CARGO_PKG_VERSION"),
            },
        }),
    )
}

fn handle_tools_list(id: Value) -> JsonRpcResponse {
    JsonRpcResponse::ok(id, json!({ "tools": list_tools() }))
}

fn handle_resources_list(id: Value) -> JsonRpcResponse {
    JsonRpcResponse::ok(
        id,
        json!({
            "resources": [
                {
                    "uri": "nuka://agents-contract",
                    "name": "NukaOS AI Collaboration & Engineering Contract",
                    "description": "Reads /etc/nuka/AGENTS.md (or local AGENTS.md) defining NukaOS guardrails and canonical paths.",
                    "mimeType": "text/markdown",
                },
                {
                    "uri": "nuka://hardware-plan",
                    "name": "NukaOS Orthogonal Hardware Plan",
                    "description": "Synthesizes packages, kernel params, mkinitcpio modules, and services from live/detected host hardware probe.",
                    "mimeType": "application/json",
                }
            ]
        }),
    )
}

fn wrap_tool_result(id: Value, payload: &Value, is_error: bool) -> JsonRpcResponse {
    let text = serde_json::to_string_pretty(payload).unwrap_or_else(|_| "{}".into());
    JsonRpcResponse::ok(
        id,
        json!({
            "content": [{
                "type": "text",
                "text": text,
            }],
            "isError": is_error,
        }),
    )
}

#[cfg(target_os = "linux")]
fn probe_host_hardware() -> HostHardwareProbe {
    use nuka_core::hardware::{GpuDevice, GpuVendor};

    let cpuinfo = fs::read_to_string("/proc/cpuinfo").unwrap_or_default();
    let cpu_vendor = if cpuinfo.contains("GenuineIntel") {
        CpuVendor::Intel
    } else if cpuinfo.contains("AuthenticAMD") {
        CpuVendor::Amd
    } else {
        CpuVendor::Unknown
    };

    let mut gpus = Vec::new();
    if let Ok(entries) = fs::read_dir("/sys/class/drm") {
        for entry in entries.flatten() {
            let name = entry.file_name();
            let name_str = name.to_string_lossy();
            if !name_str.starts_with("card") || name_str.contains('-') {
                continue;
            }
            let dev = entry.path().join("device");
            let Ok(vendor_id) = fs::read_to_string(dev.join("vendor")) else {
                continue;
            };
            let device_id = fs::read_to_string(dev.join("device")).unwrap_or_default();
            let kernel_driver = fs::read_link(dev.join("driver"))
                .ok()
                .and_then(|p| p.file_name().map(|n| n.to_string_lossy().into_owned()));
            let is_boot_vga =
                fs::read_to_string(dev.join("boot_vga")).is_ok_and(|s| s.trim() == "1");
            let vendor_trimmed = vendor_id.trim().to_owned();
            gpus.push(GpuDevice {
                vendor: GpuVendor::from_pci_vendor_id(&vendor_trimmed),
                pci_vendor_id: vendor_trimmed,
                pci_device_id: device_id.trim().to_owned(),
                kernel_driver,
                is_boot_vga,
            });
        }
    }

    let has_battery = fs::read_dir("/sys/class/power_supply").is_ok_and(|entries| {
        entries.flatten().any(|e| {
            fs::read_to_string(e.path().join("type"))
                .is_ok_and(|t| t.trim().eq_ignore_ascii_case("Battery"))
                || e.file_name().to_string_lossy().starts_with("BAT")
        })
    });
    let dmi_vendor = fs::read_to_string("/sys/class/dmi/id/sys_vendor")
        .unwrap_or_default()
        .trim()
        .to_owned();
    let dmi_product = fs::read_to_string("/sys/class/dmi/id/product_name")
        .unwrap_or_default()
        .trim()
        .to_owned();
    let hay = format!("{dmi_vendor} {dmi_product}").to_ascii_lowercase();
    let is_vm = hay.contains("qemu")
        || hay.contains("kvm")
        || hay.contains("vmware")
        || hay.contains("virtualbox")
        || hay.contains("hyper-v")
        || (hay.contains("microsoft corporation") && hay.contains("virtual"))
        || cpuinfo.contains("hypervisor");

    let mut pci_vendors = std::collections::BTreeSet::new();
    if let Ok(entries) = fs::read_dir("/sys/bus/pci/devices") {
        for entry in entries.flatten() {
            let v = fs::read_to_string(entry.path().join("vendor"))
                .unwrap_or_default()
                .trim()
                .to_ascii_lowercase();
            if !v.is_empty() {
                pci_vendors.insert(v);
            }
        }
    }

    let (cpu_family, cpu_model, cpu_model_name) = nuka_core::CpuGeneration::parse_cpuinfo(&cpuinfo);

    HostHardwareProbe {
        cpu_vendor,
        cpu_family,
        cpu_model,
        cpu_model_name,
        isa_level: CpuIsaLevel::from_cpuinfo_flags(&cpuinfo),
        gpus,
        has_battery,
        is_vm,
        hypervisor: HypervisorKind::None,
        dmi_vendor,
        dmi_product,
        pci_vendors,
    }
}

#[cfg(not(target_os = "linux"))]
fn probe_host_hardware() -> HostHardwareProbe {
    HostHardwareProbe {
        cpu_vendor: CpuVendor::Unknown,
        cpu_family: None,
        cpu_model: None,
        cpu_model_name: String::new(),
        isa_level: CpuIsaLevel::Baseline,
        gpus: Vec::new(),
        has_battery: false,
        is_vm: false,
        hypervisor: HypervisorKind::None,
        dmi_vendor: std::env::consts::OS.to_owned(),
        dmi_product: std::env::consts::ARCH.to_owned(),
        pci_vendors: std::collections::BTreeSet::new(),
    }
}

#[cfg(test)]
mod tests {
    use std::io::Cursor;
    use std::path::Path;

    use tempfile::tempdir;

    use super::*;

    fn test_server(root: &Path) -> McpServer {
        let repo_root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..").join("..");
        McpServer::new(McpContext {
            home_dir: root.join("home"),
            tokens_path: repo_root.join("theme/tokens.toml"),
            theme_overrides_path: None,
            templates_dir: repo_root.join("theme/templates"),
            theme_output_root: root.join("theme-out"),
            proxy_policy_path: root.join("proxy/policy.toml"),
            proxy_uds_path: root.join("nonexistent-mihomo.sock"),
            mail_store_dir: root.join("mail"),
            agents_contract_path: repo_root.join("AGENTS.md"),
            quirks_path: Some(repo_root.join("hardware/quirks.toml")),
            mcp_disabled_flag_path: root.join("runtime/mcp.disabled"),
            context_state_path: root.join("state/context-state.json"),
            incidents_dir: root.join("state/incidents"),
            scheduler_config_path: root.join("config/scheduler.toml"),
            scheduler_state_path: root.join("runtime/schedd-state.json"),
            vault_store_path: Some(root.join("state/vault-fallback.json")),
        })
    }

    fn call_tool_json(server: &McpServer, id: u64, name: &str, args: &Value) -> (Value, bool) {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": {
                "name": name,
                "arguments": args,
            }
        });
        let resp = server
            .handle_line(&req.to_string())
            .expect("tools/call emits response");
        assert!(
            resp.error.is_none(),
            "unexpected rpc error: {:?}",
            resp.error
        );
        let result = resp.result.expect("result present");
        let is_error = result["isError"].as_bool().unwrap_or(false);
        let text = result["content"][0]["text"]
            .as_str()
            .expect("text content present");
        let parsed: Value = serde_json::from_str(text).expect("tool output is valid JSON");
        (parsed, is_error)
    }

    #[test]
    fn initialize_notifications_ping_tools_list_and_resources_work() {
        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());

        // 1. initialize
        let init = server
            .handle_line(r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#)
            .expect("initialize response");
        let init_res = init.result.expect("initialize result");
        assert_eq!(init_res["protocolVersion"], PROTOCOL_VERSION);
        assert_eq!(init_res["serverInfo"]["name"], "nuka-mcp");
        assert!(init_res["capabilities"]["tools"].is_object());
        assert!(init_res["capabilities"]["resources"].is_object());

        // 2. notifications/initialized must emit NO response
        let notif = server
            .handle_line(r#"{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}"#);
        assert!(notif.is_none());

        // 3. ping
        let ping = server
            .handle_line(r#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#)
            .expect("ping response");
        assert_eq!(ping.result, Some(json!({})));

        // 4. tools/list verifies all structured tools & schemas
        let list_resp = server
            .handle_line(r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#)
            .expect("tools/list response");
        let tools = list_resp.result.expect("tools result")["tools"]
            .as_array()
            .expect("tools array")
            .clone();
        let names: Vec<&str> = tools.iter().filter_map(|t| t["name"].as_str()).collect();
        for expected in [
            "nuka_theme_validate",
            "nuka_theme_apply",
            "nuka_proxy_status",
            "nuka_proxy_add_rule",
            "nuka_proxy_select_node",
            "nuka_ai_hub_scan",
            "nuka_ai_hub_usage",
            "nuka_files_search",
            "nuka_mail_search",
            "nuka_mail_privacy_inspect",
            "nuka_mail_create_draft",
            "nuka_guard_check",
            "context_snapshot",
            "context_search",
            "incidents_list",
            "scheduler_status",
            "vault_list_keys",
        ] {
            assert!(
                names.contains(&expected),
                "missing tool '{expected}' in {names:?}"
            );
        }
        assert_eq!(tools.len(), 17);
        for tool in &tools {
            assert_eq!(tool["inputSchema"]["type"], "object");
        }

        // 5. resources/list & resources/read
        let res_list = server
            .handle_line(r#"{"jsonrpc":"2.0","id":4,"method":"resources/list"}"#)
            .expect("resources/list");
        let resources = res_list.result.expect("resources")["resources"]
            .as_array()
            .expect("array")
            .clone();
        assert_eq!(resources.len(), 2);

        let agents = server
            .handle_line(
                r#"{"jsonrpc":"2.0","id":5,"method":"resources/read","params":{"uri":"nuka://agents-contract"}}"#,
            )
            .expect("read agents");
        let agents_text = agents.result.expect("agents result")["contents"][0]["text"]
            .as_str()
            .expect("agents text")
            .to_owned();
        assert!(agents_text.contains("NukaOS"));

        let hw = server
            .handle_line(
                r#"{"jsonrpc":"2.0","id":6,"method":"resources/read","params":{"uri":"nuka://hardware-plan"}}"#,
            )
            .expect("read hardware plan");
        let hw_text = hw.result.expect("hw result")["contents"][0]["text"]
            .as_str()
            .expect("hw text")
            .to_owned();
        let hw_json: Value = serde_json::from_str(&hw_text).expect("valid hardware plan json");
        assert!(hw_json["plan"]["packages"].as_array().is_some_and(|p| {
            let has_linux = p.iter().any(|v| v == "linux");
            let is_vm = hw_json["probe"]["is_vm"].as_bool().unwrap_or(false);
            has_linux && (is_vm || p.iter().any(|v| v == "linux-lts"))
        }));
    }

    #[test]
    fn proxy_add_rule_enforces_dry_run_before_persisting() {
        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());
        let policy_path = server.context().proxy_policy_path.clone();

        // Default dry_run (omitted -> true) must preview without writing policy.toml
        let (preview, is_err) = call_tool_json(
            &server,
            10,
            "nuka_proxy_add_rule",
            &json!({
                "match_type": "domain-suffix",
                "pattern": "corp.internal",
                "target_policy": "DIRECT",
                "comment": "Keep internal domain direct"
            }),
        );
        assert!(!is_err);
        assert_eq!(preview["dry_run"], true);
        assert_eq!(preview["persisted"], false);
        assert_eq!(preview["mihomo_rule"], "DOMAIN-SUFFIX,corp.internal,DIRECT");
        assert!(!policy_path.exists(), "dry_run must not write policy.toml");

        // Explicit dry_run=false persists to disk and appears in nuka_proxy_status
        let (applied, is_err) = call_tool_json(
            &server,
            11,
            "nuka_proxy_add_rule",
            &json!({
                "match_type": "domain-suffix",
                "pattern": "corp.internal",
                "target_policy": "DIRECT",
                "dry_run": false
            }),
        );
        assert!(!is_err);
        assert_eq!(applied["dry_run"], false);
        assert_eq!(applied["persisted"], true);
        assert!(
            policy_path.exists(),
            "dry_run=false must persist policy.toml"
        );

        let (status, is_err) = call_tool_json(&server, 12, "nuka_proxy_status", &json!({}));
        assert!(!is_err);
        assert_eq!(status["quick_rules"].as_array().map(Vec::len), Some(1));
        assert_eq!(status["quick_rules"][0]["pattern"], "corp.internal");

        // Generic YAML group node selection respects dry_run=true
        let (sel_dry, is_err) = call_tool_json(
            &server,
            13,
            "nuka_proxy_select_node",
            &json!({
                "group": "Proxy",
                "node": "HK-IEPL-01"
            }),
        );
        assert!(!is_err);
        assert_eq!(sel_dry["dry_run"], true);
        assert_eq!(sel_dry["live_switched"], false);
        assert_eq!(sel_dry["group"], "Proxy");
    }

    #[test]
    fn mail_create_draft_is_draft_only_and_privacy_guard_blocks_otp() {
        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());

        let (draft_res, is_err) = call_tool_json(
            &server,
            20,
            "nuka_mail_create_draft",
            &json!({
                "account_id": "dev@nukaos.dev",
                "to": ["team@nukaos.dev"],
                "subject": "Phase 4 MCP Milestone",
                "body_plain": "Draft ready for human review before sending."
            }),
        );
        assert!(!is_err);
        assert_eq!(draft_res["draft_only"], true);
        assert_eq!(draft_res["sent"], false);
        assert_eq!(draft_res["persisted"], true);
        assert_eq!(draft_res["draft"]["subject"], "Phase 4 MCP Milestone");

        // Local mail search on empty store succeeds with 0 matches
        let (search_res, is_err) = call_tool_json(
            &server,
            23,
            "nuka_mail_search",
            &json!({ "query": "milestone", "limit": 10 }),
        );
        assert!(!is_err);
        assert_eq!(search_res["count"], 0);

        // OTP verification email must be hard-blocked by PrivacyGuard step 1
        let (otp_decision, is_err) = call_tool_json(
            &server,
            21,
            "nuka_mail_privacy_inspect",
            &json!({
                "subject": "Your login OTP",
                "body_plain": "Use verification code 884122 to complete sign-in."
            }),
        );
        assert!(!is_err);
        assert_eq!(otp_decision["status"], "blocked");
        assert!(
            otp_decision["reason"]
                .as_str()
                .is_some_and(|r| r.contains("PrivacyGuard"))
        );

        // Normal email redacts secrets and phone numbers cleanly
        let (ok_decision, is_err) = call_tool_json(
            &server,
            22,
            "nuka_mail_privacy_inspect",
            &json!({
                "subject": "Release checklist",
                "body_plain": "Reach 13800138000 and rotate sk-proj-998877665544 before tagging."
            }),
        );
        assert!(!is_err);
        assert_eq!(ok_decision["status"], "allowed");
        assert_eq!(ok_decision["redactions_applied"], 2);
        let redacted = ok_decision["redacted_body"].as_str().unwrap_or("");
        assert!(redacted.contains("[REDACTED_PHONE]"));
        assert!(redacted.contains("[REDACTED_SECRET]"));
    }

    #[test]
    fn guard_check_denies_protected_package_and_allows_ripgrep_with_pre_snapshot() {
        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());

        // Removing protected package `limine` must be denied
        let (denied, is_err) = call_tool_json(
            &server,
            30,
            "nuka_guard_check",
            &json!({
                "action": {
                    "kind": "pkg-remove",
                    "packages": ["limine"]
                }
            }),
        );
        assert!(!is_err);
        assert_eq!(denied["allowed"], false);
        assert_eq!(denied["action"], "PkgRemove");
        assert_eq!(denied["requires_pre_snapshot"], true);
        assert_eq!(denied["error"]["code"], "permission_denied");

        // Non-whitelisted service must be denied
        let (denied_svc, is_err) = call_tool_json(
            &server,
            31,
            "nuka_guard_check",
            &json!({
                "action": {
                    "kind": "service-action",
                    "unit": "sshd.service",
                    "op": "restart"
                }
            }),
        );
        assert!(!is_err);
        assert_eq!(denied_svc["allowed"], false);
        assert_eq!(denied_svc["error"]["code"], "permission_denied");

        // Installing `ripgrep` must be allowed with requires_pre_snapshot=true
        let (allowed, is_err) = call_tool_json(
            &server,
            32,
            "nuka_guard_check",
            &json!({
                "action": {
                    "kind": "pkg-install",
                    "packages": ["ripgrep"]
                }
            }),
        );
        assert!(!is_err);
        assert_eq!(allowed["allowed"], true);
        assert_eq!(allowed["action"], "PkgInstall");
        assert_eq!(allowed["risk_tier"], "tier2-privileged");
        assert_eq!(allowed["requires_pre_snapshot"], true);
    }

    #[test]
    fn v2_context_and_incidents_tools_work() {
        use std::collections::BTreeMap;

        use nuka_contextd::{ContextConfig, ContextStore, WindowEntry};
        use nuka_heald::{
            DEFAULT_DEDUP_WINDOW_SECS, IncidentSeverity, IncidentSource, IncidentStore,
            RawIncidentEvent,
        };

        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());
        let ctx = server.context();

        fs::create_dir_all(ctx.home_dir.join("docs")).expect("mkdir docs");
        fs::write(ctx.home_dir.join("docs/architecture_v2.md"), "NukaOS v2").expect("write");
        let cstore = ContextStore::new(ContextConfig {
            state_path: ctx.context_state_path.clone(),
            home_roots: vec![ctx.home_dir.clone()],
            mail_dir: ctx.mail_store_dir.clone(),
        });
        cstore
            .record_window(WindowEntry {
                address: "0x10".into(),
                class: "ghostty".into(),
                title: "architecture_v2 shell".into(),
                workspace: "2".into(),
                fullscreen: false,
                pid: Some(99),
                cwd: None,
                focused_at_sec: 10,
            })
            .expect("win");
        cstore
            .record_clipboard("architecture_v2 clipboard note", Some("ghostty"), None)
            .expect("clip");

        let (snap, is_err) = call_tool_json(
            &server,
            100,
            "context_snapshot",
            &json!({ "refresh_files": true }),
        );
        assert!(!is_err);
        assert_eq!(snap["active_workspace"], "2");
        assert_eq!(snap["recent_clipboard"].as_array().map(Vec::len), Some(1));
        assert_eq!(snap["recent_files"].as_array().map(Vec::len), Some(1));

        let (search, is_err) = call_tool_json(
            &server,
            101,
            "context_search",
            &json!({ "query": "architecture_v2", "domain": "all" }),
        );
        assert!(!is_err);
        assert_eq!(search["files"].as_array().map(Vec::len), Some(1));
        assert_eq!(search["clipboard"].as_array().map(Vec::len), Some(1));
        assert_eq!(search["windows"].as_array().map(Vec::len), Some(1));

        let istore = IncidentStore::new(ctx.incidents_dir.clone(), DEFAULT_DEDUP_WINDOW_SECS);
        istore
            .ingest_at(
                &RawIncidentEvent {
                    source: IncidentSource::Journal,
                    severity: IncidentSeverity::Error,
                    unit: "mihomo.service".into(),
                    message: "timeout contacting 10.0.0.5 with token sk-secret-123456".into(),
                    timestamp_sec: Some(500),
                    metadata: BTreeMap::new(),
                },
                500,
            )
            .expect("ingest incident");
        let (inc_list, is_err) = call_tool_json(&server, 102, "incidents_list", &json!({}));
        assert!(!is_err);
        assert_eq!(inc_list["count"], 1);
        let inc_str = serde_json::to_string(&inc_list).expect("serialize incidents");
        assert!(!inc_str.contains("10.0.0.5"));
        assert!(!inc_str.contains("sk-secret-123456"));
    }

    #[test]
    fn v2_scheduler_vault_and_mcp_pause_toggle_work() {
        use nuka_schedd::{
            RuntimeSignals, SchedExtAvailability, ScheddLiveState, SchedulerConfig,
            SchedulerEngine, write_live_state,
        };
        use nuka_vault::{NS_AI_HUB, VaultClient};

        let dir = tempdir().expect("tempdir");
        let server = test_server(dir.path());
        let ctx = server.context();

        let scfg = SchedulerConfig::default_workstation();
        let engine = SchedulerEngine::new(scfg.clone(), SchedExtAvailability::default());
        let sig = RuntimeSignals {
            active_class: "ollama".into(),
            fullscreen: false,
            on_battery: false,
            active_processes: vec!["ollama".into()],
        };
        let eval = engine.evaluate_immediate(&sig);
        let live = ScheddLiveState::from_evaluated(&scfg, &eval, sig, true);
        write_live_state(&ctx.scheduler_state_path, &live).expect("write schedd state");
        let (sched, is_err) = call_tool_json(&server, 103, "scheduler_status", &json!({}));
        assert!(!is_err);
        assert_eq!(sched["active_profile"], "local-llm");
        assert_eq!(sched["daemon_running"], true);

        let vault_path = ctx.vault_store_path.clone().expect("vault path");
        let vault = VaultClient::local(vault_path);
        vault
            .set(
                NS_AI_HUB,
                "openai",
                "OpenAI Key",
                "sk-live-never-expose-999",
            )
            .expect("set secret");
        let (keys_res, is_err) = call_tool_json(
            &server,
            104,
            "vault_list_keys",
            &json!({ "namespace": "nuka-ai-hub" }),
        );
        assert!(!is_err);
        assert_eq!(keys_res["metadata_only"], true);
        assert_eq!(keys_res["count"], 1);
        assert_eq!(keys_res["keys"][0]["key"], "openai");
        let keys_raw = serde_json::to_string(&keys_res).expect("serialize keys");
        assert!(!keys_raw.contains("sk-live-never-expose-999"));

        // Pausing MCP via $XDG_RUNTIME_DIR/nuka/mcp.disabled must return MCP_PAUSED_BY_USER
        fs::create_dir_all(ctx.mcp_disabled_flag_path.parent().expect("runtime parent"))
            .expect("mkdir runtime");
        fs::write(&ctx.mcp_disabled_flag_path, "1").expect("create mcp.disabled");

        let (paused, is_err) = call_tool_json(&server, 105, "scheduler_status", &json!({}));
        assert!(is_err);
        assert_eq!(paused["code"], "MCP_PAUSED_BY_USER");

        let res_paused = server
            .handle_line(
                r#"{"jsonrpc":"2.0","id":106,"method":"resources/read","params":{"uri":"nuka://agents-contract"}}"#,
            )
            .expect("paused resource resp");
        assert_eq!(
            res_paused.error.as_ref().map(|e| e.message.as_str()),
            Some("MCP_PAUSED_BY_USER")
        );

        // Removing the flag resumes normal operation
        fs::remove_file(&ctx.mcp_disabled_flag_path).expect("remove flag");
        let (resumed, is_err) = call_tool_json(&server, 107, "scheduler_status", &json!({}));
        assert!(!is_err);
        assert_eq!(resumed["active_profile"], "local-llm");
    }

    #[test]
    fn theme_files_ai_hub_and_stdio_loop_emit_clean_ndjson() {
        let dir = tempdir().expect("tempdir");
        fs::create_dir_all(dir.path().join("workspace/src")).expect("mkdir");
        fs::write(dir.path().join("workspace/src/main.rs"), "fn main() {}").expect("write");

        let server = test_server(dir.path());

        // Validate theme tokens & dry-run vs real apply
        let (wcag, is_err) = call_tool_json(&server, 40, "nuka_theme_validate", &json!({}));
        assert!(!is_err);
        assert_eq!(wcag["all_passed"], true);

        let (apply_dry, is_err) =
            call_tool_json(&server, 41, "nuka_theme_apply", &json!({ "mode": "light" }));
        assert!(!is_err);
        assert_eq!(apply_dry["dry_run"], true);
        assert!(!server.context().theme_output_root.exists());

        let (apply_live, is_err) = call_tool_json(
            &server,
            42,
            "nuka_theme_apply",
            &json!({ "mode": "dark", "dry_run": false }),
        );
        assert!(!is_err);
        assert_eq!(apply_live["dry_run"], false);
        assert!(
            server
                .context()
                .theme_output_root
                .join(".config/nuka/gpui-theme.json")
                .exists()
        );

        // AI Hub scan + usage over isolated home directory
        let (scan_res, is_err) = call_tool_json(&server, 43, "nuka_ai_hub_scan", &json!({}));
        assert!(!is_err);
        assert!(
            scan_res["harnesses"]
                .as_array()
                .is_some_and(|a| a.len() >= 14)
        );

        let (usage_res, is_err) =
            call_tool_json(&server, 44, "nuka_ai_hub_usage", &json!({ "days": 7 }));
        assert!(!is_err);
        assert_eq!(usage_res["window_days"], 7);

        // Instant 3-gram file search
        let (found, is_err) = call_tool_json(
            &server,
            45,
            "nuka_files_search",
            &json!({
                "root": dir.path().join("workspace"),
                "query": "ext:rs main",
                "limit": 10
            }),
        );
        assert!(!is_err);
        assert_eq!(found["hit_count"], 1);
        assert_eq!(found["hits"][0]["name"], "main.rs");

        // Stdio newline-delimited framing emits exact 2 lines for 2 requests + 1 notification
        let stream_in = concat!(
            r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#,
            "\n",
            r#"{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}"#,
            "\n",
            r#"{"jsonrpc":"2.0","id":2,"method":"ping"}"#,
            "\n"
        );
        let mut out = Vec::new();
        server
            .serve_io(Cursor::new(stream_in.as_bytes()), &mut out)
            .expect("serve_io");
        let text = String::from_utf8(out).expect("utf8 stdout");
        let lines: Vec<&str> = text.lines().collect();
        assert_eq!(lines.len(), 2, "only requests emit stdout JSON-RPC lines");
        let r1: Value = serde_json::from_str(lines[0]).expect("line 1 json");
        let r2: Value = serde_json::from_str(lines[1]).expect("line 2 json");
        assert_eq!(r1["id"], 1);
        assert_eq!(r2["id"], 2);
    }
}
