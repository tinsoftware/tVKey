//! Ghép / tách chữ cái tiếng Việt: chữ gốc + dấu mũ, trăng, móc, gạch + dấu thanh.

use alloc::string::String;

/// Dấu phụ gắn vào chữ cái.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Mark {
    #[default]
    None,
    /// â ê ô
    Circ,
    /// ă
    Breve,
    /// ơ ư
    Horn,
    /// đ
    Stroke,
}

/// Dấu thanh.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Tone {
    #[default]
    None,
    /// sắc
    Acute,
    /// huyền
    Grave,
    /// hỏi
    Hook,
    /// ngã
    Tilde,
    /// nặng
    Dot,
}

/// Mỗi dòng: chữ không thanh, rồi sắc, huyền, hỏi, ngã, nặng.
const VOWELS: [(char, Mark, [char; 6]); 12] = [
    ('a', Mark::None, ['a', 'á', 'à', 'ả', 'ã', 'ạ']),
    ('a', Mark::Breve, ['ă', 'ắ', 'ằ', 'ẳ', 'ẵ', 'ặ']),
    ('a', Mark::Circ, ['â', 'ấ', 'ầ', 'ẩ', 'ẫ', 'ậ']),
    ('e', Mark::None, ['e', 'é', 'è', 'ẻ', 'ẽ', 'ẹ']),
    ('e', Mark::Circ, ['ê', 'ế', 'ề', 'ể', 'ễ', 'ệ']),
    ('i', Mark::None, ['i', 'í', 'ì', 'ỉ', 'ĩ', 'ị']),
    ('o', Mark::None, ['o', 'ó', 'ò', 'ỏ', 'õ', 'ọ']),
    ('o', Mark::Circ, ['ô', 'ố', 'ồ', 'ổ', 'ỗ', 'ộ']),
    ('o', Mark::Horn, ['ơ', 'ớ', 'ờ', 'ở', 'ỡ', 'ợ']),
    ('u', Mark::None, ['u', 'ú', 'ù', 'ủ', 'ũ', 'ụ']),
    ('u', Mark::Horn, ['ư', 'ứ', 'ừ', 'ử', 'ữ', 'ự']),
    ('y', Mark::None, ['y', 'ý', 'ỳ', 'ỷ', 'ỹ', 'ỵ']),
];

const TONES: [Tone; 6] = [Tone::None, Tone::Acute, Tone::Grave, Tone::Hook, Tone::Tilde, Tone::Dot];

fn upper(c: char, yes: bool) -> char {
    if yes {
        c.to_uppercase().next().unwrap_or(c)
    } else {
        c
    }
}

/// Ghép chữ gốc (chữ thường) + dấu phụ + dấu thanh thành một ký tự dựng sẵn.
pub fn compose(base: char, mark: Mark, tone: Tone, is_upper: bool) -> char {
    if base == 'd' && mark == Mark::Stroke {
        return upper('đ', is_upper);
    }
    for (b, m, row) in VOWELS {
        if b == base && m == mark {
            return upper(row[tone as usize], is_upper);
        }
    }
    upper(base, is_upper)
}

/// Tách một ký tự dựng sẵn thành (chữ gốc thường, dấu phụ, dấu thanh, viết hoa).
pub fn decompose(c: char) -> (char, Mark, Tone, bool) {
    if c.is_ascii() {
        return (c.to_ascii_lowercase(), Mark::None, Tone::None, c.is_ascii_uppercase());
    }
    let low = c.to_lowercase().next().unwrap_or(c);
    let up = low != c;
    if low == 'đ' {
        return ('d', Mark::Stroke, Tone::None, up);
    }
    for (b, m, row) in VOWELS {
        if let Some(i) = row.iter().position(|&x| x == low) {
            return (b, m, TONES[i], up);
        }
    }
    (low, Mark::None, Tone::None, up)
}

pub(crate) fn is_vowel(base: char) -> bool {
    matches!(base, 'a' | 'e' | 'i' | 'o' | 'u' | 'y')
}

fn comb_mark(c: char) -> Option<Mark> {
    Some(match c {
        '\u{302}' => Mark::Circ,
        '\u{306}' => Mark::Breve,
        '\u{31B}' => Mark::Horn,
        _ => return None,
    })
}

fn comb_tone(c: char) -> Option<Tone> {
    Some(match c {
        '\u{301}' => Tone::Acute,
        '\u{300}' => Tone::Grave,
        '\u{309}' => Tone::Hook,
        '\u{303}' => Tone::Tilde,
        '\u{323}' => Tone::Dot,
        _ => return None,
    })
}

/// Unicode dựng sẵn → Unicode tổ hợp (thứ tự chuẩn NFD). Chỉ đụng tới chữ tiếng Việt.
pub fn nfd(s: &str) -> String {
    let mut out = String::with_capacity(s.len() * 2);
    for c in s.chars() {
        let (b, m, t, up) = decompose(c);
        if c.is_ascii() || m == Mark::Stroke || (m == Mark::None && t == Tone::None) {
            out.push(c);
            continue;
        }
        out.push(upper(b, up));
        let mk = match m {
            Mark::Circ => Some('\u{302}'),
            Mark::Breve => Some('\u{306}'),
            Mark::Horn => Some('\u{31B}'),
            _ => None,
        };
        let tn = match t {
            Tone::Acute => Some('\u{301}'),
            Tone::Grave => Some('\u{300}'),
            Tone::Hook => Some('\u{309}'),
            Tone::Tilde => Some('\u{303}'),
            Tone::Dot => Some('\u{323}'),
            Tone::None => None,
        };
        // Lớp kết hợp: móc 216 < nặng 220 < các dấu trên 230. Vì vậy nặng đứng TRƯỚC mũ / trăng.
        if t == Tone::Dot && m != Mark::Horn {
            out.extend(tn);
            out.extend(mk);
        } else {
            out.extend(mk);
            out.extend(tn);
        }
    }
    out
}

/// Unicode tổ hợp → Unicode dựng sẵn. Nhận dấu theo mọi thứ tự; dấu không ghép được giữ nguyên.
pub fn nfc(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        if let Some(prev) = out.chars().next_back() {
            let (b, m, t, up) = decompose(prev);
            let want = if let Some(nm) = comb_mark(c) {
                (m == Mark::None).then_some((nm, t))
            } else if let Some(nt) = comb_tone(c) {
                (t == Tone::None).then_some((m, nt))
            } else {
                None
            };
            if let Some((nm, nt)) = want {
                let r = compose(b, nm, nt, up);
                if r != prev && decompose(r) == (b, nm, nt, up) {
                    out.pop();
                    out.push(r);
                    continue;
                }
            }
        }
        out.push(c);
    }
    out
}

/// Bỏ dấu tiếng Việt: "Đường" → "Duong". Nhận cả chữ dựng sẵn lẫn tổ hợp.
pub fn strip_marks(s: &str) -> String {
    nfc(s)
        .chars()
        .map(|c| {
            let (b, m, t, up) = decompose(c);
            if m == Mark::None && t == Tone::None {
                c
            } else {
                upper(b, up)
            }
        })
        .collect()
}
