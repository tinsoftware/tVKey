//! Làm sạch dữ liệu dán từ Excel: mỗi dòng một ô (hoặc nhiều ô cách nhau bằng TAB).
//!
//! Nguyên tắc: không chắc thì giữ nguyên hoặc ghi chú; không bao giờ âm thầm bỏ dữ liệu.

use std::cmp::Ordering;
use std::collections::HashMap;

use tvkey_core::{decompose, nfc, strip_marks, Mark, Tone};

use crate::address::{Line, Status};
use crate::lunar::Date;
use crate::spell::{self, ToneStyle};
use crate::{money, spell::Fix};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Text = 0,
    Name = 1,
    /// Họ TAB đệm TAB tên.
    NameSplit = 2,
    /// 0912 345 678 – Excel giữ được số 0 đầu.
    Phone = 3,
    /// 0912345678
    PhonePlain = 4,
    Date = 5,
    Money = 6,
    /// Mã số thuế, CCCD.
    Id = 7,
}

impl Kind {
    pub fn from_id(id: u32) -> Option<Self> {
        use Kind::*;
        [Text, Name, NameSplit, Phone, PhonePlain, Date, Money, Id].get(id as usize).copied()
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Duplicates {
    #[default]
    Ignore,
    Mark,
    /// Bỏ dòng trùng hẳn, giữ dòng đầu.
    Remove,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Options {
    pub duplicates: Duplicates,
    pub sort: bool,
    pub spell: bool,
    pub tone: ToneStyle,
}

/// Ký tự vô hình hay lẫn vào khi chép từ web, Zalo, PDF.
fn invisible(c: char) -> bool {
    matches!(c, '\u{AD}' | '\u{200B}' | '\u{200C}' | '\u{200E}' | '\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2060}'..='\u{2069}' | '\u{FEFF}')
        || (c.is_control() && c != '\t')
}

/// Chuẩn hoá chữ: Unicode dựng sẵn, bỏ ký tự ẩn, khoảng trắng thừa, sửa dấu câu dính nhầm.
pub fn tidy(s: &str) -> String {
    let s: String = s
        .chars()
        .filter(|c| !invisible(*c))
        .map(|c| match c {
            // chữ eth nhìn y hệt Đ nhưng tìm kiếm, VLOOKUP không khớp
            '\u{D0}' => 'Đ',
            '\u{F0}' => 'đ',
            '\u{340}' => '\u{300}',
            '\u{341}' => '\u{301}',
            c if c.is_whitespace() => ' ',
            c => c,
        })
        .collect();
    let words: Vec<String> = nfc(&s).split_whitespace().map(comma).collect();
    let mut out = String::with_capacity(s.len());
    for w in &words {
        // " ," " ." " !" → dính vào từ trước; ":)" và ".NET" thì không
        let stuck = w.chars().all(|c| ",.;:!?".contains(c))
            || (w.starts_with([',', ';']) && w[1..].starts_with(char::is_whitespace));
        let open = out.ends_with(['(', '[']);
        let close = w.starts_with([')', ']']);
        if !out.is_empty() && !stuck && !open && !close {
            out.push(' ');
        }
        out.push_str(w);
    }
    out
}

/// "Hà Nội,Việt Nam" → "Hà Nội, Việt Nam". Không đụng 1,5 hay địa chỉ web.
fn comma(w: &str) -> String {
    if ["://", "www.", "@"].iter().any(|s| w.contains(s)) {
        return w.into();
    }
    let c: Vec<char> = w.chars().collect();
    let mut out = String::new();
    for (i, &x) in c.iter().enumerate() {
        out.push(x);
        if matches!(x, ',' | ';') && c.get(i + 1).is_some_and(|n| n.is_alphabetic()) {
            out.push(' ');
        }
    }
    out
}

struct Cell {
    text: String,
    note: String,
    status: Option<Status>,
}

fn ok(text: impl Into<String>) -> Cell {
    Cell { text: text.into(), note: String::new(), status: None }
}

fn look(text: impl Into<String>, note: &str) -> Cell {
    Cell { text: text.into(), note: note.into(), status: Some(Status::Check) }
}

fn fail(text: impl Into<String>, note: &str) -> Cell {
    Cell { text: text.into(), note: note.into(), status: Some(Status::Failed) }
}

fn text(s: String, o: &Options) -> Cell {
    if !o.spell && o.tone == ToneStyle::Keep {
        return ok(s);
    }
    let fixes: Vec<Fix> = spell::check(&s, o.tone).into_iter().filter(|f| o.spell || f.tone_only).collect();
    let (mut out, mut at) = (String::with_capacity(s.len()), 0);
    let mut notes: Vec<String> = Vec::new();
    for f in &fixes {
        out.push_str(&s[at..f.start]);
        out.push_str(&f.to);
        at = f.end;
        let n = format!("{} → {}", f.from, f.to);
        if !f.tone_only && !notes.contains(&n) {
            notes.push(n);
        }
    }
    out.push_str(&s[at..]);
    let unsure = fixes.iter().any(|f| !f.sure);
    Cell { text: out, note: notes.join("; "), status: unsure.then_some(Status::Check) }
}

const LONG_SURNAMES: [&str; 3] = ["ton that", "ton nu", "au duong"];

fn name(s: &str, split: bool) -> Cell {
    let mut out = String::with_capacity(s.len());
    let mut first = true;
    for c in s.chars() {
        if first {
            out.extend(c.to_uppercase());
        } else {
            out.extend(c.to_lowercase());
        }
        first = !c.is_alphabetic();
    }
    // H'Hen giữ chữ hoa sau dấu nháy, còn "O'" thì vốn vậy
    let w: Vec<&str> = out.split(' ').collect();
    let note = if s.chars().any(|c| c.is_ascii_digit()) {
        "Tên có chữ số"
    } else if w.len() < 2 {
        "Chỉ có một từ"
    } else if s.chars().any(|c| !(c.is_alphabetic() || " '-.’".contains(c))) {
        "Tên có ký tự lạ"
    } else {
        ""
    };
    let shown = if split {
        let head = strip_marks(&w[..w.len().min(2)].join(" ")).to_lowercase();
        let n = if w.len() > 2 && LONG_SURNAMES.contains(&head.as_str()) { 2 } else { 1 };
        match w.len() {
            1 => format!("\t\t{}", w[0]),
            k => format!("{}\t{}\t{}", w[..n].join(" "), w[n..k - 1].join(" "), w[k - 1]),
        }
    } else {
        out.clone()
    };
    if note.is_empty() {
        ok(shown)
    } else {
        look(shown, note)
    }
}

/// Đầu số 11 số cũ (đổi năm 2018) → 10 số.
const OLD_MOBILE: [(&str, &str); 21] = [
    ("0162", "032"),
    ("0163", "033"),
    ("0164", "034"),
    ("0165", "035"),
    ("0166", "036"),
    ("0167", "037"),
    ("0168", "038"),
    ("0169", "039"),
    ("0120", "070"),
    ("0121", "079"),
    ("0122", "077"),
    ("0126", "076"),
    ("0128", "078"),
    ("0123", "083"),
    ("0124", "084"),
    ("0125", "085"),
    ("0127", "081"),
    ("0129", "082"),
    ("0186", "056"),
    ("0188", "058"),
    ("0199", "059"),
];

fn digits(s: &str) -> String {
    s.chars().filter(char::is_ascii_digit).collect()
}

fn one_phone(s: &str, spaced: bool) -> Option<(String, &'static str)> {
    let mut d = digits(s);
    let mut note = "";
    if let Some(r) = d.strip_prefix("0084").or_else(|| d.strip_prefix("84").filter(|r| r.len() >= 9)) {
        d = format!("0{}", r.trim_start_matches('0'));
    }
    if matches!(d.len(), 8 | 10) && (d.starts_with("1800") || d.starts_with("1900")) {
        return Some((if spaced { format!("{} {}", &d[..4], &d[4..]) } else { d }, note));
    }
    if d.len() == 9 && d.starts_with(['3', '5', '7', '8', '9']) || d.len() == 10 && d.starts_with(['1', '2']) {
        d.insert(0, '0'); // Excel nuốt mất số 0 đầu
    }
    if d.len() == 11 {
        if let Some((_, new)) = OLD_MOBILE.iter().find(|(old, _)| d.starts_with(old)) {
            d = format!("{new}{}", &d[4..]);
        }
    }
    if d.len() == 10 && d.starts_with("04") {
        d = format!("024{}", &d[2..]);
        note = "Mã vùng Hà Nội cũ (04) đổi thành 024";
    }
    let mobile = d.len() == 10
        && match d.as_bytes()[1] {
            b'9' => true,
            b'8' => d.as_bytes()[2] != b'0',
            b'3' => d.as_bytes()[2] > b'1',
            b'5' => matches!(d.as_bytes()[2], b'2' | b'5' | b'6' | b'8' | b'9'),
            b'7' => matches!(d.as_bytes()[2], b'0' | b'6'..=b'9'),
            _ => false,
        }
        && d.starts_with('0');
    let fixed = d.len() == 11 && d.starts_with("02");
    if !mobile && !fixed {
        return None;
    }
    if spaced {
        // 024, 028 là mã vùng ba số, còn lại bốn số
        let a = if mobile || !(d.starts_with("024") || d.starts_with("028")) { 4 } else { 3 };
        let b = d.len() - if mobile { 3 } else { 4 };
        d = format!("{} {} {}", &d[..a], &d[a..b], &d[b..]);
    }
    Some((d, note))
}

fn phone(s: &str, spaced: bool) -> Cell {
    let plain = strip_marks(s).to_lowercase();
    let letters: String = plain.chars().map(|c| if c.is_alphabetic() { c } else { ' ' }).collect();
    const LABELS: [&str; 10] = ["dt", "sdt", "dtdd", "tel", "phone", "mobile", "zalo", "hotline", "di", "dong"];
    if letters.split_whitespace().any(|w| !LABELS.contains(&w)) {
        return fail(s, "Có chữ lẫn trong ô số điện thoại");
    }
    if let Some((d, note)) = one_phone(s, spaced) {
        return if note.is_empty() { ok(d) } else { look(d, note) };
    }
    let parts: Vec<&str> =
        s.split(['/', ';', ',', '|']).flat_map(|p| p.split(" - ")).filter(|p| !digits(p).is_empty()).collect();
    if parts.len() > 1 {
        let list: Option<Vec<_>> = parts.iter().map(|p| one_phone(p, spaced)).collect();
        if let Some(list) = list {
            return look(list.into_iter().map(|x| x.0).collect::<Vec<_>>().join("; "), "Ô có nhiều số");
        }
    }
    let n = digits(s).len();
    fail(
        s,
        &if n < 10 {
            "Thiếu số".to_string()
        } else if n > 11 {
            "Thừa số".into()
        } else {
            "Đầu số không có thật".into()
        },
    )
}

fn date(s: &str) -> Cell {
    let plain = strip_marks(s).to_lowercase();
    let words: String = plain.chars().map(|c| if c.is_ascii_digit() { c } else { ' ' }).collect();
    let n: Vec<&str> = words.split_whitespace().collect();
    let junk = plain
        .split(|c: char| !c.is_alphabetic())
        .filter(|w| !w.is_empty())
        .any(|w| !["ngay", "thang", "nam"].contains(&w));
    let show = |d: Date| format!("{:02}/{:02}/{}", d.day, d.month, d.year);
    let v: Option<Vec<i32>> = n.iter().map(|x| x.parse().ok()).collect();
    let Some(v) = v.filter(|_| !junk) else { return fail(s, "Không phải ngày") };
    match (v.as_slice(), n.as_slice()) {
        (&[x], [_]) if (20_000..60_000).contains(&x) => {
            // ngày 25569 của Excel là 01/01/1970 (JDN 2440588)
            look(show(Date::from_jdn(x + 2_415_019)), "Số ngày của Excel")
        }
        (&[y, m, d], [a, ..]) if a.len() == 4 => {
            Date::new(d, m, y).map_or_else(|| fail(s, "Ngày không có thật"), |d| ok(show(d)))
        }
        (&[d, m, y], [.., c]) => {
            let short = c.len() <= 2;
            let y = if !short {
                y
            } else if y < 50 {
                2000 + y
            } else {
                1900 + y
            };
            match (Date::new(d, m, y), Date::new(m, d, y)) {
                (Some(d), _) if short => look(show(d), "Năm viết hai số"),
                (Some(d), _) => ok(show(d)),
                (None, Some(d)) => look(show(d), "Có vẻ viết tháng trước ngày"),
                _ => fail(s, "Ngày không có thật"),
            }
        }
        _ => fail(s, "Thiếu ngày, tháng hoặc năm"),
    }
}

/// Số tiền → số trần. Nhận thêm số âm, (500.000) kiểu kế toán, ký hiệu tiền và phần lẻ "1.250.000,50".
fn amount(s: &str) -> Cell {
    let mut t: String =
        s.chars().filter(|c| !c.is_whitespace()).map(|c| if c == '\u{2212}' { '-' } else { c }).collect();
    let mut minus = false;
    if let Some(r) = t.strip_prefix('(').and_then(|r| r.strip_suffix(')')) {
        (minus, t) = (true, r.to_string());
    }
    let mut foreign = false;
    // "-$5", "$-5", "5₫": dấu trừ và ký hiệu có thể đứng trước hoặc sau nhau
    loop {
        let sign = |c: char| matches!(c, '$' | '€' | '£' | '¥' | '₫');
        if let Some(r) = t.strip_prefix('-').filter(|_| !minus) {
            (minus, t) = (true, r.to_string());
        } else if t.starts_with(sign) || t.ends_with(sign) {
            foreign |= !t.contains('₫');
            t = t.trim_matches(sign).to_string();
        } else {
            break;
        }
    }
    let (whole, cents) = split_cents(&t).unwrap_or((&t, ""));
    let Some(a) = money::parse(whole) else { return fail(s, "Không đọc được số tiền") };
    let minus = if minus && a.value > 0 { "-" } else { "" };
    let out = format!("{minus}{}{cents}", a.value);
    if foreign {
        look(out, "Có ký hiệu ngoại tệ")
    } else if !cents.is_empty() {
        look(out, "Có phần lẻ")
    } else {
        ok(out)
    }
}

/// "1.250.000,50" → ("1.250.000", ",50"). Chỉ khi chắc dấu cuối là phần lẻ; ",00" thì bỏ.
fn split_cents(t: &str) -> Option<(&str, &str)> {
    let at = t.rfind(['.', ','])?;
    let (whole, cents) = t.split_at(at);
    let group = if cents.starts_with('.') { ',' } else { '.' };
    let digits = &cents[1..];
    if !(1..=2).contains(&digits.len()) || !digits.bytes().all(|b| b.is_ascii_digit()) || !whole.contains(group) {
        return None;
    }
    let mut parts = whole.split(group);
    let head = parts.next()?;
    let good = (1..=3).contains(&head.len()) && parts.all(|p| p.len() == 3);
    good.then_some((whole, if digits.bytes().all(|b| b == b'0') { "" } else { cents }))
}

fn tax_ok(d: &str) -> bool {
    let sum: u32 = d.bytes().zip([31, 29, 23, 19, 17, 13, 7, 5, 3]).map(|(c, w)| u32::from(c - b'0') * w).sum();
    let last = u32::from(d.as_bytes()[9] - b'0');
    10u32.checked_sub(sum % 11) == Some(last)
}

/// Mã tỉnh trên CCCD (63 tỉnh trước 01/07/2025).
const ID_PROVINCES: [u8; 63] = [
    1, 2, 4, 6, 8, 10, 11, 12, 14, 15, 17, 19, 20, 22, 24, 25, 26, 27, 30, 31, 33, 34, 35, 36, 37, 38, 40, 42, 44, 45,
    46, 48, 49, 51, 52, 54, 56, 58, 60, 62, 64, 66, 67, 68, 70, 72, 74, 75, 77, 79, 80, 82, 83, 84, 86, 87, 89, 91, 92,
    93, 94, 95, 96,
];

fn id(s: &str) -> Cell {
    if s.chars().any(|c| !(c.is_ascii_digit() || " .-'".contains(c))) {
        return fail(s, "Có ký tự lạ");
    }
    let d = digits(s);
    let citizen = |d: &str| d[..3].parse::<u8>().is_ok_and(|p| ID_PROVINCES.contains(&p));
    match d.len() {
        10 if tax_ok(&d) => ok(d),
        10 => fail(s, "Mã số thuế sai số kiểm tra"),
        13 if tax_ok(&d) => ok(format!("{}-{}", &d[..10], &d[10..])),
        13 => fail(s, "Mã số thuế sai số kiểm tra"),
        12 if citizen(&d) => ok(d),
        12 => fail(s, "Ba số đầu CCCD không phải mã tỉnh"),
        11 if citizen(&format!("0{d}")) => look(format!("0{d}"), "CCCD thiếu số 0 đầu, đã thêm"),
        9 if tax_ok(&format!("0{d}")) => look(d, "CMND 9 số cũ, hoặc mã số thuế thiếu số 0 đầu"),
        9 => look(d, "CMND 9 số cũ"),
        n => fail(s, &format!("Có {n} số, cần 10, 12 hoặc 13")),
    }
}

/// Khoá so trùng: khác hoa thường, khoảng trắng, dấu câu cuối, kiểu đặt dấu thì vẫn là một.
fn same_key(s: &str) -> String {
    let mut out = String::new();
    for w in s.to_lowercase().split_whitespace() {
        let mut tone = Tone::None;
        for c in w.trim_matches([',', '.', ';', ':']).chars() {
            let (b, m, t, _) = decompose(c);
            if m == Mark::None && t == Tone::None {
                out.push(c);
                continue;
            }
            out.push(b);
            if m != Mark::None {
                out.push(char::from(b'A' + m as u8));
            }
            if t != Tone::None {
                tone = t;
            }
        }
        if tone != Tone::None {
            out.push(char::from(b'P' + tone as u8));
        }
        out.push(' ');
    }
    out
}

/// So theo bảng chữ cái tiếng Việt: a ă â b c d đ e ê… rồi mới tới thanh (ngang huyền hỏi ngã sắc nặng).
pub fn compare(a: &str, b: &str) -> Ordering {
    order(a).cmp(&order(b))
}

fn order(s: &str) -> (Vec<(char, u8)>, Vec<u8>) {
    s.to_lowercase()
        .chars()
        .map(|c| {
            let (b, m, t, _) = decompose(c);
            // khoảng trắng nhỏ nhất để "An Bình" đứng trước "Anh"
            let b = if b.is_whitespace() { '\0' } else { b };
            ((b, [0, 2, 1, 3, 4][m as usize]), [0, 4, 1, 2, 3, 5][t as usize])
        })
        .unzip()
}

fn sort_text(kind: Kind, line: &Line) -> String {
    match kind {
        Kind::Name | Kind::NameSplit => {
            let w: Vec<&str> = line.text.split_whitespace().collect();
            let Some((last, rest)) = w.split_last() else { return String::new() };
            format!("{last} {}", rest.join(" "))
        }
        Kind::Date => line.text.split('/').rev().collect(),
        Kind::Money => format!("{:0>20}", line.text),
        _ => line.text.clone(),
    }
}

pub fn clean(input: &str, kind: Kind, o: &Options) -> Vec<Line> {
    let mut lines: Vec<Line> = input
        .lines()
        .map(|src| {
            let one = |s: &str| -> Cell {
                let t = tidy(s);
                if t.is_empty() {
                    return ok(t);
                }
                match kind {
                    Kind::Text => text(t, o),
                    Kind::Name => name(&t, false),
                    Kind::NameSplit => name(&t, true),
                    Kind::Phone => phone(&t, true),
                    Kind::PhonePlain => phone(&t, false),
                    Kind::Date => date(&t),
                    Kind::Money => amount(&t),
                    Kind::Id => id(&t),
                }
            };
            // văn bản nhiều cột: làm sạch từng ô; các kiểu khác chỉ nhận một cột
            let cells: Vec<Cell> = if kind == Kind::Text { src.split('\t').map(one).collect() } else { vec![one(src)] };
            let text = cells.iter().map(|c| c.text.as_str()).collect::<Vec<_>>().join("\t");
            let note = cells.iter().map(|c| c.note.as_str()).filter(|n| !n.is_empty()).collect::<Vec<_>>().join("; ");
            let status = if src.trim().is_empty() {
                Status::Empty
            } else if let Some(s) = cells.iter().filter_map(|c| c.status).max_by_key(|s| *s as u8) {
                s
            } else if text == src {
                Status::AlreadyNew
            } else {
                Status::Done
            };
            Line { status, text, note }
        })
        .collect();

    if o.duplicates != Duplicates::Ignore {
        mark_duplicates(&mut lines, o.duplicates == Duplicates::Remove);
    }
    if o.sort {
        lines.retain(|l| l.status != Status::Empty);
        lines.sort_by_cached_key(|l| order(&sort_text(kind, l)));
    }
    lines
}

fn mark_duplicates(lines: &mut Vec<Line>, remove: bool) {
    let mut seen: HashMap<String, usize> = HashMap::new();
    let mut plain: HashMap<String, (usize, bool)> = HashMap::new();
    let mut keep = vec![true; lines.len()];
    for (i, l) in lines.iter_mut().enumerate() {
        if l.status == Status::Empty {
            continue;
        }
        let add = |l: &mut Line, n: String| {
            l.note = if l.note.is_empty() { n } else { format!("{}; {n}", l.note) };
            l.status = l.status.max_check();
        };
        if let Some(j) = seen.get(&same_key(&l.text)) {
            if remove {
                keep[i] = false;
            } else {
                add(l, format!("Trùng dòng {}", j + 1));
            }
            continue;
        }
        seen.insert(same_key(&l.text), i);
        // gõ thiếu dấu: "nguyen van an" với "Nguyễn Văn An"; hai tên đều có dấu mà khác nhau thì là hai người
        let bare = l.text.is_ascii();
        let k = same_key(&strip_marks(&l.text));
        match plain.get(&k) {
            Some((j, b)) if bare || *b => add(l, format!("Giống dòng {}, khác dấu", j + 1)),
            Some(_) => {}
            None => {
                plain.insert(k, (i, bare));
            }
        }
    }
    let mut k = keep.into_iter();
    lines.retain(|_| k.next().unwrap_or(true));
}

impl Status {
    /// Cần xem lại, trừ khi vốn đã hỏng.
    fn max_check(self) -> Status {
        if self == Status::Failed {
            self
        } else {
            Status::Check
        }
    }
}
