//! Máy gõ: nhận từng phím, trả về phần cần sửa ở cuối văn bản.

use alloc::collections::BTreeMap;
use alloc::string::{String, ToString};
use alloc::vec::Vec;

use crate::chars::{compose, decompose, nfd, Mark, Tone};
use crate::method::{Action, Method};
use crate::syllable::{plausible, tone_index, valid, vowel_run, Letter};

/// Từ dài hơn mức này chắc chắn không phải tiếng Việt – ngừng xử lý để giữ tốc độ.
const MAX_WORD: usize = 32;

/// Việc ứng dụng phải làm sau một phím, theo thứ tự: xoá `delete` ký tự trước con trỏ, chèn `insert`,
/// rồi nếu `pass` thì để phím vừa gõ đi tiếp như bình thường.
#[derive(Clone, PartialEq, Eq, Debug, Default)]
pub struct Edit {
    /// Số ký tự Unicode (không phải byte) cần xoá.
    pub delete: usize,
    pub insert: String,
    pub pass: bool,
}

#[derive(Clone, PartialEq, Eq, Debug)]
pub struct Options {
    pub method: Method,
    /// true: hoà, thuý. false: hòa, thúy.
    pub modern_tone: bool,
    /// Chỉ thêm dấu khi kết quả còn có thể là âm tiết tiếng Việt.
    pub spell_check: bool,
    /// Hết từ mà không đúng tiếng Việt thì trả lại đúng các phím đã gõ (cần `spell_check`).
    pub restore_invalid: bool,
    /// Cho gõ dấu ở bất kỳ đâu trong từ, không cần ngay sau chữ cái.
    pub free_marking: bool,
    /// Chấp nhận phụ âm đầu z, dz, f, j, w (zậy, dzô, fải…).
    pub slang_initials: bool,
    /// Xuất Unicode tổ hợp thay vì dựng sẵn.
    pub decomposed: bool,
    /// Bật gõ tắt.
    pub macros: bool,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            method: Method::Telex,
            modern_tone: false,
            spell_check: true,
            restore_invalid: true,
            free_marking: true,
            slang_initials: false,
            decomposed: false,
            macros: true,
        }
    }
}

#[derive(Clone, Default)]
struct Word {
    letters: Vec<Letter>,
    tone: Tone,
    /// Các phím đã gõ, đúng thứ tự – để khôi phục.
    raw: String,
    /// Người dùng đã huỷ dấu (gõ đúp phím dấu) → phần còn lại của từ giữ nguyên.
    lock_mark: bool,
    lock_tone: bool,
    /// Từ nạp từ văn bản có sẵn → không bao giờ khôi phục.
    loaded: bool,
}

enum Step {
    /// Không áp dụng được: coi như phím thường.
    No,
    Done,
    /// Vừa huỷ dấu: thêm chính phím đó vào từ.
    Undo,
}

#[derive(Default)]
pub struct Engine {
    pub options: Options,
    macros: BTreeMap<String, String>,
    word: Word,
    /// Chữ của từ hiện tại đang nằm trong ứng dụng.
    shown: String,
    /// Từ vừa kết thúc – để xoá dấu cách là sửa tiếp được.
    previous: Option<(Word, String)>,
    /// Dấu câu đứng sát trước từ – cho gõ tắt kiểu ";date".
    prefix: Option<char>,
    literal_next: bool,
}

impl Engine {
    pub fn new(options: Options) -> Self {
        Self { options, ..Self::default() }
    }

    /// Chữ của từ đang gõ (dùng cho nền tảng hiển thị vùng soạn thảo riêng).
    pub fn word(&self) -> &str {
        &self.shown
    }

    /// Quên từ đang gõ: gọi khi con trỏ di chuyển, đổi ô nhập, đổi ứng dụng, bấm chuột.
    pub fn reset(&mut self) {
        self.word = Word::default();
        self.shown.clear();
        self.previous = None;
        self.prefix = None;
        self.literal_next = false;
    }

    /// Thêm hoặc thay một mục gõ tắt.
    pub fn set_macro(&mut self, key: &str, text: &str) {
        if !key.is_empty() {
            self.macros.insert(key.to_string(), text.to_string());
        }
    }

    pub fn clear_macros(&mut self) {
        self.macros.clear();
    }

    /// Nạp từ có sẵn ngay trước con trỏ để thêm / đổi dấu. Trả về false nếu không phải một từ.
    pub fn load_word(&mut self, text: &str) -> bool {
        self.reset();
        let text = crate::chars::nfc(text);
        let mut w = Word { loaded: true, ..Word::default() };
        for c in text.chars() {
            let (base, mark, tone, upper) = decompose(c);
            if !base.is_ascii_alphabetic()
                || w.letters.len() >= MAX_WORD
                || (tone != Tone::None && w.tone != Tone::None)
            {
                return false;
            }
            if tone != Tone::None {
                w.tone = tone;
            }
            w.letters.push(Letter { base, mark, upper, auto: false, from_w: false });
        }
        if w.letters.is_empty() {
            return false;
        }
        self.word = w;
        self.word.raw = self.canonical_keys();
        // Giữ đúng chữ đang có trong ứng dụng, kể cả khi đặt dấu khác kiểu đã chọn.
        self.shown = if self.options.decomposed { nfd(&text) } else { text };
        true
    }

    /// Xử lý một phím ký tự (chữ, số, dấu câu, khoảng trắng, xuống dòng).
    pub fn key(&mut self, c: char) -> Edit {
        self.previous = None;
        if core::mem::take(&mut self.literal_next) {
            return if c.is_ascii_alphabetic() { self.append(c, c) } else { self.finish(c, false) };
        }
        if self.word.letters.len() < MAX_WORD {
            if let Some(action) = self.options.method.action(c.to_ascii_lowercase()) {
                match self.act(action, c) {
                    Step::Done => {
                        self.word.raw.push(c);
                        return self.sync(c);
                    }
                    Step::Undo => return self.append(c, c),
                    Step::No => {}
                }
            }
        }
        // Sau khi huỷ dấu kiểu VNI ("a11" → "a1"), các số tiếp theo vẫn thuộc về từ.
        let digit_in_word = c.is_ascii_digit() && self.word.lock_mark && !self.word.letters.is_empty();
        if c.is_ascii_alphabetic() || digit_in_word {
            self.append(c, c)
        } else {
            self.finish(c, true)
        }
    }

    /// Xử lý phím xoá lùi. `pass` = true: để ứng dụng tự xoá một ký tự.
    pub fn backspace(&mut self) -> Edit {
        self.literal_next = false;
        if self.word.letters.is_empty() {
            let back = self.previous.take();
            self.reset();
            if let Some((w, shown)) = back {
                self.word = w;
                self.shown = shown;
            }
            return Edit { pass: true, ..Edit::default() };
        }
        let before = self.shown.clone();
        let changed = before != self.word.raw;
        let tone_at = tone_index(&self.word.letters, self.options.modern_tone);
        self.word.letters.pop();
        let (a, b) = vowel_run(&self.word.letters);
        // Xoá mất chữ đang mang dấu thanh (hoặc hết nguyên âm) thì dấu thanh mất theo.
        if a == b || tone_at == Some(self.word.letters.len()) {
            self.word.tone = Tone::None;
        }
        if self.word.letters.is_empty() {
            self.word = Word::default();
        } else if changed {
            self.word.raw = self.canonical_keys();
        } else {
            self.word.raw.pop();
        }
        let mut e = self.sync('\0');
        // Xoá đúng một ký tự cuối thì nhường ứng dụng (tự nhiên hơn, giữ được hoàn tác).
        if e.delete == 1 && e.insert.is_empty() {
            e = Edit { pass: true, ..Edit::default() };
        }
        e
    }

    // ---------------------------------------------------------------- từ đang gõ

    fn append(&mut self, c: char, raw: char) -> Edit {
        self.word.letters.push(Letter {
            base: c.to_ascii_lowercase(),
            mark: Mark::None,
            upper: c.is_ascii_uppercase(),
            auto: false,
            from_w: false,
        });
        self.word.raw.push(raw);
        if !self.word.lock_mark {
            self.fix_uo();
        }
        self.sync(c)
    }

    /// "ưo" và "uơ" + chữ khác không tồn tại trong tiếng Việt → tự thành "ươ".
    fn fix_uo(&mut self) {
        let ls = &mut self.word.letters;
        let (a, b) = vowel_run(ls);
        let n = ls.len();
        for i in a..b.saturating_sub(1) {
            if ls[i].base != 'u' || ls[i + 1].base != 'o' {
                continue;
            }
            match (ls[i].mark, ls[i + 1].mark) {
                (Mark::Horn, Mark::None) if i + 2 == n => {
                    ls[i + 1].mark = Mark::Horn;
                    ls[i + 1].auto = true;
                }
                (Mark::None, Mark::Horn) if i + 2 < n => ls[i].mark = Mark::Horn,
                _ => {}
            }
        }
    }

    fn act(&mut self, action: Action, key: char) -> Step {
        match action {
            Action::Tone(t) => self.act_tone(t),
            Action::ClearTone => {
                if self.word.lock_tone || self.word.tone == Tone::None {
                    return Step::No;
                }
                self.word.tone = Tone::None;
                Step::Done
            }
            Action::Stroke => self.act_stroke(),
            Action::Circ(only) => self.act_mark(only, |b| matches!(b, 'a' | 'e' | 'o').then_some(Mark::Circ)),
            Action::Breve => self.act_mark(None, |b| (b == 'a').then_some(Mark::Breve)),
            Action::Horn => self.act_horn(|b| matches!(b, 'o' | 'u').then_some(Mark::Horn)),
            Action::W(alone) => {
                let r = self.act_horn(|b| match b {
                    'a' => Some(Mark::Breve),
                    'o' | 'u' => Some(Mark::Horn),
                    _ => None,
                });
                if matches!(r, Step::No) && alone {
                    self.act_lone_w(key)
                } else {
                    r
                }
            }
            Action::Literal => {
                self.literal_next = true;
                // Phím thoát không thuộc về từ.
                self.word.raw.pop();
                Step::Done
            }
        }
    }

    fn fits(&self, letters: &[Letter], tone: Tone) -> bool {
        plausible(letters, tone, self.options.slang_initials)
    }

    fn act_tone(&mut self, t: Tone) -> Step {
        let (a, b) = vowel_run(&self.word.letters);
        if self.word.lock_tone || a == b {
            return Step::No;
        }
        if self.word.tone == t {
            if self.options.spell_check && !self.fits(&self.word.letters, t) {
                return Step::No;
            }
            self.word.tone = Tone::None;
            self.word.lock_mark = true;
            self.word.lock_tone = true;
            return Step::Undo;
        }
        if self.options.spell_check && !self.fits(&self.word.letters, t) {
            return Step::No;
        }
        self.word.tone = t;
        Step::Done
    }

    fn act_stroke(&mut self) -> Step {
        let n = self.word.letters.len();
        let Some(first) = self.word.letters.first().copied() else {
            return Step::No;
        };
        if self.word.lock_mark || first.base != 'd' {
            return Step::No;
        }
        if first.mark == Mark::Stroke {
            self.word.letters[0].mark = Mark::None;
            self.word.lock_mark = true;
            self.word.lock_tone = true;
            return Step::Undo;
        }
        if n > 1 {
            let (a, b) = vowel_run(&self.word.letters);
            let mut ls = self.word.letters.clone();
            ls[0].mark = Mark::Stroke;
            if !self.options.free_marking || a == b || (self.options.spell_check && !self.fits(&ls, self.word.tone)) {
                return Step::No;
            }
        }
        self.word.letters[0].mark = Mark::Stroke;
        Step::Done
    }

    /// Đặt dấu phụ cho chữ thứ i trên bản sao; mũ trên o / a kéo theo bỏ móc của ư đứng trước (ươ → uô).
    fn with_mark(&self, i: usize, m: Mark) -> Vec<Letter> {
        let mut ls = self.word.letters.clone();
        ls[i].mark = m;
        ls[i].auto = false;
        if m == Mark::Circ && i > 0 && ls[i - 1].base == 'u' && ls[i - 1].mark == Mark::Horn {
            ls[i - 1].mark = Mark::None;
        }
        ls
    }

    fn act_mark(&mut self, only: Option<char>, want: impl Fn(char) -> Option<Mark>) -> Step {
        self.mark_run(
            |b| {
                if only.is_some_and(|o| o != b) {
                    None
                } else {
                    want(b)
                }
            },
            true,
        )
    }

    fn act_horn(&mut self, want: impl Fn(char) -> Option<Mark>) -> Step {
        if self.word.lock_mark {
            return Step::No;
        }
        let (a, b) = vowel_run(&self.word.letters);
        let n = self.word.letters.len();
        let pair = (a..b.saturating_sub(1))
            .find(|&i| self.word.letters[i].base == 'u' && self.word.letters[i + 1].base == 'o');
        let Some(i) = pair else {
            return self.mark_run(want, false);
        };
        if !self.options.free_marking && i + 2 != n {
            return Step::No;
        }
        let (u, o) = (self.word.letters[i], self.word.letters[i + 1]);
        if u.mark == Mark::Horn && o.mark == Mark::Horn {
            if o.auto {
                // "uwow": chữ w thứ hai xác nhận dấu lõi đã tự thêm.
                self.word.letters[i + 1].auto = false;
                return Step::Done;
            }
            return self.undo(|b| matches!(b, 'u' | 'o').then_some(Mark::Horn));
        }
        let mut ls = self.word.letters.clone();
        ls[i + 1].mark = Mark::Horn;
        // huơ, thuở, khuơ: chỉ o có móc, trừ khi còn chữ phía sau.
        let initial: String = ls[..a].iter().map(|l| l.base).collect();
        let only_o = i + 2 == n && o.mark != Mark::Horn && matches!(initial.as_str(), "h" | "th" | "kh");
        ls[i].mark = if only_o { Mark::None } else { Mark::Horn };
        if self.options.spell_check && !self.fits(&ls, self.word.tone) {
            return Step::No;
        }
        self.word.letters = ls;
        Step::Done
    }

    fn mark_run(&mut self, want: impl Fn(char) -> Option<Mark>, from_end: bool) -> Step {
        if self.word.lock_mark {
            return Step::No;
        }
        let n = self.word.letters.len();
        let (a, b) = vowel_run(&self.word.letters);
        let mut idx: Vec<usize> = (a..b).collect();
        if from_end {
            idx.reverse();
        }
        idx.retain(|&i| self.options.free_marking || i + 1 == n);
        let mut fallback = None;
        for i in idx {
            let Some(m) = want(self.word.letters[i].base) else {
                continue;
            };
            if self.word.letters[i].mark == m {
                continue;
            }
            let ls = self.with_mark(i, m);
            if self.fits(&ls, self.word.tone) {
                self.word.letters = ls;
                return Step::Done;
            }
            fallback.get_or_insert(ls);
        }
        match self.undo(&want) {
            Step::No => {}
            done => return done,
        }
        match fallback {
            Some(ls) if !self.options.spell_check => {
                self.word.letters = ls;
                Step::Done
            }
            _ => Step::No,
        }
    }

    /// Gõ lại phím dấu đã có → bỏ dấu và trả lại chữ của phím đó.
    fn undo(&mut self, want: impl Fn(char) -> Option<Mark>) -> Step {
        // Từ đã không còn là tiếng Việt ("windo" + w) thì đây là chữ thường, không phải ý muốn huỷ dấu.
        if self.options.spell_check && !self.fits(&self.word.letters, self.word.tone) {
            return Step::No;
        }
        let last = self.word.letters.len().wrapping_sub(1);
        let mut hit = None;
        for (i, l) in self.word.letters.iter_mut().enumerate() {
            if l.mark != Mark::None && want(l.base) == Some(l.mark) {
                l.mark = Mark::None;
                hit = Some((*l, i));
                if l.from_w {
                    l.base = 'w';
                }
            }
        }
        let Some((l, at)) = hit else { return Step::No };
        self.word.lock_mark = true;
        // "ooo" → "oo": vẫn cho bỏ dấu thanh vì có vần oong, ooc (xoong, coóc).
        self.word.lock_tone = !(l.base == 'o' && want('o') == Some(Mark::Circ));
        if l.from_w && at == last {
            Step::Done
        } else {
            Step::Undo
        }
    }

    fn act_lone_w(&mut self, key: char) -> Step {
        let (a, b) = vowel_run(&self.word.letters);
        if self.word.lock_mark || a != b {
            return Step::No;
        }
        let mut ls = self.word.letters.clone();
        ls.push(Letter { base: 'u', mark: Mark::Horn, upper: key.is_ascii_uppercase(), auto: false, from_w: true });
        if self.options.spell_check && !self.fits(&ls, Tone::None) {
            return Step::No;
        }
        self.word.letters = ls;
        Step::Done
    }

    // ---------------------------------------------------------------- xuất chữ

    fn render(&self) -> String {
        let at = tone_index(&self.word.letters, self.options.modern_tone);
        let s: String = self
            .word
            .letters
            .iter()
            .enumerate()
            .map(|(i, l)| compose(l.base, l.mark, if at == Some(i) { self.word.tone } else { Tone::None }, l.upper))
            .collect();
        if self.options.decomposed {
            nfd(&s)
        } else {
            s
        }
    }

    fn canonical_keys(&self) -> String {
        let m = self.options.method;
        let cased = |c: char, up: bool| if up { c.to_ascii_uppercase() } else { c };
        let mut s = String::new();
        for l in &self.word.letters {
            s.push(cased(l.base, l.upper));
            s.extend(m.mark_key(l.base, l.mark).map(|k| cased(k, l.upper)));
        }
        s.extend(m.tone_key(self.word.tone));
        s
    }

    /// So chữ mới với chữ đang hiện, trả về phần khác nhau.
    fn sync(&mut self, key: char) -> Edit {
        let new = self.render();
        let e = diff(&self.shown, &new, key);
        self.shown = new;
        e
    }

    /// Kết thúc từ bằng phím `c` (khoảng trắng, dấu câu…): gõ tắt, khôi phục nếu sai, rồi để `c` đi tiếp.
    fn finish(&mut self, c: char, may_change: bool) -> Edit {
        let prefix = self.prefix.take();
        let mut edit = Edit { pass: true, ..Edit::default() };
        let mut word = core::mem::take(&mut self.word);
        let mut shown = core::mem::take(&mut self.shown);
        if !word.letters.is_empty() && may_change {
            if let Some((with_prefix, text)) = self.find_macro(prefix, &word.raw, &shown) {
                edit.delete = shown.chars().count() + usize::from(with_prefix);
                edit.insert = if self.options.decomposed { nfd(&text) } else { text };
                self.previous = None;
                return edit;
            }
            if self.should_restore(&word, &shown) {
                edit = diff(&shown, &word.raw, '\0');
                edit.pass = true;
                shown = word.raw.clone();
                word.letters = shown
                    .chars()
                    .map(|c| Letter {
                        base: c.to_ascii_lowercase(),
                        mark: Mark::None,
                        upper: c.is_ascii_uppercase(),
                        auto: false,
                        from_w: false,
                    })
                    .collect();
                word.tone = Tone::None;
                word.lock_mark = true;
                word.lock_tone = true;
            }
        }
        if !word.letters.is_empty() {
            self.previous = Some((word, shown));
        }
        self.prefix = c.is_ascii_punctuation().then_some(c);
        edit
    }

    fn should_restore(&self, w: &Word, shown: &str) -> bool {
        let o = &self.options;
        let (a, b) = vowel_run(&w.letters);
        // Không có nguyên âm (đ, đc, đt…) là chữ viết tắt – giữ nguyên.
        o.restore_invalid
            && o.spell_check
            // đã huỷ dấu thì giữ như người dùng muốn, trừ từ tiếng Anh quen thuộc: "eror" → "error"
            && (!w.lock_mark || crate::english::known(&w.raw))
            && !w.loaded
            && a != b
            && shown != w.raw
            && !valid(&w.letters, w.tone, o.slang_initials)
    }

    fn find_macro(&self, prefix: Option<char>, raw: &str, shown: &str) -> Option<(bool, String)> {
        if !self.options.macros || self.macros.is_empty() {
            return None;
        }
        if let Some(p) = prefix {
            let mut k = String::from(p);
            k.push_str(raw);
            if let Some(t) = self.macros.get(&k) {
                return Some((true, t.clone()));
            }
        }
        for k in [raw, shown] {
            if let Some(t) = self.macros.get(k) {
                return Some((false, t.clone()));
            }
            let t = match self.macros.get(&k.to_lowercase()) {
                Some(t) => t,
                None => continue,
            };
            let all_caps = k.chars().count() > 1 && k.chars().all(|c| c.is_uppercase());
            let first_cap = k.chars().next().is_some_and(char::is_uppercase);
            if all_caps {
                return Some((false, t.to_uppercase()));
            } else if first_cap {
                let mut it = t.chars();
                let head = it.next().into_iter().flat_map(char::to_uppercase);
                return Some((false, head.chain(it).collect()));
            }
        }
        None
    }
}

fn diff(old: &str, new: &str, key: char) -> Edit {
    let same = old.chars().zip(new.chars()).take_while(|(a, b)| a == b).count();
    let delete = old.chars().count() - same;
    let insert: String = new.chars().skip(same).collect();
    // Kết quả đúng bằng phím vừa gõ → để ứng dụng tự nhận phím.
    if delete == 0 && insert.chars().eq([key]) {
        return Edit { pass: true, ..Edit::default() };
    }
    Edit { delete, insert, pass: false }
}
