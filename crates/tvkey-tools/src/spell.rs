//! Chính tả chắc chắn: luật viết phụ âm đầu, chỗ đặt dấu thanh, và danh sách cặp từ hay sai.
//!
//! Không đoán theo ngữ nghĩa. Từ không phải âm tiết tiếng Việt thì không đụng tới.

use std::cell::RefCell;
use std::collections::HashMap;
use std::sync::OnceLock;

use tvkey_core::{decompose, is_vietnamese_syllable, place_tone, Mark, Tone};

static DATA: &str = include_str!("../data/chinh-ta.txt");

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum ToneStyle {
    /// Giữ hòa / hoà như người viết, chỉ sửa chỗ đặt sai hẳn.
    #[default]
    Keep,
    /// hòa, thúy
    Old,
    /// hoà, thuý
    Modern,
}

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Fix {
    /// Vị trí byte trong văn bản gốc.
    pub start: usize,
    pub end: usize,
    pub from: String,
    pub to: String,
    /// false: nên có người xem lại.
    pub sure: bool,
    /// Chỉ đổi chỗ đặt dấu thanh, không phải lỗi chính tả thật.
    pub tone_only: bool,
}

struct Pair {
    wrong: Vec<String>,
    right: Vec<&'static str>,
    sure: bool,
    not_after: Vec<String>,
    not_before: Vec<String>,
}

/// Khoá so từ: chữ thường, dấu thanh dời về cuối (hòa = hoà), y = i.
fn key(word: &str) -> String {
    let (mut out, mut tone) = (String::new(), Tone::None);
    for c in word.chars() {
        let (b, m, t, _) = decompose(c);
        out.push(if b == 'y' { 'i' } else { b });
        if m != Mark::None {
            out.push(char::from(b'0' + m as u8));
        }
        if t != Tone::None {
            tone = t;
        }
    }
    out.push(char::from(b'0' + tone as u8));
    out
}

fn pairs() -> &'static HashMap<String, Vec<Pair>> {
    static MAP: OnceLock<HashMap<String, Vec<Pair>>> = OnceLock::new();
    MAP.get_or_init(|| {
        let mut map: HashMap<String, Vec<Pair>> = HashMap::new();
        for line in DATA.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')) {
            let (sure, line) = line.strip_prefix('?').map_or((true, line), |l| (false, l));
            let (line, before) = line.split_once('<').unwrap_or((line, ""));
            let (line, after) = line.split_once('!').unwrap_or((line, ""));
            let (wrong, right) = line.split_once('=').expect("chinh-ta.txt");
            let list = |s: &str| s.split_whitespace().map(key).collect::<Vec<_>>();
            let wrong = list(wrong);
            map.entry(wrong[0].clone()).or_default().push(Pair {
                wrong,
                right: right.split_whitespace().collect(),
                sure,
                not_after: list(before),
                not_before: list(after),
            });
        }
        // cụm dài xét trước
        map.values_mut().for_each(|v| v.sort_by_key(|p| std::cmp::Reverse(p.wrong.len())));
        map
    })
}

/// Viết hoa theo từ gốc.
fn like(from: &str, to: &str) -> String {
    let mut up = from.chars().map(char::is_uppercase);
    let first = up.next().unwrap_or(false);
    let mut rest = up.peekable();
    if first && rest.peek().is_some() && rest.all(|u| u) {
        return to.to_uppercase();
    }
    let mut it = to.chars();
    match it.next() {
        Some(c) if first => c.to_uppercase().chain(it).collect(),
        _ => to.to_string(),
    }
}

/// Luật phụ âm đầu: gh, ngh, k trước i e ê y; g, ng, c trước các nguyên âm khác.
/// Kèm độ chắc: c / k hay do gõ nhầm chữ khác ("cé" là "cố") nên chỉ báo để xem lại.
fn initial(word: &str) -> Option<(String, bool)> {
    let w: Vec<char> = word.chars().collect();
    let low: Vec<_> = w.iter().map(|c| decompose(*c)).collect();
    let base = |i: usize| low.get(i).map_or('\0', |x| x.0);
    let marked = low.iter().any(|x| x.1 != Mark::None || x.2 != Tone::None);
    let plain = |n: usize| low[..n].iter().all(|x| x.1 == Mark::None);
    let front = |c| matches!(c, 'i' | 'e' | 'y');
    let vowel = |c| matches!(c, 'a' | 'e' | 'i' | 'o' | 'u' | 'y');
    let mut out = w.clone();
    match (base(0), base(1), base(2), base(3)) {
        ('n', 'g', 'h', v) if vowel(v) && !front(v) => {
            out.remove(2);
        }
        ('n', 'g', v, _) if front(v) && marked => out.insert(2, if w[1].is_uppercase() { 'H' } else { 'h' }),
        ('g', 'h', v, _) if vowel(v) && !front(v) && marked => {
            out.remove(1);
        }
        // g + i là một âm khác (gì, giêng)
        ('g', 'e', ..) if marked => out.insert(1, if w.iter().all(|c| c.is_uppercase()) { 'H' } else { 'h' }),
        // tên riêng viết K thật (Bắc Kạn, Hồng Kông) nên chỉ xét chữ thường
        ('k', v, ..) if vowel(v) && !front(v) && marked && w[0] == 'k' => out[0] = 'c',
        ('c', v, ..) if front(v) && marked && w[0] == 'c' => out[0] = 'k',
        _ => return None,
    }
    let out: String = out.into_iter().collect();
    (plain(1) && is_vietnamese_syllable(&out)).then_some((out, base(0) != 'c' && base(0) != 'k'))
}

/// Cả hai kiểu đặt dấu. Một danh sách dài lặp đi lặp lại vài trăm từ nên nhớ lại kết quả.
fn places(word: &str) -> Option<(String, String)> {
    type Seen = HashMap<String, Option<(String, String)>>;
    thread_local!(static SEEN: RefCell<Seen> = RefCell::new(HashMap::new()));
    SEEN.with(|m| {
        let mut m = m.borrow_mut();
        if let Some(r) = m.get(word) {
            return r.clone();
        }
        if m.len() >= 4000 {
            m.clear();
        }
        let r = place_tone(word, false).zip(place_tone(word, true));
        m.insert(word.to_string(), r.clone());
        r
    })
}

fn retone(word: &str, style: ToneStyle) -> Option<String> {
    // chỉ có thể đặt sai chỗ khi có thanh và ít nhất hai nguyên âm
    let (mut vowels, mut tone) = (0, false);
    for c in word.chars() {
        let (b, _, t, _) = decompose(c);
        vowels += u32::from(matches!(b, 'a' | 'e' | 'i' | 'o' | 'u' | 'y'));
        tone |= t != Tone::None;
    }
    if !tone || vowels < 2 {
        return None;
    }
    let (old, new) = places(word)?;
    let to = match style {
        ToneStyle::Keep if word == old || word == new => return None,
        ToneStyle::Modern => new,
        _ => old,
    };
    (to != word).then_some(to)
}

struct Word<'a> {
    start: usize,
    text: &'a str,
    key: String,
    /// Chỉ cách từ trước đúng một khoảng trắng.
    joined: bool,
    /// Nằm trong địa chỉ web, email, tên tệp…
    skip: bool,
}

fn words(text: &str) -> Vec<Word<'_>> {
    let mut out: Vec<Word> = Vec::new();
    let mut at = 0;
    for chunk in text.split_inclusive(char::is_whitespace) {
        let skip = ["@", "://", "www.", "\\", "_"].iter().any(|s| chunk.contains(s));
        let mut start = None;
        for (i, c) in chunk.char_indices().chain([(chunk.len(), ' ')]) {
            if c.is_alphanumeric() {
                start.get_or_insert(i);
            } else if let Some(a) = start.take() {
                let (s, e) = (at + a, at + i);
                let joined = out.last().is_some_and(|p| text[p.start + p.text.len()..s] == *" ");
                out.push(Word { start: s, text: &text[s..e], key: key(&text[s..e]), joined, skip });
            }
        }
        at += chunk.len();
    }
    out
}

/// Tìm lỗi trong văn bản Unicode dựng sẵn.
pub fn check(text: &str, style: ToneStyle) -> Vec<Fix> {
    let ws = words(text);
    let mut out = Vec::new();
    let mut i = 0;
    while i < ws.len() {
        let w = &ws[i];
        if w.skip {
            i += 1;
            continue;
        }
        let hit = pairs().get(&w.key).into_iter().flatten().find(|p| {
            let n = p.wrong.len();
            i + n <= ws.len()
                && ws[i + 1..i + n].iter().zip(&p.wrong[1..]).all(|(w, k)| w.joined && !w.skip && w.key == *k)
                && !(w.joined && i > 0 && p.not_after.contains(&ws[i - 1].key))
                && !ws.get(i + n).is_some_and(|x| x.joined && p.not_before.contains(&x.key))
        });
        if let Some(p) = hit {
            let part = &ws[i..i + p.wrong.len()];
            let end = part.last().map_or(0, |x| x.start + x.text.len());
            // từ vốn đã đúng thì giữ nguyên cách viết của người dùng
            let to: Vec<String> = part
                .iter()
                .zip(&p.right)
                .map(|(x, r)| if x.key == key(r) { x.text.to_string() } else { like(x.text, r) })
                .collect();
            out.push(Fix {
                start: w.start,
                end,
                from: text[w.start..end].to_string(),
                to: to.join(" "),
                sure: p.sure,
                tone_only: false,
            });
            i += part.len();
            continue;
        }
        let fixed = initial(w.text);
        let to = match &fixed {
            Some((f, _)) => Some(retone(f, style).unwrap_or_else(|| f.clone())),
            None => retone(w.text, style),
        };
        if let Some(to) = to {
            out.push(Fix {
                start: w.start,
                end: w.start + w.text.len(),
                from: w.text.to_string(),
                to,
                sure: fixed.as_ref().map_or(true, |f| f.1),
                tone_only: fixed.is_none(),
            });
        }
        i += 1;
    }
    out
}

/// Lỗi chắc chắn nằm ngay trước con trỏ, để gợi ý khi đang gõ.
pub fn last(before: &str) -> Option<Fix> {
    if !before.ends_with(char::is_alphanumeric) {
        return None;
    }
    // vài từ cuối là đủ
    let from =
        before.char_indices().rev().filter(|(_, c)| c.is_whitespace()).nth(4).map_or(0, |(i, c)| i + c.len_utf8());
    let mut f = check(&before[from..], ToneStyle::Keep).pop()?;
    f.start += from;
    f.end += from;
    let waiting = pairs()
        .get(&key(f.from.split(' ').next()?))
        .into_iter()
        .flatten()
        .any(|p| !p.not_before.is_empty() && p.wrong.len() == f.from.split(' ').count());
    (f.end == before.len() && f.sure && !f.tone_only && !waiting).then_some(f)
}
