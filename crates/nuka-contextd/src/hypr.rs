use std::env;
use std::path::PathBuf;

/// Structured event decoded from Hyprland IPC `socket2`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HyprSocketEvent {
    ActiveWindow { class: String, title: String },
    ActiveWindowV2 { address: String },
    Workspace { id: String, name: String },
    Fullscreen { active: bool },
}

/// Resolve `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock` when present.
#[must_use]
pub fn hypr_socket2_path() -> Option<PathBuf> {
    let runtime = env::var_os("XDG_RUNTIME_DIR")?;
    let sig = env::var_os("HYPRLAND_INSTANCE_SIGNATURE")?;
    if sig.is_empty() {
        return None;
    }
    Some(
        PathBuf::from(runtime)
            .join("hypr")
            .join(sig)
            .join(".socket2.sock"),
    )
}

/// Parse a single Hyprland `socket2` event line (`EVENT>>DATA`).
#[must_use]
pub fn parse_hypr_event(line: &str) -> Option<HyprSocketEvent> {
    let (event, data) = line.trim_end_matches(['\r', '\n']).split_once(">>")?;
    match event {
        "activewindow" => {
            let (class, title) = data.split_once(',').unwrap_or((data, ""));
            Some(HyprSocketEvent::ActiveWindow {
                class: class.to_owned(),
                title: title.to_owned(),
            })
        }
        "activewindowv2" => Some(HyprSocketEvent::ActiveWindowV2 {
            address: data.trim().to_owned(),
        }),
        "workspacev2" => {
            let (id, name) = data.split_once(',').unwrap_or((data, data));
            Some(HyprSocketEvent::Workspace {
                id: id.trim().to_owned(),
                name: name.trim().to_owned(),
            })
        }
        "workspace" => Some(HyprSocketEvent::Workspace {
            id: data.trim().to_owned(),
            name: data.trim().to_owned(),
        }),
        "fullscreen" => Some(HyprSocketEvent::Fullscreen {
            active: data.trim() == "1",
        }),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_hyprland_socket2_events() {
        assert_eq!(
            parse_hypr_event("activewindow>>ghostty,NukaOS — cargo test"),
            Some(HyprSocketEvent::ActiveWindow {
                class: "ghostty".into(),
                title: "NukaOS — cargo test".into(),
            })
        );
        assert_eq!(
            parse_hypr_event("activewindowv2>>564a9b10c0"),
            Some(HyprSocketEvent::ActiveWindowV2 {
                address: "564a9b10c0".into(),
            })
        );
        assert_eq!(
            parse_hypr_event("workspacev2>>2,dev"),
            Some(HyprSocketEvent::Workspace {
                id: "2".into(),
                name: "dev".into(),
            })
        );
        assert_eq!(
            parse_hypr_event("fullscreen>>1"),
            Some(HyprSocketEvent::Fullscreen { active: true })
        );
        assert_eq!(
            parse_hypr_event("fullscreen>>0"),
            Some(HyprSocketEvent::Fullscreen { active: false })
        );
        assert_eq!(parse_hypr_event("unknown>>foo"), None);
    }
}
