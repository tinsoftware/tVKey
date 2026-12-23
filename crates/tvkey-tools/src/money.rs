//! Đọc số tiền và viết thành chữ.

const DIGITS: [&str; 10] = ["không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"];
/// Đọc tới dưới một tỷ tỷ.
const MAX: u64 = 999_999_999_999_999_999;

fn triple(n: u64, full: bool, out: &mut Vec<&'static str>) {
    let (h, t, u) = ((n / 100) as usize, (n / 10 % 10) as usize, (n % 10) as usize);
    if h > 0 || full {
        out.extend([DIGITS[h], "trăm"]);
    }
    match t {
        0 if u > 0 && (h > 0 || full) => out.push("lẻ"),
        0 => {}
        1 => out.push("mười"),
        _ => out.extend([DIGITS[t], "mươi"]),
    }
    match (t, u) {
        (_, 0) => {}
        (2.., 1) => out.push("mốt"),
        (2.., 4) => out.push("tư"),
        (1.., 5) => out.push("lăm"),
        _ => out.push(DIGITS[u]),
    }
}

fn below_billion(n: u64, mut full: bool, out: &mut Vec<&'static str>) {
    for (size, name) in [(1_000_000, "triệu"), (1000, "nghìn"), (1, "")] {
        let g = n / size % 1000;
        if g > 0 {
            triple(g, full, out);
            if !name.is_empty() {
                out.push(name);
            }
            full = true;
        } else if size > 1 && n >= size {
            full = true;
        }
    }
}

/// 1250000 → "một triệu hai trăm năm mươi nghìn".
pub fn words(n: u64) -> Option<String> {
    if n > MAX {
        return None;
    }
    if n == 0 {
        return Some(DIGITS[0].into());
    }
    let mut out = Vec::new();
    let (hi, lo) = (n / 1_000_000_000, n % 1_000_000_000);
    if hi > 0 {
        below_billion(hi, false, &mut out);
        out.push("tỷ");
    }
    if lo > 0 {
        below_billion(lo, hi > 0, &mut out);
    }
    Some(out.join(" "))
}

/// 1250000 → "1.250.000".
pub fn grouped(n: u64) -> String {
    let s = n.to_string();
    let mut out = String::new();
    for (i, c) in s.chars().enumerate() {
        if i > 0 && (s.len() - i) % 3 == 0 {
            out.push('.');
        }
        out.push(c);
    }
    out
}

/// Viết hoa chữ đầu và thêm "đồng".
pub fn dong(n: u64) -> Option<String> {
    let w = words(n)?;
    let mut it = w.chars();
    Some(it.next()?.to_uppercase().chain(it).collect::<String>() + " đồng")
}

pub struct Amount {
    pub value: u64,
    /// Cách viết đã cho thấy đây là tiền (có phân nhóm, đơn vị k / tr / tỷ, hoặc "đ").
    pub explicit: bool,
}

/// Hiểu "1250000", "1.250.000", "1,250,000đ", "500k", "1tr2", "1,5 triệu", "2 tỷ".
pub fn parse(text: &str) -> Option<Amount> {
    let s = tvkey_core::strip_marks(text).to_lowercase().replace(' ', "");
    let mut s = s.as_str();
    let mut currency = false;
    for suffix in ["dong", "vnd", "d"] {
        if let Some(r) = s.strip_suffix(suffix) {
            s = r;
            currency = true;
            break;
        }
    }
    let end = s.find(|c: char| !(c.is_ascii_digit() || c == '.' || c == ',')).unwrap_or(s.len());
    let (num, unit) = s.split_at(end);
    if !num.starts_with(|c: char| c.is_ascii_digit()) || !num.ends_with(|c: char| c.is_ascii_digit()) {
        return None;
    }
    // Số bắt đầu bằng 0 là số điện thoại, mã số – trừ "0,5 triệu".
    if num.starts_with('0') && (unit.is_empty() || !num[1..].starts_with([',', '.'])) {
        return None;
    }
    let (mult, tail) = [
        ("nghin", 1000),
        ("ngan", 1000),
        ("k", 1000),
        ("trieu", 1_000_000),
        ("tr", 1_000_000),
        ("ty", 1_000_000_000),
        ("ti", 1_000_000_000u64),
    ]
    .iter()
    .find_map(|(u, m)| unit.strip_prefix(u).map(|t| (*m, t)))
    .unwrap_or((1, unit));
    let parts: Vec<&str> = num.split(['.', ',']).collect();
    let mixed = num.contains('.') && num.contains(',');
    let grouped = parts.len() > 1 && !mixed && parts[0].len() <= 3 && parts[1..].iter().all(|p| p.len() == 3);
    let whole = |s: &str| s.parse::<u64>().ok();
    // phần lẻ d chữ số của đơn vị: 1,5 triệu · 1tr25
    let fraction = |s: &str| -> Option<u64> {
        let scale = 10u64.checked_pow(s.len() as u32)?;
        (mult % scale == 0).then(|| whole(s).map(|v| v * (mult / scale)))?
    };
    let value = if parts.len() == 1 || grouped {
        let base = whole(&parts.concat())?.checked_mul(mult)?;
        match tail {
            "" => base,
            t if mult > 1 && t.len() <= 3 && t.bytes().all(|b| b.is_ascii_digit()) => base.checked_add(fraction(t)?)?,
            _ => return None,
        }
    } else if parts.len() == 2 && mult > 1 && tail.is_empty() {
        whole(parts[0])?.checked_mul(mult)?.checked_add(fraction(parts[1])?)?
    } else {
        return None;
    };
    (value <= MAX).then_some(Amount { value, explicit: grouped || mult > 1 || currency })
}
