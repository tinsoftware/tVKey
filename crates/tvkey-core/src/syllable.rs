//! Cấu trúc âm tiết tiếng Việt: phụ âm đầu + vần + dấu thanh.

use crate::chars::{compose, decompose, is_vowel, Mark, Tone};

/// Một chữ cái đang gõ (chưa kèm dấu thanh – thanh thuộc về cả âm tiết).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) struct Letter {
    pub base: char,
    pub mark: Mark,
    pub upper: bool,
    /// Dấu do lõi tự thêm (ư + o → ươ); người dùng gõ lại đúng phím dấu thì không coi là huỷ.
    pub auto: bool,
    /// ư sinh ra từ một phím w đứng riêng; huỷ thì trả về chữ w.
    pub from_w: bool,
}

const INITIALS: [&str; 28] = [
    "", "b", "c", "ch", "d", "đ", "g", "gh", "gi", "h", "k", "kh", "l", "m", "n", "ng", "ngh", "nh", "p", "ph", "qu",
    "r", "s", "t", "th", "tr", "v", "x",
];
/// Phụ âm đầu ngoài chính tả chuẩn (zô, dzậy, fải, jờ, wá) – bật bằng tuỳ chọn.
const INITIALS_SLANG: [&str; 6] = ["z", "dz", "f", "j", "w", "q"];

/// Mọi vần đúng chính tả, chưa kèm dấu thanh.
const RHYMES: &str = "a ac ach ai am an ang anh ao ap at au ay \
ăc ăk ăm ăn ăng ăp ăt âc âm ân âng âp ât âu ây \
e ec em en eng eo ep et ê êch êm ên ênh êp êt êu \
i ia ich im in inh ip it iu iêc iêm iên iêng iêp iêt iêu yêm yên yêng yêt yêu \
o oc oi om on ong op ot oong ooc oa oac oach oai oam oan oang oanh oao oap oat oay \
oăc oăm oăn oăng oăt oe oen oem oeo oet ô ôc ôi ôm ôn ông ôp ôt ôông ơ ơi ơm ơn ơp ơt \
u ua uc ui um un ung up ut uân uâng uât uây uê uêch uênh uên uêt uêu uơ uy uya uych uynh uyt uyp uyu uyn uyên uyêt \
uôc uôi uôm uôn uông uôt ư ưa ưc ưi ưm ưn ưng ưt ưu ươc ươi ươm ươn ương ươp ươt ươu y";
/// Vần chỉ có sau "qu" (uy, uych… đã tính u vào phụ âm đầu).
const RHYMES_QU: &str = "ych ynh yt yp yu yn ya";

/// Âm tiết trong tên địa phương Tây Nguyên (lấy từ danh mục hành chính) và vài từ mượn: khớp đúng cả chữ lẫn thanh.
/// Bỏ những tiếng trùng cách gõ một từ tiếng Anh ("rốk" = rooks).
const SPECIAL: &str =
    "krông đak búk jút ngọk prông plông klông drông drăng drăm drắk đrắk djrăng dliê đliê jơ pơng păh \
pưh păl pốk pék púk tẻh đal bhăng blà blô khăl khươl nuôl knuếc knốp krái krêl kriêng krăng pnôn hrú đôla căngtin";

fn special(ls: &[Letter], tone: Tone, loose: bool) -> bool {
    SPECIAL.split_ascii_whitespace().any(|w| {
        let want = w.chars().map(|c| decompose(c).2).find(|t| *t != Tone::None).unwrap_or(Tone::None);
        (tone == want || (loose && tone == Tone::None)) && match_str(ls, w, loose, loose)
    })
}

fn letter_eq(l: &Letter, want: char, loose: bool) -> bool {
    let (b, m, _, _) = decompose(want);
    l.base == b && (l.mark == m || (loose && l.mark == Mark::None))
}

fn match_str(ls: &[Letter], want: &str, loose: bool, prefix: bool) -> bool {
    let mut it = want.chars();
    for l in ls {
        match it.next() {
            Some(c) if letter_eq(l, c, loose) => {}
            _ => return false,
        }
    }
    prefix || it.next().is_none()
}

fn rhymes(qu: bool) -> impl Iterator<Item = &'static str> {
    RHYMES.split_ascii_whitespace().chain(RHYMES_QU.split_ascii_whitespace().filter(move |_| qu))
}

/// c, ch, p, t (và k) cuối chỉ đi với thanh sắc hoặc nặng.
fn stop_final(ls: &[Letter]) -> bool {
    match ls {
        [.., x, y] if y.base == 'h' => x.base == 'c',
        [.., y] => matches!(y.base, 'c' | 'p' | 't'),
        _ => false,
    }
}

fn initial_ok(ini: &[Letter], rest: &[Letter], slang: bool) -> bool {
    let std = INITIALS.iter().any(|s| match_str(ini, s, false, false));
    let ok = std || (slang && INITIALS_SLANG.iter().any(|s| match_str(ini, s, false, false)));
    // c không đứng trước i, e, ê, y (dùng k)
    let c_before_front =
        ini.len() == 1 && ini[0].base == 'c' && rest.first().is_some_and(|l| matches!(l.base, 'i' | 'e' | 'y'));
    ok && !c_before_front
}

/// Có thể là (phần đầu của) một âm tiết tiếng Việt: chữ chưa có dấu phụ coi như dấu còn gõ sau.
pub(crate) fn plausible(ls: &[Letter], tone: Tone, slang: bool) -> bool {
    check(ls, tone, slang, true)
}

/// Đúng hẳn một âm tiết tiếng Việt.
pub(crate) fn valid(ls: &[Letter], tone: Tone, slang: bool) -> bool {
    check(ls, tone, slang, false)
}

fn check(ls: &[Letter], tone: Tone, slang: bool, loose: bool) -> bool {
    common(ls, tone, slang, loose) || (!ls.is_empty() && special(ls, tone, loose))
}

fn common(ls: &[Letter], tone: Tone, slang: bool, loose: bool) -> bool {
    (0..=ls.len().min(3)).any(|n| {
        let (ini, rest) = ls.split_at(n);
        if rest.is_empty() {
            return false;
        }
        let qu = n == 2 && ini[0].base == 'q';
        if !initial_ok(ini, rest, slang) || !rhymes(qu).any(|r| match_str(rest, r, loose, loose)) {
            return false;
        }
        if stop_final(rest) {
            if loose {
                matches!(tone, Tone::None | Tone::Acute | Tone::Dot)
            } else {
                matches!(tone, Tone::Acute | Tone::Dot)
            }
        } else {
            true
        }
    })
}

/// Vùng nguyên âm [đầu, cuối) của âm tiết, đã bỏ u của "qu" và i của "gi" + nguyên âm.
pub(crate) fn vowel_run(ls: &[Letter]) -> (usize, usize) {
    let mut a = ls.iter().position(|l| is_vowel(l.base)).unwrap_or(ls.len());
    let next_is_vowel = ls.get(a + 1).is_some_and(|l| is_vowel(l.base));
    if next_is_vowel && a > 0 {
        let p = ls[a - 1].base;
        let glide_u = p == 'q' && ls[a].base == 'u' && ls[a].mark == Mark::None;
        // giê… đọc là g + iê nhưng dấu vẫn nằm ở ê nên bỏ i luôn không ảnh hưởng
        let glide_i = a == 1 && p == 'g' && ls[a].base == 'i';
        if glide_u || glide_i {
            a += 1;
        }
    }
    let b = ls[a..].iter().position(|l| !is_vowel(l.base)).map_or(ls.len(), |n| a + n);
    (a, b)
}

/// Vị trí đặt dấu thanh. `modern`: hoà, thuý; ngược lại: hòa, thúy.
pub(crate) fn tone_index(ls: &[Letter], modern: bool) -> Option<usize> {
    let (a, b) = vowel_run(ls);
    if a == b {
        return None;
    }
    if let Some(i) = (a..b).rev().find(|&i| ls[i].mark != Mark::None) {
        return Some(i);
    }
    let n = b - a;
    let has_final = b < ls.len();
    Some(match n {
        1 => a,
        _ if has_final => b - 1,
        2 => {
            let glide = matches!((ls[a].base, ls[a + 1].base), ('o', 'a') | ('o', 'e') | ('u', 'y'));
            a + usize::from(glide && modern)
        }
        _ => a + 1,
    })
}

/// Kiểm tra một từ viết sẵn (dựng sẵn) có đúng cấu trúc âm tiết tiếng Việt không.
pub fn is_vietnamese_syllable(word: &str) -> bool {
    let mut ls = alloc::vec::Vec::new();
    let mut tone = Tone::None;
    for c in word.chars() {
        let (base, mark, t, upper) = decompose(c);
        if t != Tone::None {
            if tone != Tone::None {
                return false;
            }
            tone = t;
        }
        ls.push(Letter { base, mark, upper, auto: false, from_w: false });
    }
    // không dấu thanh vẫn chấp nhận âm tiết tắc ("cac") – chữ đang viết không dấu
    valid(&ls, tone, false) || (tone == Tone::None && valid(&ls, Tone::Acute, false))
}

/// Đặt lại dấu thanh đúng chỗ: "qúa" → "quá", "hòan" → "hoàn". `modern`: hoà, thuý; ngược lại: hòa, thúy.
/// None nếu không phải một âm tiết tiếng Việt.
pub fn place_tone(word: &str, modern: bool) -> Option<alloc::string::String> {
    if !is_vietnamese_syllable(word) {
        return None;
    }
    let (mut ls, mut tone) = (alloc::vec::Vec::new(), Tone::None);
    for c in word.chars() {
        let (base, mark, t, upper) = decompose(c);
        if t != Tone::None {
            tone = t;
        }
        ls.push(Letter { base, mark, upper, auto: false, from_w: false });
    }
    let at = tone_index(&ls, modern);
    let put =
        |(i, l): (usize, &Letter)| compose(l.base, l.mark, if Some(i) == at { tone } else { Tone::None }, l.upper);
    Some(ls.iter().enumerate().map(put).collect())
}
