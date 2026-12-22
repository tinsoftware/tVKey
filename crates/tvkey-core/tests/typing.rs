//! Kiểm thử hành vi gõ: mỗi ca là "chuỗi phím → chữ hiện ra" qua một ứng dụng giả lập.

use tvkey_core::{is_vietnamese_syllable, nfc, nfd, strip_marks, Engine, Method, Options};

/// Ứng dụng giả lập: '<' là phím xoá lùi.
fn run(e: &mut Engine, keys: &str) -> String {
    let mut text = String::new();
    for c in keys.chars() {
        let ed = if c == '<' { e.backspace() } else { e.key(c) };
        for _ in 0..ed.delete {
            text.pop().expect("xoá quá chữ đang có");
        }
        text.push_str(&ed.insert);
        if ed.pass {
            if c == '<' {
                text.pop();
            } else {
                text.push(c);
            }
        }
    }
    text
}

fn typed(method: Method, keys: &str) -> String {
    run(&mut Engine::new(Options { method, ..Options::default() }), keys)
}

#[track_caller]
fn telex(cases: &[(&str, &str)]) {
    for (k, want) in cases {
        assert_eq!(typed(Method::Telex, k), *want, "Telex: {k}");
    }
}

#[test]
fn telex_basic() {
    telex(&[
        ("tieengs Vieetj ", "tiếng Việt "),
        ("tieesng", "tiếng"),
        ("ddaats nuwowcs", "đất nước"),
        ("dduowngf", "đường"),
        ("dduwowngf", "đường"),
        ("dduwongf", "đường"),
        ("nguwowif", "người"),
        ("nguwoif", "người"),
        ("nguoiwf", "người"),
        ("truwowngf hocj", "trường học"),
        ("thuowr", "thuở"),
        ("thuowng", "thương"),
        ("huowu", "hươu"),
        ("quowf", "quờ"),
        ("quaan", "quân"),
        ("quys", "quý"),
        ("quyeets", "quyết"),
        ("gif", "gì"),
        ("giuwax", "giữa"),
        ("giaf", "già"),
        ("gieengs", "giếng"),
        ("muaw", "mưa"),
        ("khuyru", "khuỷu"),
        ("khuyar", "khuỷa"),
        ("ngoawcj", "ngoặc"),
        ("ngoaif", "ngoài"),
        ("xoong", "xông"),
        ("xooong", "xoong"),
        ("dday", "đay"),
        ("DDaf NAWNGX", "Đà NẴNG"),
        ("Ddawks Lawks", "Đắk Lắk"),
        ("yeeu", "yêu"),
        ("tw", "tư"),
        ("cw", "cư"),
    ]);
}

#[test]
fn telex_free_marking() {
    telex(&[
        ("tiengse", "tiếng"),
        ("dandd", "dand"),
        ("dand", "đan"),
        ("vietej", "việt"),
        ("nguoiwf", "người"),
        ("toans", "toán"),
        ("toasn", "toán"),
        ("hoafn", "hoàn"),
    ]);
}

#[test]
fn undo_by_repeating_key() {
    telex(&[
        ("aaa", "aa"),
        ("ass", "as"),
        ("tesst", "test"),
        ("ddd", "dd"),
        ("aww", "aw"),
        ("ww", "w"),
        ("uww", "uw"),
        ("uoww", "uow"),
        ("asz", "a"),
        ("asf", "à"),
        ("aaw", "ă"),
        ("cofffee", "coffee"),
    ]);
    assert_eq!(typed(Method::Vni, "a11 "), "a1 ");
}

#[test]
fn restore_non_vietnamese() {
    telex(&[
        ("windows ", "windows "),
        ("user ", "user "),
        ("google ", "google "),
        ("meeting ", "meeting "),
        ("look ", "look "),
        ("expect ", "expect "),
        ("World ", "World "),
        ("wow ", "wow "),
        ("ddc ", "đc "),
        ("Vieetj.", "Việt."),
        ("fix ", "fix "),
    ]);
}

#[test]
fn backspace_edits_word() {
    telex(&[
        ("tieengs<", "tiến"),
        ("tieengs<<<", "ti"),
        ("tieengs<<<eets", "tiết"),
        ("hoaf<", "hò"),
        ("vieetj <", "việt"),
        ("vieetj <<t", "việt"),
        ("ddi<<<", ""),
        ("as<b", "b"),
    ]);
}

#[test]
fn vni_viqr_simple_telex() {
    for (k, w) in [
        ("tie6ng1 Vie6t5", "tiếng Việt"),
        ("tieng61", "tiếng"),
        ("d9uong72", "đường"),
        ("duong972", "đường"),
        ("nguoi72", "người"),
        ("a8n", "ăn"),
        ("mp3 2026", "mp3 2026"),
        ("thu73", "thử"),
        ("a10", "a"),
    ] {
        assert_eq!(typed(Method::Vni, k), w, "VNI: {k}");
    }
    for (k, w) in [("Vie^.t", "Việt"), ("ddu+o+`ng", "đường"), ("a(n", "ăn"), ("Hoa\\?", "Hoa?"), ("to^i. ", "tội ")]
    {
        assert_eq!(typed(Method::Viqr, k), w, "VIQR: {k}");
    }
    for (k, w) in [("wa", "wa"), ("tuw", "tư"), ("ddaaus", "đấu")] {
        assert_eq!(typed(Method::SimpleTelex, k), w, "Simple Telex: {k}");
    }
}

#[test]
fn tone_style() {
    let mut e = Engine::new(Options { modern_tone: true, ..Options::default() });
    assert_eq!(run(&mut e, "hoaf thuys khoer hoangf cuar"), "hoà thuý khoẻ hoàng của");
    let mut e = Engine::new(Options::default());
    assert_eq!(run(&mut e, "hoaf thuys khoer hoangf cuar"), "hòa thúy khỏe hoàng của");
}

#[test]
fn options_work() {
    let mut e = Engine::new(Options { slang_initials: true, ..Options::default() });
    assert_eq!(run(&mut e, "zaayj dzoo "), "zậy dzô ");
    let mut e = Engine::new(Options { restore_invalid: false, ..Options::default() });
    assert_eq!(run(&mut e, "look "), "lôk ");
    let mut e = Engine::new(Options { free_marking: false, ..Options::default() });
    assert_eq!(run(&mut e, "dand"), "dand");
    let mut e = Engine::new(Options { decomposed: true, ..Options::default() });
    assert_eq!(run(&mut e, "tieengs Vieetj"), nfd("tiếng Việt"));
}

#[test]
fn macros() {
    let mut e = Engine::new(Options::default());
    e.set_macro("vn", "Việt Nam");
    e.set_macro("tks", "xin cảm ơn");
    e.set_macro(";sign", "tinsoftware");
    assert_eq!(
        run(&mut e, "vn tks, Tks TKS ;sign xvn "),
        "Việt Nam xin cảm ơn, Xin cảm ơn XIN CẢM ƠN tinsoftware xvn "
    );
    e.options.macros = false;
    e.reset();
    assert_eq!(run(&mut e, "vn "), "vn ");
}

#[test]
fn load_existing_word() {
    let mut e = Engine::new(Options::default());
    assert!(e.load_word("tiêng"));
    let ed = e.key('s');
    assert_eq!((ed.delete, ed.insert.as_str(), ed.pass), (3, "ếng", false));
    assert!(e.load_word("café"));
    assert_eq!(e.key(' ').insert, "", "không được sửa từ có sẵn");
    assert!(!e.load_word("a b"));
}

#[test]
fn unicode_forms() {
    let s = "Tiếng Việt: ậ ặ ợ ữ đ Đ ỷ ABC é";
    assert_eq!(nfc(&nfd(s)), s);
    assert_eq!(nfd("ậ"), "a\u{323}\u{302}");
    assert_eq!(nfd("ợ"), "o\u{31B}\u{323}");
    assert_eq!(nfc("a\u{302}\u{323}"), "ậ");
    assert_eq!(strip_marks("Đường phố Hồ Chí Minh"), "Duong pho Ho Chi Minh");
}

#[test]
fn syllables() {
    for w in ["nghiêng", "quyển", "gì", "giếng", "khuya", "oằn", "ý", "yến", "thuở", "Đắk", "quốc", "các", "xoong"]
    {
        assert!(is_vietnamese_syllable(w), "{w}");
    }
    for w in ["windows", "càt", "ưe", "cê", "bcd", "âa", "áá"] {
        assert!(!is_vietnamese_syllable(w), "{w}");
    }
}

/// Mọi phím ngẫu nhiên: không hoảng loạn, và chữ trong ứng dụng luôn khớp chữ lõi đang giữ.
#[test]
fn random_keys_stay_in_sync() {
    let pool: Vec<char> = "aaeeooiuuwwddsfrxjzngthckpbvqylm169 .;'^\\<<<".chars().collect();
    let mut seed = 0x9E37_79B9_7F4A_7C15u64;
    let mut next = move || {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        seed
    };
    for round in 0..4000 {
        let mut e = Engine::new(Options {
            method: Method::from_id(round % 4).unwrap(),
            spell_check: round % 3 != 0,
            decomposed: round % 5 == 0,
            free_marking: round % 7 != 0,
            ..Options::default()
        });
        let mut text = String::new();
        for _ in 0..60 {
            let c = pool[(next() % pool.len() as u64) as usize];
            let ed = if c == '<' { e.backspace() } else { e.key(c) };
            for _ in 0..ed.delete {
                assert!(text.pop().is_some());
            }
            text.push_str(&ed.insert);
            if ed.pass {
                if c == '<' {
                    text.pop();
                } else {
                    text.push(c);
                }
            }
            assert!(text.ends_with(e.word()), "{text:?} / {:?}", e.word());
        }
    }
}
