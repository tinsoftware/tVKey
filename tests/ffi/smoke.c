/* Gọi lõi qua C ABI như một nền tảng thật: "tieengs Vieetj " phải ra "tiếng Việt ". */
#include <stdio.h>
#include <string.h>
#include "tvkey.h"

int main(void) {
  char out[256] = "";
  TvkEngine *e = tvk_new();
  if (tvk_abi_version() != 1 || tvk_set_option(e, TVK_OPT_METHOD, 99) != 0) return 2;
  tvk_set_macro(e, (const uint8_t *)"vn", 2, (const uint8_t *)"Việt Nam", strlen("Việt Nam"));
  for (const char *k = "tieengs Vieetj vn "; *k; k++) {
    uint32_t pass = tvk_key(e, (unsigned char)*k);
    size_t n = strlen(out);
    for (uint32_t d = tvk_edit_delete(e); d; d--) { /* lùi một ký tự UTF-8 */
      do n--; while (((unsigned char)out[n] & 0xC0) == 0x80);
    }
    memcpy(out + n, tvk_edit_insert(e), tvk_edit_insert_len(e));
    n += tvk_edit_insert_len(e);
    if (pass) out[n++] = *k;
    out[n] = 0;
  }
  tvk_free(e);
  tvk_free(NULL);
  puts(out);
  return strcmp(out, "tiếng Việt Việt Nam ") ? 1 : 0;
}
