/* tVKey – C ABI của lõi gõ tiếng Việt. Cài đặt: crates/tvkey-ffi/src/lib.rs (sửa hai nơi cùng lúc).
 *
 * Mỗi phím ký tự: gọi tvk_key(), rồi theo đúng thứ tự
 *   1. xoá tvk_edit_delete() ký tự Unicode trước con trỏ,
 *   2. chèn tvk_edit_insert() (UTF-8, dài tvk_edit_insert_len() byte, không có số 0 ở cuối),
 *   3. nếu tvk_key() trả về 1 thì cho phím gốc đi tiếp, trả về 0 thì nuốt phím.
 * Phím xoá lùi: tvk_backspace(), xử lý y như trên.
 * Con trỏ di chuyển, bấm chuột, đổi ô nhập / ứng dụng, ô mật khẩu: tvk_reset().
 * Con trỏ trả về chỉ dùng được tới lần gọi kế tiếp trên cùng máy gõ. Không dùng một máy gõ từ nhiều luồng. */
#ifndef TVKEY_H
#define TVKEY_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct TvkEngine TvkEngine;

enum TvkOption {
  TVK_OPT_METHOD = 0,          /* giá trị TvkMethod */
  TVK_OPT_MODERN_TONE = 1,     /* 1: hoà thuý, 0: hòa thúy (mặc định) */
  TVK_OPT_SPELL_CHECK = 2,     /* mặc định bật */
  TVK_OPT_RESTORE_INVALID = 3, /* mặc định bật */
  TVK_OPT_FREE_MARKING = 4,    /* mặc định bật */
  TVK_OPT_SLANG_INITIALS = 5,  /* mặc định tắt */
  TVK_OPT_DECOMPOSED = 6,      /* mặc định tắt */
  TVK_OPT_MACROS = 7           /* mặc định bật */
};
enum TvkMethod { TVK_TELEX = 0, TVK_SIMPLE_TELEX = 1, TVK_VNI = 2, TVK_VIQR = 3 };

uint32_t tvk_abi_version(void);
TvkEngine *tvk_new(void);
void tvk_free(TvkEngine *e);
uint32_t tvk_set_option(TvkEngine *e, uint32_t option, uint32_t value);
void tvk_reset(TvkEngine *e);

uint32_t tvk_key(TvkEngine *e, uint32_t codepoint);
uint32_t tvk_backspace(TvkEngine *e);
uint32_t tvk_edit_delete(TvkEngine *e);
const uint8_t *tvk_edit_insert(TvkEngine *e);
size_t tvk_edit_insert_len(TvkEngine *e);

const uint8_t *tvk_word(TvkEngine *e);
size_t tvk_word_len(TvkEngine *e);
uint32_t tvk_load_word(TvkEngine *e, const uint8_t *text, size_t len);

uint32_t tvk_set_macro(TvkEngine *e, const uint8_t *key, size_t key_len, const uint8_t *text, size_t text_len);
void tvk_clear_macros(TvkEngine *e);

/* Công cụ văn bản. Kết quả nằm ở tvk_result() / tvk_result_len(). */
enum TvkCharset {
  TVK_CS_UNICODE = 0,
  TVK_CS_DECOMPOSED = 1,
  TVK_CS_TCVN3 = 2,    /* mỗi byte là một ký tự Windows-1252, như khi dán từ Word cũ */
  TVK_CS_VNI = 3,
  TVK_CS_VIQR = 4,
  TVK_CS_MOJIBAKE = 5, /* chỉ làm nguồn: UTF-8 bị đọc nhầm thành Windows-1252 */
  TVK_CS_PLAIN = 6     /* chỉ làm đích: bỏ dấu */
};
const uint8_t *tvk_result(TvkEngine *e);
size_t tvk_result_len(TvkEngine *e);
uint32_t tvk_detect_charset(const uint8_t *text, size_t len);
uint32_t tvk_convert(TvkEngine *e, const uint8_t *text, size_t len, uint32_t from, uint32_t to);
uint32_t tvk_rescue(TvkEngine *e, const uint8_t *text, size_t len);
/* today = năm * 10000 + tháng * 100 + ngày. Trả về số gợi ý; mỗi dòng: số ký tự cần xoá TAB chữ chèn TAB ghi chú. */
uint32_t tvk_suggest(TvkEngine *e, const uint8_t *before_caret, size_t len, uint32_t today);
/* Địa chỉ cũ → mới, mỗi dòng một địa chỉ. Trả về số dòng; mỗi dòng: trạng thái TAB địa chỉ TAB ghi chú.
   0 trống, 1 đã đổi, 2 cần xem lại, 3 vốn đã mới, 4 không đổi được (giữ nguyên). */
uint32_t tvk_address(TvkEngine *e, const uint8_t *text, size_t len);
/* Làm sạch danh sách. Mỗi dòng: trạng thái, TAB đầu, chữ (có thể chứa TAB), TAB cuối, ghi chú. Trạng thái 3: vốn đã sạch.
   kind: 0 văn bản, 1 họ tên, 2 họ tên tách cột, 3 điện thoại có cách, 4 điện thoại liền, 5 ngày, 6 số tiền, 7 MST / CCCD.
   flags: bit 0-1 dòng trùng (0 không xét, 1 đánh dấu, 2 bỏ), 4 sắp xếp, 8 sửa chính tả, bit 4-5 đặt dấu (0 giữ, 1 hòa, 2 hoà). */
uint32_t tvk_clean(TvkEngine *e, const uint8_t *text, size_t len, uint32_t kind, uint32_t flags);

uint8_t *tvk_alloc(size_t len);
void tvk_dealloc(uint8_t *p, size_t len);

#ifdef __cplusplus
}
#endif
#endif
