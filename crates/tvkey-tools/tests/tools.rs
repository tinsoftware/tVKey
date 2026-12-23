use tvkey_core::{Method, Options};
use tvkey_tools::charset::{convert, detect, Charset::*};
use tvkey_tools::lunar::{describe, from_solar, to_solar, Date, LunarDate};
use tvkey_tools::{money, rescue, suggest};

const PANGRAM: &str = "aáàảãạăắằẳẵặâấầẩẫậeéèẻẽẹêếềểễệiíìỉĩịoóòỏõọôốồổỗộơớờởỡợuúùủũụưứừửữựyýỳỷỹỵđ";

#[test]
fn known_legacy_text() {
    // Mẫu chữ như khi mở văn bản cũ bằng phông Unicode.
    assert_eq!(convert("Céng hoµ x· héi chñ nghÜa ViÖt Nam", Tcvn3, Unicode), "Cộng hoà xã hội chủ nghĩa Việt Nam");
    assert_eq!(convert("Coäng hoøa xaõ hoäi chuû nghóa Vieät Nam", Vni, Unicode), "Cộng hòa xã hội chủ nghĩa Việt Nam");
    assert_eq!(convert("Ñoäc laäp - Töï do - Haïnh phuùc", Vni, Unicode), "Độc lập - Tự do - Hạnh phúc");
    assert_eq!(
        convert("Co^.ng ho`a xa~ ho^.i chu? nghi~a Vie^.t Nam", Viqr, Unicode),
        "Cộng hòa xã hội chủ nghĩa Việt Nam"
    );
    assert_eq!(convert("Tiáº¿ng Viá»‡t Ä‘áº¹p", Mojibake, Unicode), "Tiếng Việt đẹp");
    assert_eq!(convert("Đường phố", Unicode, Plain), "Duong pho");
}

#[test]
fn round_trips() {
    let upper = PANGRAM.to_uppercase();
    for text in [PANGRAM, upper.as_str(), "Việt Nam: 100% (thử) \"ngoặc\" ô? à. dda", "Hỏi: ba? cô. a+b (a^2) add"]
    {
        for cs in [Decomposed, Vni, Viqr] {
            assert_eq!(convert(&convert(text, Unicode, cs), cs, Unicode), text, "{cs:?}");
        }
    }
    assert_eq!(convert(&convert(PANGRAM, Unicode, Tcvn3), Tcvn3, Unicode), PANGRAM);
}

#[test]
fn tcvn3_upper_case() {
    // Chữ hoa có thanh mất thông tin hoa trong TCVN3 – đoán lại theo các chữ xung quanh.
    for s in ["VIỆT NAM", "CỘNG HOÀ XÃ HỘI CHỦ NGHĨA", "Tổ quốc", "Đà Nẵng", "Có", "Bà Tú"] {
        assert_eq!(convert(&convert(s, Unicode, Tcvn3), Tcvn3, Unicode), s);
    }
}

#[test]
fn detects_source() {
    let s = "Cộng hòa xã hội chủ nghĩa Việt Nam, độc lập tự do hạnh phúc";
    for cs in [Unicode, Decomposed, Tcvn3, Vni, Viqr] {
        assert_eq!(detect(&convert(s, Unicode, cs)), cs, "{cs:?}");
    }
    assert_eq!(detect("Tiáº¿ng Viá»‡t"), Mojibake);
    assert_eq!(detect("Hello, how are you? I'm fine."), Unicode);
    assert_eq!(detect(""), Unicode);
}

#[test]
fn rescue_forgotten_input_method() {
    let o = Options::default();
    assert_eq!(rescue("tieengs vieetj", &o), "tiếng việt");
    assert_eq!(
        rescue("Mai minhf hopj team lucs 9h,  nhes!\nok windows", &o),
        "Mai mình họp team lúc 9h,  nhé!\nok windows"
    );
    assert_eq!(rescue("gửi a@test.vn https://x.com/as anhs", &o), "gửi a@test.vn https://x.com/as ánh");
    let vni = Options { method: Method::Vni, ..o };
    assert_eq!(rescue("tie6ng1 Vie6t5 2026", &vni), "tiếng Việt 2026");
}

#[test]
fn money_words() {
    for (n, w) in [
        (0, "không"),
        (10, "mười"),
        (15, "mười lăm"),
        (21, "hai mươi mốt"),
        (24, "hai mươi tư"),
        (105, "một trăm lẻ năm"),
        (1005, "một nghìn không trăm lẻ năm"),
        (1_250_000, "một triệu hai trăm năm mươi nghìn"),
        (1_000_005, "một triệu không trăm lẻ năm"),
        (2_000_000_000, "hai tỷ"),
        (1_000_500_000, "một tỷ năm trăm nghìn"),
        (1_005_000_000, "một tỷ không trăm lẻ năm triệu"),
        (3_000_000_000_000, "ba nghìn tỷ"),
        (111, "một trăm mười một"),
        (999_999, "chín trăm chín mươi chín nghìn chín trăm chín mươi chín"),
    ] {
        assert_eq!(money::words(n).unwrap(), w, "{n}");
    }
}

#[test]
fn money_parse() {
    for (s, v) in [
        ("1250000", 1_250_000),
        ("1.250.000đ", 1_250_000),
        ("1,250,000", 1_250_000),
        ("500k", 500_000),
        ("1tr2", 1_200_000),
        ("1tr25", 1_250_000),
        ("1,5 triệu", 1_500_000),
        ("0,5 triệu", 500_000),
        ("2 tỷ", 2_000_000_000),
        ("2ty5", 2_500_000_000),
        ("35 nghìn đồng", 35_000),
    ] {
        assert_eq!(money::parse(s).map(|a| a.value), Some(v), "{s}");
    }
    for s in ["0912345678", "1.2.3", "12/3", "abc", "1.", "k", "99999999999999999999", "1.25.000", ""] {
        assert!(money::parse(s).is_none(), "{s}");
    }
}

fn l(day: i32, month: i32, year: i32, leap: bool) -> LunarDate {
    LunarDate { day, month, year, leap }
}

#[test]
fn lunar_new_year_dates() {
    // 1985, 2007 và 2030: Tết Việt Nam khác Trung Quốc vì khác múi giờ.
    for (d, m, y) in [
        (29, 1, 1968),
        (21, 1, 1985),
        (17, 2, 1988),
        (5, 2, 2000),
        (17, 2, 2007),
        (25, 1, 2020),
        (12, 2, 2021),
        (1, 2, 2022),
        (22, 1, 2023),
        (10, 2, 2024),
        (29, 1, 2025),
        (17, 2, 2026),
        (6, 2, 2027),
        (2, 2, 2030),
    ] {
        assert_eq!(to_solar(l(1, 1, y, false)), Date::new(d, m, y), "Tết {y}");
    }
    assert_eq!(from_solar(Date::new(22, 3, 2023).unwrap()), Some(l(1, 2, 2023, true)));
    assert_eq!(from_solar(Date::new(25, 7, 2025).unwrap()), Some(l(1, 6, 2025, true)));
    assert_eq!(to_solar(l(1, 6, 2026, true)), None);
    assert_eq!(describe(l(15, 1, 2027, false)), "rằm tháng Giêng năm Đinh Mùi");
}

#[test]
fn lunar_round_trip_every_day() {
    let end = Date::new(31, 12, 2099).unwrap().jdn();
    for j in (Date::new(1, 2, 1969).unwrap().jdn()..=end).step_by(5) {
        let d = Date::from_jdn(j);
        assert_eq!(to_solar(from_solar(d).unwrap()), Some(d));
    }
}

#[test]
fn suggestions() {
    let today = Date::new(23, 12, 2026).unwrap();
    let first = |s: &str| suggest(s, today).first().map(|x| (x.delete, x.insert.clone()));
    let some = |n: usize, s: &str| Some((n, s.to_string()));
    assert_eq!(first("hẹn rằm tháng giêng 2027"), some(20, "Thứ Bảy, 20/02/2027"));
    assert_eq!(first("ram thang gieng"), some(15, "Thứ Bảy, 20/02/2027"));
    assert_eq!(first("mùng 10 tháng 3 năm 2027"), some(24, "Thứ Sáu, 16/04/2027"));
    assert_eq!(first("23 tháng chạp"), some(13, "Thứ Bảy, 30/01/2027"));
    assert_eq!(first("giỗ 10/3 âm"), some(7, "Thứ Sáu, 16/04/2027"));
    assert_eq!(first("tết 2027"), some(8, "Thứ Bảy, 06/02/2027"));
    assert_eq!(first("giao thừa"), some(9, "Thứ Sáu, 05/02/2027"));
    assert_eq!(first("âm 20/2/2027"), some(12, "rằm tháng Giêng năm Đinh Mùi"));
    assert_eq!(first("cọc 500k"), some(4, "500.000 đồng (Năm trăm nghìn đồng)"));
    assert_eq!(first("giá 1,5 triệu"), some(9, "1.500.000 đồng (Một triệu năm trăm nghìn đồng)"));
    // không làm phiền
    for s in ["năm 2027", "23 tháng 3", "gọi 0912345678", "nghỉ tết", "phòng 1234", "tháng 5", "500k ", "", "tầng 5"]
    {
        assert_eq!(first(s), None, "{s}");
    }
}
