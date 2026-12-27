//! Tên Tây Nguyên và từ tiếng Anh có chữ gõ đúp.

use tvkey_core::{Engine, Method, Options};

fn type_in(keys: &str, method: Method) -> String {
    let mut e = Engine::new(Options { method, ..Options::default() });
    let mut s = String::new();
    for c in keys.chars() {
        let d = e.key(c);
        for _ in 0..d.delete {
            s.pop();
        }
        s += &d.insert;
        if d.pass {
            s.push(c);
        }
    }
    s
}

#[test]
fn highland_names() {
    for (keys, want) in [
        ("Kroong Paawsc ", "Krông Pắc "),
        ("Kroong Buks ", "Krông Búk "),
        ("Cuw Juts ", "Cư Jút "),
        ("Ddak Ddoa ", "Đak Đoa "),
        ("Chuw Proong ", "Chư Prông "),
        ("Kon Ploong ", "Kon Plông "),
        ("Ngokj Hooif ", "Ngọk Hồi "),
    ] {
        assert_eq!(type_in(keys, Method::Telex), want);
    }
    assert_eq!(type_in("Kro6ng Bu1k ", Method::Vni), "Krông Búk ");
}

#[test]
fn english_double_letters() {
    let words = "error errors pass passed message current different necessary reference tests assuming carries office ";
    assert_eq!(type_in(words, Method::Telex), words);
    // tiếng Anh gần giống tên riêng vẫn nguyên
    let words = "proof draw drawing drawn blood block draft ";
    assert_eq!(type_in(words, Method::Telex), words);
    // gõ đúp có chủ ý để huỷ dấu
    assert_eq!(type_in("ass off tesst hiss Error ERROR ", Method::Telex), "as of test his Error ERROR ");
}
