//! Lightweight D-Bus-activated `org.freedesktop.impl.portal.FileChooser` backend
//! (`org.freedesktop.impl.portal.desktop.nuka`) invoking `nuka-files-gui --picker-mode`.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::process::Command;

use nuka_core::{NukaError, NukaResult};
use serde::{Deserialize, Serialize};
use zbus::interface;
use zbus::zvariant::{ObjectPath, OwnedValue, Value};

pub const PORTAL_BUS_NAME: &str = "org.freedesktop.impl.portal.desktop.nuka";
pub const PORTAL_OBJECT_PATH: &str = "/org/freedesktop/portal/desktop";
pub const FILE_CHOOSER_INTERFACE: &str = "org.freedesktop.impl.portal.FileChooser";

/// Supported `nuka-files-gui --picker-mode` flavors.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum PickerMode {
    OpenFile,
    OpenFiles,
    OpenDir,
    SaveFile,
}

impl PickerMode {
    #[must_use]
    pub const fn as_arg(self) -> &'static str {
        match self {
            Self::OpenFile => "open-file",
            Self::OpenFiles => "open-files",
            Self::OpenDir => "open-dir",
            Self::SaveFile => "save-file",
        }
    }
}

/// Structured filter entry passed to `nuka-files-gui --filters`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PickerFilter {
    pub name: String,
    pub patterns: Vec<String>,
}

/// Parsed `FileChooser` request forwarded to `nuka-files-gui --picker-mode`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PickerRequest {
    pub mode: PickerMode,
    pub title: String,
    pub start_dir: Option<PathBuf>,
    pub suggested_name: Option<String>,
    pub filters: Vec<PickerFilter>,
}

/// Structured JSON emitted by `nuka-files-gui --picker-mode` on stdout.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PickerResult {
    pub cancelled: bool,
    #[serde(default)]
    pub uris: Vec<String>,
    #[serde(default)]
    pub paths: Vec<String>,
}

impl PickerRequest {
    /// Build the exact CLI argument list for `nuka-files-gui`.
    #[must_use]
    pub fn to_cli_args(&self) -> Vec<String> {
        let mut args = vec![
            "--picker-mode".to_owned(),
            self.mode.as_arg().to_owned(),
            "--title".to_owned(),
            self.title.clone(),
        ];
        if let Some(dir) = &self.start_dir {
            args.push("--start-dir".to_owned());
            args.push(dir.to_string_lossy().into_owned());
        }
        if let Some(name) = &self.suggested_name
            && !name.trim().is_empty()
        {
            args.push("--suggested-name".to_owned());
            args.push(name.trim().to_owned());
        }
        if !self.filters.is_empty()
            && let Ok(encoded) = serde_json::to_string(&self.filters)
        {
            args.push("--filters".to_owned());
            args.push(encoded);
        }
        args
    }
}

/// Decode a Freedesktop portal byte-array path (`ay`, often NUL-terminated) into a `PathBuf`.
#[must_use]
pub fn decode_portal_bytes_path(raw: &[u8]) -> Option<PathBuf> {
    let trimmed = match raw.iter().position(|&b| b == 0) {
        Some(idx) => &raw[..idx],
        None => raw,
    };
    let s = std::str::from_utf8(trimmed).ok()?.trim();
    if s.is_empty() {
        None
    } else {
        Some(PathBuf::from(s))
    }
}

/// Convert a filesystem path to a `file://` URI with minimal RFC 3986 percent-encoding.
#[must_use]
pub fn path_to_file_uri(path: &Path) -> String {
    let raw = path.to_string_lossy();
    let mut encoded = String::with_capacity(raw.len() + 8);
    encoded.push_str("file://");
    for byte in raw.as_bytes() {
        match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' | b'/' => {
                encoded.push(char::from(*byte));
            }
            other => {
                use std::fmt::Write as _;
                let _ = write!(encoded, "%{other:02X}");
            }
        }
    }
    encoded
}

/// Parse JSON output returned by `nuka-files-gui --picker-mode`.
pub fn parse_picker_stdout(stdout: &str) -> NukaResult<PickerResult> {
    for line in stdout.lines().rev() {
        let trimmed = line.trim();
        if trimmed.starts_with('{')
            && let Ok(parsed) = serde_json::from_str::<PickerResult>(trimmed)
        {
            return Ok(parsed);
        }
    }
    Err(NukaError::Io(
        "nuka-files-gui picker returned no valid JSON result".into(),
    ))
}

fn extract_bool(opts: &HashMap<String, OwnedValue>, key: &str) -> bool {
    opts.get(key)
        .and_then(|v| bool::try_from(v).ok())
        .unwrap_or(false)
}

fn extract_string(opts: &HashMap<String, OwnedValue>, key: &str) -> Option<String> {
    opts.get(key)
        .and_then(|v| String::try_from(v.clone()).ok())
        .filter(|s| !s.trim().is_empty())
}

fn extract_path_bytes(opts: &HashMap<String, OwnedValue>, key: &str) -> Option<PathBuf> {
    let val = opts.get(key)?;
    if let Ok(bytes) = Vec::<u8>::try_from(val.clone()) {
        return decode_portal_bytes_path(&bytes);
    }
    if let Ok(s) = String::try_from(val.clone())
        && !s.trim().is_empty()
    {
        return Some(PathBuf::from(s.trim()));
    }
    None
}

fn extract_filters(opts: &HashMap<String, OwnedValue>) -> Vec<PickerFilter> {
    let Some(val) = opts.get("filters") else {
        return Vec::new();
    };
    // Freedesktop FileChooser filter signature: `a(sa(us))`
    let Ok(raw_filters) = Vec::<(String, Vec<(u32, String)>)>::try_from(val.clone()) else {
        return Vec::new();
    };
    raw_filters
        .into_iter()
        .map(|(name, specs)| PickerFilter {
            name,
            patterns: specs.into_iter().map(|(_, pat)| pat).collect(),
        })
        .collect()
}

fn invoke_nuka_files_picker(binary: &str, req: &PickerRequest) -> NukaResult<PickerResult> {
    let out = Command::new(binary)
        .args(req.to_cli_args())
        .output()
        .map_err(|e| NukaError::DaemonUnavailable(format!("spawn {binary}: {e}")))?;
    let stdout = String::from_utf8_lossy(&out.stdout);
    if let Ok(res) = parse_picker_stdout(&stdout) {
        return Ok(res);
    }
    if !out.status.success() {
        return Ok(PickerResult {
            cancelled: true,
            uris: Vec::new(),
            paths: Vec::new(),
        });
    }
    Err(NukaError::Io(format!(
        "{binary} exited cleanly without JSON payload"
    )))
}

fn build_portal_response(res: &PickerResult) -> (u32, HashMap<String, OwnedValue>) {
    if res.cancelled || res.uris.is_empty() {
        return (1, HashMap::new());
    }
    let mut map: HashMap<String, OwnedValue> = HashMap::new();
    if let Ok(owned) = OwnedValue::try_from(Value::from(res.uris.clone())) {
        map.insert("uris".to_owned(), owned);
    }
    (0, map)
}

/// D-Bus implementation of `org.freedesktop.impl.portal.FileChooser`.
pub struct NukaFileChooserPortal {
    picker_binary: String,
}

impl Default for NukaFileChooserPortal {
    fn default() -> Self {
        Self {
            picker_binary: std::env::var("NUKA_FILES_PICKER_BIN")
                .unwrap_or_else(|_| "nuka-files-gui".to_owned()),
        }
    }
}

#[interface(name = "org.freedesktop.impl.portal.FileChooser")]
#[allow(clippy::needless_pass_by_value)]
impl NukaFileChooserPortal {
    fn open_file(
        &self,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: HashMap<String, OwnedValue>,
    ) -> zbus::fdo::Result<(u32, HashMap<String, OwnedValue>)> {
        let _ = (handle, app_id, parent_window);
        let directory = extract_bool(&options, "directory");
        let multiple = extract_bool(&options, "multiple");
        let mode = if directory {
            PickerMode::OpenDir
        } else if multiple {
            PickerMode::OpenFiles
        } else {
            PickerMode::OpenFile
        };
        let req = PickerRequest {
            mode,
            title: if title.trim().is_empty() {
                "Open File".to_owned()
            } else {
                title.to_owned()
            },
            start_dir: extract_path_bytes(&options, "current_folder"),
            suggested_name: None,
            filters: extract_filters(&options),
        };
        let result = invoke_nuka_files_picker(&self.picker_binary, &req)
            .map_err(|e| zbus::fdo::Error::Failed(e.to_string()))?;
        Ok(build_portal_response(&result))
    }

    fn save_file(
        &self,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: HashMap<String, OwnedValue>,
    ) -> zbus::fdo::Result<(u32, HashMap<String, OwnedValue>)> {
        let _ = (handle, app_id, parent_window);
        let req = PickerRequest {
            mode: PickerMode::SaveFile,
            title: if title.trim().is_empty() {
                "Save File".to_owned()
            } else {
                title.to_owned()
            },
            start_dir: extract_path_bytes(&options, "current_folder"),
            suggested_name: extract_string(&options, "current_name"),
            filters: extract_filters(&options),
        };
        let result = invoke_nuka_files_picker(&self.picker_binary, &req)
            .map_err(|e| zbus::fdo::Error::Failed(e.to_string()))?;
        Ok(build_portal_response(&result))
    }

    fn save_files(
        &self,
        handle: ObjectPath<'_>,
        app_id: &str,
        parent_window: &str,
        title: &str,
        options: HashMap<String, OwnedValue>,
    ) -> zbus::fdo::Result<(u32, HashMap<String, OwnedValue>)> {
        let _ = (handle, app_id, parent_window);
        let req = PickerRequest {
            mode: PickerMode::OpenDir,
            title: if title.trim().is_empty() {
                "Select Destination Folder".to_owned()
            } else {
                title.to_owned()
            },
            start_dir: extract_path_bytes(&options, "current_folder"),
            suggested_name: None,
            filters: Vec::new(),
        };
        let result = invoke_nuka_files_picker(&self.picker_binary, &req)
            .map_err(|e| zbus::fdo::Error::Failed(e.to_string()))?;
        if result.cancelled {
            return Ok((1, HashMap::new()));
        }
        let Some(base_dir) = result.paths.first().map(PathBuf::from) else {
            return Ok((1, HashMap::new()));
        };
        let requested_files: Vec<PathBuf> = options
            .get("files")
            .and_then(|v| Vec::<Vec<u8>>::try_from(v.clone()).ok())
            .unwrap_or_default()
            .into_iter()
            .filter_map(|b| decode_portal_bytes_path(&b))
            .collect();

        let uris: Vec<String> = if requested_files.is_empty() {
            result.uris
        } else {
            requested_files
                .into_iter()
                .map(|name| {
                    let clean_name = name
                        .file_name()
                        .map_or_else(|| PathBuf::from("file"), PathBuf::from);
                    path_to_file_uri(&base_dir.join(clean_name))
                })
                .collect()
        };
        Ok(build_portal_response(&PickerResult {
            cancelled: false,
            uris,
            paths: Vec::new(),
        }))
    }
}

/// Run the D-Bus-activated session portal service `org.freedesktop.impl.portal.desktop.nuka`.
pub fn serve_portal() -> NukaResult<()> {
    let _conn = zbus::blocking::connection::Builder::session()
        .map_err(|e| NukaError::DaemonUnavailable(format!("connect session dbus: {e}")))?
        .name(PORTAL_BUS_NAME)
        .map_err(|e| NukaError::DaemonUnavailable(format!("claim {PORTAL_BUS_NAME}: {e}")))?
        .serve_at(PORTAL_OBJECT_PATH, NukaFileChooserPortal::default())
        .map_err(|e| NukaError::DaemonUnavailable(format!("serve {PORTAL_OBJECT_PATH}: {e}")))?
        .build()
        .map_err(|e| NukaError::DaemonUnavailable(format!("start portal service: {e}")))?;

    tracing::info!(
        bus = PORTAL_BUS_NAME,
        path = PORTAL_OBJECT_PATH,
        "xdg-desktop-portal-nuka FileChooser backend active"
    );
    loop {
        std::thread::park();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn builds_picker_cli_args_and_decodes_results() {
        let req = PickerRequest {
            mode: PickerMode::SaveFile,
            title: "Save Screenshot".into(),
            start_dir: Some(PathBuf::from("/home/nuka/Pictures")),
            suggested_name: Some("shot.png".into()),
            filters: vec![PickerFilter {
                name: "Images".into(),
                patterns: vec!["*.png".into(), "*.jpg".into()],
            }],
        };
        let args = req.to_cli_args();
        assert_eq!(args[0], "--picker-mode");
        assert_eq!(args[1], "save-file");
        assert!(args.contains(&"--suggested-name".to_owned()));
        assert!(args.contains(&"shot.png".to_owned()));
        assert!(args.contains(&"--filters".to_owned()));

        let decoded = decode_portal_bytes_path(b"/home/nuka/Documents\0").expect("decode path");
        assert_eq!(decoded, PathBuf::from("/home/nuka/Documents"));
        assert_eq!(
            path_to_file_uri(Path::new("/home/nuka/My Doc.pdf")),
            "file:///home/nuka/My%20Doc.pdf"
        );

        let parsed = parse_picker_stdout(
            "qt info line\n{\"cancelled\":false,\"uris\":[\"file:///tmp/a.png\"],\"paths\":[\"/tmp/a.png\"]}\n",
        )
        .expect("parse picker stdout");
        assert!(!parsed.cancelled);
        assert_eq!(parsed.uris, vec!["file:///tmp/a.png"]);
    }
}
