use tvkey_core::is_vietnamese_syllable;
use tvkey_tools::address::Status;
use tvkey_tools::clean::{clean, compare, tidy, Duplicates, Kind, Options};
use tvkey_tools::spell::{check, last, ToneStyle};
use tvkey_tools::{lunar::Date, suggest};

fn one(s: &str, k: Kind) -> (Status, String) {
    let l = clean(s, k, &Options::default()).remove(0);
    (l.status, l.text)
}

fn fixed(s: &str) -> String {
    clean(s, Kind::Text, &Options { spell: true, ..Options::default() }).remove(0).text
}

#[test]
fn text() {
    // tổ hợp, chữ eth, ký tự ẩn, khoảng trắng cứng
    assert_eq!(tidy("Tie\u{302}\u{301}ng  Vie\u{323}\u{302}t\u{a0}\u{200b} \u{d0}ẹp "), "Tiếng Việt Đẹp");
    assert_eq!(tidy("Hà Nội ,Việt Nam ( thủ đô ) ."), "Hà Nội, Việt Nam (thủ đô).");
    for s in ["giá 1,5 triệu", "dùng .NET :)", "https://a.vn/x,y a@b.vn", "10:30 - 11:00", "👨\u{200d}👩\u{200d}👧 nhà"]
    {
        assert_eq!(tidy(s), s);
    }
    assert_eq!(one("Đã sạch", Kind::Text).0, Status::AlreadyNew);
    assert_eq!(one(" a \t b", Kind::Text), (Status::Done, "a\tb".into()));
    assert_eq!(clean("a\n\nb", Kind::Text, &Options::default()).len(), 3);
}

#[test]
fn names() {
    for (s, w) in [
        ("NGUYỄN  văn AN", "Nguyễn Văn An"),
        ("trần thị ánh", "Trần Thị Ánh"),
        ("h'hen niê", "H'Hen Niê"),
        ("ĐẶNG LÊ-MINH", "Đặng Lê-Minh"),
    ] {
        assert_eq!(one(s, Kind::Name), (Status::Done, w.into()));
    }
    assert_eq!(one("nguyễn thị minh khai", Kind::NameSplit).1, "Nguyễn\tThị Minh\tKhai");
    assert_eq!(one("tôn nữ thị ninh", Kind::NameSplit).1, "Tôn Nữ\tThị\tNinh");
    assert_eq!(one("Lê An", Kind::NameSplit).1, "Lê\t\tAn");
    assert_eq!(one("An", Kind::Name).0, Status::Check);
    assert_eq!(one("An 2", Kind::Name).0, Status::Check);
}

#[test]
fn phones() {
    for (s, w) in [
        ("0912.345.678", "0912 345 678"),
        ("+84 912 345 678", "0912 345 678"),
        ("84912345678", "0912 345 678"),
        ("(+84) 0912345678", "0912 345 678"),
        ("912345678", "0912 345 678"),
        ("01681234567", "0381 234 567"),
        ("0123 456 7890", "0834 567 890"),
        ("ĐT: 0987-654-321", "0987 654 321"),
        ("02838223344", "028 3822 3344"),
        ("(0236) 3822 334", "0236 3822 334"),
        ("19001234", "1900 1234"),
    ] {
        let l = clean(s, Kind::Phone, &Options::default()).remove(0);
        assert!(l.text == w || l.text.replace(' ', "") == w.replace(' ', ""), "{s} → {l:?}");
        assert_eq!(l.status, if s == w { Status::AlreadyNew } else { Status::Done }, "{s} → {l:?}");
    }
    assert_eq!(one("0912 345 678", Kind::PhonePlain).1, "0912345678");
    assert_eq!(one("0912345678 / 0987654321", Kind::Phone), (Status::Check, "0912 345 678; 0987 654 321".into()));
    assert_eq!(one("0438223344", Kind::Phone), (Status::Check, "024 3822 3344".into()));
    for s in ["091234567", "09123456789", "0012345678", "anh Nam 0912345678", "0612345678"] {
        assert_eq!(one(s, Kind::Phone), (Status::Failed, s.into()));
    }
}

#[test]
fn dates_money_ids() {
    for (s, st, w) in [
        ("5/3/2026", Status::Done, "05/03/2026"),
        ("2026-03-05", Status::Done, "05/03/2026"),
        ("ngày 5 tháng 3 năm 2026", Status::Done, "05/03/2026"),
        ("5.3.90", Status::Check, "05/03/1990"),
        ("12/25/2025", Status::Check, "25/12/2025"),
        ("46082", Status::Check, "01/03/2026"),
        ("31/02/2026", Status::Failed, "31/02/2026"),
        ("tháng 3/2026", Status::Failed, "tháng 3/2026"),
    ] {
        assert_eq!(one(s, Kind::Date), (st, w.into()), "{s}");
    }
    assert_eq!(one("1.250.000đ", Kind::Money).1, "1250000");
    assert_eq!(one("1tr25", Kind::Money).1, "1250000");
    assert_eq!(one("chưa rõ", Kind::Money).0, Status::Failed);
    for (s, st) in [
        ("0300588569", Status::AlreadyNew),
        ("0101248141", Status::AlreadyNew),
        ("0101248141001", Status::Done),
        ("0101248142", Status::Failed),
        ("001090123456", Status::AlreadyNew),
        ("003090123456", Status::Failed),
        ("1090123456 7", Status::Check),
        ("12345", Status::Failed),
    ] {
        assert_eq!(one(s, Kind::Id).0, st, "{s}");
    }
}

#[test]
fn duplicates_and_order() {
    let src = "Lê Hòa\nlê  hoà\nLê Hoa\nle hoa\nTrần An";
    let o = Options { duplicates: Duplicates::Mark, ..Options::default() };
    let notes: Vec<_> = clean(src, Kind::Text, &o).into_iter().map(|l| l.note).collect();
    assert_eq!(notes, ["", "Trùng dòng 1", "", "Giống dòng 1, khác dấu", ""]);
    let o = Options { duplicates: Duplicates::Remove, ..Options::default() };
    assert_eq!(clean(src, Kind::Text, &o).len(), 4);
    // dấu câu bên trong là dữ liệu
    assert_eq!(clean("1,5\n15\n1.5", Kind::Text, &o).len(), 3);

    let mut v = vec!["đa", "da", "dạ", "dà", "ăn", "ân", "an", "anh", "an bình"];
    v.sort_by(|a, b| compare(a, b));
    assert_eq!(v, ["an", "an bình", "anh", "ăn", "ân", "da", "dà", "dạ", "đa"]);
    let o = Options { sort: true, ..Options::default() };
    let v: Vec<_> = clean("Trần Văn Bình\nLê Thị Ánh\n\nVõ An", Kind::Name, &o).into_iter().map(|l| l.text).collect();
    assert_eq!(v, ["Võ An", "Lê Thị Ánh", "Trần Văn Bình"]);
}

#[test]
fn spelling() {
    for (s, w) in [
        ("Nghành y tế", "Ngành y tế"),
        ("cái gế gổ", "cái ghế gổ"),
        ("kách làm, ngiêng ngả", "cách làm, nghiêng ngả"),
        ("SÁT NHẬP tỉnh, Sát nhập xã", "SÁP NHẬP tỉnh, Sáp nhập xã"),
        ("qúa trình hòan thành", "quá trình hoàn thành"),
        ("nhửng người củng thế", "những người cũng thế"),
        ("Công ty sử lý đơn", "Công ty xử lý đơn"),
    ] {
        assert_eq!(fixed(s), w);
    }
    // không sửa nhầm
    for s in [
        "lịch sử lý luận, khả năng xuất hiện, củng cố, cảm xúc tích cực",
        "Bắc Kạn, Hồng Kông, Đắk Lắk, giêng, gì, quốc, khuỷu tay, thuở, hoà và hòa",
        "The king gets a ghost game, kèm email nghanh@abc.vn",
        "Phường Phường Đúc, Kỳ Anh, Krông Pắc, Pleiku, cà phê",
    ] {
        assert_eq!(fixed(s), s);
    }
    let l = clean("anh chia sẽ", Kind::Text, &Options { spell: true, ..Options::default() }).remove(0);
    assert_eq!((l.status, l.note.as_str()), (Status::Check, "chia sẽ → chia sẻ"));
    let o = Options { tone: ToneStyle::Modern, ..Options::default() };
    assert_eq!(clean("hòa thúy của sát nhập", Kind::Text, &o)[0].text, "hoà thuý của sát nhập");
}

#[test]
fn while_typing() {
    let f = last("việc bổ xung").unwrap();
    assert_eq!((f.from.as_str(), f.to.as_str()), ("bổ xung", "bổ sung"));
    for s in ["anh chia sẽ", "củng", "khả năng xuất", "bổ xung ", "lịch sử lý", "hòan", "tiếng Việt"]
    {
        assert!(last(s).is_none(), "{s}");
    }
    let x = suggest("Nhờ anh sử lý", Date::new(26, 12, 2026).unwrap());
    assert_eq!((x[0].delete, x[0].insert.as_str()), (5, "xử lý"));
}

/// Danh sách cặp từ phải tự nhất quán.
#[test]
fn pair_list() {
    let mut seen = std::collections::HashSet::new();
    for line in include_str!("../data/chinh-ta.txt").lines().filter(|l| !l.is_empty() && !l.starts_with('#')) {
        let (wrong, rest) = line.trim_start_matches('?').split_once('=').unwrap();
        let (wrong, right) = (wrong.trim(), rest.split(['!', '<']).next().unwrap().trim());
        assert_eq!(wrong.split(' ').count(), right.split(' ').count(), "{line}");
        assert!(right.split(' ').all(is_vietnamese_syllable), "{line}");
        assert!(seen.insert(wrong), "lặp: {line}");
        assert!(check(right, ToneStyle::Keep).is_empty(), "vế đúng lại bị sửa: {line}");
        assert_eq!(check(wrong, ToneStyle::Keep).first().map(|f| f.to.as_str()), Some(right), "{line}");
    }
    assert!(seen.len() > 200);
}

#[test]
fn money_forms() {
    for (s, w) in
        [("-500.000", "-500000"), ("(500.000)", "-500000"), ("500.000 ₫", "500000"), ("1.250.000,00", "1250000")]
    {
        assert_eq!(one(s, Kind::Money), (Status::Done, w.into()), "{s}");
    }
    for (s, w) in [("$1,200", "1200"), ("-$1,200.50", "-1200.50"), ("1.250.000,50", "1250000,50")] {
        assert_eq!(one(s, Kind::Money), (Status::Check, w.into()), "{s}");
    }
    for s in ["1,5", "--5", "(5", "1.25.000,5", "$", "()"] {
        assert_eq!(one(s, Kind::Money), (Status::Failed, s.into()), "{s}");
    }
}

#[test]
fn odd_dates_do_not_overflow() {
    for s in ["31/12/20262026", "912345678/12/2026"] {
        assert_eq!(one(s, Kind::Date), (Status::Failed, s.into()));
    }
}

#[test]
fn hints_wait_for_whole_unit() {
    let day = Date::new(27, 12, 2026).unwrap();
    let first = |s: &str| suggest(s, day).first().map(|x| x.insert.clone());
    for s in ["có 3 k", "có 2 tr", "ở 5 tỉ", "được 5000 đ"] {
        assert_eq!(first(s), None, "{s}");
    }
    for s in ["có 3k", "có 2 triệu", "5 tỷ", "500.000 đ", "100000 đ"] {
        assert!(first(s).is_some(), "{s}");
    }
    assert_eq!(first("(P. Bến Nghé, Q.1).").unwrap(), "Phường Sài Gòn, Thành phố Hồ Chí Minh).");
}
