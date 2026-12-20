use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Canonical capture rectangle (`x,y widthxheight` compatible with `slurp`/`grim`/`wf-recorder`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct CaptureRect {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
}

impl CaptureRect {
    /// Parse `slurp` / `grim` syntax (`"X,Y WxH"`) or X11 syntax (`"WxH+X+Y"`).
    pub fn parse(raw: &str) -> NukaResult<Self> {
        let s = raw.trim();
        if let Some((pos, dims)) = s.split_once(' ') {
            let (xs, ys) = pos.split_once(',').ok_or_else(|| {
                NukaError::ValidationFailed(format!("invalid geometry position '{s}'"))
            })?;
            let (ws, hs) = dims.split_once('x').ok_or_else(|| {
                NukaError::ValidationFailed(format!("invalid geometry dimensions '{s}'"))
            })?;
            return Self::validated(
                xs.trim().parse().map_err(parse_err)?,
                ys.trim().parse().map_err(parse_err)?,
                ws.trim().parse().map_err(parse_err)?,
                hs.trim().parse().map_err(parse_err)?,
            );
        }
        if let Some((dims, rest)) = s.split_once('+')
            && let Some((xs, ys)) = rest.split_once('+')
            && let Some((ws, hs)) = dims.split_once('x')
        {
            return Self::validated(
                xs.trim().parse().map_err(parse_err)?,
                ys.trim().parse().map_err(parse_err)?,
                ws.trim().parse().map_err(parse_err)?,
                hs.trim().parse().map_err(parse_err)?,
            );
        }
        Err(NukaError::ValidationFailed(format!(
            "unsupported geometry '{s}' (expected 'X,Y WxH' or 'WxH+X+Y')"
        )))
    }

    fn validated(x: i32, y: i32, width: u32, height: u32) -> NukaResult<Self> {
        if width == 0 || height == 0 {
            return Err(NukaError::ValidationFailed(
                "capture geometry width and height must be > 0".to_owned(),
            ));
        }
        Ok(Self {
            x,
            y,
            width,
            height,
        })
    }

    /// Format as `"X,Y WxH"` expected by `grim -g` / `wf-recorder -g` / `wl-screenrec -g`.
    #[must_use]
    pub fn to_slurp_string(self) -> String {
        format!("{},{} {}x{}", self.x, self.y, self.width, self.height)
    }

    /// Ensure even width/height (required by YUV420 hardware video encoders like VAAPI/NVENC/x264).
    #[must_use]
    pub const fn align_even(self) -> Self {
        let w = if self.width >= 2 { self.width & !1 } else { 2 };
        let h = if self.height >= 2 {
            self.height & !1
        } else {
            2
        };
        Self {
            x: self.x,
            y: self.y,
            width: w,
            height: h,
        }
    }
}

fn parse_err<E: std::fmt::Display>(err: E) -> NukaError {
    NukaError::ValidationFailed(format!("geometry integer parse error: {err}"))
}

/// Query Hyprland directly over its native Unix socket (zero shell/jq forks).
#[cfg(target_os = "linux")]
pub fn query_hyprland_active_window_rect() -> NukaResult<CaptureRect> {
    let raw = query_hyprland_socket("j/activewindow")?;
    let val: serde_json::Value = serde_json::from_str(&raw)?;
    let at = val
        .get("at")
        .and_then(serde_json::Value::as_array)
        .ok_or_else(|| NukaError::ValidationFailed("no active Hyprland window".to_owned()))?;
    let size = val
        .get("size")
        .and_then(serde_json::Value::as_array)
        .ok_or_else(|| NukaError::ValidationFailed("missing active window size".to_owned()))?;
    let x = i32::try_from(at.first().and_then(serde_json::Value::as_i64).unwrap_or(0)).unwrap_or(0);
    let y = i32::try_from(at.get(1).and_then(serde_json::Value::as_i64).unwrap_or(0)).unwrap_or(0);
    let w = u32::try_from(
        size.first()
            .and_then(serde_json::Value::as_u64)
            .unwrap_or(0),
    )
    .unwrap_or(0);
    let h =
        u32::try_from(size.get(1).and_then(serde_json::Value::as_u64).unwrap_or(0)).unwrap_or(0);
    CaptureRect::validated(x, y, w, h)
}

#[cfg(not(target_os = "linux"))]
pub fn query_hyprland_active_window_rect() -> NukaResult<CaptureRect> {
    Err(NukaError::DaemonUnavailable(
        "Hyprland IPC is only available on Linux Wayland sessions".to_owned(),
    ))
}

/// Query focused output name from Hyprland socket (`j/monitors`).
#[cfg(target_os = "linux")]
pub fn query_hyprland_focused_output() -> NukaResult<String> {
    let raw = query_hyprland_socket("j/monitors")?;
    let arr: Vec<serde_json::Value> = serde_json::from_str(&raw)?;
    for mon in &arr {
        if mon
            .get("focused")
            .and_then(serde_json::Value::as_bool)
            .unwrap_or(false)
            && let Some(name) = mon.get("name").and_then(serde_json::Value::as_str)
        {
            return Ok(name.to_owned());
        }
    }
    arr.first()
        .and_then(|m| m.get("name"))
        .and_then(serde_json::Value::as_str)
        .map(str::to_owned)
        .ok_or_else(|| NukaError::DaemonUnavailable("no active Wayland monitors".to_owned()))
}

#[cfg(not(target_os = "linux"))]
pub fn query_hyprland_focused_output() -> NukaResult<String> {
    Err(NukaError::DaemonUnavailable(
        "Hyprland monitor IPC is only available on Linux Wayland sessions".to_owned(),
    ))
}

#[cfg(target_os = "linux")]
fn query_hyprland_socket(request: &str) -> NukaResult<String> {
    use std::io::{Read, Write};
    use std::os::unix::net::UnixStream;
    use std::path::PathBuf;
    use std::time::Duration;

    let runtime = std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".to_owned());
    let sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").map_err(|_| {
        NukaError::DaemonUnavailable("HYPRLAND_INSTANCE_SIGNATURE not set".to_owned())
    })?;
    let sock = PathBuf::from(runtime)
        .join("hypr")
        .join(sig)
        .join(".socket.sock");
    let mut stream = UnixStream::connect(&sock)
        .map_err(|e| NukaError::DaemonUnavailable(format!("connect '{}': {e}", sock.display())))?;
    let _ = stream.set_read_timeout(Some(Duration::from_millis(800)));
    stream.write_all(request.as_bytes())?;
    let mut buf = String::new();
    stream.read_to_string(&mut buf)?;
    Ok(buf)
}

/// Interactive Wayland region selector styled with NukaOS Obsidian-Gold palette.
pub fn select_region_interactive() -> NukaResult<Option<CaptureRect>> {
    use std::process::Command;

    let out = Command::new("slurp")
        .args([
            "-b", "0b0b1077", "-c", "d4af37dd", "-s", "00000000", "-w", "1",
        ])
        .output()
        .map_err(|e| NukaError::DaemonUnavailable(format!("failed to invoke slurp: {e}")))?;

    if !out.status.success() {
        return Ok(None); // User pressed Esc / cancelled
    }
    let text = String::from_utf8_lossy(&out.stdout);
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return Ok(None);
    }
    Ok(Some(CaptureRect::parse(trimmed)?))
}
