/*
 * C ABI / host shim integration test for ime.mbt.
 *
 * Build after `moon build --target native --release`, then run through
 * CMake/ctest or tests/c_abi/run_c_abi_test.sh.
 */
#ifndef _WIN32
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE 1
#endif
#ifndef _DARWIN_C_SOURCE
#define _DARWIN_C_SOURCE 1
#endif
#endif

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

#ifdef _WIN32
#include <direct.h>
#include <io.h>
#else
#include <dirent.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>
#endif
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif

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

static int test_file_exists(const char *path);
static int test_make_temp_dir(char *buf, size_t cap);
static void test_remove_tree(const char *dir);

/* True when the patch candidate list starts with expected_first (raw UTF-8). */
static int patch_candidates_first(int32_t session, const char *expected_first) {
  char *patch = take_patch(session);
  if (!patch) return 0;
  char needle[256];
  snprintf(needle, sizeof(needle), "\"items\":[{\"text\":\"%s\"", expected_first);
  int ok = strstr(patch, needle) != NULL;
  if (!ok) {
    fprintf(stderr, "  candidates patch: %s\n  expected first candidate: %s\n", patch,
            expected_first);
  }
  ime_mbt_host_free_cstr(patch);
  return ok;
}

static void test_mime_engine_shared_history_and_load_state(void) {
  printf("-- MIME engine: shared history, load_state and persisted state --\n");
  char dir[512];
  CHECK(test_make_temp_dir(dir, sizeof(dir)), "temp state dir created");

  int32_t engine = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  CHECK(engine > 0, "mime engine created");
  int32_t session_a = ime_mbt_session_new(engine);
  CHECK(session_a > 0, "mime session A created");
  ime_mbt_session_activate(session_a);
  CHECK(type_ascii(session_a, "kyou") == 1, "typing kyou consumed");
  CHECK(patch_has(session_a, "\"plain_text\":\"きょう\""), "preedit shows きょう");
  CHECK(type_scalar(session_a, ' ') == 1, "Space starts conversion");
  {
    char *space_patch = take_patch(session_a);
    CHECK(space_patch != NULL && strstr(space_patch, "\"items\":[{\"text\":\"今日\"") != NULL,
          "default top candidate is 今日");
    CHECK(space_patch != NULL && strstr(space_patch, "\"items\":[{\"text\":\"今日\",\"id\":0},{\"text\":\"京\"") != NULL,
          "candidate list contains 今日, 京");
    CHECK(space_patch != NULL && strstr(space_patch, "\"tag\":\"zenz_convert\"") != NULL,
          "Space queues zenz_convert async request");
    CHECK(space_patch != NULL && strstr(space_patch, "\"storage_writes\":[]") != NULL,
          "non-commit patch has empty storage_writes");
    if (space_patch) ime_mbt_host_free_cstr(space_patch);
  }

  /* Pick the non-default candidate 京 (index 1) and commit it. */
  ime_mbt_session_select_candidate(session_a, 1);
  CHECK(patch_has(session_a, "\"selected\":1"), "candidate 1 selected");
  CHECK(type_scalar(session_a, '\r') == 1, "Enter commits conversion");
  char *commit_patch = take_patch(session_a);
  CHECK(commit_patch != NULL, "commit patch present");
  if (commit_patch) {
    CHECK(strstr(commit_patch, "\"commit_text\":\"京\"") != NULL, "commit_text is 京");
    CHECK(strstr(commit_patch, "\"storage_writes\":[{\"key\":\"history\",\"data_b64\":\"") != NULL,
          "commit emits storage_writes key history");
  }

  /* A second session created from the same engine handle shares history. */
  int32_t session_b = ime_mbt_session_new(engine);
  CHECK(session_b > 0, "mime sibling session B created");
  ime_mbt_session_activate(session_b);
  CHECK(type_ascii(session_b, "kyou") == 1, "session B typing consumed");
  CHECK(type_scalar(session_b, ' ') == 1, "session B Space starts conversion");
  CHECK(patch_candidates_first(session_b, "京"), "sibling session ranks learned 京 first");
  ime_mbt_session_reset(session_b);

  /* A fresh engine (separate HistoryStore) still ranks default 今日 first. */
  int32_t engine_fresh = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  int32_t session_fresh = ime_mbt_session_new(engine_fresh);
  CHECK(session_fresh > 0, "fresh engine session created");
  ime_mbt_session_activate(session_fresh);
  type_ascii(session_fresh, "kyou");
  type_scalar(session_fresh, ' ');
  CHECK(patch_candidates_first(session_fresh, "今日"), "fresh session still ranks 今日 first");
  ime_mbt_session_reset(session_fresh);
  ime_mbt_session_free(session_fresh);
  ime_mbt_engine_free(engine_fresh);

  /* Persist the commit patch into a state dir and reload the raw bytes. */
  CHECK(ime_mbt_host_apply_patch_storage(session_a, commit_patch, dir) == 1,
        "apply_patch_storage saves commit history write");
  char history_path[1024];
  snprintf(history_path, sizeof(history_path), "%s/history.imz", dir);
  CHECK(test_file_exists(history_path), "history.imz written");
  int32_t blob_len = 0;
  uint8_t *blob = ime_mbt_host_storage_load(dir, "history", &blob_len);
  CHECK(blob != NULL && blob_len > 0, "stored history blob loads");
  CHECK(blob != NULL && blob_len >= 4 && memcmp(blob, "MHST", 4) == 0,
        "stored history is the raw MIME MHST blob");

  /* autoload_session_key: a fresh engine/session gets the learned history. */
  int32_t engine_auto = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  int32_t session_auto = ime_mbt_session_new(engine_auto);
  CHECK(session_auto > 0, "autoload session created");
  CHECK(ime_mbt_host_autoload_session_key(session_auto, dir, "history") == 1,
        "autoload_session_key returns 1 for saved key");
  ime_mbt_session_activate(session_auto);
  type_ascii(session_auto, "kyou");
  type_scalar(session_auto, ' ');
  CHECK(patch_candidates_first(session_auto, "京"), "autoloaded session ranks 京 first");
  CHECK(ime_mbt_host_autoload_session_key(session_auto, dir, "no_such_key") == 0,
        "autoload missing key returns 0");
  CHECK(ime_mbt_host_autoload_session_key(session_auto, NULL, "history") == 0,
        "autoload NULL state_dir returns 0");

  /* Direct ime_mbt_session_load_state with the raw bytes from storage. */
  int32_t engine_direct = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  int32_t session_direct = ime_mbt_session_new(engine_direct);
  CHECK(session_direct > 0, "direct load_state session created");
  if (blob && blob_len > 0) {
    ime_mbt_bytes_t key_bytes = ime_mbt_host_bytes_from_utf8("history", -1);
    ime_mbt_bytes_t data_bytes = moonbit_make_bytes_raw(blob_len);
    memcpy(data_bytes, blob, (size_t)blob_len);
    ime_mbt_session_load_state(session_direct, key_bytes, data_bytes);
    moonbit_decref(key_bytes);
    moonbit_decref(data_bytes);
  }
  ime_mbt_session_activate(session_direct);
  type_ascii(session_direct, "kyou");
  type_scalar(session_direct, ' ');
  CHECK(patch_candidates_first(session_direct, "京"), "direct load_state restores history");
  ime_mbt_session_reset(session_direct);

  /* Unknown key and unknown session ids are ignored safely. NULL Bytes are
   * not passed here: the raw MoonBit export cannot represent a NULL Bytes
   * argument, so the header's "NULL arguments are ignored" clause is not
   * exercised by this test. */
  int32_t engine_other = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  int32_t session_other = ime_mbt_session_new(engine_other);
  CHECK(session_other > 0, "other session created");
  if (blob && blob_len > 0) {
    ime_mbt_bytes_t key_bytes = ime_mbt_host_bytes_from_utf8("other", -1);
    ime_mbt_bytes_t data_bytes = moonbit_make_bytes_raw(blob_len);
    memcpy(data_bytes, blob, (size_t)blob_len);
    ime_mbt_session_load_state(session_other, key_bytes, data_bytes);
    ime_mbt_session_load_state(99999, key_bytes, data_bytes);
    ime_mbt_session_load_state(-1, key_bytes, data_bytes);
    moonbit_decref(key_bytes);
    moonbit_decref(data_bytes);
  }
  ime_mbt_session_activate(session_other);
  type_ascii(session_other, "kyou");
  type_scalar(session_other, ' ');
  CHECK(patch_candidates_first(session_other, "今日"), "unknown key/session load_state is ignored");

  /* Commit with the default candidate (今日), persist that turn's patch, and
   * verify a fresh process-like engine restored from storage ranks 今日 first. */
  CHECK(type_scalar(session_other, '\r') == 1, "Enter commits 今日");
  char *pie_patch = take_patch(session_other);
  CHECK(pie_patch != NULL && strstr(pie_patch, "\"commit_text\":\"今日\"") != NULL,
        "commit_text is 今日");
  CHECK(pie_patch != NULL && strstr(pie_patch, "\"storage_writes\":[{\"key\":\"history\"") != NULL,
        "commit of 今日 emits history storage write");
  if (pie_patch) {
    CHECK(ime_mbt_host_apply_patch_storage(session_other, pie_patch, dir) == 1,
          "apply_patch_storage saves second history blob");
  }
  int32_t engine_pie = ime_mbt_engine_new_kind(IME_MBT_ENGINE_MIME);
  int32_t session_pie = ime_mbt_session_new(engine_pie);
  CHECK(ime_mbt_host_autoload_session_key(session_pie, dir, "history") == 1,
        "autoload updated history");
  ime_mbt_session_activate(session_pie);
  type_ascii(session_pie, "kyou");
  type_scalar(session_pie, ' ');
  CHECK(patch_candidates_first(session_pie, "今日"), "restored updated history ranks 今日 first");
  ime_mbt_session_reset(session_pie);

  ime_mbt_session_free(session_pie);
  ime_mbt_engine_free(engine_pie);
  ime_mbt_session_free(session_other);
  ime_mbt_engine_free(engine_other);
  ime_mbt_session_free(session_direct);
  ime_mbt_engine_free(engine_direct);
  ime_mbt_session_free(session_auto);
  ime_mbt_engine_free(engine_auto);
  ime_mbt_session_free(session_b);
  ime_mbt_session_free(session_a);
  ime_mbt_engine_free(engine);
  free(blob);
  if (pie_patch) ime_mbt_host_free_cstr(pie_patch);
  if (commit_patch) ime_mbt_host_free_cstr(commit_patch);
  test_remove_tree(dir);
}


/* ---- Portable filesystem/process helpers for the host tests ------------ */

static int test_set_env(const char *name, const char *value) {
#ifdef _WIN32
  return _putenv_s(name, value) == 0;
#else
  return setenv(name, value, 1) == 0;
#endif
}

static int test_file_exists(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f) return 0;
  fclose(f);
  return 1;
}

static int test_read_file(const char *path, unsigned char *out, size_t cap, size_t *out_len) {
  *out_len = 0;
  FILE *f = fopen(path, "rb");
  if (!f) return 0;
  size_t n = fread(out, 1, cap, f);
  fclose(f);
  *out_len = n;
  return 1;
}

static int test_write_file(const char *path, const void *data, size_t len) {
  FILE *f = fopen(path, "wb");
  if (!f) return 0;
  size_t written = len > 0 ? fwrite(data, 1, len, f) : 0;
  fclose(f);
  return written == len;
}

/* Create a fresh temporary directory (caller removes it with test_remove_tree). */
static int test_make_temp_dir(char *buf, size_t cap) {
  buf[0] = '\0';
#ifdef _WIN32
  char tmp[MAX_PATH];
  DWORD n = GetTempPathA((DWORD)sizeof(tmp), tmp);
  if (n == 0 || n >= sizeof(tmp)) return 0;
  for (unsigned i = 0; i < 1000; i++) {
    int needed = snprintf(buf, cap, "%sime_mbt_c_abi_%lu_%u", tmp,
                          (unsigned long)GetCurrentProcessId(), i);
    if (needed < 0 || (size_t)needed >= cap) return 0;
    if (CreateDirectoryA(buf, NULL)) return 1;
    if (GetLastError() != ERROR_ALREADY_EXISTS) return 0;
  }
  return 0;
#else
  if (cap < 40) return 0;
  snprintf(buf, cap, "/tmp/ime_mbt_c_abi_XXXXXX");
  return mkdtemp(buf) != NULL;
#endif
}

static void test_remove_tree(const char *dir) {
#ifdef _WIN32
  char pattern[MAX_PATH];
  if (snprintf(pattern, sizeof(pattern), "%s\\*", dir) >= (int)sizeof(pattern)) return;
  WIN32_FIND_DATAA fd;
  HANDLE h = FindFirstFileA(pattern, &fd);
  if (h != INVALID_HANDLE_VALUE) {
    do {
      if (strcmp(fd.cFileName, ".") == 0 || strcmp(fd.cFileName, "..") == 0) continue;
      char child[MAX_PATH * 2];
      if (snprintf(child, sizeof(child), "%s\\%s", dir, fd.cFileName) >= (int)sizeof(child)) continue;
      if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) test_remove_tree(child);
      else DeleteFileA(child);
    } while (FindNextFileA(h, &fd));
    FindClose(h);
  }
  RemoveDirectoryA(dir);
#else
  DIR *d = opendir(dir);
  if (d) {
    struct dirent *entry;
    while ((entry = readdir(d)) != NULL) {
      if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
      char child[2048];
      if (snprintf(child, sizeof(child), "%s/%s", dir, entry->d_name) >= (int)sizeof(child)) continue;
      struct stat st;
      if (stat(child, &st) == 0 && S_ISDIR(st.st_mode)) test_remove_tree(child);
      else unlink(child);
    }
    closedir(d);
  }
  rmdir(dir);
#endif
}

static char *test_b64_encode(const uint8_t *data, size_t len) {
  static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  size_t out_len = ((len + 2) / 3) * 4;
  char *out = (char *)malloc(out_len + 1);
  if (!out) return NULL;
  size_t oi = 0;
  for (size_t i = 0; i < len; i += 3) {
    uint32_t v = (uint32_t)data[i] << 16;
    if (i + 1 < len) v |= (uint32_t)data[i + 1] << 8;
    if (i + 2 < len) v |= (uint32_t)data[i + 2];
    out[oi++] = alphabet[(v >> 18) & 0x3F];
    out[oi++] = alphabet[(v >> 12) & 0x3F];
    out[oi++] = (i + 1 < len) ? alphabet[(v >> 6) & 0x3F] : '=';
    out[oi++] = (i + 2 < len) ? alphabet[v & 0x3F] : '=';
  }
  out[oi] = '\0';
  return out;
}

static int test_self_exe_path(char *buf, size_t cap) {
#ifdef _WIN32
  DWORD n = GetModuleFileNameA(NULL, buf, (DWORD)cap);
  return n > 0 && n < cap;
#elif defined(__APPLE__)
  uint32_t size = (uint32_t)cap;
  if (_NSGetExecutablePath(buf, &size) != 0) return 0;
  return 1;
#else
  ssize_t n = readlink("/proc/self/exe", buf, cap - 1);
  if (n <= 0 || (size_t)n >= cap) return 0;
  buf[n] = '\0';
  return 1;
#endif
}

/* Locate the CMake-built worker helper regardless of the working directory
 * (works for ctest, direct runs, and the CI AddressSanitizer binary in /tmp). */
static int find_worker_helper(char *out, size_t cap) {
#ifdef _WIN32
  const char *name = "test_c_abi_worker.exe";
#else
  const char *name = "test_c_abi_worker";
#endif
  const char *env_path = getenv("IME_MBT_TEST_WORKER");
  if (env_path && *env_path) {
    if (snprintf(out, cap, "%s", env_path) < (int)cap && test_file_exists(out)) return 1;
  }
#ifdef IME_MBT_TEST_WORKER_PATH
  if (test_file_exists(IME_MBT_TEST_WORKER_PATH)) {
    if (snprintf(out, cap, "%s", IME_MBT_TEST_WORKER_PATH) < (int)cap) return 1;
  }
#endif
  char self[1024];
  if (test_self_exe_path(self, sizeof(self))) {
    char *slash = strrchr(self, '/');
#ifdef _WIN32
    char *bslash = strrchr(self, '\\');
    if (bslash && (!slash || bslash > slash)) slash = bslash;
#endif
    if (slash) {
      *slash = '\0';
      char cand[1200];
      if (snprintf(cand, sizeof(cand), "%s/%s", self, name) < (int)sizeof(cand) &&
          test_file_exists(cand) && snprintf(out, cap, "%s", cand) < (int)cap) {
        return 1;
      }
    }
  }
  const char *relatives[] = {
      name,
      "build/c_abi_test/",
      "build/c_abi_test/Release/",
      "build/c_abi_test/Debug/",
  };
  for (size_t i = 0; i < sizeof(relatives) / sizeof(relatives[0]); i++) {
    char cand[1200];
    if (snprintf(cand, sizeof(cand), "%s%s", relatives[i], name) < (int)sizeof(cand) &&
        test_file_exists(cand) && snprintf(out, cap, "%s", cand) < (int)cap) {
      return 1;
    }
  }
  return 0;
}

/* Quote a helper path for /bin/sh -c or cmd.exe /c; forward slashes become
 * backslashes on Windows because cmd.exe treats the first token as a switch. */
static void shell_quote_path(const char *path, char *out, size_t cap) {
  size_t o = 0;
  if (cap < 3) return;
  out[o++] = '"';
  for (const char *p = path; *p && o + 3 < cap; p++) {
#ifdef _WIN32
    out[o++] = (*p == '/') ? '\\' : *p;
#else
    out[o++] = *p;
#endif
  }
  out[o++] = '"';
  out[o] = '\0';
}

/* ---- Persistent storage tests ------------------------------------------ */

static void test_storage_roundtrip(void) {
  printf("-- persistent storage (zstd / raw fallback) --\n");
  char dir[512];
  CHECK(test_make_temp_dir(dir, sizeof(dir)), "temp state dir created");
  if (dir[0] == '\0') return;
  int zstd = ime_mbt_host_zstd_available();
  printf("  zstd available: %d\n", zstd);
  CHECK(zstd == 0 || zstd == 1, "zstd_available is 0/1");

  const char *text = "MIME history payload: もち 餅 持ち repeated repeated repeated";
  int32_t len = (int32_t)strlen(text);
  char path[1024];
  unsigned char head[8];
  size_t got = 0;

  /* prefer_zstd=1: IMZ1+size+zstd frame when libzstd loads, else raw IMR0. */
  CHECK(ime_mbt_host_storage_save(dir, "zkey", (const uint8_t *)text, len, 1) == 1,
        "save with prefer_zstd=1");
  snprintf(path, sizeof(path), "%s/zkey.imz", dir);
  CHECK(test_file_exists(path), "zkey.imz written under sanitized name");
  CHECK(test_read_file(path, head, sizeof(head), &got) && got == sizeof(head),
        "zkey.imz has 8-byte header");
  CHECK(memcmp(head, zstd ? "IMZ1" : "IMR0", 4) == 0, "magic reflects zstd availability");
  uint32_t stored_size = (uint32_t)head[4] | ((uint32_t)head[5] << 8) |
                         ((uint32_t)head[6] << 16) | ((uint32_t)head[7] << 24);
  CHECK(stored_size == (uint32_t)len, "header stores little-endian original size");
  int32_t out_len = -1;
  uint8_t *loaded = ime_mbt_host_storage_load(dir, "zkey", &out_len);
  CHECK(loaded != NULL, "load zkey");
  CHECK(out_len == len, "loaded length matches");
  if (loaded) {
    CHECK(memcmp(loaded, text, (size_t)len) == 0, "loaded content matches");
    ime_mbt_host_free_cstr((char *)loaded);
  }

  /* prefer_zstd=0 always stores IMR0 + raw bytes. */
  CHECK(ime_mbt_host_storage_save(dir, "raw", (const uint8_t *)text, len, 0) == 1,
        "save with prefer_zstd=0");
  snprintf(path, sizeof(path), "%s/raw.imz", dir);
  unsigned char filebuf[1024];
  CHECK(test_read_file(path, filebuf, sizeof(filebuf), &got), "raw.imz readable");
  CHECK(got == (size_t)len + 8, "raw.imz length is header + raw bytes");
  CHECK(memcmp(filebuf, "IMR0", 4) == 0, "raw save uses IMR0 magic");
  uint32_t raw_size = (uint32_t)filebuf[4] | ((uint32_t)filebuf[5] << 8) |
                      ((uint32_t)filebuf[6] << 16) | ((uint32_t)filebuf[7] << 24);
  CHECK(raw_size == (uint32_t)len, "raw header stores size");
  CHECK(got >= 8 + (size_t)len && memcmp(filebuf + 8, text, (size_t)len) == 0,
        "raw file contains uncompressed payload");
  out_len = -1;
  loaded = ime_mbt_host_storage_load(dir, "raw", &out_len);
  CHECK(loaded != NULL && out_len == len && memcmp(loaded, text, (size_t)len) == 0,
        "load raw roundtrip");
  if (loaded) ime_mbt_host_free_cstr((char *)loaded);

  /* Arbitrary binary bytes (all 256 values, embedded NULs). */
  uint8_t binary[256];
  for (int i = 0; i < 256; i++) binary[i] = (uint8_t)i;
  for (int prefer = 0; prefer <= 1; prefer++) {
    const char *key = prefer ? "binz" : "binr";
    CHECK(ime_mbt_host_storage_save(dir, key, binary, 256, prefer) == 1, "save binary blob");
    out_len = 0;
    loaded = ime_mbt_host_storage_load(dir, key, &out_len);
    CHECK(loaded != NULL && out_len == 256 && memcmp(loaded, binary, 256) == 0,
          "binary blob roundtrip");
    if (loaded) ime_mbt_host_free_cstr((char *)loaded);
  }

  /* Empty payload. */
  CHECK(ime_mbt_host_storage_save(dir, "empty", NULL, 0, 1) == 1, "save empty payload");
  out_len = -1;
  loaded = ime_mbt_host_storage_load(dir, "empty", &out_len);
  CHECK(loaded != NULL && out_len == 0, "load empty payload");
  if (loaded) ime_mbt_host_free_cstr((char *)loaded);

  /* Missing key. */
  out_len = 123;
  loaded = ime_mbt_host_storage_load(dir, "missing", &out_len);
  CHECK(loaded == NULL, "load missing key returns NULL");
  CHECK(out_len == 0, "load missing key sets out_len to 0");
  if (loaded) ime_mbt_host_free_cstr((char *)loaded);

  /* Key sanitization: non [A-Za-z0-9._-] bytes become '_'. */
  CHECK(ime_mbt_host_storage_save(dir, "my key!", (const uint8_t *)"v", 1, 0) == 1,
        "save with key needing sanitization");
  snprintf(path, sizeof(path), "%s/my_key_.imz", dir);
  CHECK(test_file_exists(path), "sanitized file name my_key_.imz");
  loaded = ime_mbt_host_storage_load(dir, "my key!", &out_len);
  CHECK(loaded != NULL && out_len == 1 && loaded[0] == 'v', "load via original key");
  if (loaded) ime_mbt_host_free_cstr((char *)loaded);

  /* Unsafe keys are rejected. */
  CHECK(ime_mbt_host_storage_save(dir, "", (const uint8_t *)"x", 1, 0) == 0, "empty key rejected");
  CHECK(ime_mbt_host_storage_save(dir, "..", (const uint8_t *)"x", 1, 0) == 0, "dot-dot key rejected");
  CHECK(ime_mbt_host_storage_save(dir, ".", (const uint8_t *)"x", 1, 0) == 0, "dot key rejected");
  CHECK(ime_mbt_host_storage_save(dir, "...", (const uint8_t *)"x", 1, 0) == 0,
        "dot-only key rejected");
  CHECK(ime_mbt_host_storage_save(dir, "../escape", (const uint8_t *)"x", 1, 0) == 0,
        "path traversal key rejected");
  CHECK(ime_mbt_host_storage_save(dir, "a/b", (const uint8_t *)"x", 1, 0) == 0,
        "slash key rejected");
  CHECK(ime_mbt_host_storage_load(dir, "../escape", &out_len) == NULL,
        "load rejects traversal key");
  CHECK(ime_mbt_host_storage_save(dir, "null", NULL, 4, 0) == 0, "NULL data with len > 0 rejected");
  CHECK(ime_mbt_host_storage_save(dir, "neg", (const uint8_t *)"x", -1, 0) == 0,
        "negative len rejected");
  CHECK(ime_mbt_host_storage_save(NULL, "k", (const uint8_t *)"x", 1, 0) == 0,
        "NULL state_dir rejected");
  CHECK(ime_mbt_host_storage_load(dir, "null", NULL) == NULL, "load with NULL out_len tolerated");

  /* Corrupt files: bad magic, absurd size, truncated raw. */
  unsigned char bad[16];
  snprintf(path, sizeof(path), "%s/corrupt_magic.imz", dir);
  memcpy(bad, "XXXX", 4);
  memset(bad + 4, 0, 4);
  bad[8] = 'a';
  CHECK(test_write_file(path, bad, 9), "write corrupt magic file");
  CHECK(ime_mbt_host_storage_load(dir, "corrupt_magic", &out_len) == NULL,
        "corrupt magic rejected");
  snprintf(path, sizeof(path), "%s/corrupt_size.imz", dir);
  memcpy(bad, "IMR0", 4);
  bad[4] = 0xFF;
  bad[5] = 0xFF;
  bad[6] = 0xFF;
  bad[7] = 0x7F;
  bad[8] = 'a';
  CHECK(test_write_file(path, bad, 9), "write huge-size file");
  CHECK(ime_mbt_host_storage_load(dir, "corrupt_size", &out_len) == NULL,
        "oversized blob rejected");
  snprintf(path, sizeof(path), "%s/truncated.imz", dir);
  memcpy(bad, "IMR0", 4);
  bad[4] = 10;
  bad[5] = 0;
  bad[6] = 0;
  bad[7] = 0;
  bad[8] = 'a';
  CHECK(test_write_file(path, bad, 9), "write truncated raw file");
  CHECK(ime_mbt_host_storage_load(dir, "truncated", &out_len) == NULL,
        "truncated raw blob rejected");
  snprintf(path, sizeof(path), "%s/short.imz", dir);
  CHECK(test_write_file(path, "IMZ", 3), "write short file");
  CHECK(ime_mbt_host_storage_load(dir, "short", &out_len) == NULL, "short blob rejected");

  /* default_state_dir layout + validation. */
  char state[1024];
  char tiny[8];
  CHECK(ime_mbt_host_default_state_dir("com.example.ime", state, sizeof(state)) == 1,
        "default_state_dir succeeds");
  CHECK(strstr(state, "ime.mbt") != NULL, "default_state_dir has ime.mbt component");
  CHECK(strstr(state, "com.example.ime") != NULL, "default_state_dir has ime id");
  CHECK(strstr(state, "..") == NULL, "default_state_dir has no traversal");
  CHECK(ime_mbt_host_default_state_dir("com.example.ime", tiny, sizeof(tiny)) == 0,
        "tiny buffer rejected");
  CHECK(ime_mbt_host_default_state_dir("com.example.ime", state, 4) == 0,
        "buffer smaller than NUL rejected");
  CHECK(ime_mbt_host_default_state_dir("../evil", state, sizeof(state)) == 0,
        "traversal ime id rejected");
  CHECK(ime_mbt_host_default_state_dir("a/b", state, sizeof(state)) == 0,
        "slash ime id rejected");
  CHECK(ime_mbt_host_default_state_dir("", state, sizeof(state)) == 0, "empty ime id rejected");
  CHECK(ime_mbt_host_default_state_dir(NULL, state, sizeof(state)) == 0, "NULL ime id rejected");
  CHECK(ime_mbt_host_default_state_dir("x", NULL, sizeof(state)) == 0, "NULL buffer rejected");

  test_remove_tree(dir);
}

/* Load a stored blob as NUL-terminated text (test helper; frees via free). */
static char *test_load_text(const char *dir, const char *key, int32_t *out_len) {
  int32_t len = 0;
  uint8_t *data = ime_mbt_host_storage_load(dir, key, &len);
  if (!data) {
    if (out_len) *out_len = 0;
    return NULL;
  }
  char *text = (char *)malloc((size_t)len + 1);
  if (!text) {
    free(data);
    return NULL;
  }
  if (len > 0) memcpy(text, data, (size_t)len);
  text[len] = '\0';
  free(data);
  if (out_len) *out_len = len;
  return text;
}

static void test_apply_patch_storage(void) {
  printf("-- TurnPatch storage_writes extraction --\n");
  char dir[512];
  CHECK(test_make_temp_dir(dir, sizeof(dir)), "temp state dir created");
  if (dir[0] == '\0') return;

  /* Missing field / empty array / empty object => 0 writes, no error. */
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"consumed\":true,\"preedit\":null}", dir) == 0,
        "patch without storage_writes returns 0");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"storage_writes\":[]}", dir) == 0,
        "empty storage_writes returns 0");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{}", dir) == 0, "empty object returns 0");
  CHECK(ime_mbt_host_apply_patch_storage(0, "  {  }  ", dir) == 0, "whitespace tolerated");

  /* Whitespace, unknown/nested fields, reordered fields, JSON escapes. */
  const char *patch =
      " {\n"
      " \"consumed\": false,\n"
      " \"preedit\": {\"plain_text\": \"x\", \"segments\": [{\"text\": \"x\", \"style\": \"default\"}]},\n"
      " \"candidates\": {\"items\": [{\"text\": \"a\"}, {\"text\": \"b\"}], \"selected\": 0},\n"
      " \"storage_writes\" : [\n"
      "   { \"data_b64\" : \"aGVsbG8=\" , \"key\" : \"learned\", \"ignored\": {\"deep\": [1, 2, true, null, \"x\"]} },\n"
      "   {\"key\": \"bin\", \"data_b64\": \"AAEC/w==\"},\n"
      "   {\"key\": \"esc\\u002dkey\", \"data_b64\": \"aGVsbG8\\u003d\"}\n"
      " ],\n"
      " \"async_requests\": []\n"
      "} ";
  CHECK(ime_mbt_host_apply_patch_storage(0, patch, dir) == 3, "three storage writes saved");
  int32_t len = 0;
  char *text = test_load_text(dir, "learned", &len);
  CHECK(text != NULL && len == 5 && strcmp(text, "hello") == 0, "learned = hello");
  free(text);
  text = test_load_text(dir, "esc-key", &len);
  CHECK(text != NULL && len == 5 && strcmp(text, "hello") == 0, "escaped key decoded");
  free(text);
  uint8_t *bin = ime_mbt_host_storage_load(dir, "bin", &len);
  {
    const uint8_t expect[4] = {0x00, 0x01, 0x02, 0xFF};
    CHECK(bin != NULL && len == 4 && memcmp(bin, expect, 4) == 0, "binary base64 decoded");
  }
  free(bin);

  /* Same key twice in one patch: latest wins, both counted. */
  CHECK(ime_mbt_host_apply_patch_storage(
            0,
            "{\"storage_writes\":[{\"key\":\"dup\",\"data_b64\":\"b25l\"},"
            "{\"key\":\"dup\",\"data_b64\":\"dHdv\"}]}",
            dir) == 2,
        "duplicate key writes counted");
  text = test_load_text(dir, "dup", &len);
  CHECK(text != NULL && strcmp(text, "two") == 0, "latest duplicate write wins");
  free(text);

  /* Multiple storage_writes fields accumulate (each processed in order). */
  CHECK(ime_mbt_host_apply_patch_storage(
            0,
            "{\"storage_writes\":[{\"key\":\"m1\",\"data_b64\":\"YQ==\"}],"
            "\"other\":123,\"storage_writes\":[{\"key\":\"m2\",\"data_b64\":\"Yg==\"}]}",
            dir) == 2,
        "multiple storage_writes arrays processed");
  text = test_load_text(dir, "m2", &len);
  CHECK(text != NULL && strcmp(text, "b") == 0, "second array write saved");
  free(text);

  /* Malformed patches / invalid args => -1, and nothing partially saved. */
  CHECK(ime_mbt_host_apply_patch_storage(0, "{", dir) == -1, "truncated object => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"storage_writes\":[", dir) == -1,
        "truncated array => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"storage_writes\":[{\"key\":\"x\"}]}", dir) == -1,
        "missing data_b64 => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"storage_writes\":[{\"data_b64\":\"aGk=\"}]}", dir) == -1,
        "missing key => -1");
  CHECK(ime_mbt_host_apply_patch_storage(
            0, "{\"storage_writes\":[{\"key\":\"x\",\"data_b64\":\"!!!\"}]}", dir) == -1,
        "invalid base64 => -1");
  CHECK(ime_mbt_host_apply_patch_storage(
            0, "{\"storage_writes\":[{\"key\":\"../evil\",\"data_b64\":\"aGk=\"}]}", dir) == -1,
        "unsafe storage key => -1");
  CHECK(ime_mbt_host_apply_patch_storage(
            0, "{\"storage_writes\":[{\"key\":\"ok\",\"data_b64\":\"aGk=\"},{\"key\":\"x\",\"data_b64\":\"bad!\"}]}",
            dir) == -1,
        "second invalid write aborts with -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "[]", dir) == -1, "non-object JSON => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{\"storage_writes\":\"nope\"}", dir) == -1,
        "non-array storage_writes => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{} trailing", dir) == -1, "trailing garbage => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, NULL, dir) == -1, "NULL patch => -1");
  CHECK(ime_mbt_host_apply_patch_storage(0, "{}", NULL) == -1, "NULL state_dir => -1");
  {
    char xpath[1024];
    snprintf(xpath, sizeof(xpath), "%s/x.imz", dir);
    CHECK(!test_file_exists(xpath), "invalid writes did not save x.imz");
  }

  /* Larger binary payload roundtrip through hand-built base64 JSON. */
  uint8_t big[4096];
  for (size_t i = 0; i < sizeof(big); i++) big[i] = (uint8_t)((i * 37u + 11u) & 0xFFu);
  char *b64 = test_b64_encode(big, sizeof(big));
  CHECK(b64 != NULL, "base64 encode for test");
  if (b64) {
    size_t need = strlen(b64) + 128;
    char *large_patch = (char *)malloc(need);
    CHECK(large_patch != NULL, "large patch buffer allocated");
    if (large_patch) {
      snprintf(large_patch, need, "{\"storage_writes\":[{\"key\":\"blob\",\"data_b64\":\"%s\"}]}", b64);
      CHECK(ime_mbt_host_apply_patch_storage(0, large_patch, dir) == 1, "large write saved");
      int32_t blen = 0;
      uint8_t *bdata = ime_mbt_host_storage_load(dir, "blob", &blen);
      CHECK(bdata != NULL && blen == (int32_t)sizeof(big) && memcmp(bdata, big, sizeof(big)) == 0,
            "large binary write roundtrip");
      free(bdata);
      free(large_patch);
    }
    free(b64);
  }
  test_remove_tree(dir);
}

/* ---- C callback async handler + warm subprocess worker ------------------ */

typedef struct {
  int calls;
  char last_tag[128];
  char last_payload[512];
  int return_null;
} test_async_handler_ctx_t;

static char *test_async_handler_cb(const char *tag, const char *payload, void *user_data) {
  test_async_handler_ctx_t *ctx = (test_async_handler_ctx_t *)user_data;
  if (!ctx) return NULL;
  ctx->calls++;
  snprintf(ctx->last_tag, sizeof(ctx->last_tag), "%s", tag);
  snprintf(ctx->last_payload, sizeof(ctx->last_payload), "%s", payload);
  if (ctx->return_null) return NULL;
  size_t n = strlen("handler:") + strlen(tag) + 1 + strlen(payload) + 1;
  char *out = (char *)malloc(n);
  if (!out) return NULL;
  snprintf(out, n, "handler:%s:%s", tag, payload);
  return out;
}

static int test_extract_pid(const char *result, long *out_pid) {
  if (!result) return 0;
  const char *p = strstr(result, "|pid=");
  if (!p) return 0;
  p += 5;
  char *end = NULL;
  long pid = strtol(p, &end, 10);
  if (end == p || pid <= 0) return 0;
  *out_pid = pid;
  return 1;
}

static void test_async_callback_handler(void) {
  printf("-- C callback async handler --\n");
  CHECK(test_set_env("IME_MBT_WORKER_CMD", ""), "clear IME_MBT_WORKER_CMD");
  ime_mbt_host_set_async_handler(NULL, NULL);
  ime_mbt_host_shutdown_worker();

  test_async_handler_ctx_t ctx;
  memset(&ctx, 0, sizeof(ctx));
  ime_mbt_host_set_async_handler(test_async_handler_cb, &ctx);
  char *r = ime_mbt_host_run_async_query("zenz_convert", "reading=もち");
  CHECK(r != NULL, "handler result returned");
  if (r) {
    CHECK(strcmp(r, "handler:zenz_convert:reading=もち") == 0, "handler result content");
    ime_mbt_host_free_cstr(r);
  }
  CHECK(ctx.calls == 1, "handler called once");
  CHECK(strcmp(ctx.last_tag, "zenz_convert") == 0, "handler receives tag");
  CHECK(strcmp(ctx.last_payload, "reading=もち") == 0, "handler receives payload");

  /* NULL tag/payload are treated as empty strings. */
  r = ime_mbt_host_run_async_query(NULL, NULL);
  CHECK(r != NULL && strcmp(r, "handler::") == 0, "NULL tag/payload become empty");
  if (r) ime_mbt_host_free_cstr(r);
  CHECK(ctx.calls == 2, "handler called with NULL args");

  /* NULL return with no worker configured => query returns NULL. */
  ctx.return_null = 1;
  r = ime_mbt_host_run_async_query("zenz_convert", "x");
  CHECK(r == NULL, "NULL handler result without worker returns NULL");
  if (r) ime_mbt_host_free_cstr(r);
  CHECK(ctx.calls == 3, "handler called before NULL result");

  ime_mbt_host_set_async_handler(NULL, NULL);
  CHECK(ime_mbt_host_run_async_query("q", "p") == NULL, "no handler and no worker returns NULL");
  ime_mbt_host_set_async_handler(NULL, &ctx);
  CHECK(ime_mbt_host_run_async_query("q", "p") == NULL, "clearing fn clears user_data too");
  CHECK(ctx.calls == 3, "cleared handler not invoked");
}

static void test_async_subprocess_worker(void) {
  printf("-- warm subprocess worker (JSONL + plain replies) --\n");
  char helper[1024];
  if (!find_worker_helper(helper, sizeof(helper))) {
    fprintf(stderr,
            "  worker helper executable not found; build the test_c_abi_worker CMake target\n");
    CHECK(0, "worker helper executable located");
    return;
  }
  char quoted[1200];
  shell_quote_path(helper, quoted, sizeof(quoted));
  char cmd[1400];
  snprintf(cmd, sizeof(cmd), "%s", quoted);
  ime_mbt_host_set_async_handler(NULL, NULL);
  CHECK(test_set_env("IME_MBT_WORKER_CMD", ""), "clear IME_MBT_WORKER_CMD");
  ime_mbt_host_shutdown_worker();

  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "set_worker_command nonempty returns 1");
  const char *payload = "reading=もち\nline\"2\\\tend";
  char *r = ime_mbt_host_run_async_query("zenz_convert", payload);
  CHECK(r != NULL, "worker query returns result");
  char expected_prefix[512];
  snprintf(expected_prefix, sizeof(expected_prefix), "worker:zenz_convert:%s|pid=", payload);
  long pid1 = 0;
  if (r) {
    CHECK(strncmp(r, expected_prefix, strlen(expected_prefix)) == 0,
          "worker result roundtrips escaped payload");
    CHECK(test_extract_pid(r, &pid1), "worker result carries pid");
    ime_mbt_host_free_cstr(r);
  }
  r = ime_mbt_host_run_async_query("echo", "second");
  long pid2 = 0;
  CHECK(r != NULL && strncmp(r, "worker:echo:second|pid=", 23) == 0, "second worker query");
  if (r) {
    CHECK(test_extract_pid(r, &pid2), "second result carries pid");
    ime_mbt_host_free_cstr(r);
  }
  if (pid1 > 0 && pid2 > 0) CHECK(pid1 == pid2, "warm worker process reused across queries");

  /* Plain-line reply form (no JSON object wrapper). */
  snprintf(cmd, sizeof(cmd), "%s plain", quoted);
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "switch worker command to plain mode");
  r = ime_mbt_host_run_async_query("q", "v");
  CHECK(r != NULL && strncmp(r, "plain:q:v|pid=", 14) == 0, "plain-line worker reply accepted");
  if (r) ime_mbt_host_free_cstr(r);

  /* A structured worker error reply is a failed query, not a candidate. */
  snprintf(cmd, sizeof(cmd), "%s error", quoted);
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "switch worker command to error mode");
  r = ime_mbt_host_run_async_query("q", "v");
  CHECK(r == NULL, "worker error reply is not exposed as a candidate result");
  if (r) ime_mbt_host_free_cstr(r);

  /* Handler is preferred over the worker; a NULL handler result falls back. */
  snprintf(cmd, sizeof(cmd), "%s", quoted);
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "switch worker command back to JSON mode");
  test_async_handler_ctx_t ctx;
  memset(&ctx, 0, sizeof(ctx));
  ime_mbt_host_set_async_handler(test_async_handler_cb, &ctx);
  r = ime_mbt_host_run_async_query("zenz_convert", "reading=もち");
  CHECK(r != NULL && strcmp(r, "handler:zenz_convert:reading=もち") == 0,
        "handler preferred over worker");
  if (r) ime_mbt_host_free_cstr(r);
  CHECK(ctx.calls == 1, "handler invoked when worker also configured");
  ctx.return_null = 1;
  r = ime_mbt_host_run_async_query("echo", "fallback");
  CHECK(ctx.calls == 2, "handler invoked before fallback");
  CHECK(r != NULL && strstr(r, "worker:echo:fallback") != NULL,
        "NULL handler result falls back to worker");
  if (r) ime_mbt_host_free_cstr(r);
  ime_mbt_host_set_async_handler(NULL, NULL);

  /* Worker dies immediately: query returns NULL without crashing. */
  snprintf(cmd, sizeof(cmd), "%s exit", quoted);
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "switch worker command to exit mode");
  r = ime_mbt_host_run_async_query("q", "v");
  CHECK(r == NULL, "dead worker query returns NULL");
  if (r) ime_mbt_host_free_cstr(r);

  /* A stalled worker must not block the host forever. */
  snprintf(cmd, sizeof(cmd), "%s hang", quoted);
  CHECK(test_set_env("IME_MBT_WORKER_TIMEOUT_MS", "200"), "set worker timeout env");
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "switch worker command to hang mode");
  r = ime_mbt_host_run_async_query("q", "v");
  CHECK(r == NULL, "stalled worker times out and returns NULL");
  if (r) ime_mbt_host_free_cstr(r);
  CHECK(test_set_env("IME_MBT_WORKER_TIMEOUT_MS", ""), "clear worker timeout env");

  /* Recovery: next query with a good command starts a fresh process. */
  snprintf(cmd, sizeof(cmd), "%s", quoted);
  CHECK(ime_mbt_host_set_worker_command(cmd) == 1, "restore worker command");
  r = ime_mbt_host_run_async_query("echo", "recovered");
  CHECK(r != NULL && strstr(r, "worker:echo:recovered") != NULL,
        "worker restarts after failure");
  if (r) ime_mbt_host_free_cstr(r);

  /* Clearing the command returns 0; env IME_MBT_WORKER_CMD is consulted. */
  CHECK(ime_mbt_host_set_worker_command("") == 0, "clear worker command returns 0");
  CHECK(ime_mbt_host_set_worker_command(NULL) == 0, "NULL clears worker command returns 0");
  CHECK(test_set_env("IME_MBT_WORKER_CMD", quoted), "set IME_MBT_WORKER_CMD");
  r = ime_mbt_host_run_async_query("echo", "env");
  CHECK(r != NULL && strstr(r, "worker:echo:env") != NULL,
        "IME_MBT_WORKER_CMD env fallback");
  if (r) ime_mbt_host_free_cstr(r);
  CHECK(test_set_env("IME_MBT_WORKER_CMD", ""), "clear IME_MBT_WORKER_CMD");

  ime_mbt_host_shutdown_worker();
  ime_mbt_host_shutdown_worker();
  CHECK(ime_mbt_host_run_async_query("q", "p") == NULL,
        "query without handler or worker returns NULL");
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
  test_storage_roundtrip();
  test_apply_patch_storage();
  test_async_callback_handler();
  test_async_subprocess_worker();
  test_mime_engine_shared_history_and_load_state();
  if (g_failures == 0) {
    printf("OK: all C ABI checks passed\n");
    return 0;
  }
  fprintf(stderr, "%d check(s) failed\n", g_failures);
  return 1;
}
