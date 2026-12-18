use schemars::JsonSchema;
use serde::{Deserialize, Serialize, de::DeserializeOwned};

use crate::error::{NukaError, NukaResult};

/// Current wire protocol version for all NukaOS local Unix Domain Socket services.
pub const IPC_PROTOCOL_VERSION: u16 = 1;

/// Maximum permitted payload size per single IPC frame (8 MiB).
pub const MAX_IPC_FRAME_BYTES: usize = 8 * 1024 * 1024;

/// Length-prefixed IPC envelope shared by `nuka-fswatchd`, `nuka-indexd`, and internal tools.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct IpcEnvelope<T> {
    pub protocol_version: u16,
    pub request_id: u64,
    pub payload: T,
}

impl<T> IpcEnvelope<T> {
    #[must_use]
    pub const fn new(request_id: u64, payload: T) -> Self {
        Self {
            protocol_version: IPC_PROTOCOL_VERSION,
            request_id,
            payload,
        }
    }
}

/// Encode an `IpcEnvelope` into a 4-byte big-endian length-prefixed JSON frame.
pub fn encode_frame<T: Serialize>(envelope: &IpcEnvelope<T>) -> NukaResult<Vec<u8>> {
    let body = serde_json::to_vec(envelope)?;
    if body.len() > MAX_IPC_FRAME_BYTES {
        return Err(NukaError::Codec(format!(
            "frame payload {} bytes exceeds limit {} bytes",
            body.len(),
            MAX_IPC_FRAME_BYTES
        )));
    }
    let len_u32 =
        u32::try_from(body.len()).map_err(|_| NukaError::Codec("frame length overflow".into()))?;

    let mut buf = Vec::with_capacity(4 + body.len());
    buf.extend_from_slice(&len_u32.to_be_bytes());
    buf.extend_from_slice(&body);
    Ok(buf)
}

/// Decode a single 4-byte big-endian length-prefixed JSON frame.
pub fn decode_frame<T: DeserializeOwned>(frame: &[u8]) -> NukaResult<IpcEnvelope<T>> {
    if frame.len() < 4 {
        return Err(NukaError::Codec(
            "truncated frame: fewer than 4 header bytes".into(),
        ));
    }
    let len = u32::from_be_bytes([frame[0], frame[1], frame[2], frame[3]]) as usize;
    if len > MAX_IPC_FRAME_BYTES {
        return Err(NukaError::Codec(format!(
            "declared frame length {len} exceeds limit {MAX_IPC_FRAME_BYTES}"
        )));
    }
    if frame.len() != 4 + len {
        return Err(NukaError::Codec(format!(
            "frame size mismatch: header declared {len} bytes, actual payload {} bytes",
            frame.len().saturating_sub(4)
        )));
    }
    let envelope: IpcEnvelope<T> = serde_json::from_slice(&frame[4..])?;
    if envelope.protocol_version != IPC_PROTOCOL_VERSION {
        return Err(NukaError::Codec(format!(
            "unsupported IPC protocol version {} (expected {})",
            envelope.protocol_version, IPC_PROTOCOL_VERSION
        )));
    }
    Ok(envelope)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Debug, PartialEq, Eq, Serialize, Deserialize)]
    struct Ping {
        msg: String,
    }

    #[test]
    fn roundtrip_encode_and_decode() {
        let env = IpcEnvelope::new(42, Ping { msg: "ok".into() });
        let bytes = encode_frame(&env).expect("encode");
        let decoded: IpcEnvelope<Ping> = decode_frame(&bytes).expect("decode");
        assert_eq!(decoded, env);
    }

    #[test]
    fn rejects_version_mismatch_and_truncation() {
        assert!(matches!(
            decode_frame::<Ping>(&[0, 0]),
            Err(NukaError::Codec(_))
        ));

        let bad_ver = IpcEnvelope {
            protocol_version: 99,
            request_id: 1,
            payload: Ping { msg: "x".into() },
        };
        let bytes = encode_frame(&bad_ver).expect("encode");
        assert!(matches!(
            decode_frame::<Ping>(&bytes),
            Err(NukaError::Codec(_))
        ));
    }
}
