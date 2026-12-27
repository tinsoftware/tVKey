//! Gợi ý "gõ ra kết quả" cho phần chữ ngay trước con trỏ.

use tvkey_core::{nfc, strip_marks};

use crate::address::{self, Outcome};
use crate::lunar::{describe, from_solar, to_solar, Date, LunarDate, YEARS};
use crate::{money, spell};

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Suggestion {
    /// Số ký tự Unicode trước con trỏ sẽ bị thay.
    pub delete: usize,
    pub insert: String,
    /// Dòng giải thích ngắn, có thể rỗng.
    pub note: String,
}

/// Cụm dài nhất được xét ("hai ba tháng chạp nhuận năm 2027").
const MAX_WORDS: usize = 8;
const MAX_ADDRESSES: usize = 4;

/// `before`: chữ của dòng hiện tại, tới con trỏ. `today`: để hiểu "hôm nay" và ngày thiếu năm.
pub fn suggest(before: &str, today: Date) -> Vec<Suggestion> {
    let chars = before.chars().count();
    if before.ends_with(char::is_whitespace) || before.is_empty() {
        return Vec::new();
    }
    // Vị trí bắt đầu của các từ cuối, cụm dài xét trước.
    let mut starts: Vec<usize> = before
        .char_indices()
        .filter(|&(i, c)| !c.is_whitespace() && (i == 0 || before[..i].ends_with(char::is_whitespace)))
        .map(|(i, _)| i)
        .collect();
    if let Some(list) = address_phrase(before, chars) {
        return list;
    }
    let skip = starts.len().saturating_sub(MAX_WORDS);
    starts.drain(..skip);

    for &i in &starts {
        if let Some((insert, note)) = lunar_phrase(&before[i..], today) {
            return vec![Suggestion { delete: chars - before[..i].chars().count(), insert, note }];
        }
    }
    for &i in starts.iter().rev().take(2).collect::<Vec<_>>().into_iter().rev() {
        let tail = &before[i..];
        let Some(a) = money::parse(tail) else { continue };
        if half_typed(tail) {
            continue;
        }
        // Số trần ngắn (năm, số lượng) thì không làm phiền.
        if !(a.explicit || a.value >= 100_000) || a.value < 1000 {
            continue;
        }
        let Some(text) = money::dong(a.value) else { continue };
        let delete = tail.chars().count();
        return vec![
            Suggestion { delete, insert: format!("{} đồng ({text})", money::grouped(a.value)), note: String::new() },
            Suggestion { delete, insert: text, note: String::new() },
        ];
    }
    if let Some(f) = spell::last(before) {
        let delete = before[f.start..].chars().count();
        return vec![Suggestion { delete, insert: f.to, note: "chính tả".into() }];
    }
    Vec::new()
}

/// "3 k", "2 tr", "5 tỉ": rất có thể đang gõ dở "3 kết quả", "2 trường hợp", "5 tỉnh". Viết liền (3k) thì chắc là tiền.
fn half_typed(tail: &str) -> bool {
    let s = strip_marks(tail).to_lowercase();
    match s.split_whitespace().collect::<Vec<_>>().as_slice() {
        [_, "k" | "tr" | "ti"] => true,
        [n, "d"] => !n.contains(['.', ',']) && n.len() < 6,
        _ => false,
    }
}

/// Địa chỉ cũ vừa gõ xong → địa chỉ mới. Chỉ khi tên khớp hẳn, để không làm phiền giữa câu.
fn address_phrase(before: &str, chars: usize) -> Option<Vec<Suggestion>> {
    // địa chỉ ngắn nhất có ích cũng có hai cấp
    if chars < 8 {
        return None;
    }
    let Outcome::Found { start, choices, exact: true } = address::parse(before) else { return None };
    let delete = chars - before[..start].chars().count();
    // dấu câu đứng sau địa chỉ không thuộc về địa chỉ: "(P. Bến Nghé, Q.1)."
    let end = before.trim_end_matches(|c: char| !c.is_alphanumeric()).len();
    let several = choices.len() > 1;
    let list = choices.into_iter().take(MAX_ADDRESSES).map(|c| Suggestion {
        delete,
        insert: c.new + &before[end..],
        note: if several {
            "phường, xã cũ bị chia: chọn theo vị trí nhà".into()
        } else {
            "địa chỉ mới từ 01/07/2025".into()
        },
    });
    Some(list.collect())
}

fn long(d: Date) -> String {
    format!("{}, {:02}/{:02}/{}", d.weekday(), d.day, d.month, d.year)
}

fn numbers(s: &str) -> Option<Vec<i32>> {
    s.split(['/', '-', '.']).map(|p| if p.len() <= 4 { p.parse().ok() } else { None }).collect()
}

fn lunar_phrase(text: &str, today: Date) -> Option<(String, String)> {
    let s = strip_marks(&nfc(text)).to_lowercase();
    let mut w: Vec<&str> = s.split_whitespace().collect();

    // Dương → âm: "hôm nay âm", "âm 20/2/2027"
    let to_lunar = |d: Date| Some((describe(from_solar(d)?), long(d)));
    match w.as_slice() {
        ["hom", "nay", "am"] | ["hom", "nay", "am", "lich"] | ["am", "lich", "hom", "nay"] => return to_lunar(today),
        ["am", d] | ["am", "lich", d] => {
            return match numbers(d)?.as_slice() {
                [d, m] => to_lunar(Date::new(*d, *m, today.year)?),
                [d, m, y] => to_lunar(Date::new(*d, *m, *y)?),
                _ => None,
            }
        }
        _ => {}
    }

    // Âm → dương
    let marked = w.last() == Some(&"am") || w.ends_with(&["am", "lich"]);
    if w.last() == Some(&"lich") {
        w.pop();
    }
    if w.last() == Some(&"am") {
        w.pop();
    }
    if let (true, [d]) = (marked, w.as_slice()) {
        return match numbers(d)?.as_slice() {
            [d, m] => solar(*d, *m, false, None, today),
            [d, m, y] => solar(*d, *m, false, Some(*y), today),
            _ => None,
        };
    }
    let mut year = None;
    if let Some(y) = w.last().and_then(|y| y.parse::<i32>().ok()).filter(|y| YEARS.contains(y)) {
        year = Some(y);
        w.pop();
        if w.last() == Some(&"nam") {
            w.pop();
        }
    }
    if w == ["giao", "thua"] {
        // Giao thừa năm Y: đêm trước mùng 1 Tết năm Y.
        let (day, note) = tet(year, today)?;
        return Some((long(Date::from_jdn(day.jdn() - 1)), format!("đêm trước {note}")));
    }
    if w == ["tet"] || w == ["mung", "1", "tet"] {
        let (day, note) = tet(year, today)?;
        // "tết" trần xuất hiện quá thường trong câu – chỉ gợi ý khi có năm hoặc "mùng 1".
        return (year.is_some() || w.len() > 1).then(|| (long(day), note));
    }
    let leap = w.last() == Some(&"nhuan");
    if leap {
        w.pop();
    }
    let (day, rest) = match w.as_slice() {
        ["ram", rest @ ..] => (15, rest),
        ["mung" | "mong", d, rest @ ..] => (small(d).filter(|d| *d <= 10)?, rest),
        // "23 tháng 3" là ngày dương thường ngày: cần tháng chạp / giêng hoặc chữ "âm".
        [d, rest @ ..] => {
            let clear = marked || matches!(rest, ["thang", "chap" | "gieng"]);
            (small(d).filter(|_| clear)?, rest)
        }
        _ => return None,
    };
    let month = match rest {
        ["thang", "gieng"] => 1,
        ["thang", "chap"] => 12,
        ["thang", m] => small(m).filter(|m| *m <= 12)?,
        _ => return None,
    };
    solar(day, month, leap, year, today)
}

fn small(s: &str) -> Option<i32> {
    const NAMES: [&str; 11] = ["", "mot", "hai", "ba", "tu", "nam", "sau", "bay", "tam", "chin", "muoi"];
    s.parse().ok().or_else(|| NAMES.iter().position(|n| *n == s).map(|i| i as i32)).filter(|n| (1..=30).contains(n))
}

fn tet(year: Option<i32>, today: Date) -> Option<(Date, String)> {
    let at = |y| to_solar(LunarDate { day: 1, month: 1, year: y, leap: false });
    let y = match year {
        Some(y) => y,
        None if at(today.year)?.jdn() >= today.jdn() => today.year,
        None => today.year + 1,
    };
    Some((at(y)?, format!("mùng 1 Tết {}", year_name_of(y))))
}

fn year_name_of(y: i32) -> String {
    crate::lunar::year_name(y)
}

/// Thiếu năm: lấy lần gần nhất tính từ hôm nay.
fn solar(day: i32, month: i32, leap: bool, year: Option<i32>, today: Date) -> Option<(String, String)> {
    let at = |year| to_solar(LunarDate { day, month, year, leap }).map(|d| (d, year));
    let (d, y) = match year {
        Some(y) => at(y)?,
        None => (today.year - 1..=today.year + 3).filter_map(at).find(|(d, _)| d.jdn() >= today.jdn())?,
    };
    Some((long(d), describe(LunarDate { day, month, year: y, leap })))
}
