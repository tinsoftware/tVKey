//! C ABI của lõi tVKey. Khai báo cho C ở `include/tvkey.h` – sửa hai nơi cùng lúc.
//!
//! Quy ước: chuỗi là UTF-8 kèm độ dài (không cần ký tự 0 cuối); con trỏ kết quả thuộc về máy gõ và chỉ
//! dùng được tới lần gọi kế tiếp trên cùng máy gõ. Một máy gõ chỉ dùng từ một luồng tại một thời điểm.
//! Mọi hàm nhận máy gõ NULL đều không làm gì và trả về 0 / NULL.

use std::slice;

use tvkey_core::{Edit, Engine, Method, Options};
use tvkey_tools::charset::{convert, detect, Charset};
use tvkey_tools::lunar::Date;

pub struct TvkEngine {
    engine: Engine,
    edit: Edit,
    text: String,
}

fn get<'a>(e: *mut TvkEngine) -> Option<&'a mut TvkEngine> {
    // SAFETY: con trỏ do tvk_new cấp, bên gọi cam kết không dùng song song (xem quy ước ở đầu tệp).
    unsafe { e.as_mut() }
}

fn text<'a>(p: *const u8, len: usize) -> Option<&'a str> {
    if p.is_null() {
        return (len == 0).then_some("");
    }
    // SAFETY: bên gọi cam kết p trỏ tới len byte đọc được.
    std::str::from_utf8(unsafe { slice::from_raw_parts(p, len) }).ok()
}

#[no_mangle]
pub extern "C" fn tvk_abi_version() -> u32 {
    1
}

#[no_mangle]
pub extern "C" fn tvk_new() -> *mut TvkEngine {
    Box::into_raw(Box::new(TvkEngine {
        engine: Engine::new(Options::default()),
        edit: Edit::default(),
        text: String::new(),
    }))
}

/// # Safety
/// `e` là NULL hoặc con trỏ từ `tvk_new` chưa giải phóng.
#[no_mangle]
pub unsafe extern "C" fn tvk_free(e: *mut TvkEngine) {
    if !e.is_null() {
        drop(Box::from_raw(e));
    }
}

/// Trả về 1 nếu nhận, 0 nếu mã tuỳ chọn hoặc giá trị không hợp lệ.
#[no_mangle]
pub extern "C" fn tvk_set_option(e: *mut TvkEngine, option: u32, value: u32) -> u32 {
    let Some(t) = get(e) else { return 0 };
    let on = value != 0;
    let o = &mut t.engine.options;
    match option {
        0 => match Method::from_id(value) {
            Some(m) => o.method = m,
            None => return 0,
        },
        1 => o.modern_tone = on,
        2 => o.spell_check = on,
        3 => o.restore_invalid = on,
        4 => o.free_marking = on,
        5 => o.slang_initials = on,
        6 => o.decomposed = on,
        7 => o.macros = on,
        _ => return 0,
    }
    t.engine.reset();
    1
}

#[no_mangle]
pub extern "C" fn tvk_reset(e: *mut TvkEngine) {
    if let Some(t) = get(e) {
        t.engine.reset();
    }
}

/// Trả về 1 nếu phím phải đi tiếp tới ứng dụng (sau khi đã xoá / chèn), 0 nếu nuốt phím.
#[no_mangle]
pub extern "C" fn tvk_key(e: *mut TvkEngine, codepoint: u32) -> u32 {
    let Some(t) = get(e) else { return 1 };
    t.edit = match char::from_u32(codepoint) {
        Some(c) => t.engine.key(c),
        None => Edit { pass: true, ..Edit::default() },
    };
    u32::from(t.edit.pass)
}

/// Như `tvk_key`, cho phím xoá lùi.
#[no_mangle]
pub extern "C" fn tvk_backspace(e: *mut TvkEngine) -> u32 {
    let Some(t) = get(e) else { return 1 };
    t.edit = t.engine.backspace();
    u32::from(t.edit.pass)
}

/// Số ký tự Unicode phải xoá trước con trỏ (sau `tvk_key` / `tvk_backspace`).
#[no_mangle]
pub extern "C" fn tvk_edit_delete(e: *mut TvkEngine) -> u32 {
    get(e).map_or(0, |t| t.edit.delete as u32)
}

#[no_mangle]
pub extern "C" fn tvk_edit_insert(e: *mut TvkEngine) -> *const u8 {
    get(e).map_or(std::ptr::null(), |t| t.edit.insert.as_ptr())
}

#[no_mangle]
pub extern "C" fn tvk_edit_insert_len(e: *mut TvkEngine) -> usize {
    get(e).map_or(0, |t| t.edit.insert.len())
}

/// Từ đang gõ (cho vùng soạn thảo riêng). Độ dài lấy bằng `tvk_word_len`.
#[no_mangle]
pub extern "C" fn tvk_word(e: *mut TvkEngine) -> *const u8 {
    get(e).map_or(std::ptr::null(), |t| {
        t.text = t.engine.word().to_owned();
        t.text.as_ptr()
    })
}

#[no_mangle]
pub extern "C" fn tvk_word_len(e: *mut TvkEngine) -> usize {
    get(e).map_or(0, |t| t.engine.word().len())
}

/// Nạp từ đứng ngay trước con trỏ để sửa dấu. Trả về 1 nếu nạp được.
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_load_word(e: *mut TvkEngine, p: *const u8, len: usize) -> u32 {
    match (get(e), text(p, len)) {
        (Some(t), Some(s)) => u32::from(t.engine.load_word(s)),
        _ => 0,
    }
}

/// # Safety
/// `key`, `value` trỏ tới số byte tương ứng đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_set_macro(
    e: *mut TvkEngine,
    key: *const u8,
    key_len: usize,
    value: *const u8,
    value_len: usize,
) -> u32 {
    match (get(e), text(key, key_len), text(value, value_len)) {
        (Some(t), Some(k), Some(v)) if !k.is_empty() => {
            t.engine.set_macro(k, v);
            1
        }
        _ => 0,
    }
}

#[no_mangle]
pub extern "C" fn tvk_clear_macros(e: *mut TvkEngine) {
    if let Some(t) = get(e) {
        t.engine.clear_macros();
    }
}

// -------------------------------------------------------------------- công cụ văn bản
// Kết quả nằm ở tvk_result / tvk_result_len, dùng được tới lần gọi kế tiếp trên cùng máy gõ.

#[no_mangle]
pub extern "C" fn tvk_result(e: *mut TvkEngine) -> *const u8 {
    get(e).map_or(std::ptr::null(), |t| t.text.as_ptr())
}

#[no_mangle]
pub extern "C" fn tvk_result_len(e: *mut TvkEngine) -> usize {
    get(e).map_or(0, |t| t.text.len())
}

/// Đoán bảng mã. Trả về mã `TvkCharset`.
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_detect_charset(p: *const u8, len: usize) -> u32 {
    text(p, len).map_or(0, |s| detect(s) as u32)
}

/// Chuyển bảng mã. Trả về 1 nếu được, 0 nếu mã không hợp lệ.
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_convert(e: *mut TvkEngine, p: *const u8, len: usize, from: u32, to: u32) -> u32 {
    match (get(e), text(p, len), Charset::from_id(from), Charset::from_id(to)) {
        (Some(t), Some(s), Some(from), Some(to)) => {
            t.text = convert(s, from, to);
            1
        }
        _ => 0,
    }
}

/// Cứu chữ quên bật bộ gõ, theo kiểu gõ đang chọn. Trả về 1 nếu có gì thay đổi.
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_rescue(e: *mut TvkEngine, p: *const u8, len: usize) -> u32 {
    match (get(e), text(p, len)) {
        (Some(t), Some(s)) => {
            t.text = tvkey_tools::rescue(s, &t.engine.options);
            u32::from(t.text != s)
        }
        _ => 0,
    }
}

/// Gợi ý cho phần chữ trước con trỏ. `today` = năm * 10000 + tháng * 100 + ngày (giờ địa phương).
/// Trả về số gợi ý; kết quả mỗi dòng: số ký tự cần xoá, TAB, chữ chèn, TAB, ghi chú.
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_suggest(e: *mut TvkEngine, p: *const u8, len: usize, today: u32) -> u32 {
    let (y, m, d) = ((today / 10_000) as i32, (today / 100 % 100) as i32, (today % 100) as i32);
    match (get(e), text(p, len), Date::new(d, m, y)) {
        (Some(t), Some(s), Some(day)) => {
            let list = tvkey_tools::suggest(s, day);
            t.text = list.iter().map(|x| format!("{}\t{}\t{}\n", x.delete, x.insert, x.note)).collect();
            list.len() as u32
        }
        _ => 0,
    }
}

/// Đổi danh sách địa chỉ cũ (mỗi dòng một địa chỉ, cột cách nhau bằng TAB) sang địa chỉ mới. Trả về số dòng.
/// Kết quả mỗi dòng: trạng thái, TAB, địa chỉ, TAB, ghi chú.
/// Trạng thái: 0 trống, 1 đã đổi, 2 đã đổi nhưng cần xem lại, 3 vốn là địa chỉ mới, 4 không đổi được (giữ nguyên).
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_address(e: *mut TvkEngine, p: *const u8, len: usize) -> u32 {
    let (Some(t), Some(s)) = (get(e), text(p, len)) else { return 0 };
    put_lines(t, s.lines().map(tvkey_tools::address::convert_line))
}

fn put_lines(t: &mut TvkEngine, lines: impl IntoIterator<Item = tvkey_tools::address::Line>) -> u32 {
    t.text.clear();
    let mut n = 0;
    for l in lines {
        t.text.push_str(&format!("{}\t{}\t{}\n", l.status as u32, l.text, l.note));
        n += 1;
    }
    n
}

/// Làm sạch danh sách, mỗi dòng một ô. Trả về số dòng; kết quả như `tvk_address`, nhưng chữ có thể chứa TAB
/// (nhiều cột): trạng thái đứng trước TAB đầu tiên, ghi chú sau TAB cuối cùng. Trạng thái 3: vốn đã sạch.
///
/// `kind`: 0 văn bản, 1 họ tên, 2 họ tên tách ba cột, 3 điện thoại có cách, 4 điện thoại liền, 5 ngày, 6 số tiền,
/// 7 mã số thuế / CCCD. `flags`: bit 0–1 dòng trùng (0 không xét, 1 đánh dấu, 2 bỏ), bit 2 sắp xếp, bit 3 sửa chính tả,
/// bit 4–5 kiểu đặt dấu (0 giữ, 1 hòa, 2 hoà).
/// # Safety
/// `p` trỏ tới `len` byte đọc được.
#[no_mangle]
pub unsafe extern "C" fn tvk_clean(e: *mut TvkEngine, p: *const u8, len: usize, kind: u32, flags: u32) -> u32 {
    use tvkey_tools::{clean, spell::ToneStyle};
    let (Some(t), Some(s), Some(kind)) = (get(e), text(p, len), clean::Kind::from_id(kind)) else { return 0 };
    let o = clean::Options {
        duplicates: match flags & 3 {
            1 => clean::Duplicates::Mark,
            2 => clean::Duplicates::Remove,
            _ => clean::Duplicates::Ignore,
        },
        sort: flags & 4 != 0,
        spell: flags & 8 != 0,
        tone: match flags >> 4 & 3 {
            1 => ToneStyle::Old,
            2 => ToneStyle::Modern,
            _ => ToneStyle::Keep,
        },
    };
    put_lines(t, clean::clean(s, kind, &o))
}

/// Cấp vùng nhớ để JavaScript ghi chuỗi vào WebAssembly. Trả lại bằng `tvk_dealloc` cùng độ dài.
#[no_mangle]
pub extern "C" fn tvk_alloc(len: usize) -> *mut u8 {
    Box::into_raw(vec![0u8; len].into_boxed_slice()).cast()
}

/// # Safety
/// `p`, `len` đúng như lúc gọi `tvk_alloc`.
#[no_mangle]
pub unsafe extern "C" fn tvk_dealloc(p: *mut u8, len: usize) {
    if !p.is_null() {
        drop(Box::from_raw(std::ptr::slice_from_raw_parts_mut(p, len)));
    }
}
