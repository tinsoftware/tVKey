use tvkey_core::strip_marks;
use tvkey_tools::address::{convert_line, parse, Outcome, Status};
use tvkey_tools::{lunar::Date, suggest};

fn conv(s: &str) -> (Status, String) {
    let l = convert_line(s);
    (l.status, l.text)
}

#[test]
fn common_ways_to_write() {
    let want = "12 Lê Lợi, Phường Sài Gòn, Thành phố Hồ Chí Minh";
    for s in [
        "12 Lê Lợi, Phường Bến Nghé, Quận 1, Thành phố Hồ Chí Minh",
        "12 Lê Lợi, P. Bến Nghé, Q.1, TP.HCM",
        "12 Lê Lợi, P.Bến Nghé, Q1, TPHCM",
        "12 Lê Lợi, phường bến nghé, quận 01, hồ chí minh, Việt Nam",
        "12 Lê Lợi, Bến Nghé, Quận 1, HCM",
        "12 Lê Lợi, P. Bến Nghé, Q. 1",
        "12 Lê Lợi, p ben nghe q1 hcm",
        "12 Lê Lợi\tPhường Bến Nghé\tQuận 1\tTP Hồ Chí Minh",
        "\"12 Lê Lợi, Phường Bến Nghé - Quận 1 - Sài Gòn.\"",
    ] {
        assert_eq!(conv(s), (Status::Done, want.into()), "{s}");
    }
}

#[test]
fn other_provinces() {
    for (s, w) in [
        ("Thôn 3, xã Tam Hợp, huyện Bình Xuyên, tỉnh Vĩnh Phúc", ", Tỉnh Phú Thọ"),
        ("P. Trần Phú, TP Hải Dương", ", Thành phố Hải Phòng"),
        ("phường Phường Đúc, quận Thuận Hóa, thành phố Huế", ", Thành phố Huế"),
        ("số 1, P.1, TP Vũng Tàu, BR-VT", ", Thành phố Hồ Chí Minh"),
        ("số 1, P.1, TP Vũng Tàu, Bà Rịa - Vũng Tàu", ", Thành phố Hồ Chí Minh"),
        ("phường Đáp Cầu, thành phố Bắc Ninh, tỉnh Bắc Ninh", ", Thành phố Bắc Ninh"),
        ("thị trấn Yên Viên, Gia Lâm, HN", "Xã Phù Đổng, Thành phố Hà Nội"),
        ("Cầu cảng, huyện Côn Đảo, Bà Rịa - Vũng Tàu", "Cầu cảng, Đặc khu Côn Đảo, Thành phố Hồ Chí Minh"),
    ] {
        let l = convert_line(s);
        assert!(matches!(l.status, Status::Done | Status::Check) && l.text.ends_with(w), "{s} → {l:?}");
    }
}

#[test]
fn never_guess() {
    // phường bị chia: có đủ phương án
    let l = convert_line("Phường Đa Kao, Quận 1, TP.HCM");
    assert_eq!(l.status, Status::Check);
    assert!(l.text.starts_with("Phường Sài Gòn") && l.note.contains("Tân Định"), "{l:?}");
    // đã mới thì giữ nguyên
    for s in ["Phường Sài Gòn, Thành phố Hồ Chí Minh", "5 Lê Duẩn, P. Bến Thành, TP.HCM", "Xã Tam Đảo, tỉnh Phú Thọ"]
    {
        assert_eq!(conv(s), (Status::AlreadyNew, s.into()));
    }
    for s in ["Quận 1, TP.HCM", "12 Lê Lợi, Hà Nội", "xin chào", "Phường Không Có, Quận 1, HCM", "1234", ","]
    {
        assert_eq!(convert_line(s).status, Status::Failed, "{s}");
    }
    assert_eq!(convert_line("  ").status, Status::Empty);
    // sai dấu: đổi nhưng nhắc xem lại
    assert_eq!(convert_line("Phường Bến Nghè, Quận 1, HCM").status, Status::Check);
}

#[test]
fn suggestions_in_text() {
    let today = Date::new(26, 12, 2026).unwrap();
    let s = "Giao tới 12 Lê Lợi, P. Bến Nghé, Q.1";
    let x = suggest(s, today);
    assert_eq!((x.len(), x[0].delete, x[0].insert.as_str()), (1, 16, "Phường Sài Gòn, Thành phố Hồ Chí Minh"));
    for s in [
        "tôi ở quận 1",
        "đi Hà Nội",
        "xã hội Hà Nội",
        "gặp ở phường",
        "Phường Sài Gòn, Thành phố Hồ Chí Minh",
        "anh Bình, chị Tân, Hà Nội",
        "hội nghị tại thành phố Đà Nẵng",
    ] {
        assert!(suggest(s, today).is_empty(), "{s} → {:?}", suggest(s, today));
    }
}

/// Mọi xã phường cũ trong danh mục, viết đủ ba cấp, phải ra đúng các mã trong danh mục – có dấu lẫn không dấu.
#[test]
fn every_old_ward() {
    let data = include_str!("../data/dia-gioi.txt");
    let unit = |u: &str| match u {
        "C" => "Thành phố",
        "I" => "Tỉnh",
        "Q" => "Quận",
        "H" => "Huyện",
        "S" => "Thị xã",
        "P" => "Phường",
        "X" => "Xã",
        "T" => "Thị trấn",
        _ => "Đặc khu",
    };
    let full = |r: &str| {
        let (u, n) = r.split_once('|').unwrap();
        format!("{} {n}", unit(u))
    };
    let mut names = std::collections::HashMap::new();
    let mut provinces = std::collections::HashMap::new();
    let (mut province, mut district, mut n) = (String::new(), String::new(), 0);
    for l in data.lines() {
        let row = &l[1..];
        match &l[..1] {
            "#" => {}
            "=" => {
                let (c, r) = row.split_once('|').unwrap();
                provinces.insert(c, full(r));
            }
            "+" => {
                let (c, r) = row.split_once('|').unwrap();
                let (r, p) = r.rsplit_once('|').unwrap();
                names.insert(c, format!("{}, {}", full(r), provinces[p]));
            }
            "~" => province = full(row.rsplit_once('|').unwrap().0),
            "@" => district = full(row.split([';', '>']).next().unwrap()),
            _ => {
                let (w, to) = l.rsplit_once('|').unwrap();
                let mut want: Vec<_> = to.split(' ').map(|c| names[c].clone()).collect();
                want.sort();
                let old = format!("{}, {district}, {province}", full(w));
                let Outcome::Found { start: 0, choices, exact: true } = parse(&old) else {
                    panic!("{old}: {:?}", parse(&old))
                };
                let mut got: Vec<_> = choices.into_iter().map(|c| c.new).collect();
                got.sort();
                assert_eq!(got, want, "{old}");
                let plain = strip_marks(&old);
                let Outcome::Found { choices, .. } = parse(&plain) else { panic!("{plain}: {:?}", parse(&plain)) };
                assert!(want.iter().all(|w| choices.iter().any(|c| c.new == *w)), "{plain}: {choices:?}");
                n += 1;
            }
        }
    }
    assert!(n > 10_900);
}
