//! Địa chỉ trước 01/07/2025 (xã, huyện, tỉnh) → địa chỉ mới (xã, tỉnh).
//!
//! Đọc từ phải sang trái: tỉnh, quận / huyện, phường / xã. Phần trước phường xã (số nhà, đường) giữ nguyên từng chữ.
//! Nguyên tắc: không chắc thì đưa đủ phương án, không tự đoán.

use std::collections::HashMap;
use std::sync::OnceLock;

use tvkey_core::{decompose, nfc, Mark, Tone};

static DATA: &str = include_str!("../data/dia-gioi.txt");

/// Nhiều hơn số này thì coi là thiếu thông tin chứ không phải "chọn một".
const MAX_CHOICES: usize = 6;

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Choice {
    /// "Phường Sài Gòn, Thành phố Hồ Chí Minh"
    pub new: String,
    /// "Phường Bến Nghé, Quận 1, Thành phố Hồ Chí Minh"
    pub old: String,
}

#[derive(Clone, PartialEq, Eq, Debug)]
pub enum Outcome {
    /// Phần từ byte `start` thay bằng một trong các `choices` (cái đầu là nơi nhận phần lớn phường cũ).
    /// `exact` = false: tên chỉ gần giống (sai dấu).
    Found {
        start: usize,
        choices: Vec<Choice>,
        exact: bool,
    },
    AlreadyNew,
    /// Nhận ra quận huyện, tỉnh nhưng thiếu hoặc không khớp phường xã.
    NeedWard,
    /// Thiếu quận huyện nên có quá nhiều nơi trùng tên.
    NeedDistrict,
    Unknown,
}

struct Name {
    unit: char,
    text: &'static str,
    strict: String,
}

struct District {
    names: Vec<Name>,
    province: usize,
    /// Huyện đảo không có xã.
    own: Vec<&'static str>,
}

struct OldWard {
    name: Name,
    district: usize,
    to: Vec<&'static str>,
}

struct Province {
    name: Name,
}

struct NewWard {
    name: Name,
    province: &'static str,
}

#[derive(Default)]
struct Db {
    new_provinces: HashMap<&'static str, Name>,
    new_wards: HashMap<&'static str, NewWard>,
    provinces: Vec<Province>,
    districts: Vec<District>,
    wards: Vec<OldWard>,
    // khoá: tên không dấu, viết liền
    by_new_province: HashMap<String, Vec<&'static str>>,
    by_new_ward: HashMap<String, Vec<&'static str>>,
    by_province: HashMap<String, Vec<usize>>,
    by_district: HashMap<String, Vec<(usize, usize)>>,
    by_ward: HashMap<String, Vec<usize>>,
}

/// Tên hay viết khác danh mục: khoá không dấu → khoá trong danh mục.
const PROVINCE_ALIASES: [(&str, &str); 13] = [
    ("hcm", "hochiminh"),
    ("tphcm", "hochiminh"),
    ("hcmc", "hochiminh"),
    ("saigon", "hochiminh"),
    ("sg", "hochiminh"),
    ("hn", "hanoi"),
    ("tphn", "hanoi"),
    ("thuathienhue", "hue"),
    ("tthue", "hue"),
    ("brvt", "bariavungtau"),
    ("vungtau", "bariavungtau"),
    ("daclac", "daklak"),
    ("baccan", "backan"),
];

/// Khoá có dấu và khoá không dấu của một từ. Dấu thanh dời về cuối để "hòa" = "hoà"; y = i để "Quý" = "Quí".
fn keys(word: &str) -> (String, String) {
    let (mut strict, mut loose, mut tone) = (String::new(), String::new(), Tone::None);
    for c in word.chars() {
        let (b, m, t, _) = decompose(c);
        let b = b.to_ascii_lowercase();
        let b = if b == 'y' { 'i' } else { b };
        if !b.is_ascii_alphanumeric() {
            continue;
        }
        loose.push(b);
        strict.push(b);
        if m != Mark::None {
            strict.push(char::from(b'A' + m as u8));
        }
        if t != Tone::None {
            tone = t;
        }
    }
    if tone != Tone::None {
        strict.push(char::from(b'P' + tone as u8));
    }
    (strict, loose)
}

fn join(text: &str) -> (String, String) {
    let mut out = (String::new(), String::new());
    for w in text.split(|c: char| !c.is_alphanumeric()) {
        let (s, l) = keys(w);
        out.0 += &s;
        out.1 += &l;
    }
    out
}

fn name(row: &'static str) -> (Name, String) {
    let (unit, text) = row.split_once('|').expect("dia-gioi.txt");
    let (strict, loose) = join(text);
    (Name { unit: unit.chars().next().expect("dia-gioi.txt"), text, strict }, loose)
}

fn db() -> &'static Db {
    static DB: OnceLock<Db> = OnceLock::new();
    DB.get_or_init(|| {
        let mut d = Db::default();
        for line in DATA.lines() {
            let (kind, row) = line.split_at(1);
            match kind {
                "#" => {}
                "=" => {
                    let (code, row) = row.split_once('|').expect("dia-gioi.txt");
                    let (n, k) = name(row);
                    d.by_new_province.entry(k).or_default().push(code);
                    d.new_provinces.insert(code, n);
                }
                "+" => {
                    let (code, row) = row.split_once('|').expect("dia-gioi.txt");
                    let (row, province) = row.rsplit_once('|').expect("dia-gioi.txt");
                    let (n, k) = name(row);
                    d.by_new_ward.entry(k).or_default().push(code);
                    d.new_wards.insert(code, NewWard { name: n, province });
                }
                "~" => {
                    let (row, _) = row.rsplit_once('|').expect("dia-gioi.txt");
                    let (n, k) = name(row);
                    d.by_province.entry(k).or_default().push(d.provinces.len());
                    d.provinces.push(Province { name: n });
                }
                "@" => {
                    let (row, own) = row.split_once('>').unwrap_or((row, ""));
                    let mut names = Vec::new();
                    for (i, r) in row.split(';').enumerate() {
                        let (n, k) = name(r);
                        d.by_district.entry(k).or_default().push((d.districts.len(), i));
                        names.push(n);
                    }
                    let own = own.split_whitespace().collect();
                    d.districts.push(District { names, province: d.provinces.len() - 1, own });
                }
                _ => {
                    let (row, to) = line.rsplit_once('|').expect("dia-gioi.txt");
                    let (n, k) = name(row);
                    d.by_ward.entry(k).or_default().push(d.wards.len());
                    d.wards.push(OldWard { name: n, district: d.districts.len() - 1, to: to.split(' ').collect() });
                }
            }
        }
        for (alias, real) in PROVINCE_ALIASES {
            let list = d.by_province[real].clone();
            d.by_province.insert(alias.into(), list);
            if let Some(list) = d.by_new_province.get(real).cloned() {
                d.by_new_province.insert(alias.into(), list);
            }
        }
        d
    })
}

struct Token {
    start: usize,
    strict: String,
    loose: String,
    ascii: bool,
    /// Đứng đầu dòng hoặc ngay sau dấu phẩy, gạch, tab…
    first: bool,
}

fn tokens(text: &str) -> Vec<Token> {
    let mut out: Vec<Token> = Vec::new();
    let mut first = true;
    let mut start = None;
    let mut push = |a: usize, b: usize, first: &mut bool| {
        let w = &text[a..b];
        // "P5", "Q1", "TP1" dính liền → đơn vị + số
        let digits = w.find(|c: char| c.is_ascii_digit()).unwrap_or(w.len());
        let glued = matches!(w[..digits].to_ascii_lowercase().as_str(), "p" | "q" | "f")
            && digits < w.len()
            && w[digits..].bytes().all(|c| c.is_ascii_digit());
        for (x, y) in if glued { vec![(a, a + digits), (a + digits, b)] } else { vec![(a, b)] } {
            let part = &text[x..y];
            let part = if part.bytes().all(|c| c.is_ascii_digit()) {
                match part.trim_start_matches('0') {
                    "" => "0",
                    s => s,
                }
            } else {
                part
            };
            let (strict, loose) = keys(part);
            out.push(Token { start: x, strict, loose, ascii: part.is_ascii(), first: *first });
            *first = false;
        }
    };
    for (i, c) in text.char_indices() {
        if c.is_alphanumeric() {
            start.get_or_insert(i);
            continue;
        }
        if let Some(a) = start.take() {
            push(a, i, &mut first);
        }
        if matches!(c, ',' | ';' | '-' | '–' | '\t' | '|' | '/' | '(' | ':') {
            first = true;
        }
    }
    if let Some(a) = start {
        push(a, text.len(), &mut first);
    }
    out
}

/// Chữ chỉ đơn vị. Viết tắt của xã / thị xã / thị trấn… thử cụm dài trước.
const UNITS: [(&[&str], char); 19] = [
    (&["thanh", "pho"], 'C'),
    (&["thi", "xa"], 'S'),
    (&["thi", "tran"], 'T'),
    (&["dac", "khu"], 'D'),
    (&["tinh"], 'I'),
    (&["quan"], 'Q'),
    (&["huien"], 'H'),
    (&["phuong"], 'P'),
    (&["xa"], 'X'),
    (&["tp"], 'C'),
    (&["tx"], 'S'),
    (&["tt"], 'T'),
    (&["p"], 'P'),
    (&["f"], 'P'),
    (&["q"], 'Q'),
    (&["h"], 'H'),
    (&["x"], 'X'),
    (&["t"], 'I'),
    (&["dk"], 'D'),
];

/// Đơn vị đứng ngay trước vị trí `end`: (loại, số từ).
fn unit_before(t: &[Token], end: usize) -> Option<(char, usize)> {
    UNITS.iter().find_map(|(words, u)| {
        let n = words.len();
        (end >= n && words.iter().zip(&t[end - n..end]).all(|(w, t)| *w == t.loose && unit_word(t))).then_some((*u, n))
    })
}

/// "phường" khác "phương", "xã" khác "xa": đã gõ dấu thì dấu phải đúng.
fn unit_word(t: &Token) -> bool {
    if t.ascii {
        return true;
    }
    static OK: OnceLock<Vec<String>> = OnceLock::new();
    OK.get_or_init(|| "thành phố thị xã trấn đặc khu tỉnh quận huyện phường xã".split(' ').map(|w| keys(w).0).collect())
        .contains(&t.strict)
}

/// Một cách đọc phần đuôi `t[..end]`: tên bắt đầu ở `name`, kể cả đơn vị ở `start`.
struct Tail {
    start: usize,
    unit: Option<char>,
    strict: String,
    loose: String,
    ascii: bool,
    first: bool,
}

fn tails(t: &[Token], end: usize) -> Vec<Tail> {
    let mut out = Vec::new();
    let (mut strict, mut loose, mut ascii) = (String::new(), String::new(), true);
    for n in 1..=end.min(8) {
        let k = &t[end - n];
        strict.insert_str(0, &k.strict);
        loose.insert_str(0, &k.loose);
        ascii &= k.ascii;
        let unit = unit_before(t, end - n);
        let start = end - n - unit.map_or(0, |u| u.1);
        out.push(Tail {
            start,
            unit: unit.map(|u| u.0),
            strict: strict.clone(),
            loose: loose.clone(),
            ascii,
            first: t[start].first,
        });
        if k.first && n > 1 && t[end - n..end].iter().filter(|k| k.first).count() > 2 {
            break; // tên riêng không vắt qua quá một dấu ngăn ("Bà Rịa - Vũng Tàu")
        }
    }
    out
}

impl Tail {
    /// Some(true): khớp cả dấu; Some(false): chỉ khớp khi bỏ dấu.
    fn fits(&self, n: &Name) -> bool {
        self.ascii || self.strict == n.strict
    }
}

struct Path {
    start: usize,
    ward: usize,
    fuzzy: bool,
    rank: usize,
}

fn unit_name(u: char) -> &'static str {
    match u {
        'C' => "Thành phố",
        'I' => "Tỉnh",
        'Q' => "Quận",
        'H' => "Huyện",
        'S' => "Thị xã",
        'P' => "Phường",
        'X' => "Xã",
        'T' => "Thị trấn",
        _ => "Đặc khu",
    }
}

fn full(n: &Name) -> String {
    format!("{} {}", unit_name(n.unit), n.text)
}

fn new_text(d: &Db, code: &str) -> String {
    let w = &d.new_wards[code];
    format!("{}, {}", full(&w.name), full(&d.new_provinces[w.province]))
}

/// Đọc một địa chỉ. `text` là một dòng; con trỏ hoặc cuối dòng nằm ngay sau tên tỉnh / huyện.
pub fn parse(text: &str) -> Outcome {
    let d = db();
    let t = tokens(text);
    let mut end = t.len();
    if end >= 3 && t[end - 2].loose == "viet" && t[end - 1].loose == "nam" || end >= 2 && t[end - 1].loose == "vn" {
        end -= if t[end - 1].loose == "vn" { 1 } else { 2 };
    }
    if end == 0 {
        return Outcome::Unknown;
    }
    let end_tails = tails(&t, end);

    // tỉnh cũ có thể có: (tỉnh, vị trí bắt đầu, khớp dấu)
    let mut provinces: Vec<(Option<usize>, usize, bool)> = Vec::new();
    for x in &end_tails {
        for &p in d.by_province.get(&x.loose).into_iter().flatten() {
            let n = &d.provinces[p].name;
            // "TP Hải Dương" là thành phố thuộc tỉnh, không phải tỉnh Hải Dương
            let unit_ok = x.unit.map_or(true, |u| u == n.unit || (u == 'I' && n.text == "Huế"));
            if unit_ok {
                provinces.push((Some(p), x.start, x.fits(n) || PROVINCE_ALIASES.iter().any(|a| a.0 == x.loose)));
            }
        }
    }
    let known = !provinces.is_empty();

    // đã là địa chỉ mới: phường xã mới + tỉnh mới, không có quận huyện
    let mut is_new = false;
    for x in &end_tails {
        for &p in d.by_new_province.get(&x.loose).into_iter().flatten() {
            let n = &d.new_provinces[p];
            if x.unit.is_some_and(|u| u != n.unit) || x.start == 0 {
                continue;
            }
            is_new |= tails(&t, x.start).iter().any(|w| {
                (w.unit.is_some() || w.first)
                    && d.by_new_ward.get(&w.loose).into_iter().flatten().any(|c| {
                        let nw = &d.new_wards[c];
                        nw.province == p && w.fits(&nw.name) && w.unit.map_or(true, |u| u == nw.name.unit)
                    })
            });
        }
    }

    let mut paths: Vec<Path> = Vec::new();
    let mut islands: Vec<(usize, usize)> = Vec::new();
    let mut district_seen = false;
    provinces.push((None, end, true));
    for &(province, p_end, p_exact) in &provinces {
        let in_province = |i: usize| province.map_or(true, |p| d.districts[i].province == p);
        for x in tails(&t, p_end) {
            for &(i, alias) in d.by_district.get(&x.loose).into_iter().flatten() {
                let n = &d.districts[i].names[alias];
                let number = n.text.as_bytes()[0].is_ascii_digit();
                // huyện lên thị xã, thị xã lên thành phố: nhận cả tên đơn vị cũ
                let unit_ok = match x.unit {
                    Some(u) => u == n.unit || (!number && "HSC".contains(u) && "HSC".contains(n.unit)),
                    None => x.first && !number,
                };
                if !in_province(i) || !unit_ok {
                    continue;
                }
                district_seen |= province.is_some() || x.unit.is_some();
                let exact = p_exact && x.fits(n);
                if !d.districts[i].own.is_empty() && x.unit.is_some() {
                    islands.push((i, x.start));
                }
                for w in tails(&t, x.start) {
                    ward_paths(d, &w, |o| o.district == i, exact, 4 + usize::from(province.is_some()) * 2, &mut paths);
                }
            }
        }
        // bỏ quận huyện: "xã Tân Lập, tỉnh Bình Phước"
        if let Some(p) = province {
            for w in tails(&t, p_end).iter().filter(|w| w.unit.is_some()) {
                ward_paths(d, w, |o| d.districts[o.district].province == p, p_exact, 2, &mut paths);
            }
        }
    }

    if text.is_ascii() {
        // gõ không dấu: mọi tên cùng khoá ngang nhau, đưa đủ phương án
        paths.iter_mut().for_each(|p| p.rank &= !2);
    }
    let best = paths.iter().map(|p| p.rank).max().unwrap_or(0);
    if is_new && best < 32 {
        return Outcome::AlreadyNew;
    }
    if best == 0 {
        if let [(i, start)] = islands[..] {
            let x = &d.districts[i];
            let old = format!("{}, {}", full(&x.names[0]), full(&d.provinces[x.province].name));
            let choices = x.own.iter().map(|c| Choice { new: new_text(d, c), old: old.clone() }).collect();
            return Outcome::Found { start: t[start].start, choices, exact: true };
        }
        return if district_seen || known { Outcome::NeedWard } else { Outcome::Unknown };
    }
    paths.retain(|p| p.rank == best);
    let start = paths.iter().map(|p| p.start).min().unwrap_or(0);
    paths.retain(|p| p.start == start);

    let mut choices: Vec<Choice> = Vec::new();
    for p in &paths {
        let w = &d.wards[p.ward];
        let x = &d.districts[w.district];
        let old = format!("{}, {}, {}", full(&w.name), full(&x.names[0]), full(&d.provinces[x.province].name));
        for code in &w.to {
            let new = new_text(d, code);
            if !choices.iter().any(|c| c.new == new) {
                choices.push(Choice { new, old: old.clone() });
            }
        }
    }
    if choices.len() > MAX_CHOICES {
        return Outcome::NeedDistrict;
    }
    Outcome::Found { start: t[start].start, choices, exact: !paths.iter().any(|p| p.fuzzy) }
}

fn ward_paths(d: &Db, w: &Tail, within: impl Fn(&OldWard) -> bool, exact: bool, rank: usize, out: &mut Vec<Path>) {
    for &i in d.by_ward.get(&w.loose).into_iter().flatten() {
        let o = &d.wards[i];
        let number = o.name.text.as_bytes()[0].is_ascii_digit();
        let unit_ok = match w.unit {
            Some(u) => "PXT".contains(u),
            None => w.first && !number,
        };
        if !unit_ok || !within(o) {
            continue;
        }
        let ok = exact && w.fits(&o.name);
        // đúng dấu hơn hẳn, rồi tới đúng loại (thị trấn Yên Viên khác xã Yên Viên)
        // "Nga Thanh" trong câu có dấu là chính nó trước, rồi mới là "Nga Thành" gõ thiếu dấu
        let same = w.unit.map_or(true, |u| u == o.name.unit);
        out.push(Path {
            start: w.start,
            ward: i,
            fuzzy: !ok,
            rank: rank * 8 + usize::from(ok) * 4 + usize::from(w.strict == o.name.strict) * 2 + usize::from(same),
        });
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Status {
    Empty,
    /// Đổi được, chỉ một kết quả.
    Done,
    /// Đã điền phương án thường gặp nhất, cần người xem lại.
    Check,
    AlreadyNew,
    /// Giữ nguyên dòng gốc.
    Failed,
}

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Line {
    pub status: Status,
    pub text: String,
    pub note: String,
}

/// Đổi một dòng của danh sách (dán từ Excel được: nhiều cột thì nối bằng dấu phẩy).
pub fn convert_line(line: &str) -> Line {
    let src = nfc(line.trim().trim_matches('"').trim());
    let src = src.split('\t').map(str::trim).filter(|s| !s.is_empty()).collect::<Vec<_>>().join(", ");
    let done = |status, text: String, note: &str| Line { status, text, note: note.into() };
    if src.is_empty() {
        return done(Status::Empty, src, "");
    }
    match parse(src.trim_end_matches(['.', ',', ' '])) {
        Outcome::Found { start, choices, exact } => {
            let text = format!("{}{}", &src[..start], choices[0].new);
            let mut note = Vec::new();
            if choices.len() > 1 {
                let more: Vec<_> = choices[1..].iter().map(|c| c.new.split(',').next().unwrap_or("")).collect();
                note.push(format!("Có thể là: {}", more.join("; ")));
            }
            if !exact {
                note.push(format!("Tên gần giống: {}", choices[0].old));
            }
            Line { status: if note.is_empty() { Status::Done } else { Status::Check }, text, note: note.join(". ") }
        }
        Outcome::AlreadyNew => done(Status::AlreadyNew, src, "Đã là địa chỉ mới"),
        Outcome::NeedWard => done(Status::Failed, src, "Thiếu hoặc không thấy phường, xã"),
        Outcome::NeedDistrict => done(Status::Failed, src, "Thiếu quận, huyện: nhiều nơi trùng tên"),
        Outcome::Unknown => done(Status::Failed, src, "Không nhận ra địa chỉ"),
    }
}
