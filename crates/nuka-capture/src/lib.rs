//! Ultra-lightweight native Rust screenshot and screen-recording engine for NukaOS.

pub mod capture;
pub mod geometry;
pub mod recorder;

pub use capture::{
    CaptureCapabilities, CaptureTarget, ImageFormat, ShotRequest, ShotResult, probe_capabilities,
    take_screenshot,
};
pub use geometry::CaptureRect;
pub use recorder::{
    AudioSource, RecordStartRequest, RecordingState, VideoFormat, build_recorder_args,
    read_recording_status, recording_state_path, start_recording, stop_recording,
};

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::Path;
    use tempfile::tempdir;

    #[test]
    fn parses_and_aligns_capture_geometry() {
        let r1 = CaptureRect::parse("120,45 1281x721").expect("parse slurp");
        assert_eq!(r1.x, 120);
        assert_eq!(r1.y, 45);
        assert_eq!(r1.width, 1281);
        assert_eq!(r1.height, 721);
        assert_eq!(r1.align_even().to_slurp_string(), "120,45 1280x720");

        let r2 = CaptureRect::parse("800x600+10+20").expect("parse x11");
        assert_eq!(r2.to_slurp_string(), "10,20 800x600");
        assert!(CaptureRect::parse("0,0 0x100").is_err());
    }

    #[test]
    fn builds_vaapi_and_software_wf_recorder_commands() {
        let rect = CaptureRect::parse("100,100 1280x720").unwrap();
        let vaapi_args = build_recorder_args(
            "wf-recorder",
            Path::new("/tmp/out.mp4"),
            Some(rect),
            None,
            60,
            AudioSource::System,
            VideoFormat::Mp4,
            Some(Path::new("/dev/dri/renderD128")),
        );
        assert!(vaapi_args.contains(&"h264_vaapi".to_owned()));
        assert!(vaapi_args.contains(&"--audio".to_owned()));

        let sw_args = build_recorder_args(
            "wf-recorder",
            Path::new("/tmp/out.mp4"),
            Some(rect),
            None,
            30,
            AudioSource::None,
            VideoFormat::Mp4,
            None,
        );
        assert!(sw_args.contains(&"libx264".to_owned()));
        assert!(!sw_args.contains(&"--audio".to_owned()));
    }

    #[test]
    fn missing_recording_state_returns_inactive() {
        let dir = tempdir().unwrap();
        let st = read_recording_status(&dir.path().join("capture-recording.json"));
        assert!(!st.active);
        assert!(st.pid.is_none());
    }
}
