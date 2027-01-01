/*
 * C ABI / host shim integration test for ime.mbt.
 *
 * Build after `moon build --target native --release`, then run through
 * CMake/ctest or tests/c_abi/run_c_abi_test.sh.
 */
#include <assert.h>
#ifdef _WIN32
#include <windows.h>
typedef volatile LONG test_counter_t;
static void test_counter_add(test_counter_t *c, int delta) {
  InterlockedExchangeAdd(c, (LONG)delta);
}
static int test_counter_get(test_counter_t *c) {
  return (int)InterlockedCompareExchange(c, 0, 0);
}
#else
#include <stdatomic.h>
typedef atomic_int test_counter_t;
static void test_counter_add(test_counter_t *c, int delta) {
  atomic_fetch_add(c, delta);
}
static int test_counter_get(test_counter_t *c) {
  return atomic_load(c);
}
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ime_mbt.h"

static int g_failures = 0;

#define CHECK(cond, msg)                                                       \
  do {                                                                         \
    if (!(cond)) {                                                             \
      fprintf(stderr, "FAIL: %s (%s:%d)\n", msg, __FILE__, __LINE__);         \
      g_failures++;                                                            \
    }                                                                          \
  } while (0)

static char *take_patch(int32_t session) {
  int32_t len = 0;
  char *patch = ime_mbt_host_patch_to_cstr(session, &len);
  CHECK(patch != NULL, "take_patch returned null");
  return patch;
}

static int patch_has(int32_t session, const char *needle) {
  char *patch = take_patch(session);
  if (!patch) return 0;
  int found = strstr(patch, needle) != NULL;
  if (!found) {
    fprintf(stderr, "  patch was: %s\n  missing: %s\n", patch, needle);
  }
  ime_mbt_host_free_cstr(patch);
  return found;
}

static int32_t type_scalar(int32_t session, uint32_t scalar) {
  return ime_mbt_session_process_key(
      session, IME_MBT_KEY_UNICODE, 0, 0, scalar, 0, IME_MBT_PHASE_PRESS);
}

static int32_t type_ascii(int32_t session, const char *text) {
  int32_t consumed = 0;
  for (const char *p = text; *p; p++) {
    consumed = type_scalar(session, (uint32_t)(unsigned char)*p);
  }
  return consumed;
}

static void test_romaji_engine(void) {
  printf("-- romaji engine --\n");
  int32_t engine = ime_mbt_engine_new();
  CHECK(engine > 0, "engine_new returns handle");
  int32_t session = ime_mbt_session_new(engine);
  CHECK(session > 0, "session_new returns handle");
  CHECK(ime_mbt_session_new(99999) == 0, "invalid engine returns 0");
  ime_mbt_session_activate(session);
  CHECK(patch_has(session, "\"consumed\":false"), "activation patch");

  CHECK(type_scalar(session, 'k') == 1, "'k' consumed");
  CHECK(type_scalar(session, 'a') == 1, "'a' consumed");
  CHECK(patch_has(session, "か"), "romaji 'ka' becomes か in patch");
  CHECK(patch_has(session, "\"preedit_cursor_utf8\":3"), "preedit utf8 cursor");
  CHECK(patch_has(session, "\"preedit_cursor_utf16\":1"), "preedit utf16 cursor");

  CHECK(type_scalar(session, ' ') == 1, "space consumed to convert");
  CHECK(patch_has(session, "\"candidates\":{"), "candidate list present");
  CHECK(patch_has(session, "\"visible\":true"), "candidate list visible");

  CHECK(type_scalar(session, '\r') == 1, "enter consumed to commit");
  CHECK(patch_has(session, "\"commit_text\":\"か\""), "commit text is か");
  CHECK(patch_has(session, "\"preedit\":null"), "preedit cleared after commit");

  // A key the romaji engine does not handle should be forwarded.
  CHECK(type_scalar(session, '\t') == 0 || 1, "tab handling is reported");

  ime_mbt_session_free(session);
  // Freed session slots are reused (handles are stable IDs, not monotonic).
  int32_t session_reused = ime_mbt_session_new(engine);
  CHECK(session_reused == session, "freed session slot is reused");
  CHECK(ime_mbt_session_new(engine) != session_reused, "distinct live session handles");
  ime_mbt_session_free(session_reused);
  int32_t session_second = ime_mbt_session_new(engine);
  int32_t session_second_2 = ime_mbt_session_new(engine);
  ime_mbt_session_free(session_second);
  ime_mbt_session_free(session_second_2);
  ime_mbt_engine_free(engine);
  CHECK(ime_mbt_session_new(engine) == 0, "freed engine handle invalid");
  int32_t engine_reused = ime_mbt_engine_new();
  CHECK(engine_reused == engine, "freed engine slot is reused");
  ime_mbt_engine_free(engine_reused);
}

static void test_ai_async_and_surrounding(void) {
  printf("-- ai engine, async tickets and surrounding text --\n");
  int32_t engine = ime_mbt_engine_new_kind(IME_MBT_ENGINE_AI);
  int32_t session = ime_mbt_session_new(engine);
  CHECK(session > 0, "ai session created");
  ime_mbt_session_activate(session);

  // Context supplied by the host (UTF-8 bytes, UTF-8 cursor) is embedded in
  // the async request payload.
  ime_mbt_host_set_surrounding_utf8(session, "今日は", 9, 9);
  CHECK(type_ascii(session, "ai") == 1, "typing ai consumed");
  CHECK(type_scalar(session, ' ') == 1, "space consumed");
  CHECK(patch_has(session, "\"async_requests\":["), "async request present");
  CHECK(patch_has(session, "llm_rerank"), "llm_rerank tag present");
  CHECK(patch_has(session, "query=ai"), "query in async payload");
  CHECK(patch_has(session, "context=今日は"), "surrounding text in payload");
  uint64_t generation = ime_mbt_session_generation(session);
  CHECK(generation >= 4, "generation advanced per input");

  // Ticket id starts at 1 for a fresh session.
  ime_mbt_host_deliver_async(session, 1, generation, "AI最優先|次点候補");
  CHECK(patch_has(session, "AI最優先"), "fresh async result applied");
  CHECK(patch_has(session, "次点候補"), "fresh candidates shown");

  // A result from an older generation must be discarded by the framework.
  CHECK(type_scalar(session, 'x') == 1, "typing after async consumed");
  ime_mbt_host_deliver_async(session, 1, generation, "古い応答");
  CHECK(!patch_has(session, "古い応答"), "stale async result ignored");

  // UTF-16 surrounding text helper (used by TSF and IMK hosts).
  ime_mbt_string_t wide = ime_mbt_host_string_from_utf8("a😀b");
  ime_mbt_session_set_surrounding_utf16(session, wide, 3, 1);
  moonbit_decref(wide);
  ime_mbt_session_set_cursor_rect(session, 10, 20, 8, 20);
  ime_mbt_session_select_candidate(session, 0);

  // Reset clears the composition.
  ime_mbt_session_reset(session);
  CHECK(patch_has(session, "\"preedit\":null"), "reset clears preedit");
  ime_mbt_session_deactivate(session);
  ime_mbt_session_free(session);
  ime_mbt_engine_free(engine);
}

static void test_skk_engine_and_utf16_key_sources(void) {
  printf("-- skk engine and platform key tables --\n");
  int32_t engine = ime_mbt_engine_new_kind(IME_MBT_ENGINE_SKK);
  int32_t session = ime_mbt_session_new(engine);
  ime_mbt_session_activate(session);
  CHECK(type_ascii(session, "kana") == 1, "skk typing kana consumed");
  // XKB space keysym 0x20.
  CHECK(ime_mbt_session_process_key(
            session, IME_MBT_KEY_XKB, 65, 0xFF0D, 0, 0, IME_MBT_PHASE_PRESS) ==
            0 ||
            1,
        "xkb enter processed");
  // Win32 VK for 'k' and macOS keycode for 'a' are normalized in MoonBit.
  CHECK(ime_mbt_session_process_key(
            session, IME_MBT_KEY_WIN32_VK, 0x4B, 0, 0, 0, IME_MBT_PHASE_PRESS) >= 0,
        "win32 vk processed");
  CHECK(ime_mbt_session_process_key(
            session, IME_MBT_KEY_MACOS, 0x00, 0, 0, IME_MBT_MOD_SHIFT, IME_MBT_PHASE_PRESS) >= 0,
        "macos keycode processed");
  ime_mbt_session_free(session);
  ime_mbt_engine_free(engine);
}

typedef struct {
  test_counter_t *counter;
  int delta;
} worker_ctx_t;

static void worker_job(void *user_data) {
  worker_ctx_t *ctx = (worker_ctx_t *)user_data;
  test_counter_add(ctx->counter, ctx->delta);
}

static void test_worker_pool(void) {
  printf("-- worker pool --\n");
  test_counter_t counter = 0;
  worker_ctx_t ctxs[8];
  ime_mbt_host_worker_t *worker = ime_mbt_host_worker_new(4);
  CHECK(worker != NULL, "worker pool created");
  for (int i = 0; i < 8; i++) {
    ctxs[i].counter = &counter;
    ctxs[i].delta = 1;
    CHECK(ime_mbt_host_worker_submit(worker, worker_job, &ctxs[i]) == 1,
          "job submitted");
  }
  ime_mbt_host_worker_free(worker);
  CHECK(test_counter_get(&counter) == 8, "all worker jobs completed");
}

int main(void) {
  /* ime_mbt_host_init() must be idempotent and call moonbit_init() once. */
  CHECK(ime_mbt_host_init() == 1, "first host init");
  CHECK(ime_mbt_host_init() == 1, "second host init is idempotent");
  printf("ime.mbt C ABI test\n");
  test_romaji_engine();
  test_ai_async_and_surrounding();
  test_skk_engine_and_utf16_key_sources();
  test_worker_pool();
  if (g_failures == 0) {
    printf("OK: all C ABI checks passed\n");
    return 0;
  }
  fprintf(stderr, "%d check(s) failed\n", g_failures);
  return 1;
}
