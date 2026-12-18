use schemars::{JsonSchema, schema_for};

use crate::error::NukaResult;

/// Export a formatted JSON Schema string for any NukaOS configuration or IPC type.
pub fn export_json_schema<T: JsonSchema>() -> NukaResult<String> {
    let schema = schema_for!(T);
    Ok(serde_json::to_string_pretty(&schema)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::hardware::HardwareProfile;

    #[test]
    fn exports_valid_json_schema_for_hardware_profile() {
        let raw = export_json_schema::<HardwareProfile>().expect("export schema");
        let parsed: serde_json::Value = serde_json::from_str(&raw).expect("valid json");
        assert_eq!(parsed["title"], "HardwareProfile");
    }
}
