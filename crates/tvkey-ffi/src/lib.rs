//! C ABI của lõi tVKey. Khai báo cho C ở `include/tvkey.h` – sửa hai nơi cùng lúc.
//!
//! Quy ước: chuỗi là UTF-8 kèm độ dài (không cần ký tự 0 cuối); con trỏ kết quả thuộc về máy gõ và chỉ
//! dùng được tới lần gọi kế tiếp trên cùng máy gõ. Một máy gõ chỉ dùng từ một luồng tại một thời điểm.
//! Mọi hàm nhận máy gõ NULL đều không làm gì và trả về 0 / NULL.

use std::slice;

use tvkey_core::{Edit, Engine, Method, Options};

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
