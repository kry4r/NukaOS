use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_ai_hub::{PricingCatalog, collect_usage, scan_harnesses};
use nuka_contextd::{ContextConfig, ContextStore, SearchDomain};
use nuka_core::{NukaError, NukaPaths, NukaResult};
use nuka_guardd::{GuardAction, GuardDbusClient, classify_action, validate_action};
use nuka_heald::{DEFAULT_DEDUP_WINDOW_SECS, IncidentStore};
use nuka_indexd::{PathIndex, SearchQuery};
use nuka_mail::{DraftMessage, MailStore, PrivacyGuardDecision, check_privacy_guard};
use nuka_proxy::model::DEFAULT_UDS_PATH;
use nuka_proxy::{
    MatchType, MihomoClient, ProxyPolicyConfig, ProxyStatusSnapshot, QuickRule, UdsMihomoClient,
    compile_policy_with_profiles,
};
use nuka_schedd::{
    RuntimeSignals, SchedExtAvailability, ScheddLiveState, SchedulerConfig, SchedulerEngine,
    read_live_state,
};
use nuka_theme::{ApplyOptions, ThemeCompiler, ThemeMode, ThemeTokens, validate_tokens_contrast};
use nuka_vault::VaultClient;
use schemars::{JsonSchema, schema_for};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};

/// Runtime filesystem and socket paths used by `nuka-mcp` tool and resource handlers.
#[derive(Debug, Clone)]
pub struct McpContext {
    pub home_dir: PathBuf,
    pub tokens_path: PathBuf,
    pub theme_overrides_path: Option<PathBuf>,
    pub templates_dir: PathBuf,
    pub theme_output_root: PathBuf,
    pub proxy_policy_path: PathBuf,
    pub proxy_uds_path: PathBuf,
    pub mail_store_dir: PathBuf,
    pub agents_contract_path: PathBuf,
    pub quirks_path: Option<PathBuf>,
    pub mcp_disabled_flag_path: PathBuf,
    pub context_state_path: PathBuf,
    pub incidents_dir: PathBuf,
    pub scheduler_config_path: PathBuf,
    pub scheduler_state_path: PathBuf,
    pub vault_store_path: Option<PathBuf>,
}

impl McpContext {
    /// Discover canonical NukaOS paths, falling back to local repository paths in dev checkouts.
    #[must_use]
    pub fn discover() -> Self {
        let paths = NukaPaths::standard();
        let home_dir = NukaPaths::home_dir();

        let tokens_path = first_existing(&[
            PathBuf::from("theme/tokens.toml"),
            paths.resolve_config("tokens.toml"),
        ]);
        let templates_dir = first_existing(&[
            PathBuf::from("theme/templates"),
            paths.defaults_dir.join("theme/templates"),
        ]);
        // Default writable proxy config to `~/.config/nuka/proxy.toml` (not read-only `/etc/nuka/proxy/policy.toml`)
        let proxy_policy_path = paths.user_config_dir.join("proxy.toml");
        let agents_contract_path = first_existing(&[
            PathBuf::from(NukaPaths::AGENTS_DOC_PATH),
            PathBuf::from("AGENTS.md"),
            PathBuf::from(NukaPaths::AGENTS_DOC_PATH),
        ]);
        let quirks_path = [
            PathBuf::from("/usr/share/nuka/hardware/quirks.toml"),
            paths.defaults_dir.join("hardware/quirks.toml"),
            PathBuf::from("hardware/quirks.toml"),
        ]
        .into_iter()
        .find(|p| p.exists());

        let mail_store_dir = first_existing(&[
            home_dir.join(".local/share/nuka/mail"),
            home_dir.join(".local/share/nuka-mail"),
            home_dir.join(".local/share/nuka/mail"),
        ]);

        Self {
            theme_output_root: home_dir.clone(),
            mail_store_dir,
            home_dir,
            tokens_path,
            theme_overrides_path: Some(paths.theme_overrides_toml()),
            templates_dir,
            proxy_policy_path,
            proxy_uds_path: PathBuf::from(DEFAULT_UDS_PATH),
            agents_contract_path,
            quirks_path,
            mcp_disabled_flag_path: paths.user_runtime_dir.join("mcp.disabled"),
            context_state_path: paths.user_state_dir.join("context-state.json"),
            incidents_dir: paths.user_state_dir.join("incidents"),
            scheduler_config_path: paths.user_config_dir.join("scheduler.toml"),
            scheduler_state_path: paths.user_runtime_dir.join("schedd-state.json"),
            vault_store_path: None,
        }
    }

    /// Returns `true` when the user paused MCP execution via `$XDG_RUNTIME_DIR/nuka/mcp.disabled`.
    #[must_use]
    pub fn is_mcp_paused(&self) -> bool {
        self.mcp_disabled_flag_path.exists()
    }
}

/// MCP `tools/list` descriptor entry.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ToolDescriptor {
    pub name: &'static str,
    pub description: &'static str,
    #[serde(rename = "inputSchema")]
    pub input_schema: Value,
}

/// Outcome of routing a `tools/call` invocation.
#[derive(Debug)]
pub enum ToolDispatch {
    Success(Value),
    ToolError(NukaError),
    Paused(PathBuf),
    UnknownTool(String),
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ThemeValidateArgs {
    /// Optional path to `tokens.toml`.
    #[serde(default)]
    tokens_path: Option<PathBuf>,
    /// Optional path to `theme-overrides.toml`.
    #[serde(default)]
    overrides_path: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ThemeApplyArgs {
    /// Target polarity (`"dark"` or `"light"`). Defaults to `tokens.active_mode`.
    #[serde(default)]
    mode: Option<ThemeMode>,
    /// Write-Guard preview mode (`true` by default; set `false` to persist targets).
    #[serde(default = "default_true")]
    dry_run: bool,
    /// Require all WCAG 2.1 AA contrast checks to pass before writing (`true` by default).
    #[serde(default = "default_true")]
    strict_wcag: bool,
    /// Trigger desktop reload hooks after writing (`false` by default; ignored on `dry_run`).
    #[serde(default)]
    reload: bool,
    /// Optional target output root directory (defaults to user home).
    #[serde(default)]
    output_root: Option<PathBuf>,
    /// Optional path to `tokens.toml`.
    #[serde(default)]
    tokens_path: Option<PathBuf>,
    /// Optional directory containing `.j2` theme templates.
    #[serde(default)]
    templates_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ProxyStatusArgs {
    /// Optional path to `ProxyPolicyConfig` TOML.
    #[serde(default)]
    policy_path: Option<PathBuf>,
    /// Optional path to Mihomo Unix Domain Socket.
    #[serde(default)]
    uds_path: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ProxyAddRuleArgs {
    /// Optional unique rule identifier (auto-derived from `match_type` and `pattern` if omitted).
    #[serde(default)]
    id: Option<String>,
    /// Matcher kind (`domain`, `domain-suffix`, `domain-keyword`, `ip-cidr`, or `process-name`).
    match_type: MatchType,
    /// Domain, keyword, CIDR, or process name to match.
    pattern: String,
    /// Target policy group or node defined in the active Clash YAML (e.g., `Proxy`, `DIRECT`, `REJECT`).
    target_policy: String,
    /// Optional human-readable comment.
    #[serde(default)]
    comment: Option<String>,
    /// Whether the rule is active (`true` by default).
    #[serde(default = "default_true")]
    enabled: bool,
    /// Write-Guard preview mode (`true` by default; set `false` to persist policy TOML).
    #[serde(default = "default_true")]
    dry_run: bool,
    /// Optional path to `ProxyPolicyConfig` TOML.
    #[serde(default)]
    policy_path: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ProxySelectNodeArgs {
    /// Target Mihomo proxy group name defined in the active Clash YAML (e.g., `Proxy`, `Streaming`).
    group: String,
    /// Outbound proxy node or policy name (`HK-IEPL-01`, `DIRECT`, etc.).
    node: String,
    /// Write-Guard preview mode (`true` by default; set `false` to perform live Mihomo UDS switch).
    #[serde(default = "default_true")]
    dry_run: bool,
    /// Optional path to Mihomo Unix Domain Socket.
    #[serde(default)]
    uds_path: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct AiHubScanArgs {
    /// Optional home directory to scan (defaults to current user's `$HOME`).
    #[serde(default)]
    home_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct AiHubUsageArgs {
    /// Lookback window in days (`7` by default).
    #[serde(default = "default_usage_days")]
    days: u32,
    /// Optional home directory to scan (defaults to current user's `$HOME`).
    #[serde(default)]
    home_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct FilesSearchArgs {
    /// Root directory to index and search (defaults to current working directory).
    #[serde(default)]
    root: Option<PathBuf>,
    /// Search query (supports `ext:<ext>` and `type:dir` shorthand filters).
    query: String,
    /// Maximum number of ranked hits (`25` by default, clamped to `1..=500`).
    #[serde(default = "default_search_limit")]
    limit: usize,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct MailSearchArgs {
    /// Case-insensitive full-text query over subject, sender, and plain body.
    query: String,
    /// Maximum number of messages returned (`20` by default, clamped to `1..=200`).
    #[serde(default = "default_mail_limit")]
    limit: usize,
    /// Optional local `nuka-mail` store directory.
    #[serde(default)]
    store_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct MailPrivacyInspectArgs {
    /// Email subject line to evaluate.
    subject: String,
    /// Visible plain-text email body (never raw headers or attachments).
    #[serde(alias = "body")]
    body_plain: String,
    /// Whether to include the redacted subject in output (`true` by default).
    #[serde(default = "default_true")]
    include_subject: bool,
    /// Explicit user-triggered consent flag (`true` by default; `false` triggers step-4 block).
    #[serde(default = "default_true")]
    user_triggered: bool,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct MailCreateDraftArgs {
    /// Optional draft identifier (auto-generated if omitted).
    #[serde(default)]
    id: Option<String>,
    /// Account identifier in the local `nuka-mail` store.
    account_id: String,
    /// Recipient email addresses.
    to: Vec<String>,
    /// Draft subject line.
    subject: String,
    /// Draft plain-text body (strictly saved as draft; never sent).
    #[serde(alias = "body")]
    body_plain: String,
    /// Optional `Message-ID` this draft replies to.
    #[serde(default)]
    in_reply_to: Option<String>,
    /// Preview draft payload without writing to disk (`false` by default).
    #[serde(default)]
    dry_run: bool,
    /// Optional local `nuka-mail` store directory.
    #[serde(default)]
    store_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct GuardCheckArgs {
    /// Privileged `nuka-guardd` action payload (`pkg-install`, `pkg-remove`, `service-action`, `snapshot-create`, etc.).
    action: GuardAction,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct GuardExecuteArgs {
    /// Strongly-typed whitelisted `GuardAction` executed over System D-Bus `org.nukaos.Guard1` (no raw shell).
    action: GuardAction,
    /// Write-Guard preview mode (`true` by default; set `false` to invoke `org.nukaos.Guard1` with Polkit + pre-snapshot).
    #[serde(default = "default_true")]
    dry_run: bool,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ContextSnapshotArgs {
    /// Rescan watched home directories for recently modified files (`false` by default).
    #[serde(default)]
    refresh_files: bool,
    /// Optional override root directory to scan for recent files.
    #[serde(default)]
    home_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct ContextSearchArgs {
    /// Search query across local context domains.
    query: String,
    /// Domain filter (`all`, `files`, `mail`, `clipboard`, or `windows`). Defaults to `all`.
    #[serde(default)]
    domain: SearchDomain,
    /// Maximum hits per domain (`20` by default, clamped to `1..=200`).
    #[serde(default = "default_mail_limit")]
    limit: usize,
    /// Optional override root directory for file search.
    #[serde(default)]
    home_dir: Option<PathBuf>,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct IncidentsListArgs {
    /// Include resolved incidents in addition to open incidents (`false` by default).
    #[serde(default)]
    include_resolved: bool,
    /// Maximum number of incidents returned (`50` by default, clamped to `1..=200`).
    #[serde(default = "default_incidents_limit")]
    limit: usize,
}

#[derive(Debug, Deserialize, JsonSchema)]
struct SchedulerStatusArgs {}

#[derive(Debug, Deserialize, JsonSchema)]
struct VaultListKeysArgs {
    /// Optional namespace filter (`nuka-mail`, `nuka-ai-hub`, `nuka-custom`). Lists all namespaces when omitted.
    #[serde(default)]
    namespace: Option<String>,
}

/// Return all registered `nuka-mcp` tools with their JSON Schemas.
#[must_use]
pub fn list_tools() -> Vec<ToolDescriptor> {
    vec![
        descriptor::<ThemeValidateArgs>(
            "nuka_theme_validate",
            "Validate theme/tokens.toml color syntax and WCAG 2.1 AA contrast ratios across Dark and Light modes.",
        ),
        descriptor::<ThemeApplyArgs>(
            "nuka_theme_apply",
            "Compile and apply NukaOS theme targets (dark or light). Defaults to dry_run=true for Write-Guard safety.",
        ),
        descriptor::<ProxyStatusArgs>(
            "nuka_proxy_status",
            "Inspect built-in Mihomo (Clash.Meta) config, active YAML profiles, live proxy groups, nodes, and override rules.",
        ),
        descriptor::<ProxyAddRuleArgs>(
            "nuka_proxy_add_rule",
            "Add or update an optional override routing rule prepended above the active Clash YAML rules. Defaults to dry_run=true.",
        ),
        descriptor::<ProxySelectNodeArgs>(
            "nuka_proxy_select_node",
            "Switch the active outbound node in any Mihomo proxy group defined in the user's active Clash YAML. Defaults to dry_run=true.",
        ),
        descriptor::<AiHubScanArgs>(
            "nuka_ai_hub_scan",
            "One-click probe of installed AI CLI harnesses (Claude Code, Codex, Gemini CLI, OpenCode, Copilot) and OAuth/API auth states.",
        ),
        descriptor::<AiHubUsageArgs>(
            "nuka_ai_hub_usage",
            "Aggregate local AI CLI session token usage and USD/CNY cost over the last N days (default 7).",
        ),
        descriptor::<FilesSearchArgs>(
            "nuka_files_search",
            "Instant 3-gram fuzzy file search via nuka-indexd PathIndex supporting ext:<ext> and type:dir filters.",
        ),
        descriptor::<MailSearchArgs>(
            "nuka_mail_search",
            "Search the local content-addressed nuka-mail index without network uploads.",
        ),
        descriptor::<MailPrivacyInspectArgs>(
            "nuka_mail_privacy_inspect",
            "Run the 5-step PrivacyGuard protocol to block OTP/financial emails and redact PII/secrets before AI processing.",
        ),
        descriptor::<MailCreateDraftArgs>(
            "nuka_mail_create_draft",
            "Save a local email draft in nuka-mail. DRAFT ONLY: explicitly never sends mail.",
        ),
        descriptor::<GuardCheckArgs>(
            "nuka_guard_check",
            "Validate a privileged nuka-guardd GuardAction against protected-package, service-whitelist, and RiskTier policies.",
        ),
        descriptor::<GuardExecuteArgs>(
            "nuka_guard_execute",
            "Execute a whitelisted GuardAction over System D-Bus (org.nukaos.Guard1) with Polkit auth, tx.lock, pre-snapshot & audit log. Defaults to dry_run=true.",
        ),
        descriptor::<ContextSnapshotArgs>(
            "context_snapshot",
            "Tier 0 read-only snapshot of active window, workspace, recent redacted clipboard entries, recent files, and unread mail.",
        ),
        descriptor::<ContextSearchArgs>(
            "context_search",
            "Tier 0 read-only unified search across local files, mail, redacted clipboard history, and active window history.",
        ),
        descriptor::<IncidentsListArgs>(
            "incidents_list",
            "Tier 0 read-only list of sanitized system self-healing incidents captured by nuka-heald.",
        ),
        descriptor::<SchedulerStatusArgs>(
            "scheduler_status",
            "Tier 0 read-only status of nuka-schedd active power profile, effective sched-ext scheduler, and runtime signals.",
        ),
        descriptor::<VaultListKeysArgs>(
            "vault_list_keys",
            "Tier 0 read-only list of stored secret metadata keys in nuka-vault (metadata ONLY; never exposes raw secret values).",
        ),
    ]
}

/// Dispatch an MCP `tools/call` request to the matching structured handler.
#[must_use]
pub fn call_tool(ctx: &McpContext, name: &str, arguments: Value) -> ToolDispatch {
    if ctx.is_mcp_paused() {
        return ToolDispatch::Paused(ctx.mcp_disabled_flag_path.clone());
    }

    let args = match arguments {
        Value::Null => Value::Object(Map::new()),
        other => other,
    };

    let outcome = match name {
        "nuka_theme_validate" => handle_theme_validate(ctx, args),
        "nuka_theme_apply" => handle_theme_apply(ctx, args),
        "nuka_proxy_status" => handle_proxy_status(ctx, args),
        "nuka_proxy_add_rule" => handle_proxy_add_rule(ctx, args),
        "nuka_proxy_select_node" => handle_proxy_select_node(ctx, args),
        "nuka_ai_hub_scan" => handle_ai_hub_scan(ctx, args),
        "nuka_ai_hub_usage" => handle_ai_hub_usage(ctx, args),
        "nuka_files_search" => handle_files_search(ctx, args),
        "nuka_mail_search" => handle_mail_search(ctx, args),
        "nuka_mail_privacy_inspect" => handle_mail_privacy_inspect(args),
        "nuka_mail_create_draft" => handle_mail_create_draft(ctx, args),
        "nuka_guard_check" => handle_guard_check(args),
        "nuka_guard_execute" => handle_guard_execute(args),
        "context_snapshot" => handle_context_snapshot(ctx, args),
        "context_search" => handle_context_search(ctx, args),
        "incidents_list" => handle_incidents_list(ctx, args),
        "scheduler_status" => handle_scheduler_status(ctx, args),
        "vault_list_keys" => handle_vault_list_keys(ctx, args),
        unknown => return ToolDispatch::UnknownTool(unknown.to_owned()),
    };

    match outcome {
        Ok(value) => ToolDispatch::Success(value),
        Err(err) => ToolDispatch::ToolError(err),
    }
}

fn handle_theme_validate(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ThemeValidateArgs = parse_args(raw)?;
    let tokens_path = args.tokens_path.unwrap_or_else(|| ctx.tokens_path.clone());
    let overrides_path = args
        .overrides_path
        .or_else(|| ctx.theme_overrides_path.clone());

    let tokens = ThemeTokens::load_with_overrides(&tokens_path, overrides_path.as_deref())?;
    let report = validate_tokens_contrast(&tokens)?;
    let failures: Vec<_> = report.failures().into_iter().cloned().collect();
    let passed_count = report.checks.len().saturating_sub(failures.len());

    Ok(json!({
        "tokens_path": tokens_path,
        "active_mode": tokens.active_mode,
        "all_passed": report.all_passed(),
        "passed_count": passed_count,
        "failed_count": failures.len(),
        "failures": failures,
        "checks": report.checks,
    }))
}

fn handle_theme_apply(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ThemeApplyArgs = parse_args(raw)?;
    let tokens_path = args.tokens_path.unwrap_or_else(|| ctx.tokens_path.clone());
    let templates_dir = args
        .templates_dir
        .unwrap_or_else(|| ctx.templates_dir.clone());
    let output_root = args
        .output_root
        .unwrap_or_else(|| ctx.theme_output_root.clone());

    let tokens =
        ThemeTokens::load_with_overrides(&tokens_path, ctx.theme_overrides_path.as_deref())?;
    let effective_mode = args.mode.or_else(|| {
        let state_file = output_root.join(".config/nuka/theme-state.toml");
        std::fs::read_to_string(state_file).ok().and_then(|raw| {
            for line in raw.lines() {
                let line = line.trim();
                if let Some((k, v)) = line.split_once('=')
                    && matches!(k.trim(), "active_mode" | "mode")
                {
                    let cleaned = v.trim().trim_matches(['"', '\'']);
                    if cleaned.eq_ignore_ascii_case("light") {
                        return Some(ThemeMode::Light);
                    }
                    if cleaned.eq_ignore_ascii_case("dark") {
                        return Some(ThemeMode::Dark);
                    }
                }
            }
            None
        })
    });
    let compiler = ThemeCompiler::new(templates_dir);
    let opts = ApplyOptions {
        output_root: output_root.clone(),
        mode_override: effective_mode,
        strict_wcag: args.strict_wcag,
        dry_run: args.dry_run,
        reload: args.reload && !args.dry_run,
    };
    let report = compiler.apply(&tokens, &opts)?;

    Ok(json!({
        "dry_run": args.dry_run,
        "mode": report.mode,
        "output_root": output_root,
        "target_count": report.outcomes.len(),
        "outcomes": report.outcomes,
    }))
}

fn handle_proxy_status(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ProxyStatusArgs = parse_args(raw)?;
    let policy_path = args
        .policy_path
        .unwrap_or_else(|| ctx.proxy_policy_path.clone());
    let uds_path = args.uds_path.unwrap_or_else(|| ctx.proxy_uds_path.clone());

    let policy = load_or_default_policy(&policy_path)?;
    let client = UdsMihomoClient::new(&uds_path);
    let live = client
        .status()
        .unwrap_or_else(|_| ProxyStatusSnapshot::offline());

    Ok(json!({
        "policy_path": policy_path,
        "uds_path": uds_path,
        "connected": live.connected,
        "live_mode": live.mode,
        "mode": policy.mode,
        "tun_enabled": policy.tun_enabled,
        "tun_stack": policy.tun_stack,
        "mixed_port": policy.mixed_port,
        "allow_lan": policy.allow_lan,
        "ipv6": policy.ipv6,
        "active_profile_id": policy.active_profile_id,
        "local_profiles": policy.local_profiles,
        "active_group": live.active_group,
        "active_node": live.active_node,
        "latency_ms": live.latency_ms,
        "version": live.version,
        "groups": live.groups,
        "group_order": live.group_order,
        "nodes": live.nodes,
        "chains": policy.chains,
        "quick_rules": policy.quick_rules,
    }))
}

fn handle_proxy_add_rule(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ProxyAddRuleArgs = parse_args(raw)?;
    let policy_path = args
        .policy_path
        .unwrap_or_else(|| ctx.proxy_policy_path.clone());

    let mut policy = load_or_default_policy(&policy_path)?;
    let id = args
        .id
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| derive_rule_id(args.match_type, &args.pattern));

    let rule = QuickRule {
        id: id.clone(),
        enabled: args.enabled,
        match_type: args.match_type,
        pattern: args.pattern.trim().to_owned(),
        target_policy: args.target_policy.trim().to_owned(),
        comment: args.comment,
    };
    let mihomo_rule = rule.to_mihomo_rule()?;

    let before = policy.quick_rules.len();
    policy.quick_rules.retain(|existing| existing.id != id);
    let replaced = policy.quick_rules.len() != before;
    policy.quick_rules.push(rule.clone());
    policy.validate()?;
    let compiled_yaml = compile_policy_with_profiles(&policy, &policy_path, &[])?;

    if !args.dry_run {
        policy.save(&policy_path)?;
    }

    let action_verb = if replaced { "update" } else { "+1" };
    Ok(json!({
        "dry_run": args.dry_run,
        "persisted": !args.dry_run,
        "replaced": replaced,
        "policy_path": policy_path,
        "rule": rule,
        "mihomo_rule": mihomo_rule,
        "total_quick_rules": policy.quick_rules.len(),
        "compiled_yaml_bytes": compiled_yaml.len(),
        "diff_summary": format!("{action_verb} rule: {mihomo_rule}"),
    }))
}

fn handle_proxy_select_node(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ProxySelectNodeArgs = parse_args(raw)?;
    let group = args.group.trim().to_owned();
    let node = args.node.trim().to_owned();
    if group.is_empty() || node.is_empty() {
        return Err(NukaError::ValidationFailed(
            "both 'group' and 'node' must be non-empty".into(),
        ));
    }
    let uds_path = args.uds_path.unwrap_or_else(|| ctx.proxy_uds_path.clone());

    let mut live_switched = false;
    let mut live_switch_note: Option<String> = None;
    if !args.dry_run {
        let client = UdsMihomoClient::new(&uds_path);
        match client.select_proxy(&group, &node) {
            Ok(()) => live_switched = true,
            Err(err) => live_switch_note = Some(err.to_string()),
        }
    }

    Ok(json!({
        "dry_run": args.dry_run,
        "live_switched": live_switched,
        "live_switch_note": live_switch_note,
        "uds_path": uds_path,
        "group": group,
        "node": node,
        "diff_summary": format!("{group} -> {node}"),
    }))
}

fn handle_ai_hub_scan(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: AiHubScanArgs = parse_args(raw)?;
    let home = args.home_dir.unwrap_or_else(|| ctx.home_dir.clone());
    let harnesses = scan_harnesses(&home);
    let installed_count = harnesses.iter().filter(|h| h.installed).count();

    Ok(json!({
        "home_dir": home,
        "installed_count": installed_count,
        "harnesses": harnesses,
    }))
}

fn handle_ai_hub_usage(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: AiHubUsageArgs = parse_args(raw)?;
    let home = args.home_dir.unwrap_or_else(|| ctx.home_dir.clone());
    let pricing_override = home.join(".config/nuka/model-pricing.toml");
    let catalog = PricingCatalog::load_with_override(Some(&pricing_override));
    let report = collect_usage(&home, &catalog, args.days);

    Ok(serde_json::to_value(report)?)
}

fn handle_files_search(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: FilesSearchArgs = parse_args(raw)?;
    let root = args
        .root
        .unwrap_or_else(|| std::env::current_dir().unwrap_or_else(|_| ctx.home_dir.clone()));
    if !root.is_dir() {
        return Err(NukaError::NotFound(format!(
            "search root '{}' does not exist or is not a directory",
            root.display()
        )));
    }

    let mut index = PathIndex::new();
    let stats = index.index_directory(&root);
    let query = SearchQuery::parse(&args.query, args.limit);
    let hits = index.search(&query);

    Ok(json!({
        "root": root,
        "query": args.query,
        "stats": stats,
        "hit_count": hits.len(),
        "hits": hits,
    }))
}

fn handle_mail_search(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: MailSearchArgs = parse_args(raw)?;
    let store_dir = args.store_dir.unwrap_or_else(|| ctx.mail_store_dir.clone());
    if !store_dir.join("mail-index.json").is_file() {
        return Ok(json!({
            "store_dir": store_dir,
            "query": args.query,
            "count": 0,
            "privacy_enforced": true,
            "messages": [],
        }));
    }
    let store = MailStore::open(&store_dir)?;
    let raw_messages = store.search(&args.query, args.limit)?;
    // Enforce 5-step PrivacyGuard on every search hit so OTP/financial emails and secrets can never leak via MCP.
    let mut safe_messages = Vec::with_capacity(raw_messages.len());
    for m in raw_messages {
        match check_privacy_guard(&m.subject, &m.body_plain, true, true) {
            PrivacyGuardDecision::Blocked { reason } => {
                safe_messages.push(json!({
                    "id": m.id,
                    "account_id": m.account_id,
                    "folder": m.folder,
                    "from": m.from,
                    "date_iso": m.date_iso,
                    "unread": m.unread,
                    "dmarc": m.dmarc,
                    "privacy_blocked": true,
                    "privacy_reason": reason,
                }));
            }
            PrivacyGuardDecision::Allowed {
                redacted_subject,
                redacted_body,
                redactions_applied,
            } => {
                let snippet: String = redacted_body.chars().take(180).collect();
                safe_messages.push(json!({
                    "id": m.id,
                    "account_id": m.account_id,
                    "folder": m.folder,
                    "from": m.from,
                    "subject": redacted_subject.unwrap_or(m.subject),
                    "date_iso": m.date_iso,
                    "unread": m.unread,
                    "dmarc": m.dmarc,
                    "snippet": snippet,
                    "redactions_applied": redactions_applied,
                    "privacy_blocked": false,
                }));
            }
        }
    }

    Ok(json!({
        "store_dir": store_dir,
        "query": args.query,
        "count": safe_messages.len(),
        "privacy_enforced": true,
        "messages": safe_messages,
    }))
}

fn handle_mail_privacy_inspect(raw: Value) -> NukaResult<Value> {
    let args: MailPrivacyInspectArgs = parse_args(raw)?;
    let decision = check_privacy_guard(
        &args.subject,
        &args.body_plain,
        args.include_subject,
        args.user_triggered,
    );
    Ok(serde_json::to_value(decision)?)
}

fn handle_mail_create_draft(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: MailCreateDraftArgs = parse_args(raw)?;
    if args.account_id.trim().is_empty() {
        return Err(NukaError::ValidationFailed(
            "account_id cannot be empty".into(),
        ));
    }
    let recipients: Vec<String> = args
        .to
        .into_iter()
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .collect();
    if recipients.is_empty() {
        return Err(NukaError::ValidationFailed(
            "draft requires at least one recipient in 'to'".into(),
        ));
    }
    if args.subject.trim().is_empty() {
        return Err(NukaError::ValidationFailed(
            "draft subject cannot be empty".into(),
        ));
    }

    let store_dir = args.store_dir.unwrap_or_else(|| ctx.mail_store_dir.clone());
    let draft_id = args
        .id
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(generate_draft_id);

    let draft = DraftMessage {
        id: draft_id,
        account_id: args.account_id.trim().to_owned(),
        to: recipients,
        subject: args.subject.trim().to_owned(),
        body_plain: args.body_plain,
        in_reply_to: args.in_reply_to,
    };

    let saved = if args.dry_run {
        draft
    } else {
        MailStore::open(&store_dir)?.create_draft(draft)?
    };

    Ok(json!({
        "draft_only": true,
        "sent": false,
        "dry_run": args.dry_run,
        "persisted": !args.dry_run,
        "store_dir": store_dir,
        "draft": saved,
    }))
}

fn handle_guard_check(raw: Value) -> NukaResult<Value> {
    let action: GuardAction = if raw.get("action").is_some() {
        let wrapped: GuardCheckArgs = parse_args(raw)?;
        wrapped.action
    } else {
        parse_args(raw)?
    };

    let action_name = action.action_name();
    let summary = action.summary();
    let requires_pre_snapshot = action.requires_pre_snapshot();
    let risk_tier = classify_action(&action);

    match validate_action(&action) {
        Ok(()) => Ok(json!({
            "allowed": true,
            "action": action_name,
            "risk_tier": risk_tier,
            "summary": summary,
            "requires_pre_snapshot": requires_pre_snapshot,
            "reason": Value::Null,
            "error": Value::Null,
        })),
        Err(err) => Ok(json!({
            "allowed": false,
            "action": action_name,
            "risk_tier": risk_tier,
            "summary": summary,
            "requires_pre_snapshot": requires_pre_snapshot,
            "reason": err.to_string(),
            "error": err,
        })),
    }
}

fn handle_guard_execute(raw: Value) -> NukaResult<Value> {
    let args: GuardExecuteArgs = parse_args(raw)?;
    validate_action(&args.action)?;
    if args.dry_run {
        return Ok(json!({
            "dry_run": true,
            "bus_name": nuka_guardd::GUARD_BUS_NAME,
            "object_path": nuka_guardd::GUARD_OBJECT_PATH,
            "action": args.action.action_name(),
            "polkit_action_id": args.action.polkit_action_id(),
            "risk_tier": classify_action(&args.action),
            "requires_pre_snapshot": args.action.requires_pre_snapshot(),
            "summary": args.action.summary(),
        }));
    }
    let outcome = GuardDbusClient::execute_via_system_bus(&args.action, false)?;
    Ok(serde_json::to_value(outcome)?)
}

fn handle_context_snapshot(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ContextSnapshotArgs = parse_args(raw)?;
    let root = args.home_dir.unwrap_or_else(|| ctx.home_dir.clone());
    let store = ContextStore::new(ContextConfig {
        state_path: ctx.context_state_path.clone(),
        home_roots: vec![root],
        mail_dir: ctx.mail_store_dir.clone(),
    });
    let snap = store.snapshot(args.refresh_files)?;
    Ok(serde_json::to_value(snap)?)
}

fn handle_context_search(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: ContextSearchArgs = parse_args(raw)?;
    let root = args.home_dir.unwrap_or_else(|| ctx.home_dir.clone());
    let store = ContextStore::new(ContextConfig {
        state_path: ctx.context_state_path.clone(),
        home_roots: vec![root],
        mail_dir: ctx.mail_store_dir.clone(),
    });
    let res = store.search(&args.query, args.domain, args.limit)?;
    Ok(serde_json::to_value(res)?)
}

fn handle_incidents_list(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: IncidentsListArgs = parse_args(raw)?;
    let store = IncidentStore::new(ctx.incidents_dir.clone(), DEFAULT_DEDUP_WINDOW_SECS);
    let mut incidents = store.list(args.include_resolved)?;
    incidents.truncate(args.limit.clamp(1, 200));
    Ok(json!({
        "incidents_dir": ctx.incidents_dir,
        "include_resolved": args.include_resolved,
        "count": incidents.len(),
        "incidents": incidents,
    }))
}

fn handle_scheduler_status(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let _args: SchedulerStatusArgs = parse_args(raw)?;
    let state = if let Some(live) = read_live_state(&ctx.scheduler_state_path)? {
        live
    } else {
        let cfg = SchedulerConfig::load_or_default(&ctx.scheduler_config_path)?;
        let avail = SchedExtAvailability::detect();
        let engine = SchedulerEngine::new(cfg.clone(), avail);
        let signals = RuntimeSignals::default();
        let eval = engine.evaluate_immediate(&signals);
        ScheddLiveState::from_evaluated(&cfg, &eval, signals, false)
    };
    Ok(serde_json::to_value(state)?)
}

fn handle_vault_list_keys(ctx: &McpContext, raw: Value) -> NukaResult<Value> {
    let args: VaultListKeysArgs = parse_args(raw)?;
    let client = ctx
        .vault_store_path
        .as_ref()
        .map_or_else(VaultClient::discover, |p| VaultClient::local(p.clone()));
    let keys = client.list(args.namespace.as_deref())?;
    Ok(json!({
        "backend": client.backend_name(),
        "namespace": args.namespace,
        "metadata_only": true,
        "count": keys.len(),
        "keys": keys,
    }))
}

fn descriptor<T: JsonSchema>(name: &'static str, description: &'static str) -> ToolDescriptor {
    let input_schema = serde_json::to_value(schema_for!(T))
        .unwrap_or_else(|_| json!({ "type": "object", "properties": {} }));
    ToolDescriptor {
        name,
        description,
        input_schema,
    }
}

fn parse_args<T: for<'de> Deserialize<'de>>(raw: Value) -> NukaResult<T> {
    serde_json::from_value(raw)
        .map_err(|err| NukaError::ValidationFailed(format!("invalid tool arguments: {err}")))
}

fn load_or_default_policy(path: &Path) -> NukaResult<ProxyPolicyConfig> {
    if path.exists() {
        ProxyPolicyConfig::load(path)
    } else {
        Ok(ProxyPolicyConfig::default())
    }
}

fn derive_rule_id(match_type: MatchType, pattern: &str) -> String {
    let prefix = match_type.mihomo_token().to_ascii_lowercase();
    let slug: String = pattern
        .trim()
        .to_ascii_lowercase()
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() { c } else { '-' })
        .collect();
    let trimmed = slug.trim_matches('-');
    if trimmed.is_empty() {
        format!("{prefix}-rule")
    } else {
        format!("{prefix}-{trimmed}")
    }
}

fn generate_draft_id() -> String {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_nanos());
    format!("draft-{:x}", nanos & 0xFFFF_FFFF_FFFF)
}

fn first_existing(candidates: &[PathBuf]) -> PathBuf {
    candidates
        .iter()
        .find(|p| p.exists())
        .cloned()
        .or_else(|| candidates.last().cloned())
        .unwrap_or_default()
}

const fn default_true() -> bool {
    true
}

const fn default_usage_days() -> u32 {
    7
}

const fn default_search_limit() -> usize {
    25
}

const fn default_mail_limit() -> usize {
    20
}

const fn default_incidents_limit() -> usize {
    50
}
