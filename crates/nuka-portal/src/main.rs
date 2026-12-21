use std::process::ExitCode;

fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_writer(std::io::stderr)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn")),
        )
        .init();

    match nuka_portal::serve_portal() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("xdg-desktop-portal-nuka error: {err}");
            ExitCode::FAILURE
        }
    }
}
