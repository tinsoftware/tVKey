use tvkey_core::{Engine, Options};

/// Cứu chữ quên bật bộ gõ: "tieengs vieetj" → "tiếng việt".
///
/// Chỉ đổi cụm toàn ASCII; bỏ qua địa chỉ web, email, đường dẫn. Từ không phải tiếng Việt giữ nguyên.
pub fn rescue(text: &str, options: &Options) -> String {
    let mut e = Engine::new(Options { macros: false, spell_check: true, restore_invalid: true, ..options.clone() });
    let mut out = String::with_capacity(text.len());
    for token in text.split_inclusive(char::is_whitespace) {
        let word = token.trim_end();
        if !word.is_ascii() || ["@", "://", "www.", "\\", "/", "_"].iter().any(|s| word.contains(s)) {
            out.push_str(token);
            continue;
        }
        e.reset();
        let mut s: Vec<char> = Vec::new();
        // dấu cách giả ở cuối để từ cuối cùng cũng được kiểm tra, khôi phục
        for c in word.chars().chain([' ']) {
            let ed = e.key(c);
            s.truncate(s.len() - ed.delete);
            s.extend(ed.insert.chars());
            if ed.pass {
                s.push(c);
            }
        }
        s.pop();
        out.extend(s);
        out.push_str(&token[word.len()..]);
    }
    out
}
