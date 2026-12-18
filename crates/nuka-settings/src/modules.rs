use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Top-level native `nuka-settings` sidebar navigation domains.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum SettingsTab {
    Proxy,
    AiHarnesses,
    Appearance,
    Displays,
    Audio,
    Power,
    System,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, JsonSchema)]
pub struct SettingsModuleMeta {
    pub tab: SettingsTab,
    pub id: &'static str,
    pub title: &'static str,
    pub title_zh: &'static str,
    pub keywords: &'static [&'static str],
}

const MODULES: &[SettingsModuleMeta] = &[
    SettingsModuleMeta {
        tab: SettingsTab::Proxy,
        id: "proxy",
        title: "Network & Proxy",
        title_zh: "网络与代理分流",
        keywords: &[
            "proxy",
            "mihomo",
            "tun",
            "rules",
            "subscription",
            "dns",
            "ai-claude",
            "代理",
            "分流",
        ],
    },
    SettingsModuleMeta {
        tab: SettingsTab::AiHarnesses,
        id: "ai-harnesses",
        title: "AI Harnesses",
        title_zh: "AI 工具与用量",
        keywords: &[
            "ai",
            "claude",
            "codex",
            "gemini",
            "opencode",
            "token",
            "cost",
            "cc-switch",
            "配置",
        ],
    },
    SettingsModuleMeta {
        tab: SettingsTab::Appearance,
        id: "appearance",
        title: "Appearance & Bar",
        title_zh: "外观与顶栏",
        keywords: &[
            "theme",
            "dark",
            "light",
            "gold",
            "bar",
            "quickshell",
            "sddm",
            "主题",
            "顶栏",
        ],
    },
    SettingsModuleMeta {
        tab: SettingsTab::Displays,
        id: "displays",
        title: "Displays",
        title_zh: "显示与多屏",
        keywords: &[
            "monitor",
            "hidpi",
            "vrr",
            "scale",
            "refresh",
            "显示器",
            "缩放",
        ],
    },
    SettingsModuleMeta {
        tab: SettingsTab::Audio,
        id: "audio",
        title: "Audio",
        title_zh: "声音与设备",
        keywords: &["pipewire", "volume", "mic", "output", "音频", "音量"],
    },
    SettingsModuleMeta {
        tab: SettingsTab::Power,
        id: "power",
        title: "Power",
        title_zh: "电源与能效",
        keywords: &[
            "battery",
            "performance",
            "balanced",
            "quiet",
            "power-profiles",
            "电源",
        ],
    },
    SettingsModuleMeta {
        tab: SettingsTab::System,
        id: "system",
        title: "System & Snapshots",
        title_zh: "系统与快照回滚",
        keywords: &[
            "snapper", "limine", "btrfs", "rollback", "audit", "快照", "回滚",
        ],
    },
];

#[must_use]
pub fn all_modules() -> &'static [SettingsModuleMeta] {
    MODULES
}

#[must_use]
pub fn search_modules(query: &str) -> Vec<&'static SettingsModuleMeta> {
    let q = query.trim().to_ascii_lowercase();
    if q.is_empty() {
        return MODULES.iter().collect();
    }
    MODULES
        .iter()
        .filter(|m| {
            m.id.contains(&q)
                || m.title.to_ascii_lowercase().contains(&q)
                || m.title_zh.contains(&q)
                || m.keywords.iter().any(|k| k.contains(&q))
        })
        .collect()
}
