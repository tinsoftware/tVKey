//! Âm lịch Việt Nam, tính theo thiên văn ở múi giờ +7.
//!
//! Công thức sóc: Jean Meeus, *Astronomical Algorithms*, chương 49; kinh độ Mặt Trời: chương 25.
//! Quy tắc: ngày 1 là ngày có sóc; tháng 11 chứa Đông chí; năm 13 tháng thì tháng đầu tiên không có trung khí là nhuận.

/// Việt Nam dùng múi giờ +7 cho âm lịch từ 1968.
pub const YEARS: std::ops::RangeInclusive<i32> = 1968..=2100;
const TZ: f64 = 7.0;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct Date {
    pub day: i32,
    pub month: i32,
    pub year: i32,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub struct LunarDate {
    pub day: i32,
    pub month: i32,
    pub year: i32,
    pub leap: bool,
}

impl Date {
    pub fn new(day: i32, month: i32, year: i32) -> Option<Self> {
        let d = Date { day, month, year };
        ((1..=12).contains(&month)
            && (1..=9999).contains(&year)
            && (1..=31).contains(&day)
            && Date::from_jdn(d.jdn()) == d)
            .then_some(d)
    }

    pub fn jdn(self) -> i32 {
        let a = (14 - self.month) / 12;
        let (y, m) = (self.year + 4800 - a, self.month + 12 * a - 3);
        self.day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }

    pub fn from_jdn(j: i32) -> Self {
        let a = j + 32044;
        let b = (4 * a + 3) / 146097;
        let c = a - 146097 * b / 4;
        let d = (4 * c + 3) / 1461;
        let e = c - 1461 * d / 4;
        let m = (5 * e + 2) / 153;
        Date { day: e - (153 * m + 2) / 5 + 1, month: m + 3 - 12 * (m / 10), year: 100 * b + d - 4800 + m / 10 }
    }

    pub fn weekday(self) -> &'static str {
        ["Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy", "Chủ Nhật"][self.jdn().rem_euclid(7) as usize]
    }
}

fn sin(deg: f64) -> f64 {
    deg.to_radians().sin()
}

/// Chênh lệch giờ lịch thiên văn – giờ thế giới, tính bằng ngày (Espenak & Meeus, rút gọn; sai vài giây).
fn delta_t(year: f64) -> f64 {
    let t = year - 2000.0;
    let s = if year < 1986.0 {
        let t = year - 1975.0;
        45.45 + 1.067 * t - t * t / 260.0 - t * t * t / 718.0
    } else if year < 2005.0 {
        63.86 + 0.3345 * t - 0.060374 * t * t
            + 0.0017275 * t.powi(3)
            + 0.000651814 * t.powi(4)
            + 0.00002373599 * t.powi(5)
    } else if year < 2050.0 {
        62.92 + 0.32217 * t + 0.005589 * t * t
    } else {
        -20.0 + 32.0 * ((year - 1820.0) / 100.0).powi(2) - 0.5628 * (2150.0 - year)
    };
    s / 86400.0
}

/// Ngày Julius (giờ Việt Nam) có sóc thứ k tính từ 6/1/2000.
fn new_moon_day(k: i32) -> i32 {
    let k = f64::from(k);
    let t = k / 1236.85;
    let (t2, t3) = (t * t, t * t * t);
    let e = 1.0 - 0.002516 * t - 0.0000074 * t2;
    let m = 2.5534 + 29.10535670 * k - 0.0000014 * t2;
    let l = 201.5643 + 385.81693528 * k + 0.0107582 * t2 + 0.00001238 * t3;
    let f = 160.7108 + 390.67050284 * k - 0.0016118 * t2 - 0.00000227 * t3;
    let node = 124.7746 - 1.56375588 * k + 0.0020672 * t2;
    let mut jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * t2 - 0.000000150 * t3;
    for (c, a) in [
        (-0.40720, l),
        (0.17241 * e, m),
        (0.01608, 2.0 * l),
        (0.01039, 2.0 * f),
        (0.00739 * e, l - m),
        (-0.00514 * e, l + m),
        (0.00208 * e * e, 2.0 * m),
        (-0.00111, l - 2.0 * f),
        (-0.00057, l + 2.0 * f),
        (0.00056 * e, 2.0 * l + m),
        (-0.00042, 3.0 * l),
        (0.00042 * e, m + 2.0 * f),
        (0.00038 * e, m - 2.0 * f),
        (-0.00024 * e, 2.0 * l - m),
        (-0.00017, node),
        (0.000325, 299.77 + 0.107408 * k - 0.009173 * t2),
        (0.000165, 251.88 + 0.016321 * k),
        (0.000164, 251.83 + 26.651886 * k),
    ] {
        jde += c * sin(a);
    }
    (jde - delta_t(2000.0 + k / 12.3685) + 0.5 + TZ / 24.0).floor() as i32
}

/// Cung hoàng đạo 30° (0..11) của Mặt Trời lúc 0 giờ Việt Nam ngày j.
fn sun_sector(j: i32) -> i32 {
    let jd = f64::from(j) - 0.5 - TZ / 24.0;
    let t = (jd + delta_t(2000.0 + (jd - 2451545.0) / 365.25) - 2451545.0) / 36525.0;
    let m = 357.52911 + 35999.05029 * t - 0.0001537 * t * t;
    let c = (1.914602 - 0.004817 * t) * sin(m) + (0.019993 - 0.000101 * t) * sin(2.0 * m) + 0.000289 * sin(3.0 * m);
    let node = 125.04 - 1934.136 * t;
    let lon = 280.46646 + 36000.76983 * t + 0.0003032 * t * t + c - 0.00569 - 0.00478 * sin(node);
    (lon.rem_euclid(360.0) / 30.0).floor() as i32
}

fn last_new_moon(jdn: i32) -> i32 {
    let mut k = ((f64::from(jdn) - 2451550.0) / 29.530588861).floor() as i32 + 1;
    while new_moon_day(k) > jdn {
        k -= 1;
    }
    k
}

/// Sóc mở đầu tháng 11 âm của năm dương y.
fn month_11(y: i32) -> i32 {
    let k = last_new_moon(Date { day: 31, month: 12, year: y }.jdn());
    // Đông chí (270°) đã qua trước ngày 1 → tháng trước mới là tháng 11.
    if sun_sector(new_moon_day(k)) >= 9 {
        k - 1
    } else {
        k
    }
}

/// Vị trí (tính từ tháng 11) của tháng nhuận trong khoảng hai Đông chí.
fn leap_offset(a: i32, b: i32) -> Option<i32> {
    if b - a != 13 {
        return None;
    }
    (1..13).find(|i| sun_sector(new_moon_day(a + i)) == sun_sector(new_moon_day(a + i + 1)))
}

pub fn from_solar(d: Date) -> Option<LunarDate> {
    if !YEARS.contains(&d.year) {
        return None;
    }
    let k = last_new_moon(d.jdn());
    let (mut a, mut b, mut year) = (month_11(d.year - 1), month_11(d.year), d.year);
    if k >= b {
        (a, b, year) = (b, month_11(d.year + 1), d.year + 1);
    }
    let i = k - a;
    let leap_at = leap_offset(a, b);
    let n = i - i32::from(leap_at.is_some_and(|l| i >= l));
    let month = (n + 10) % 12 + 1;
    Some(LunarDate {
        day: d.jdn() - new_moon_day(k) + 1,
        month,
        year: if n < 2 { year - 1 } else { year },
        leap: leap_at == Some(i),
    })
}

/// None nếu ngày không tồn tại (tháng thiếu không có ngày 30, năm không nhuận tháng đó).
pub fn to_solar(l: LunarDate) -> Option<Date> {
    if !YEARS.contains(&l.year) || !(1..=12).contains(&l.month) || l.day < 1 {
        return None;
    }
    let end = if l.month >= 11 { l.year } else { l.year - 1 };
    let (a, b) = (month_11(end), month_11(end + 1));
    let n = (l.month + 1) % 12;
    let leap_at = leap_offset(a, b);
    let k = match (leap_at, l.leap) {
        (Some(x), true) if x == n + 1 => a + x,
        (_, true) => return None,
        (Some(x), false) if n >= x => a + n + 1,
        _ => a + n,
    };
    let start = new_moon_day(k);
    (l.day <= new_moon_day(k + 1) - start).then(|| Date::from_jdn(start + l.day - 1))
}

/// "Đinh Mùi"
pub fn year_name(y: i32) -> String {
    const CAN: [&str; 10] = ["Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý"];
    const CHI: [&str; 12] = ["Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi"];
    format!("{} {}", CAN[(y + 6).rem_euclid(10) as usize], CHI[(y + 8).rem_euclid(12) as usize])
}

/// "rằm tháng Giêng năm Đinh Mùi"
pub fn describe(l: LunarDate) -> String {
    let day = match l.day {
        15 => "rằm".to_string(),
        1..=10 => format!("mùng {}", l.day),
        d => d.to_string(),
    };
    let month = match l.month {
        1 => "Giêng".to_string(),
        12 => "Chạp".to_string(),
        m => m.to_string(),
    };
    let leap = if l.leap { " nhuận" } else { "" };
    format!("{day} tháng {month}{leap} năm {}", year_name(l.year))
}
