/// Human-friendly token count formatter (e.g., `4.82M`, `560K`, `842`).
#[must_use]
#[allow(clippy::cast_precision_loss)]
pub fn format_tokens(count: u64) -> String {
    if count >= 1_000_000 {
        format!("{:.2}M", count as f64 / 1_000_000.0)
    } else if count >= 1_000 {
        format!("{:.1}K", count as f64 / 1_000.0)
    } else {
        count.to_string()
    }
}

/// Human-friendly byte size formatter (e.g., `1.48 GiB`, `18.2 KiB`).
#[must_use]
#[allow(clippy::cast_precision_loss)]
pub fn format_bytes(bytes: u64) -> String {
    const KIB: f64 = 1024.0;
    const MIB: f64 = KIB * 1024.0;
    const GIB: f64 = MIB * 1024.0;
    let b = bytes as f64;
    if b >= GIB {
        format!("{:.2} GiB", b / GIB)
    } else if b >= MIB {
        format!("{:.1} MiB", b / MIB)
    } else if b >= KIB {
        format!("{:.1} KiB", b / KIB)
    } else {
        format!("{bytes} B")
    }
}

#[must_use]
pub fn format_usd(amount: f64) -> String {
    let sign = if amount < 0.0 { "-" } else { "" };
    let abs = amount.abs();
    if abs >= 100.0 {
        format!("{sign}${abs:.1}")
    } else if abs >= 0.01 || abs == 0.0 {
        format!("{sign}${abs:.2}")
    } else {
        format!("{sign}${abs:.4}")
    }
}

#[must_use]
pub fn format_cny(amount: f64) -> String {
    let sign = if amount < 0.0 { "-" } else { "" };
    let abs = amount.abs();
    format!("{sign}¥{abs:.2}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn formats_tokens_bytes_and_currency_cleanly() {
        assert_eq!(format_tokens(4_820_000), "4.82M");
        assert_eq!(format_tokens(560_400), "560.4K");
        assert_eq!(format_bytes(18_637), "18.2 KiB");
        assert_eq!(format_usd(11.4), "$11.40");
        assert_eq!(format_cny(82.65), "¥82.65");
    }
}
