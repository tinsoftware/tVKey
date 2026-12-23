//! Chuyển bảng mã tiếng Việt.
//!
//! Chữ TCVN3 và VNI Windows được biểu diễn đúng như khi dán từ Word cũ: mỗi byte là một ký tự Windows-1252.

use tvkey_core::{compose, decompose, is_vietnamese_syllable, nfc, nfd, strip_marks, Mark, Tone};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Charset {
    /// Unicode dựng sẵn (NFC).
    Unicode = 0,
    /// Unicode tổ hợp (NFD).
    Decomposed = 1,
    /// TCVN3 (ABC) – phông .VnTime, .VnArial…
    Tcvn3 = 2,
    /// VNI Windows – phông VNI-Times…
    Vni = 3,
    Viqr = 4,
    /// UTF-8 bị đọc nhầm thành Windows-1252 ("Tiáº¿ng Viá»‡t"). Chỉ dùng làm nguồn.
    Mojibake = 5,
    /// Bỏ dấu. Chỉ dùng làm đích.
    Plain = 6,
}

impl Charset {
    pub fn from_id(id: u32) -> Option<Self> {
        use Charset::*;
        [Unicode, Decomposed, Tcvn3, Vni, Viqr, Mojibake, Plain].get(id as usize).copied()
    }
}

/// Thứ tự: không dấu, sắc, huyền, hỏi, ngã, nặng. '\0': giữ chữ gốc ASCII.
const TCVN3: [(char, Mark, [u8; 6]); 12] = [
    ('a', Mark::None, [0, 0xB8, 0xB5, 0xB6, 0xB7, 0xB9]),
    ('a', Mark::Breve, [0xA8, 0xBE, 0xBB, 0xBC, 0xBD, 0xC6]),
    ('a', Mark::Circ, [0xA9, 0xCA, 0xC7, 0xC8, 0xC9, 0xCB]),
    ('e', Mark::None, [0, 0xD0, 0xCC, 0xCE, 0xCF, 0xD1]),
    ('e', Mark::Circ, [0xAA, 0xD5, 0xD2, 0xD3, 0xD4, 0xD6]),
    ('i', Mark::None, [0, 0xDD, 0xD7, 0xD8, 0xDC, 0xDE]),
    ('o', Mark::None, [0, 0xE3, 0xDF, 0xE1, 0xE2, 0xE4]),
    ('o', Mark::Circ, [0xAB, 0xE8, 0xE5, 0xE6, 0xE7, 0xE9]),
    ('o', Mark::Horn, [0xAC, 0xED, 0xEA, 0xEB, 0xEC, 0xEE]),
    ('u', Mark::None, [0, 0xF3, 0xEF, 0xF1, 0xF2, 0xF4]),
    ('u', Mark::Horn, [0xAD, 0xF8, 0xF5, 0xF6, 0xF7, 0xF9]),
    ('y', Mark::None, [0, 0xFD, 0xFA, 0xFB, 0xFC, 0xFE]),
];
const TCVN3_UPPER: [(char, u8); 7] =
    [('Ă', 0xA1), ('Â', 0xA2), ('Ê', 0xA3), ('Ô', 0xA4), ('Ơ', 0xA5), ('Ư', 0xA6), ('Đ', 0xA7)];
const TCVN3_DD: u8 = 0xAE;

const TONES: [Tone; 6] = [Tone::None, Tone::Acute, Tone::Grave, Tone::Hook, Tone::Tilde, Tone::Dot];

/// VNI: chữ gốc + một ký tự dấu. Chỉ số theo dấu thanh.
const VNI_PLAIN: [char; 6] = ['\0', 'ù', 'ø', 'û', 'õ', 'ï'];
const VNI_CIRC: [char; 6] = ['â', 'á', 'à', 'å', 'ã', 'ä'];
const VNI_BREVE: [char; 6] = ['ê', 'é', 'è', 'ú', 'ü', 'ë'];
const VNI_I: [char; 6] = ['i', 'í', 'ì', 'æ', 'ó', 'ò'];

fn up(c: char, yes: bool) -> char {
    if yes {
        c.to_uppercase().next().unwrap_or(c)
    } else {
        c
    }
}

/// Ký tự ↔ byte Windows-1252; 5 byte không định nghĩa giữ nguyên giá trị (như trình duyệt).
const CP1252_HIGH: [char; 32] = [
    '€', '\u{81}', '‚', 'ƒ', '„', '…', '†', '‡', 'ˆ', '‰', 'Š', '‹', 'Œ', '\u{8D}', 'Ž', '\u{8F}', '\u{90}', '‘', '’',
    '“', '”', '•', '–', '—', '˜', '™', 'š', '›', 'œ', '\u{9D}', 'ž', 'Ÿ',
];

fn cp1252_byte(c: char) -> Option<u8> {
    match c as u32 {
        n @ (0..=0x7F | 0xA0..=0xFF) => Some(n as u8),
        _ => CP1252_HIGH.iter().position(|&x| x == c).map(|i| 0x80 + i as u8),
    }
}

/// Chuyển `text` từ bảng mã này sang bảng mã kia, đi qua Unicode dựng sẵn.
pub fn convert(text: &str, from: Charset, to: Charset) -> String {
    let u = decode(text, from);
    match to {
        Charset::Unicode | Charset::Mojibake => u,
        Charset::Decomposed => nfd(&u),
        Charset::Plain => strip_marks(&u),
        Charset::Tcvn3 => u.chars().map(to_tcvn3).collect(),
        Charset::Vni => u.chars().fold(String::new(), |mut s, c| {
            to_vni(c, &mut s);
            s
        }),
        Charset::Viqr => to_viqr(&u),
    }
}

/// Đoán bảng mã nguồn: thử giải mã từng kiểu, kiểu nào ra nhiều âm tiết tiếng Việt có dấu nhất thì chọn.
pub fn detect(text: &str) -> Charset {
    use Charset::*;
    if text.chars().any(|c| {
        matches!(c, '\u{300}' | '\u{301}' | '\u{302}' | '\u{303}' | '\u{306}' | '\u{309}' | '\u{31B}' | '\u{323}')
    }) {
        return Decomposed;
    }
    // Đủ để đoán mà không chậm với văn bản dài.
    let sample: String = text.chars().take(20_000).collect();
    let mut best = (Unicode, score(&sample));
    for cs in [Mojibake, Tcvn3, Vni, Viqr] {
        let s = score(&decode(&sample, cs));
        if s > best.1 {
            best = (cs, s);
        }
    }
    best.0
}

fn score(s: &str) -> i64 {
    let mut n = 0;
    for w in s.split(|c: char| !c.is_alphabetic()).filter(|w| !w.is_ascii() && !w.is_empty()) {
        n += if is_vietnamese_syllable(w) { 2 } else { -1 };
    }
    // Ký hiệu lạ của bảng mã cũ còn sót lại là dấu hiệu giải mã sai.
    n - s.chars().filter(|c| matches!(*c as u32, 0x80..=0xBF)).count() as i64
}

fn decode(text: &str, from: Charset) -> String {
    match from {
        Charset::Unicode | Charset::Decomposed | Charset::Plain => nfc(text),
        Charset::Tcvn3 => fix_case(&text.chars().map(from_tcvn3).collect::<Vec<_>>()),
        Charset::Vni => from_vni(text),
        Charset::Viqr => from_viqr(text),
        Charset::Mojibake => from_mojibake(text),
    }
}

// -------------------------------------------------------------------- TCVN3

fn to_tcvn3(c: char) -> char {
    let (b, m, t, u) = decompose(c);
    if m == Mark::Stroke {
        return if u { 0xA7 as char } else { TCVN3_DD as char };
    }
    if u && t == Tone::None {
        if let Some((_, x)) = TCVN3_UPPER.iter().find(|(k, _)| *k == c) {
            return *x as char;
        }
    }
    // TCVN3 không có chữ hoa kèm dấu thanh: dùng mã chữ thường, hiển thị hoa nhờ phông .VnTimeH.
    TCVN3
        .iter()
        .find(|(x, y, _)| *x == b && *y == m)
        .and_then(|(_, _, row)| (row[t as usize] != 0).then_some(row[t as usize] as char))
        .unwrap_or(c)
}

/// Trả về (ký tự, có phải chữ có thanh bị mất thông tin hoa / thường không).
fn from_tcvn3(c: char) -> (char, bool) {
    let n = c as u32;
    if !(0xA1..=0xFE).contains(&n) {
        return (c, false);
    }
    let n = n as u8;
    if n == TCVN3_DD {
        return ('đ', false);
    }
    if let Some((k, _)) = TCVN3_UPPER.iter().find(|(_, x)| *x == n) {
        return (*k, false);
    }
    for (b, m, row) in TCVN3 {
        if let Some(i) = row.iter().position(|&x| x == n) {
            return (compose(b, m, TONES[i], false), i > 0);
        }
    }
    (c, false)
}

/// "VIÖT NAM": các chữ còn lại trong từ đều hoa thì chữ có thanh cũng hoa.
fn fix_case(cs: &[(char, bool)]) -> String {
    let mut out = String::with_capacity(cs.len());
    let mut line_upper = false;
    for word in cs.split_inclusive(|(c, _)| !c.is_alphabetic()) {
        let known = || word.iter().filter(|(c, lost)| c.is_alphabetic() && !lost);
        // Từ một chữ hoa đứng đầu như "Tó" không đủ kết luận: cần chữ hoa không nằm ở đầu từ, hoặc từ trước cũng viết hoa hết.
        let all_upper = known().count() > 0 && known().all(|(c, _)| c.is_uppercase());
        let inner_upper = word.iter().skip(1).any(|(c, lost)| !lost && c.is_uppercase());
        let raise = all_upper && (inner_upper || line_upper || word.first().is_some_and(|(_, lost)| *lost));
        if known().count() > 0 {
            line_upper = all_upper && (inner_upper || line_upper);
        }
        out.extend(word.iter().map(|&(c, lost)| if lost { up(c, raise) } else { c }));
        if word.last().is_some_and(|(c, _)| matches!(c, '\n' | '.')) {
            line_upper = false;
        }
    }
    out
}

// -------------------------------------------------------------------- VNI Windows

fn to_vni(c: char, out: &mut String) {
    let (b, m, t, u) = decompose(c);
    let i = t as usize;
    let mut pair = |base: char, mark: char| {
        out.push(up(base, u));
        if mark != '\0' {
            out.push(up(mark, u));
        }
    };
    match (b, m) {
        ('d', Mark::Stroke) => pair('ñ', '\0'),
        ('i', _) => pair(VNI_I[i], '\0'),
        ('y', _) if t == Tone::Dot => pair('î', '\0'),
        ('o', Mark::Horn) => pair('ô', VNI_PLAIN[i]),
        ('u', Mark::Horn) => pair('ö', VNI_PLAIN[i]),
        (_, Mark::Circ) => pair(b, VNI_CIRC[i]),
        (_, Mark::Breve) => pair(b, VNI_BREVE[i]),
        ('a' | 'e' | 'o' | 'u' | 'y', Mark::None) if t != Tone::None => pair(b, VNI_PLAIN[i]),
        _ => out.push(c),
    }
}

fn from_vni(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut it = text.chars().peekable();
    while let Some(c) = it.next() {
        let low = c.to_lowercase().next().unwrap_or(c);
        let u = low != c;
        if let Some(i) = VNI_I.iter().position(|&x| x == low) {
            out.push(compose('i', Mark::None, TONES[i], u));
            continue;
        }
        let (b, own) = match low {
            'ñ' => {
                out.push(up('đ', u));
                continue;
            }
            'î' => {
                out.push(up('ỵ', u));
                continue;
            }
            'ô' => ('o', Mark::Horn),
            'ö' => ('u', Mark::Horn),
            'a' | 'e' | 'o' | 'u' | 'y' => (low, Mark::None),
            _ => {
                out.push(c);
                continue;
            }
        };
        let next = it.peek().and_then(|n| n.to_lowercase().next()).unwrap_or('\0');
        let at = |row: &[char; 6]| if next == '\0' { None } else { row.iter().position(|&x| x == next) };
        let hit = if let Some(i) = at(&VNI_PLAIN) {
            Some((own, i))
        } else if own == Mark::None && matches!(b, 'a' | 'e' | 'o') && at(&VNI_CIRC).is_some() {
            at(&VNI_CIRC).map(|i| (Mark::Circ, i))
        } else if b == 'a' {
            at(&VNI_BREVE).map(|i| (Mark::Breve, i))
        } else {
            None
        };
        match hit {
            Some((m, i)) => {
                it.next();
                out.push(compose(b, m, TONES[i], u));
            }
            None => out.push(compose(b, own, Tone::None, u)),
        }
    }
    out
}

// -------------------------------------------------------------------- VIQR

const VIQR_TONES: [char; 6] = ['\0', '\'', '`', '?', '~', '.'];

fn to_viqr(s: &str) -> String {
    let mut out = String::with_capacity(s.len() * 2);
    let mut it = s.chars().peekable();
    while let Some(c) = it.next() {
        let (b, m, t, u) = decompose(c);
        if m == Mark::Stroke {
            out.push_str(if u { "DD" } else { "dd" });
            continue;
        }
        out.push(up(b, u));
        match m {
            Mark::Circ => out.push('^'),
            Mark::Breve => out.push('('),
            Mark::Horn => out.push('+'),
            _ => {}
        }
        if t != Tone::None {
            out.push(VIQR_TONES[t as usize]);
        }
        // Dấu câu thật đứng sát nguyên âm phải có \ để không bị hiểu là dấu tiếng Việt.
        if matches!(b, 'a' | 'e' | 'i' | 'o' | 'u' | 'y') {
            if let Some(&n) = it.peek() {
                let tone_like = t == Tone::None && VIQR_TONES[1..].contains(&n);
                let mark_like = m == Mark::None && t == Tone::None && matches!(n, '^' | '(' | '+' | '*');
                if tone_like || mark_like {
                    out.push('\\');
                }
            }
        }
        if b == 'd' && it.peek().is_some_and(|n| n.eq_ignore_ascii_case(&'d')) {
            out.push('\\');
        }
    }
    out
}

fn from_viqr(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut it = s.chars().peekable();
    while let Some(c) = it.next() {
        if c == '\\' {
            out.extend(it.next());
            continue;
        }
        let low = c.to_ascii_lowercase();
        let u = low != c;
        if low == 'd' && it.peek().is_some_and(|n| n.eq_ignore_ascii_case(&'d')) {
            it.next();
            out.push(up('đ', u));
            continue;
        }
        if !matches!(low, 'a' | 'e' | 'i' | 'o' | 'u' | 'y') {
            out.push(c);
            continue;
        }
        let mark = match (it.peek(), low) {
            (Some('^'), 'a' | 'e' | 'o') => Mark::Circ,
            (Some('('), 'a') => Mark::Breve,
            (Some('+' | '*'), 'o' | 'u') => Mark::Horn,
            _ => Mark::None,
        };
        if mark != Mark::None {
            it.next();
        }
        let i = it.peek().and_then(|n| VIQR_TONES[1..].iter().position(|x| x == n)).map_or(0, |i| i + 1);
        if i > 0 {
            it.next();
        }
        out.push(compose(low, mark, TONES[i], u));
    }
    out
}

// -------------------------------------------------------------------- UTF-8 đọc nhầm

fn from_mojibake(text: &str) -> String {
    // Giải mã từng cụm ký tự ngoài ASCII; cụm nào không phải UTF-8 hợp lệ thì giữ nguyên.
    let mut out = String::with_capacity(text.len());
    let mut run = String::new();
    let flush = |run: &mut String, out: &mut String| {
        let bytes: Option<Vec<u8>> = run.chars().map(cp1252_byte).collect();
        match bytes.and_then(|b| String::from_utf8(b).ok()) {
            Some(s) => out.push_str(&s),
            None => out.push_str(run),
        }
        run.clear();
    };
    for c in text.chars() {
        if c.is_ascii() {
            flush(&mut run, &mut out);
            out.push(c);
        } else {
            run.push(c);
        }
    }
    flush(&mut run, &mut out);
    nfc(&out)
}
