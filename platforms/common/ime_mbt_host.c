#include "ime_mbt.h"

#include <stddef.h>
#include <stdint.h>

static int g_ime_mbt_initialized = 0;

int ime_mbt_host_init(void) {
  if (!g_ime_mbt_initialized) {
    moonbit_init();
    g_ime_mbt_initialized = 1;
  }
  return 1;
}

int32_t ime_mbt_take_patch_json(char *out_buf, size_t out_cap) {
  if (out_buf == NULL || out_cap == 0) {
    return -1;
  }
  int32_t len = ime_mbt_patch_json_len();
  if (len < 0) {
    out_buf[0] = '\0';
    return -1;
  }
  size_t copy_len = (size_t)len;
  if (copy_len >= out_cap) {
    copy_len = out_cap - 1;
  }
  for (size_t i = 0; i < copy_len; ++i) {
    int32_t b = ime_mbt_patch_json_byte((int32_t)i);
    if (b < 0) {
      copy_len = i;
      break;
    }
    out_buf[i] = (char)(b & 0xFF);
  }
  out_buf[copy_len] = '\0';
  ime_mbt_clear_patch_json();
  return (int32_t)copy_len;
}

int32_t ime_mbt_host_dispatch_async(
    uint64_t session_id,
    uint64_t ticket_id,
    uint64_t generation,
    const char *candidate_utf8) {
  ime_mbt_async_begin();
  if (candidate_utf8 != NULL) {
    for (const unsigned char *p = (const unsigned char *)candidate_utf8; *p != '\0'; ++p) {
      ime_mbt_async_push_byte((int32_t)(*p));
    }
  }
  return ime_mbt_dispatch_async_response(session_id, ticket_id, generation);
}
