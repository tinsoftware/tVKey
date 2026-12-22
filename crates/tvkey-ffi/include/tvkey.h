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

uint8_t *tvk_alloc(size_t len);
void tvk_dealloc(uint8_t *p, size_t len);

#ifdef __cplusplus
}
#endif
#endif
