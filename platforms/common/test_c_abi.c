#include "ime_mbt.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
  assert(ime_mbt_host_init() == 1);
  assert(ime_mbt_select_engine(IME_MBT_ENGINE_ROMAJI_KANA) == 1);

  uint64_t sid = ime_mbt_create_session();
  assert(sid > 0);
  assert(ime_mbt_generation(sid) == 0);

  char buf[4096];

  /* 'k' (0x006B) -> preedit "k" */
  int32_t len1 = ime_mbt_on_key_xkb(sid, 0x006B, 0);
  assert(len1 > 0);
  int32_t n1 = ime_mbt_take_patch_json(buf, sizeof(buf));
  assert(n1 == len1);
  assert(strstr(buf, "\"text\":\"k\"") != NULL);
  assert(ime_mbt_generation(sid) == 1);

  /* 'a' (0x0061) -> preedit "か" */
  int32_t len2 = ime_mbt_on_key_xkb(sid, 0x0061, 0);
  assert(len2 > 0);
  int32_t n2 = ime_mbt_take_patch_json(buf, sizeof(buf));
  assert(n2 == len2);
  assert(strstr(buf, "\"text\":\"\xE3\x81\x8B\"") != NULL); /* UTF-8 "か" */
  assert(ime_mbt_generation(sid) == 2);

  /* Enter (0xFF0D) -> commit_text "か" */
  int32_t len3 = ime_mbt_on_key_xkb(sid, 0xFF0D, 0);
  assert(len3 > 0);
  int32_t n3 = ime_mbt_take_patch_json(buf, sizeof(buf));
  assert(n3 == len3);
  assert(strstr(buf, "\"commit_text\":\"\xE3\x81\x8B\"") != NULL);
  assert(ime_mbt_generation(sid) == 3);

  /* Buffer cleared after take_patch_json */
  assert(ime_mbt_patch_json_len() == 0);

  /* Async response dispatch: stale generation discarded, current generation applied */
  assert(ime_mbt_select_engine(IME_MBT_ENGINE_AI_IME) == 1);
  int32_t len_ai = ime_mbt_on_key_xkb(sid, 0x0061, 0); /* 'a' -> gen 4 */
  assert(len_ai > 0);
  assert(ime_mbt_take_patch_json(buf, sizeof(buf)) == len_ai);
  uint64_t cur_gen = ime_mbt_generation(sid);
  assert(cur_gen == 4);

  /* Stale generation (cur_gen - 1) must be discarded */
  int32_t len_stale = ime_mbt_host_dispatch_async(sid, 1, cur_gen - 1, "stale-cand");
  assert(len_stale > 0);
  assert(ime_mbt_take_patch_json(buf, sizeof(buf)) == len_stale);
  assert(strstr(buf, "stale-cand") == NULL);

  /* Fresh generation (cur_gen) must be applied */
  int32_t len_fresh = ime_mbt_host_dispatch_async(sid, 2, cur_gen, "fresh-cand");
  assert(len_fresh > 0);
  assert(ime_mbt_take_patch_json(buf, sizeof(buf)) == len_fresh);
  assert(strstr(buf, "fresh-cand") != NULL);

  assert(ime_mbt_destroy_session(sid) == 1);
  printf("C ABI round-trip PASS: moonbit_init -> on_key_xkb -> async_response -> take_patch_json\n");
  return 0;
}
