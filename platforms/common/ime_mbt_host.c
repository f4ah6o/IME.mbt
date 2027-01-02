/*
 * Host-side helpers shared by every native ime.mbt backend.
 *
 * This file links against the MoonBit runtime (moonbit.h) and the foreign
 * library archive. It is deliberately C11 with a small Windows branch so it
 * can be dropped into a C, C++, Swift (bridging header) or COM host.
 */
/* Feature-test macros must be defined before the first system header so the
 * POSIX calls below (mkstemp, sigtimedwait, fork, pipe, ...) stay visible
 * under -std=c11 on glibc and Darwin. */
#if !defined(_WIN32)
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

#include <moonbit.h>

#include "ime_mbt.h"

#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#endif

#ifdef _WIN32
static INIT_ONCE g_ime_mbt_host_once = INIT_ONCE_STATIC_INIT;
static BOOL CALLBACK ime_mbt_host_init_once(PINIT_ONCE once, PVOID param, PVOID *context) {
  (void)once;
  (void)param;
  (void)context;
  moonbit_init();
  return TRUE;
}
int ime_mbt_host_init(void) {
  InitOnceExecuteOnce(&g_ime_mbt_host_once, ime_mbt_host_init_once, NULL, NULL);
  return 1;
}
#else
static pthread_once_t g_ime_mbt_host_once = PTHREAD_ONCE_INIT;
static void ime_mbt_host_init_once(void) {
  moonbit_init();
}
int ime_mbt_host_init(void) {
  pthread_once(&g_ime_mbt_host_once, ime_mbt_host_init_once);
  return 1;
}
#endif

ime_mbt_bytes_t ime_mbt_host_bytes_from_utf8(const char *utf8, int32_t len) {
  if (!utf8) return moonbit_make_bytes_raw(0);
  if (len < 0) len = (int32_t)strlen(utf8);
  if (len == 0) return moonbit_make_bytes_raw(0);
  ime_mbt_bytes_t out = moonbit_make_bytes_raw(len);
  memcpy(out, utf8, (size_t)len);
  return out;
}

ime_mbt_string_t ime_mbt_host_string_from_utf8(const char *utf8) {
  if (!utf8) return moonbit_make_string_raw(0);
  const unsigned char *p = (const unsigned char *)utf8;
  int32_t units = 0;
  while (*p) {
    unsigned char c = *p;
    unsigned int cp = 0;
    int extra = 0;
    if (c < 0x80) {
      cp = c;
      extra = 0;
    } else if ((c & 0xE0) == 0xC0) {
      cp = c & 0x1F;
      extra = 1;
    } else if ((c & 0xF0) == 0xE0) {
      cp = c & 0x0F;
      extra = 2;
    } else if ((c & 0xF8) == 0xF0) {
      cp = c & 0x07;
      extra = 3;
    } else {
      cp = 0xFFFD;
      extra = 0;
    }
    p++;
    for (int i = 0; i < extra; i++) {
      if ((*p & 0xC0) != 0x80) {
        cp = 0xFFFD;
        break;
      }
      cp = (cp << 6) | (*p & 0x3F);
      p++;
    }
    if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0xFFFD;
    units += (cp > 0xFFFF) ? 2 : 1;
  }
  moonbit_string_t out = moonbit_make_string_raw(units);
  p = (const unsigned char *)utf8;
  int32_t idx = 0;
  while (*p && idx < units) {
    unsigned char c = *p;
    unsigned int cp = 0;
    int extra = 0;
    if (c < 0x80) {
      cp = c;
      extra = 0;
    } else if ((c & 0xE0) == 0xC0) {
      cp = c & 0x1F;
      extra = 1;
    } else if ((c & 0xF0) == 0xE0) {
      cp = c & 0x0F;
      extra = 2;
    } else if ((c & 0xF8) == 0xF0) {
      cp = c & 0x07;
      extra = 3;
    } else {
      cp = 0xFFFD;
      extra = 0;
    }
    p++;
    for (int i = 0; i < extra; i++) {
      if ((*p & 0xC0) != 0x80) {
        cp = 0xFFFD;
        break;
      }
      cp = (cp << 6) | (*p & 0x3F);
      p++;
    }
    if (cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0xFFFD;
    if (cp > 0xFFFF) {
      unsigned int v = cp - 0x10000;
      out[idx++] = (uint16_t)(0xD800 + (v >> 10));
      if (idx < units) out[idx++] = (uint16_t)(0xDC00 + (v & 0x3FF));
    } else {
      out[idx++] = (uint16_t)cp;
    }
  }
  return out;
}

void ime_mbt_host_free_bytes(ime_mbt_bytes_t bytes) {
  if (bytes) moonbit_decref(bytes);
}

void ime_mbt_host_free_cstr(char *ptr) {
  free(ptr);
}

char *ime_mbt_host_patch_to_cstr(int32_t session_id, int32_t *out_len) {
  ime_mbt_bytes_t bytes = ime_mbt_session_take_patch_json(session_id);
  if (!bytes) {
    if (out_len) *out_len = 0;
    return NULL;
  }
  int32_t len = Moonbit_array_length(bytes);
  char *copy = (char *)malloc((size_t)len + 1);
  if (copy) {
    if (len > 0) memcpy(copy, bytes, (size_t)len);
    copy[len] = 0;
    if (out_len) *out_len = len;
  }
  moonbit_decref(bytes);
  return copy;
}

int32_t ime_mbt_host_set_surrounding_utf8(
    int32_t session_id,
    const char *utf8,
    int32_t cursor_byte,
    int32_t anchor_byte) {
  /* Exported MoonBit functions borrow Bytes arguments; MoonBit increfs the
   * decoded string if it is retained. Release our temporary buffer here. */
  ime_mbt_bytes_t bytes = ime_mbt_host_bytes_from_utf8(utf8, -1);
  ime_mbt_session_set_surrounding_utf8(session_id, bytes, cursor_byte, anchor_byte);
  moonbit_decref(bytes);
  return 0;
}

int32_t ime_mbt_host_deliver_async(
    int32_t session_id,
    uint64_t ticket_id,
    uint64_t generation,
    const char *payload_utf8) {
  /* Borrowed argument: the temporary payload buffer belongs to this wrapper. */
  ime_mbt_bytes_t bytes = ime_mbt_host_bytes_from_utf8(payload_utf8, -1);
  ime_mbt_session_deliver_async(
      session_id,
      (uint32_t)(ticket_id & 0xFFFFFFFFu),
      (uint32_t)(ticket_id >> 32),
      (uint32_t)(generation & 0xFFFFFFFFu),
      (uint32_t)(generation >> 32),
      bytes);
  moonbit_decref(bytes);
  return 0;
}

int32_t ime_mbt_host_process_key(
    int32_t session_id,
    int32_t key_source,
    uint32_t raw_code,
    uint32_t raw_sym,
    uint32_t unicode_scalar,
    uint32_t mods,
    int32_t phase) {
  return ime_mbt_session_process_key(
      session_id, key_source, raw_code, raw_sym, unicode_scalar, mods, phase);
}

/* ---- Worker pool ------------------------------------------------------ */

#define IME_MBT_WORKER_QUEUE_CAPACITY 256
#define IME_MBT_WORKER_MAX_THREADS 8

typedef struct {
  ime_mbt_worker_fn fn;
  void *user_data;
} ime_mbt_worker_job_t;

struct ime_mbt_host_worker {
#ifdef _WIN32
  CRITICAL_SECTION lock;
  CONDITION_VARIABLE wake;
  CONDITION_VARIABLE idle;
  HANDLE threads[IME_MBT_WORKER_MAX_THREADS];
#else
  pthread_mutex_t lock;
  pthread_cond_t wake;
  pthread_cond_t idle;
  pthread_t threads[IME_MBT_WORKER_MAX_THREADS];
#endif
  int32_t thread_count;
  int32_t head;
  int32_t tail;
  int32_t count;
  int32_t active;
  int32_t stopping;
  ime_mbt_worker_job_t jobs[IME_MBT_WORKER_QUEUE_CAPACITY];
};

#ifndef _WIN32
static void *ime_mbt_worker_main(void *arg) {
  ime_mbt_host_worker_t *w = (ime_mbt_host_worker_t *)arg;
  for (;;) {
    pthread_mutex_lock(&w->lock);
    while (w->count == 0 && !w->stopping) {
      pthread_cond_wait(&w->wake, &w->lock);
    }
    if (w->count == 0 && w->stopping) {
      pthread_mutex_unlock(&w->lock);
      break;
    }
    ime_mbt_worker_job_t job = w->jobs[w->head];
    w->head = (w->head + 1) % IME_MBT_WORKER_QUEUE_CAPACITY;
    w->count--;
    w->active++;
    pthread_mutex_unlock(&w->lock);
    if (job.fn) job.fn(job.user_data);
    pthread_mutex_lock(&w->lock);
    w->active--;
    if (w->count == 0 && w->active == 0) pthread_cond_broadcast(&w->idle);
    pthread_mutex_unlock(&w->lock);
  }
  return NULL;
}
#else
static DWORD WINAPI ime_mbt_worker_main(LPVOID arg) {
  ime_mbt_host_worker_t *w = (ime_mbt_host_worker_t *)arg;
  for (;;) {
    EnterCriticalSection(&w->lock);
    while (w->count == 0 && !w->stopping) {
      SleepConditionVariableCS(&w->wake, &w->lock, INFINITE);
    }
    if (w->count == 0 && w->stopping) {
      LeaveCriticalSection(&w->lock);
      break;
    }
    ime_mbt_worker_job_t job = w->jobs[w->head];
    w->head = (w->head + 1) % IME_MBT_WORKER_QUEUE_CAPACITY;
    w->count--;
    w->active++;
    LeaveCriticalSection(&w->lock);
    if (job.fn) job.fn(job.user_data);
    EnterCriticalSection(&w->lock);
    w->active--;
    if (w->count == 0 && w->active == 0) WakeAllConditionVariable(&w->idle);
    LeaveCriticalSection(&w->lock);
  }
  return 0;
}
#endif

ime_mbt_host_worker_t *ime_mbt_host_worker_new(int32_t threads) {
  ime_mbt_host_worker_t *w = (ime_mbt_host_worker_t *)calloc(1, sizeof(*w));
  if (!w) return NULL;
  if (threads <= 0) threads = 1;
  if (threads > IME_MBT_WORKER_MAX_THREADS) threads = IME_MBT_WORKER_MAX_THREADS;
#ifdef _WIN32
  InitializeCriticalSection(&w->lock);
  InitializeConditionVariable(&w->wake);
  InitializeConditionVariable(&w->idle);
  for (int32_t i = 0; i < threads; i++) {
    w->threads[i] = CreateThread(NULL, 0, ime_mbt_worker_main, w, 0, NULL);
    if (!w->threads[i]) break;
    w->thread_count++;
  }
#else
  pthread_mutex_init(&w->lock, NULL);
  pthread_cond_init(&w->wake, NULL);
  pthread_cond_init(&w->idle, NULL);
  for (int32_t i = 0; i < threads; i++) {
    if (pthread_create(&w->threads[i], NULL, ime_mbt_worker_main, w) == 0) {
      w->thread_count++;
    } else {
      break;
    }
  }
#endif
  if (w->thread_count == 0) {
    ime_mbt_host_worker_free(w);
    return NULL;
  }
  return w;
}

int32_t ime_mbt_host_worker_submit(
    ime_mbt_host_worker_t *worker,
    ime_mbt_worker_fn fn,
    void *user_data) {
  if (!worker || !fn) return 0;
#ifdef _WIN32
  EnterCriticalSection(&worker->lock);
#else
  pthread_mutex_lock(&worker->lock);
#endif
  if (worker->stopping || worker->count >= IME_MBT_WORKER_QUEUE_CAPACITY) {
#ifdef _WIN32
    LeaveCriticalSection(&worker->lock);
#else
    pthread_mutex_unlock(&worker->lock);
#endif
    return 0;
  }
  worker->jobs[worker->tail].fn = fn;
  worker->jobs[worker->tail].user_data = user_data;
  worker->tail = (worker->tail + 1) % IME_MBT_WORKER_QUEUE_CAPACITY;
  worker->count++;
#ifdef _WIN32
  WakeConditionVariable(&worker->wake);
  LeaveCriticalSection(&worker->lock);
#else
  pthread_cond_signal(&worker->wake);
  pthread_mutex_unlock(&worker->lock);
#endif
  return 1;
}

int32_t ime_mbt_host_worker_pending(ime_mbt_host_worker_t *worker) {
  if (!worker) return 0;
#ifdef _WIN32
  EnterCriticalSection(&worker->lock);
  int32_t pending = worker->count;
  LeaveCriticalSection(&worker->lock);
#else
  pthread_mutex_lock(&worker->lock);
  int32_t pending = worker->count;
  pthread_mutex_unlock(&worker->lock);
#endif
  return pending;
}

void ime_mbt_host_worker_free(ime_mbt_host_worker_t *worker) {
  if (!worker) return;
#ifdef _WIN32
  EnterCriticalSection(&worker->lock);
  worker->stopping = 1;
  WakeAllConditionVariable(&worker->wake);
  while (worker->count > 0 || worker->active > 0) {
    SleepConditionVariableCS(&worker->idle, &worker->lock, INFINITE);
  }
  LeaveCriticalSection(&worker->lock);
  for (int32_t i = 0; i < worker->thread_count; i++) {
    WaitForSingleObject(worker->threads[i], INFINITE);
    CloseHandle(worker->threads[i]);
  }
  DeleteCriticalSection(&worker->lock);
#else
  pthread_mutex_lock(&worker->lock);
  worker->stopping = 1;
  pthread_cond_broadcast(&worker->wake);
  while (worker->count > 0 || worker->active > 0) {
    pthread_cond_wait(&worker->idle, &worker->lock);
  }
  pthread_mutex_unlock(&worker->lock);
  for (int32_t i = 0; i < worker->thread_count; i++) {
    pthread_join(worker->threads[i], NULL);
  }
  pthread_cond_destroy(&worker->wake);
  pthread_cond_destroy(&worker->idle);
  pthread_mutex_destroy(&worker->lock);
#endif
  free(worker);
}
/* ---- Persistent state storage (Zstd with raw fallback) ---------------- */

#define IME_MBT_STATE_KEY_MAX 128
#define IME_MBT_STORAGE_MAX_RAW (64u * 1024u * 1024u)
#define IME_MBT_STORAGE_MAX_FILE (IME_MBT_STORAGE_MAX_RAW + 1024u * 1024u)
#define IME_MBT_ZSTD_LEVEL 3

/* Dynamically resolved Zstd entry points (never linked directly so hosts can
 * build and run without libzstd installed). */
typedef struct {
  void *module;
  size_t (*compress_bound)(size_t);
  size_t (*compress)(void *, size_t, const void *, size_t, int);
  size_t (*decompress)(void *, size_t, const void *, size_t);
  unsigned (*is_error)(size_t);
} ime_mbt_zstd_api_t;

static ime_mbt_zstd_api_t g_ime_mbt_zstd;
static int g_ime_mbt_zstd_state = 0; /* 0 = untried, 1 = ready, -1 = absent */

#ifdef _WIN32
static int ime_mbt_zstd_try_load(const char *name) {
  HMODULE mod = LoadLibraryA(name);
  if (!mod) return 0;
  FARPROC p_bound = GetProcAddress(mod, "ZSTD_compressBound");
  FARPROC p_compress = GetProcAddress(mod, "ZSTD_compress");
  FARPROC p_decompress = GetProcAddress(mod, "ZSTD_decompress");
  FARPROC p_is_error = GetProcAddress(mod, "ZSTD_isError");
  if (!p_bound || !p_compress || !p_decompress || !p_is_error) {
    FreeLibrary(mod);
    return 0;
  }
  union { FARPROC proc; size_t (*fn)(size_t); } u_bound;
  union { FARPROC proc; size_t (*fn)(void *, size_t, const void *, size_t, int); } u_compress;
  union { FARPROC proc; size_t (*fn)(void *, size_t, const void *, size_t); } u_decompress;
  union { FARPROC proc; unsigned (*fn)(size_t); } u_is_error;
  u_bound.proc = p_bound;
  u_compress.proc = p_compress;
  u_decompress.proc = p_decompress;
  u_is_error.proc = p_is_error;
  g_ime_mbt_zstd.module = (void *)mod;
  g_ime_mbt_zstd.compress_bound = u_bound.fn;
  g_ime_mbt_zstd.compress = u_compress.fn;
  g_ime_mbt_zstd.decompress = u_decompress.fn;
  g_ime_mbt_zstd.is_error = u_is_error.fn;
  return 1;
}

static void ime_mbt_zstd_load_once(void) {
  static const char *names[] = {"zstd.dll", "libzstd.dll"};
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
    if (ime_mbt_zstd_try_load(names[i])) {
      g_ime_mbt_zstd_state = 1;
      return;
    }
  }
  g_ime_mbt_zstd_state = -1;
}

static BOOL CALLBACK ime_mbt_zstd_init_once(PINIT_ONCE once, PVOID param, PVOID *context) {
  (void)once;
  (void)param;
  (void)context;
  ime_mbt_zstd_load_once();
  return TRUE;
}

static ime_mbt_zstd_api_t *ime_mbt_zstd_get(void) {
  static INIT_ONCE once = INIT_ONCE_STATIC_INIT;
  InitOnceExecuteOnce(&once, ime_mbt_zstd_init_once, NULL, NULL);
  return g_ime_mbt_zstd_state == 1 ? &g_ime_mbt_zstd : NULL;
}
#else
static int ime_mbt_zstd_try_load(const char *name) {
  void *mod = dlopen(name, RTLD_LAZY | RTLD_LOCAL);
  if (!mod) return 0;
  void *s_bound = dlsym(mod, "ZSTD_compressBound");
  void *s_compress = dlsym(mod, "ZSTD_compress");
  void *s_decompress = dlsym(mod, "ZSTD_decompress");
  void *s_is_error = dlsym(mod, "ZSTD_isError");
  if (!s_bound || !s_compress || !s_decompress || !s_is_error) {
    dlclose(mod);
    return 0;
  }
  union { void *obj; size_t (*fn)(size_t); } u_bound;
  union { void *obj; size_t (*fn)(void *, size_t, const void *, size_t, int); } u_compress;
  union { void *obj; size_t (*fn)(void *, size_t, const void *, size_t); } u_decompress;
  union { void *obj; unsigned (*fn)(size_t); } u_is_error;
  u_bound.obj = s_bound;
  u_compress.obj = s_compress;
  u_decompress.obj = s_decompress;
  u_is_error.obj = s_is_error;
  g_ime_mbt_zstd.module = mod;
  g_ime_mbt_zstd.compress_bound = u_bound.fn;
  g_ime_mbt_zstd.compress = u_compress.fn;
  g_ime_mbt_zstd.decompress = u_decompress.fn;
  g_ime_mbt_zstd.is_error = u_is_error.fn;
  return 1;
}

static void ime_mbt_zstd_load_once(void) {
  static const char *names[] = {
      "libzstd.so.1",
      "libzstd.so",
      "libzstd.1.dylib",
      "libzstd.dylib",
  };
  for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
    if (ime_mbt_zstd_try_load(names[i])) {
      g_ime_mbt_zstd_state = 1;
      return;
    }
  }
  g_ime_mbt_zstd_state = -1;
}

static ime_mbt_zstd_api_t *ime_mbt_zstd_get(void) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, ime_mbt_zstd_load_once);
  return g_ime_mbt_zstd_state == 1 ? &g_ime_mbt_zstd : NULL;
}
#endif

int32_t ime_mbt_host_zstd_available(void) {
  return ime_mbt_zstd_get() != NULL ? 1 : 0;
}

static void ime_mbt_put_u32_le(uint8_t *out, uint32_t value) {
  out[0] = (uint8_t)(value & 0xFFu);
  out[1] = (uint8_t)((value >> 8) & 0xFFu);
  out[2] = (uint8_t)((value >> 16) & 0xFFu);
  out[3] = (uint8_t)((value >> 24) & 0xFFu);
}

static uint32_t ime_mbt_get_u32_le(const uint8_t *in) {
  return (uint32_t)in[0] | ((uint32_t)in[1] << 8) | ((uint32_t)in[2] << 16) |
         ((uint32_t)in[3] << 24);
}

/* Sanitize a storage key or IME id into a safe single path component.
 * Allowed characters are [A-Za-z0-9._-]; other bytes become '_'. Path
 * separators and ".." are rejected outright, as are empty/dot-only keys. */
static int ime_mbt_sanitize_key(const char *key, char *out, size_t cap) {
  if (!key || !out || cap < 2) return 0;
  if (key[0] == '\0') return 0;
  if (strstr(key, "..") != NULL) return 0;
  size_t n = 0;
  int has_non_dot = 0;
  for (const unsigned char *p = (const unsigned char *)key; *p; p++) {
    unsigned char c = *p;
    char mapped;
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.') {
      mapped = (char)c;
    } else if (c == '/' || c == '\\') {
      return 0;
    } else {
      mapped = '_';
    }
    if (c != '.') has_non_dot = 1;
    if (n + 1 >= cap) return 0;
    out[n++] = mapped;
  }
  if (!has_non_dot) return 0;
  out[n] = '\0';
  return 1;
}

static char *ime_mbt_storage_path(const char *state_dir, const char *key) {
  if (!state_dir || !*state_dir || !key) return NULL;
  char sanitized[IME_MBT_STATE_KEY_MAX + 1];
  if (!ime_mbt_sanitize_key(key, sanitized, sizeof(sanitized))) return NULL;
  size_t dlen = strlen(state_dir);
  while (dlen > 1 && (state_dir[dlen - 1] == '/' || state_dir[dlen - 1] == '\\')) {
    dlen--;
  }
  size_t klen = strlen(sanitized);
  char *path = (char *)malloc(dlen + 1 + klen + 4 + 1);
  if (!path) return NULL;
  memcpy(path, state_dir, dlen);
  path[dlen] = '/';
  memcpy(path + dlen + 1, sanitized, klen);
  memcpy(path + dlen + 1 + klen, ".imz", 5);
  return path;
}

static int ime_mbt_mkdir_p(const char *path) {
  if (!path || !*path) return 0;
  size_t len = strlen(path);
  char *tmp = (char *)malloc(len + 1);
  if (!tmp) return 0;
  memcpy(tmp, path, len + 1);
  while (len > 1 && (tmp[len - 1] == '/' || tmp[len - 1] == '\\')) {
    tmp[--len] = '\0';
  }
#ifdef _WIN32
  for (size_t i = 1; i < len; i++) {
    if (tmp[i] != '/' && tmp[i] != '\\') continue;
    char saved = tmp[i];
    tmp[i] = '\0';
    int skip = (i == 2 && tmp[1] == ':'); /* drive root like "C:" */
    if (!skip) {
      if (!CreateDirectoryA(tmp, NULL)) {
        DWORD err = GetLastError();
        if (err != ERROR_ALREADY_EXISTS) {
          free(tmp);
          return 0;
        }
        DWORD attrs = GetFileAttributesA(tmp);
        if (attrs == INVALID_FILE_ATTRIBUTES || !(attrs & FILE_ATTRIBUTE_DIRECTORY)) {
          free(tmp);
          return 0;
        }
      }
    }
    tmp[i] = saved;
  }
  if (!CreateDirectoryA(tmp, NULL)) {
    DWORD err = GetLastError();
    if (err != ERROR_ALREADY_EXISTS) {
      free(tmp);
      return 0;
    }
    DWORD attrs = GetFileAttributesA(tmp);
    if (attrs == INVALID_FILE_ATTRIBUTES || !(attrs & FILE_ATTRIBUTE_DIRECTORY)) {
      free(tmp);
      return 0;
    }
  }
#else
  for (size_t i = 1; i <= len; i++) {
    if (tmp[i] != '/' && tmp[i] != '\0') continue;
    char saved = tmp[i];
    tmp[i] = '\0';
    if (mkdir(tmp, 0700) != 0) {
      if (errno != EEXIST) {
        free(tmp);
        return 0;
      }
      struct stat st;
      if (stat(tmp, &st) != 0 || !S_ISDIR(st.st_mode)) {
        free(tmp);
        return 0;
      }
    }
    tmp[i] = saved;
  }
#endif
  free(tmp);
  return 1;
}

/* Write len bytes to path via a sibling temporary file and an atomic rename so
 * readers never observe a partial blob. */
static int ime_mbt_write_atomic(const char *path, const uint8_t *data, size_t len) {
  if (!path) return 0;
  size_t plen = strlen(path);
#ifdef _WIN32
  char *tmp = (char *)malloc(plen + 48);
  if (!tmp) return 0;
  DWORD pid = GetCurrentProcessId();
  int ok = 0;
  for (unsigned attempt = 0; attempt < 32 && !ok; attempt++) {
    snprintf(tmp, plen + 48, "%s.tmp.%lu.%u", path, (unsigned long)pid, attempt);
    HANDLE h = CreateFileA(tmp, GENERIC_WRITE, 0, NULL, CREATE_NEW,
                           FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) {
      if (GetLastError() == ERROR_FILE_EXISTS) continue;
      break;
    }
    size_t off = 0;
    int wrote = 1;
    while (off < len) {
      size_t remain = len - off;
      DWORD chunk = remain > 0xFFFFFFFFu ? 0xFFFFFFFFu : (DWORD)remain;
      DWORD n = 0;
      if (!WriteFile(h, data + off, chunk, &n, NULL) || n == 0) {
        wrote = 0;
        break;
      }
      off += (size_t)n;
    }
    if (wrote) FlushFileBuffers(h);
    CloseHandle(h);
    if (wrote && MoveFileExA(tmp, path, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
      ok = 1;
    } else {
      DeleteFileA(tmp);
    }
  }
  free(tmp);
  return ok;
#else
  char *tmp = (char *)malloc(plen + 16);
  if (!tmp) return 0;
  memcpy(tmp, path, plen);
  memcpy(tmp + plen, ".tmp.XXXXXX", 12);
  int fd = mkstemp(tmp);
  if (fd < 0) {
    free(tmp);
    return 0;
  }
  int ok = 1;
  size_t off = 0;
  while (off < len) {
    ssize_t n = write(fd, data + off, len - off);
    if (n > 0) {
      off += (size_t)n;
      continue;
    }
    if (n < 0 && errno == EINTR) continue;
    ok = 0;
    break;
  }
  if (ok) {
    (void)fsync(fd);
  }
  if (close(fd) != 0) ok = 0;
  if (ok && rename(tmp, path) != 0) ok = 0;
  if (!ok) unlink(tmp);
  free(tmp);
  return ok;
#endif
}

static uint8_t *ime_mbt_read_file(const char *path, size_t max_size, size_t *out_len) {
  if (out_len) *out_len = 0;
  if (!path) return NULL;
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    return NULL;
  }
  long sz = ftell(f);
  if (sz < 0 || (unsigned long)sz > (unsigned long)max_size) {
    fclose(f);
    return NULL;
  }
  if (fseek(f, 0, SEEK_SET) != 0) {
    fclose(f);
    return NULL;
  }
  size_t n = (size_t)sz;
  uint8_t *buf = (uint8_t *)malloc(n > 0 ? n : 1);
  if (!buf) {
    fclose(f);
    return NULL;
  }
  if (n > 0 && fread(buf, 1, n, f) != n) {
    free(buf);
    fclose(f);
    return NULL;
  }
  fclose(f);
  if (out_len) *out_len = n;
  return buf;
}

int32_t ime_mbt_host_default_state_dir(const char *ime_id, char *buf, size_t cap) {
  if (!buf || cap == 0) return 0;
  buf[0] = '\0';
  if (!ime_id) return 0;
  char id[IME_MBT_STATE_KEY_MAX + 1];
  if (!ime_mbt_sanitize_key(ime_id, id, sizeof(id))) return 0;
  int written = -1;
#ifdef _WIN32
  const char *local = getenv("LOCALAPPDATA");
  if (!local || !*local) return 0;
  written = snprintf(buf, cap, "%s\\ime.mbt\\%s", local, id);
#elif defined(__APPLE__)
  const char *home = getenv("HOME");
  if (!home || !*home) return 0;
  written = snprintf(buf, cap, "%s/Library/Application Support/ime.mbt/%s", home, id);
#else
  const char *xdg = getenv("XDG_STATE_HOME");
  if (xdg && *xdg) {
    written = snprintf(buf, cap, "%s/ime.mbt/%s", xdg, id);
  } else {
    const char *home = getenv("HOME");
    if (!home || !*home) return 0;
    written = snprintf(buf, cap, "%s/.local/state/ime.mbt/%s", home, id);
  }
#endif
  if (written < 0 || (size_t)written >= cap) {
    buf[0] = '\0';
    return 0;
  }
  return 1;
}

int32_t ime_mbt_host_storage_save(const char *state_dir, const char *key,
                                  const uint8_t *data, int32_t len,
                                  int32_t prefer_zstd) {
  if (!state_dir || !*state_dir || !key || len < 0) return 0;
  if (len > 0 && !data) return 0;
  if ((uint32_t)len > IME_MBT_STORAGE_MAX_RAW) return 0;
  char *path = ime_mbt_storage_path(state_dir, key);
  if (!path) return 0;
  if (!ime_mbt_mkdir_p(state_dir)) {
    free(path);
    return 0;
  }
  static const uint8_t empty = 0;
  if (!data) data = &empty;
  size_t raw_len = (size_t)len;
  uint8_t *payload = NULL;
  size_t payload_len = 0;

  ime_mbt_zstd_api_t *zstd = prefer_zstd ? ime_mbt_zstd_get() : NULL;
  if (zstd) {
    size_t bound = zstd->compress_bound(raw_len);
    if (bound > 0 && bound <= IME_MBT_STORAGE_MAX_FILE - 8) {
      uint8_t *frame = (uint8_t *)malloc(bound + 8);
      if (frame) {
        size_t csize = zstd->compress(frame + 8, bound, data, raw_len, IME_MBT_ZSTD_LEVEL);
        if (!zstd->is_error(csize) && csize > 0 && csize <= bound) {
          memcpy(frame, "IMZ1", 4);
          ime_mbt_put_u32_le(frame + 4, (uint32_t)len);
          payload = frame;
          payload_len = 8 + csize;
        } else {
          free(frame);
        }
      }
    }
  }
  if (!payload) {
    if (raw_len > IME_MBT_STORAGE_MAX_FILE - 8) {
      free(path);
      return 0;
    }
    payload = (uint8_t *)malloc(raw_len + 8);
    if (!payload) {
      free(path);
      return 0;
    }
    memcpy(payload, "IMR0", 4);
    ime_mbt_put_u32_le(payload + 4, (uint32_t)len);
    if (raw_len > 0) memcpy(payload + 8, data, raw_len);
    payload_len = raw_len + 8;
  }

  int ok = ime_mbt_write_atomic(path, payload, payload_len);
  free(payload);
  free(path);
  return ok ? 1 : 0;
}

uint8_t *ime_mbt_host_storage_load(const char *state_dir, const char *key,
                                   int32_t *out_len) {
  if (out_len) *out_len = 0;
  if (!state_dir || !*state_dir || !key) return NULL;
  char *path = ime_mbt_storage_path(state_dir, key);
  if (!path) return NULL;
  size_t file_len = 0;
  uint8_t *blob = ime_mbt_read_file(path, (size_t)IME_MBT_STORAGE_MAX_FILE, &file_len);
  free(path);
  if (!blob) return NULL;
  if (file_len < 8) {
    free(blob);
    return NULL;
  }
  uint32_t size = ime_mbt_get_u32_le(blob + 4);
  if (size > IME_MBT_STORAGE_MAX_RAW) {
    free(blob);
    return NULL;
  }
  uint8_t *out = NULL;
  if (memcmp(blob, "IMZ1", 4) == 0) {
    ime_mbt_zstd_api_t *zstd = ime_mbt_zstd_get();
    if (zstd) {
      out = (uint8_t *)malloc(size > 0 ? (size_t)size : 1);
      if (out) {
        size_t dsize = zstd->decompress(out, (size_t)size, blob + 8, file_len - 8);
        if (zstd->is_error(dsize) || dsize != (size_t)size) {
          free(out);
          out = NULL;
        }
      }
    }
  } else if (memcmp(blob, "IMR0", 4) == 0) {
    if (file_len == (size_t)size + 8) {
      out = (uint8_t *)malloc(size > 0 ? (size_t)size : 1);
      if (out && size > 0) memcpy(out, blob + 8, (size_t)size);
    }
  }
  free(blob);
  if (!out) return NULL;
  if (out_len) *out_len = (int32_t)size;
  return out;
}

/* ---- Minimal JSON support for storage_writes and worker replies -------- */

typedef struct {
  const char *p;
  const char *end;
} ime_mbt_json_t;

typedef struct {
  char *data;
  size_t len;
  size_t cap;
} ime_mbt_sbuf_t;

static int ime_mbt_sbuf_reserve(ime_mbt_sbuf_t *b, size_t extra) {
  if (extra > (size_t)-1 - b->len - 1) return 0;
  size_t need = b->len + extra + 1;
  if (need <= b->cap) return 1;
  size_t cap = b->cap ? b->cap : 32;
  while (cap < need) {
    if (cap > (size_t)-1 / 2) {
      cap = need;
      break;
    }
    cap *= 2;
  }
  char *grown = (char *)realloc(b->data, cap);
  if (!grown) return 0;
  b->data = grown;
  b->cap = cap;
  return 1;
}

static int ime_mbt_sbuf_put(ime_mbt_sbuf_t *b, char c) {
  if (!ime_mbt_sbuf_reserve(b, 1)) return 0;
  b->data[b->len++] = c;
  b->data[b->len] = '\0';
  return 1;
}

static int ime_mbt_sbuf_append(ime_mbt_sbuf_t *b, const char *text, size_t len) {
  if (!ime_mbt_sbuf_reserve(b, len)) return 0;
  if (len > 0) memcpy(b->data + b->len, text, len);
  b->len += len;
  b->data[b->len] = '\0';
  return 1;
}

static int ime_mbt_sbuf_put_utf8(ime_mbt_sbuf_t *b, uint32_t cp) {
  char tmp[4];
  size_t n = 0;
  if (cp < 0x80u) {
    tmp[0] = (char)cp;
    n = 1;
  } else if (cp < 0x800u) {
    tmp[0] = (char)(0xC0u | (cp >> 6));
    tmp[1] = (char)(0x80u | (cp & 0x3Fu));
    n = 2;
  } else if (cp < 0x10000u) {
    tmp[0] = (char)(0xE0u | (cp >> 12));
    tmp[1] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
    tmp[2] = (char)(0x80u | (cp & 0x3Fu));
    n = 3;
  } else {
    tmp[0] = (char)(0xF0u | (cp >> 18));
    tmp[1] = (char)(0x80u | ((cp >> 12) & 0x3Fu));
    tmp[2] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
    tmp[3] = (char)(0x80u | (cp & 0x3Fu));
    n = 4;
  }
  if (!ime_mbt_sbuf_reserve(b, n)) return 0;
  memcpy(b->data + b->len, tmp, n);
  b->len += n;
  b->data[b->len] = '\0';
  return 1;
}

static void ime_mbt_json_ws(ime_mbt_json_t *j) {
  while (j->p < j->end) {
    char c = *j->p;
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
      j->p++;
    } else {
      break;
    }
  }
}

static int ime_mbt_json_hex4(ime_mbt_json_t *j, uint32_t *out) {
  if (j->end - j->p < 4) return 0;
  uint32_t value = 0;
  for (int i = 0; i < 4; i++) {
    char c = j->p[i];
    int digit;
    if (c >= '0' && c <= '9') {
      digit = c - '0';
    } else if (c >= 'a' && c <= 'f') {
      digit = c - 'a' + 10;
    } else if (c >= 'A' && c <= 'F') {
      digit = c - 'A' + 10;
    } else {
      return 0;
    }
    value = (value << 4) | (uint32_t)digit;
  }
  j->p += 4;
  *out = value;
  return 1;
}

/* Parse a JSON string token. When out is non-NULL the decoded UTF-8 string is
 * heap-allocated (NUL-terminated); decoded NUL bytes are rejected because the
 * caller's key/base64/result values are C strings. */
static int ime_mbt_json_parse_string(ime_mbt_json_t *j, char **out, size_t *out_len) {
  if (out) *out = NULL;
  if (out_len) *out_len = 0;
  if (j->p >= j->end || *j->p != '"') return 0;
  j->p++;
  ime_mbt_sbuf_t b;
  memset(&b, 0, sizeof(b));
  if (!ime_mbt_sbuf_reserve(&b, 8)) return 0;
  b.data[0] = '\0';
  int ok = 0;
  while (j->p < j->end) {
    unsigned char c = (unsigned char)*j->p++;
    if (c == '"') {
      ok = 1;
      break;
    }
    if (c < 0x20u) break;
    if (c == '\\') {
      if (j->p >= j->end) break;
      char esc = *j->p++;
      int put_ok = 1;
      switch (esc) {
        case '"': put_ok = ime_mbt_sbuf_put(&b, '"'); break;
        case '\\': put_ok = ime_mbt_sbuf_put(&b, '\\'); break;
        case '/': put_ok = ime_mbt_sbuf_put(&b, '/'); break;
        case 'b': put_ok = ime_mbt_sbuf_put(&b, '\b'); break;
        case 'f': put_ok = ime_mbt_sbuf_put(&b, '\f'); break;
        case 'n': put_ok = ime_mbt_sbuf_put(&b, '\n'); break;
        case 'r': put_ok = ime_mbt_sbuf_put(&b, '\r'); break;
        case 't': put_ok = ime_mbt_sbuf_put(&b, '\t'); break;
        case 'u': {
          uint32_t cp = 0;
          if (!ime_mbt_json_hex4(j, &cp)) {
            put_ok = -1;
            break;
          }
          if (cp >= 0xD800u && cp <= 0xDBFFu) {
            ime_mbt_json_t save = *j;
            uint32_t low = 0;
            if (j->end - j->p >= 6 && j->p[0] == '\\' && j->p[1] == 'u') {
              j->p += 2;
              if (ime_mbt_json_hex4(j, &low) && low >= 0xDC00u && low <= 0xDFFFu) {
                cp = 0x10000u + ((cp - 0xD800u) << 10) + (low - 0xDC00u);
              } else {
                *j = save;
                cp = 0xFFFDu;
              }
            } else {
              cp = 0xFFFDu;
            }
          } else if (cp >= 0xDC00u && cp <= 0xDFFFu) {
            cp = 0xFFFDu;
          }
          if (cp == 0) {
            put_ok = -1;
            break;
          }
          put_ok = ime_mbt_sbuf_put_utf8(&b, cp);
          break;
        }
        default:
          put_ok = -1;
          break;
      }
      if (put_ok <= 0) break;
    } else {
      if (!ime_mbt_sbuf_put(&b, (char)c)) break;
    }
  }
  if (!ok) {
    free(b.data);
    return 0;
  }
  if (out) {
    *out = b.data;
  } else {
    free(b.data);
  }
  if (out_len) *out_len = b.len;
  return 1;
}

static int ime_mbt_json_match(ime_mbt_json_t *j, const char *lit) {
  size_t n = strlen(lit);
  if ((size_t)(j->end - j->p) < n || memcmp(j->p, lit, n) != 0) return 0;
  j->p += n;
  return 1;
}

static int ime_mbt_json_skip_value(ime_mbt_json_t *j, int depth) {
  if (depth > 64) return 0;
  ime_mbt_json_ws(j);
  if (j->p >= j->end) return 0;
  char c = *j->p;
  if (c == '"') return ime_mbt_json_parse_string(j, NULL, NULL);
  if (c == '{') {
    j->p++;
    ime_mbt_json_ws(j);
    if (j->p < j->end && *j->p == '}') {
      j->p++;
      return 1;
    }
    for (;;) {
      ime_mbt_json_ws(j);
      if (!ime_mbt_json_parse_string(j, NULL, NULL)) return 0;
      ime_mbt_json_ws(j);
      if (j->p >= j->end || *j->p != ':') return 0;
      j->p++;
      if (!ime_mbt_json_skip_value(j, depth + 1)) return 0;
      ime_mbt_json_ws(j);
      if (j->p >= j->end) return 0;
      if (*j->p == ',') {
        j->p++;
        continue;
      }
      if (*j->p == '}') {
        j->p++;
        return 1;
      }
      return 0;
    }
  }
  if (c == '[') {
    j->p++;
    ime_mbt_json_ws(j);
    if (j->p < j->end && *j->p == ']') {
      j->p++;
      return 1;
    }
    for (;;) {
      if (!ime_mbt_json_skip_value(j, depth + 1)) return 0;
      ime_mbt_json_ws(j);
      if (j->p >= j->end) return 0;
      if (*j->p == ',') {
        j->p++;
        continue;
      }
      if (*j->p == ']') {
        j->p++;
        return 1;
      }
      return 0;
    }
  }
  if (c == 't') return ime_mbt_json_match(j, "true");
  if (c == 'f') return ime_mbt_json_match(j, "false");
  if (c == 'n') return ime_mbt_json_match(j, "null");
  if (c == '-' || (c >= '0' && c <= '9')) {
    if (*j->p == '-') j->p++;
    if (j->p >= j->end) return 0;
    if (*j->p == '0') {
      j->p++;
    } else if (*j->p >= '1' && *j->p <= '9') {
      while (j->p < j->end && *j->p >= '0' && *j->p <= '9') j->p++;
    } else {
      return 0;
    }
    if (j->p < j->end && *j->p == '.') {
      j->p++;
      if (j->p >= j->end || *j->p < '0' || *j->p > '9') return 0;
      while (j->p < j->end && *j->p >= '0' && *j->p <= '9') j->p++;
    }
    if (j->p < j->end && (*j->p == 'e' || *j->p == 'E')) {
      j->p++;
      if (j->p < j->end && (*j->p == '+' || *j->p == '-')) j->p++;
      if (j->p >= j->end || *j->p < '0' || *j->p > '9') return 0;
      while (j->p < j->end && *j->p >= '0' && *j->p <= '9') j->p++;
    }
    return 1;
  }
  return 0;
}

static int ime_mbt_b64_value(unsigned char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+') return 62;
  if (c == '/') return 63;
  return -1;
}

/* Strict standard-base64 decode (whitespace ignored, padding optional).
 * Returns a heap buffer (never NULL for valid input, even when empty) or NULL
 * for invalid input / allocation failure. */
static uint8_t *ime_mbt_base64_decode(const char *text, size_t *out_len) {
  if (out_len) *out_len = 0;
  if (!text) return NULL;
  size_t raw_len = strlen(text);
  char *clean = (char *)malloc(raw_len + 1);
  if (!clean) return NULL;
  size_t n = 0;
  for (size_t i = 0; i < raw_len; i++) {
    unsigned char c = (unsigned char)text[i];
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') continue;
    clean[n++] = (char)c;
  }
  clean[n] = '\0';
  size_t pad = 0;
  if (n > 0 && clean[n - 1] == '=') {
    pad = 1;
    if (n > 1 && clean[n - 2] == '=') pad = 2;
  }
  if (pad > 0 && (n % 4) != 0) {
    free(clean);
    return NULL;
  }
  size_t data_len = n - pad;
  for (size_t i = 0; i < data_len; i++) {
    if (ime_mbt_b64_value((unsigned char)clean[i]) < 0) {
      free(clean);
      return NULL;
    }
  }
  for (size_t i = data_len; i < n; i++) {
    if (clean[i] != '=') {
      free(clean);
      return NULL;
    }
  }
  size_t rem = data_len % 4;
  if (rem == 1) {
    free(clean);
    return NULL;
  }
  size_t full = data_len / 4;
  size_t outn = full * 3 + (rem == 2 ? 1 : (rem == 3 ? 2 : 0));
  uint8_t *out = (uint8_t *)malloc(outn > 0 ? outn : 1);
  if (!out) {
    free(clean);
    return NULL;
  }
  size_t oi = 0;
  size_t ii = 0;
  for (size_t q = 0; q < full; q++) {
    int v0 = ime_mbt_b64_value((unsigned char)clean[ii]);
    int v1 = ime_mbt_b64_value((unsigned char)clean[ii + 1]);
    int v2 = ime_mbt_b64_value((unsigned char)clean[ii + 2]);
    int v3 = ime_mbt_b64_value((unsigned char)clean[ii + 3]);
    ii += 4;
    out[oi++] = (uint8_t)((v0 << 2) | (v1 >> 4));
    out[oi++] = (uint8_t)(((v1 & 0xF) << 4) | (v2 >> 2));
    out[oi++] = (uint8_t)(((v2 & 0x3) << 6) | v3);
  }
  if (rem >= 2) {
    int v0 = ime_mbt_b64_value((unsigned char)clean[ii]);
    int v1 = ime_mbt_b64_value((unsigned char)clean[ii + 1]);
    out[oi++] = (uint8_t)((v0 << 2) | (v1 >> 4));
    if (rem == 3) {
      int v2 = ime_mbt_b64_value((unsigned char)clean[ii + 2]);
      out[oi++] = (uint8_t)(((v1 & 0xF) << 4) | (v2 >> 2));
    }
  }
  free(clean);
  if (out_len) *out_len = oi;
  return out;
}

static int ime_mbt_json_parse_storage_writes(ime_mbt_json_t *j, const char *state_dir,
                                             int32_t *saved) {
  ime_mbt_json_ws(j);
  if (j->p >= j->end || *j->p != '[') return 0;
  j->p++;
  ime_mbt_json_ws(j);
  if (j->p < j->end && *j->p == ']') {
    j->p++;
    return 1;
  }
  for (;;) {
    ime_mbt_json_ws(j);
    if (j->p >= j->end || *j->p != '{') return 0;
    j->p++;
    char *wkey = NULL;
    char *wb64 = NULL;
    int have_key = 0;
    int have_b64 = 0;
    int ok = 1;
    ime_mbt_json_ws(j);
    if (j->p < j->end && *j->p == '}') {
      j->p++;
    } else {
      for (;;) {
        ime_mbt_json_ws(j);
        char *field = NULL;
        size_t flen = 0;
        if (!ime_mbt_json_parse_string(j, &field, &flen)) {
          ok = 0;
          break;
        }
        ime_mbt_json_ws(j);
        if (j->p >= j->end || *j->p != ':') {
          free(field);
          ok = 0;
          break;
        }
        j->p++;
        ime_mbt_json_ws(j);
        if (flen == 3 && memcmp(field, "key", 3) == 0 && j->p < j->end && *j->p == '"') {
          char *val = NULL;
          size_t vlen = 0;
          if (!ime_mbt_json_parse_string(j, &val, &vlen)) {
            free(field);
            ok = 0;
            break;
          }
          free(wkey);
          wkey = val;
          have_key = 1;
        } else if (flen == 8 && memcmp(field, "data_b64", 8) == 0 && j->p < j->end &&
                   *j->p == '"') {
          char *val = NULL;
          size_t vlen = 0;
          if (!ime_mbt_json_parse_string(j, &val, &vlen)) {
            free(field);
            ok = 0;
            break;
          }
          free(wb64);
          wb64 = val;
          have_b64 = 1;
        } else {
          if (!ime_mbt_json_skip_value(j, 0)) {
            free(field);
            ok = 0;
            break;
          }
        }
        free(field);
        ime_mbt_json_ws(j);
        if (j->p >= j->end) {
          ok = 0;
          break;
        }
        if (*j->p == ',') {
          j->p++;
          continue;
        }
        if (*j->p == '}') {
          j->p++;
          break;
        }
        ok = 0;
        break;
      }
    }
    if (ok && (!have_key || !have_b64)) ok = 0;
    if (ok) {
      size_t dlen = 0;
      uint8_t *decoded = ime_mbt_base64_decode(wb64, &dlen);
      if (!decoded) {
        ok = 0;
      } else {
        if (dlen > (size_t)IME_MBT_STORAGE_MAX_RAW ||
            !ime_mbt_host_storage_save(state_dir, wkey, decoded, (int32_t)dlen, 1)) {
          ok = 0;
        }
        free(decoded);
      }
    }
    free(wkey);
    free(wb64);
    if (!ok) return 0;
    (*saved)++;
    ime_mbt_json_ws(j);
    if (j->p >= j->end) return 0;
    if (*j->p == ',') {
      j->p++;
      continue;
    }
    if (*j->p == ']') {
      j->p++;
      return 1;
    }
    return 0;
  }
}

int32_t ime_mbt_host_apply_patch_storage(int32_t session_id, const char *patch_json,
                                         const char *state_dir) {
  /* session_id is accepted for API stability; writes are keyed by storage
   * key + state_dir, not by session. */
  (void)session_id;
  if (!patch_json || !state_dir || !*state_dir) return -1;
  ime_mbt_json_t j;
  j.p = patch_json;
  j.end = patch_json + strlen(patch_json);
  ime_mbt_json_ws(&j);
  if (j.p >= j.end || *j.p != '{') return -1;
  j.p++;
  int32_t saved = 0;
  ime_mbt_json_ws(&j);
  if (j.p < j.end && *j.p == '}') {
    j.p++;
  } else {
    for (;;) {
      ime_mbt_json_ws(&j);
      char *key = NULL;
      size_t klen = 0;
      if (!ime_mbt_json_parse_string(&j, &key, &klen)) return -1;
      ime_mbt_json_ws(&j);
      if (j.p >= j.end || *j.p != ':') {
        free(key);
        return -1;
      }
      j.p++;
      ime_mbt_json_ws(&j);
      if (klen == 14 && memcmp(key, "storage_writes", 14) == 0) {
        free(key);
        if (!ime_mbt_json_parse_storage_writes(&j, state_dir, &saved)) return -1;
      } else {
        free(key);
        if (!ime_mbt_json_skip_value(&j, 0)) return -1;
      }
      ime_mbt_json_ws(&j);
      if (j.p >= j.end) return -1;
      if (*j.p == ',') {
        j.p++;
        continue;
      }
      if (*j.p == '}') {
        j.p++;
        break;
      }
      return -1;
    }
  }
  ime_mbt_json_ws(&j);
  if (j.p != j.end) return -1;
  return saved;
}

int32_t ime_mbt_host_autoload_session_key(int32_t session_id, const char *state_dir,
                                          const char *key) {
  if (!state_dir || !key) return 0;
  int32_t len = 0;
  uint8_t *data = ime_mbt_host_storage_load(state_dir, key, &len);
  if (!data) return 0;
  ime_mbt_bytes_t key_bytes = ime_mbt_host_bytes_from_utf8(key, -1);
  ime_mbt_bytes_t data_bytes = moonbit_make_bytes_raw(len);
  if (len > 0 && data_bytes) memcpy(data_bytes, data, (size_t)len);
  ime_mbt_session_load_state(session_id, key_bytes, data_bytes);
  moonbit_decref(key_bytes);
  moonbit_decref(data_bytes);
  free(data);
  return 1;
}
/* ---- Async query dispatch: callback handler + warm worker process ------ */

#ifdef _WIN32
typedef SRWLOCK ime_mbt_mutex_t;
#define IME_MBT_MUTEX_INITIALIZER SRWLOCK_INIT
static void ime_mbt_mutex_lock(ime_mbt_mutex_t *m) { AcquireSRWLockExclusive(m); }
static void ime_mbt_mutex_unlock(ime_mbt_mutex_t *m) { ReleaseSRWLockExclusive(m); }
#else
typedef pthread_mutex_t ime_mbt_mutex_t;
#define IME_MBT_MUTEX_INITIALIZER PTHREAD_MUTEX_INITIALIZER
static void ime_mbt_mutex_lock(ime_mbt_mutex_t *m) { pthread_mutex_lock(m); }
static void ime_mbt_mutex_unlock(ime_mbt_mutex_t *m) { pthread_mutex_unlock(m); }
#endif

static ime_mbt_mutex_t g_ime_mbt_async_lock = IME_MBT_MUTEX_INITIALIZER;
static ime_mbt_mutex_t g_ime_mbt_worker_lock = IME_MBT_MUTEX_INITIALIZER;
static ime_mbt_async_handler_fn g_ime_mbt_async_handler = NULL;
static void *g_ime_mbt_async_user_data = NULL;
static char *g_ime_mbt_worker_cmd = NULL;

#define IME_MBT_WORKER_READ_BUFFER 4096
#define IME_MBT_WORKER_LINE_LIMIT (8u * 1024u * 1024u)

typedef struct {
#ifdef _WIN32
  HANDLE process;
  HANDLE thread;
  HANDLE stdin_write;
  HANDLE stdout_read;
#else
  pid_t pid;
  int stdin_fd;
  int stdout_fd;
#endif
  char *cmd;
  int alive;
  char rbuf[IME_MBT_WORKER_READ_BUFFER];
  size_t rpos;
  size_t rlen;
} ime_mbt_worker_proc_t;

static ime_mbt_worker_proc_t g_ime_mbt_worker;

/* Bound every worker reply wait so a stalled inference process cannot block
 * host shutdown forever. Override with IME_MBT_WORKER_TIMEOUT_MS (50..600000). */
static int ime_mbt_worker_timeout_ms(void) {
  const char *value = getenv("IME_MBT_WORKER_TIMEOUT_MS");
  if (value && *value) {
    long parsed = strtol(value, NULL, 10);
    if (parsed >= 50 && parsed <= 600000) return (int)parsed;
  }
  return 60000;
}

static int ime_mbt_worker_start_locked(const char *cmd) {
  if (!cmd || !*cmd) return 0;
  char *cmd_copy = (char *)malloc(strlen(cmd) + 1);
  if (!cmd_copy) return 0;
  strcpy(cmd_copy, cmd);
#ifdef _WIN32
  SECURITY_ATTRIBUTES sa;
  memset(&sa, 0, sizeof(sa));
  sa.nLength = (DWORD)sizeof(sa);
  sa.bInheritHandle = TRUE;
  HANDLE in_read = NULL;
  HANDLE in_write = NULL;
  HANDLE out_read = NULL;
  HANDLE out_write = NULL;
  if (!CreatePipe(&in_read, &in_write, &sa, 0)) {
    free(cmd_copy);
    return 0;
  }
  if (!SetHandleInformation(in_write, HANDLE_FLAG_INHERIT, 0) ||
      !CreatePipe(&out_read, &out_write, &sa, 0) ||
      !SetHandleInformation(out_read, HANDLE_FLAG_INHERIT, 0)) {
    if (in_read) CloseHandle(in_read);
    if (in_write) CloseHandle(in_write);
    if (out_read) CloseHandle(out_read);
    if (out_write) CloseHandle(out_write);
    free(cmd_copy);
    return 0;
  }
  static const char prefix[] = "cmd.exe /c ";
  size_t plen = sizeof(prefix) - 1;
  size_t clen = strlen(cmd_copy);
  char *cmdline = (char *)malloc(plen + clen + 1);
  if (!cmdline) {
    CloseHandle(in_read);
    CloseHandle(in_write);
    CloseHandle(out_read);
    CloseHandle(out_write);
    free(cmd_copy);
    return 0;
  }
  memcpy(cmdline, prefix, plen);
  memcpy(cmdline + plen, cmd_copy, clen + 1);
  STARTUPINFOA si;
  memset(&si, 0, sizeof(si));
  si.cb = (DWORD)sizeof(si);
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdInput = in_read;
  si.hStdOutput = out_write;
  si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
  PROCESS_INFORMATION pi;
  memset(&pi, 0, sizeof(pi));
  BOOL created = CreateProcessA(NULL, cmdline, NULL, NULL, TRUE, CREATE_NO_WINDOW,
                                NULL, NULL, &si, &pi);
  free(cmdline);
  CloseHandle(in_read);
  CloseHandle(out_write);
  if (!created) {
    CloseHandle(in_write);
    CloseHandle(out_read);
    free(cmd_copy);
    return 0;
  }
  g_ime_mbt_worker.process = pi.hProcess;
  g_ime_mbt_worker.thread = pi.hThread;
  g_ime_mbt_worker.stdin_write = in_write;
  g_ime_mbt_worker.stdout_read = out_read;
  g_ime_mbt_worker.cmd = cmd_copy;
  g_ime_mbt_worker.alive = 1;
  g_ime_mbt_worker.rpos = 0;
  g_ime_mbt_worker.rlen = 0;
  return 1;
#else
  int in_pipe[2] = {-1, -1};
  int out_pipe[2] = {-1, -1};
  if (pipe(in_pipe) != 0) {
    free(cmd_copy);
    return 0;
  }
  if (pipe(out_pipe) != 0) {
    close(in_pipe[0]);
    close(in_pipe[1]);
    free(cmd_copy);
    return 0;
  }
  pid_t pid = fork();
  if (pid < 0) {
    close(in_pipe[0]);
    close(in_pipe[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    free(cmd_copy);
    return 0;
  }
  if (pid == 0) {
    /* Child: wire the pipes to stdin/stdout and exec the shell. Only
     * async-signal-safe calls are used between fork and exec. */
    if (dup2(in_pipe[0], STDIN_FILENO) < 0) _exit(127);
    if (dup2(out_pipe[1], STDOUT_FILENO) < 0) _exit(127);
    close(in_pipe[0]);
    close(in_pipe[1]);
    close(out_pipe[0]);
    close(out_pipe[1]);
    execl("/bin/sh", "sh", "-c", cmd_copy, (char *)NULL);
    _exit(127);
  }
  close(in_pipe[0]);
  close(out_pipe[1]);
  (void)fcntl(in_pipe[1], F_SETFD, FD_CLOEXEC);
  (void)fcntl(out_pipe[0], F_SETFD, FD_CLOEXEC);
  g_ime_mbt_worker.pid = pid;
  g_ime_mbt_worker.stdin_fd = in_pipe[1];
  g_ime_mbt_worker.stdout_fd = out_pipe[0];
  g_ime_mbt_worker.cmd = cmd_copy;
  g_ime_mbt_worker.alive = 1;
  g_ime_mbt_worker.rpos = 0;
  g_ime_mbt_worker.rlen = 0;
  return 1;
#endif
}

static void ime_mbt_worker_shutdown_locked(void) {
#ifdef _WIN32
  if (g_ime_mbt_worker.stdin_write != NULL &&
      g_ime_mbt_worker.stdin_write != INVALID_HANDLE_VALUE) {
    CloseHandle(g_ime_mbt_worker.stdin_write);
  }
  g_ime_mbt_worker.stdin_write = NULL;
  if (g_ime_mbt_worker.process != NULL && g_ime_mbt_worker.process != INVALID_HANDLE_VALUE) {
    if (g_ime_mbt_worker.alive) {
      DWORD waited = WaitForSingleObject(g_ime_mbt_worker.process, 200);
      if (waited == WAIT_TIMEOUT) {
        TerminateProcess(g_ime_mbt_worker.process, 1);
        WaitForSingleObject(g_ime_mbt_worker.process, 1000);
      }
    }
    CloseHandle(g_ime_mbt_worker.process);
  }
  g_ime_mbt_worker.process = NULL;
  if (g_ime_mbt_worker.stdout_read != NULL &&
      g_ime_mbt_worker.stdout_read != INVALID_HANDLE_VALUE) {
    CloseHandle(g_ime_mbt_worker.stdout_read);
  }
  g_ime_mbt_worker.stdout_read = NULL;
  if (g_ime_mbt_worker.thread != NULL && g_ime_mbt_worker.thread != INVALID_HANDLE_VALUE) {
    CloseHandle(g_ime_mbt_worker.thread);
  }
  g_ime_mbt_worker.thread = NULL;
#else
  int had_worker = g_ime_mbt_worker.pid > 0;
  if (had_worker && g_ime_mbt_worker.stdin_fd >= 0) {
    close(g_ime_mbt_worker.stdin_fd);
  }
  g_ime_mbt_worker.stdin_fd = -1;
  if (had_worker) {
    int status = 0;
    int exited = 0;
    for (int i = 0; i < 20; i++) {
      pid_t r = waitpid(g_ime_mbt_worker.pid, &status, WNOHANG);
      if (r == g_ime_mbt_worker.pid) {
        exited = 1;
        break;
      }
      if (r < 0 && errno != EINTR) {
        exited = 1;
        break;
      }
      struct timespec ts;
      ts.tv_sec = 0;
      ts.tv_nsec = 10 * 1000 * 1000;
      nanosleep(&ts, NULL);
    }
    if (!exited) {
      (void)kill(g_ime_mbt_worker.pid, SIGTERM);
      for (int i = 0; i < 10; i++) {
        pid_t r = waitpid(g_ime_mbt_worker.pid, &status, WNOHANG);
        if (r == g_ime_mbt_worker.pid) {
          exited = 1;
          break;
        }
        if (r < 0 && errno != EINTR) {
          exited = 1;
          break;
        }
        struct timespec ts;
        ts.tv_sec = 0;
        ts.tv_nsec = 10 * 1000 * 1000;
        nanosleep(&ts, NULL);
      }
      if (!exited) {
        (void)kill(g_ime_mbt_worker.pid, SIGKILL);
        while (waitpid(g_ime_mbt_worker.pid, &status, 0) < 0 && errno == EINTR) {
        }
      }
    }
  }
  if (had_worker && g_ime_mbt_worker.stdout_fd >= 0) {
    close(g_ime_mbt_worker.stdout_fd);
  }
  g_ime_mbt_worker.stdout_fd = -1;
  g_ime_mbt_worker.pid = 0;
#endif
  free(g_ime_mbt_worker.cmd);
  g_ime_mbt_worker.cmd = NULL;
  g_ime_mbt_worker.alive = 0;
  g_ime_mbt_worker.rpos = 0;
  g_ime_mbt_worker.rlen = 0;
}

static int ime_mbt_worker_write_all_locked(const char *buf, size_t len) {
#ifdef _WIN32
  HANDLE h = g_ime_mbt_worker.stdin_write;
  if (h == NULL || h == INVALID_HANDLE_VALUE) return 0;
  size_t off = 0;
  while (off < len) {
    size_t remain = len - off;
    DWORD chunk = remain > 0xFFFFFFFFu ? 0xFFFFFFFFu : (DWORD)remain;
    DWORD written = 0;
    if (!WriteFile(h, buf + off, chunk, &written, NULL) || written == 0) return 0;
    off += (size_t)written;
  }
  return 1;
#else
  int fd = g_ime_mbt_worker.stdin_fd;
  if (fd < 0) return 0;
  /* Write failures (a dead worker) must not raise SIGPIPE in the host
   * process: block SIGPIPE for this thread, write, then consume the signal
   * we generated if it was not already pending. */
  sigset_t pipe_set;
  sigset_t old_set;
  sigset_t pending;
  sigemptyset(&pipe_set);
  sigaddset(&pipe_set, SIGPIPE);
  int already_pending = 0;
  if (sigpending(&pending) == 0 && sigismember(&pending, SIGPIPE)) already_pending = 1;
  if (pthread_sigmask(SIG_BLOCK, &pipe_set, &old_set) != 0) return 0;
  size_t off = 0;
  int ok = 1;
  while (off < len) {
    ssize_t n = write(fd, buf + off, len - off);
    if (n > 0) {
      off += (size_t)n;
      continue;
    }
    if (n < 0 && errno == EINTR) continue;
    ok = 0;
    break;
  }
  if (!ok && !already_pending) {
    /* A failed write may have queued SIGPIPE on this thread. Drain it with
     * sigwait (portable to Darwin, which has no sigtimedwait). */
    sigset_t wait_set;
    sigemptyset(&wait_set);
    sigaddset(&wait_set, SIGPIPE);
    for (int i = 0; i < 20; i++) {
      sigset_t now_pending;
      if (sigpending(&now_pending) == 0 && sigismember(&now_pending, SIGPIPE)) {
        int signo = 0;
        (void)sigwait(&wait_set, &signo);
        break;
      }
      struct timespec ts;
      ts.tv_sec = 0;
      ts.tv_nsec = 1000000;
      nanosleep(&ts, NULL);
    }
  }
  pthread_sigmask(SIG_SETMASK, &old_set, NULL);
  return ok;
#endif
}

/* Returns 1 when data was read, 0 on EOF/error, -1 on timeout. */
static int ime_mbt_worker_fill_locked(void) {
#ifdef _WIN32
  HANDLE h = g_ime_mbt_worker.stdout_read;
  if (h == NULL || h == INVALID_HANDLE_VALUE) return 0;
  ULONGLONG deadline = GetTickCount64() + (ULONGLONG)ime_mbt_worker_timeout_ms();
  for (;;) {
    DWORD available = 0;
    if (!PeekNamedPipe(h, NULL, 0, NULL, &available, NULL)) return 0;
    if (available > 0) break;
    if (GetTickCount64() >= deadline) return -1;
    Sleep(10);
  }
  DWORD n = 0;
  if (!ReadFile(h, g_ime_mbt_worker.rbuf, (DWORD)sizeof(g_ime_mbt_worker.rbuf), &n, NULL) ||
      n == 0) {
    return 0;
  }
  g_ime_mbt_worker.rpos = 0;
  g_ime_mbt_worker.rlen = (size_t)n;
  return 1;
#else
  int fd = g_ime_mbt_worker.stdout_fd;
  if (fd < 0) return 0;
  struct timespec start;
  if (clock_gettime(CLOCK_MONOTONIC, &start) != 0) return 0;
  for (;;) {
    struct timespec now;
    if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) return 0;
    long elapsed = (now.tv_sec - start.tv_sec) * 1000L +
                   (now.tv_nsec - start.tv_nsec) / 1000000L;
    long remaining = (long)ime_mbt_worker_timeout_ms() - elapsed;
    if (remaining <= 0) return -1;
    struct pollfd pfd;
    pfd.fd = fd;
    pfd.events = POLLIN;
    pfd.revents = 0;
    int ready = poll(&pfd, 1, (int)remaining);
    if (ready > 0) break;
    if (ready == 0) return -1;
    if (errno != EINTR) return 0;
  }
  for (;;) {
    ssize_t n = read(fd, g_ime_mbt_worker.rbuf, sizeof(g_ime_mbt_worker.rbuf));
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) return 0;
    g_ime_mbt_worker.rpos = 0;
    g_ime_mbt_worker.rlen = (size_t)n;
    return 1;
  }
#endif
}

static char *ime_mbt_worker_read_line_locked(void) {
  size_t cap = 256;
  size_t len = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) return NULL;
  int any = 0;
  for (;;) {
    if (g_ime_mbt_worker.rpos >= g_ime_mbt_worker.rlen) {
      int filled = ime_mbt_worker_fill_locked();
      if (filled < 0) {
        free(buf);
        return NULL;
      }
      if (filled == 0) break;
    }
    char ch = g_ime_mbt_worker.rbuf[g_ime_mbt_worker.rpos++];
    any = 1;
    if (ch == '\n') break;
    if (len + 1 >= cap) {
      if (cap >= IME_MBT_WORKER_LINE_LIMIT) {
        free(buf);
        return NULL;
      }
      size_t ncap = cap * 2;
      if (ncap > IME_MBT_WORKER_LINE_LIMIT + 1) ncap = IME_MBT_WORKER_LINE_LIMIT + 1;
      char *grown = (char *)realloc(buf, ncap);
      if (!grown) {
        free(buf);
        return NULL;
      }
      buf = grown;
      cap = ncap;
    }
    buf[len++] = ch;
  }
  if (!any) {
    free(buf);
    return NULL;
  }
  while (len > 0 && buf[len - 1] == '\r') len--;
  buf[len] = '\0';
  return buf;
}

static int ime_mbt_json_escape_into(ime_mbt_sbuf_t *b, const char *text) {
  static const char hex[] = "0123456789abcdef";
  for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
    unsigned char c = *p;
    switch (c) {
      case '"':
        if (!ime_mbt_sbuf_append(b, "\\\"", 2)) return 0;
        break;
      case '\\':
        if (!ime_mbt_sbuf_append(b, "\\\\", 2)) return 0;
        break;
      case '\b':
        if (!ime_mbt_sbuf_append(b, "\\b", 2)) return 0;
        break;
      case '\f':
        if (!ime_mbt_sbuf_append(b, "\\f", 2)) return 0;
        break;
      case '\n':
        if (!ime_mbt_sbuf_append(b, "\\n", 2)) return 0;
        break;
      case '\r':
        if (!ime_mbt_sbuf_append(b, "\\r", 2)) return 0;
        break;
      case '\t':
        if (!ime_mbt_sbuf_append(b, "\\t", 2)) return 0;
        break;
      default:
        if (c < 0x20u) {
          char esc[6];
          esc[0] = '\\';
          esc[1] = 'u';
          esc[2] = '0';
          esc[3] = '0';
          esc[4] = hex[c >> 4];
          esc[5] = hex[c & 0x0Fu];
          if (!ime_mbt_sbuf_append(b, esc, 6)) return 0;
        } else if (!ime_mbt_sbuf_put(b, (char)c)) {
          return 0;
        }
        break;
    }
  }
  return 1;
}

/* Interpret one worker reply line: a JSON object with a "result" string is
 * unwrapped (and unescaped); a valid JSON object without a string result
 * (for example {"error":"..."}) is a failed reply and returns NULL. Lines
 * that are not JSON objects are treated as plain result lines. Returns a
 * heap string or NULL on allocation failure or worker-reported error. */
static char *ime_mbt_parse_worker_reply(const char *line) {
  ime_mbt_json_t j;
  j.p = line;
  j.end = line + strlen(line);
  ime_mbt_json_ws(&j);
  if (j.p < j.end && *j.p == '{') {
    ime_mbt_json_t save = j;
    j.p++;
    ime_mbt_json_ws(&j);
    int ok = 1;
    int found = 0;
    char *result = NULL;
    if (j.p < j.end && *j.p == '}') {
      j.p++;
    } else {
      for (;;) {
        ime_mbt_json_ws(&j);
        char *key = NULL;
        size_t klen = 0;
        if (!ime_mbt_json_parse_string(&j, &key, &klen)) {
          ok = 0;
          break;
        }
        ime_mbt_json_ws(&j);
        if (j.p >= j.end || *j.p != ':') {
          free(key);
          ok = 0;
          break;
        }
        j.p++;
        ime_mbt_json_ws(&j);
        if (klen == 6 && memcmp(key, "result", 6) == 0 && j.p < j.end && *j.p == '"') {
          char *val = NULL;
          size_t vlen = 0;
          if (!ime_mbt_json_parse_string(&j, &val, &vlen)) {
            free(key);
            ok = 0;
            break;
          }
          free(result);
          result = val;
          found = 1;
        } else if (!ime_mbt_json_skip_value(&j, 0)) {
          free(key);
          ok = 0;
          break;
        }
        free(key);
        ime_mbt_json_ws(&j);
        if (j.p >= j.end) {
          ok = 0;
          break;
        }
        if (*j.p == ',') {
          j.p++;
          continue;
        }
        if (*j.p == '}') {
          j.p++;
          break;
        }
        ok = 0;
        break;
      }
    }
    ime_mbt_json_ws(&j);
    if (j.p != j.end) ok = 0;
    if (ok) {
      if (found && result != NULL) return result;
      free(result);
      return NULL;
    }
    free(result);
    j = save;
  }
  size_t n = strlen(line);
  char *copy = (char *)malloc(n + 1);
  if (copy) memcpy(copy, line, n + 1);
  return copy;
}

void ime_mbt_host_set_async_handler(ime_mbt_async_handler_fn fn, void *user_data) {
  ime_mbt_mutex_lock(&g_ime_mbt_async_lock);
  g_ime_mbt_async_handler = fn;
  g_ime_mbt_async_user_data = fn ? user_data : NULL;
  ime_mbt_mutex_unlock(&g_ime_mbt_async_lock);
}

int32_t ime_mbt_host_set_worker_command(const char *cmd) {
  char *copy = NULL;
  if (cmd && *cmd) {
    copy = (char *)malloc(strlen(cmd) + 1);
    if (!copy) return 0;
    strcpy(copy, cmd);
  }
  ime_mbt_mutex_lock(&g_ime_mbt_async_lock);
  char *old = g_ime_mbt_worker_cmd;
  int changed = 0;
  if (copy != NULL || old != NULL) {
    changed = (copy == NULL || old == NULL || strcmp(copy, old) != 0) ? 1 : 0;
  }
  g_ime_mbt_worker_cmd = copy;
  ime_mbt_mutex_unlock(&g_ime_mbt_async_lock);
  free(old);
  if (changed) ime_mbt_host_shutdown_worker();
  return (cmd && *cmd) ? 1 : 0;
}

void ime_mbt_host_shutdown_worker(void) {
  ime_mbt_mutex_lock(&g_ime_mbt_worker_lock);
  ime_mbt_worker_shutdown_locked();
  ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
}

static char *ime_mbt_worker_query(const char *tag, const char *payload) {
  ime_mbt_mutex_lock(&g_ime_mbt_worker_lock);
  char *desired = NULL;
  ime_mbt_mutex_lock(&g_ime_mbt_async_lock);
  const char *cmd = g_ime_mbt_worker_cmd;
  if (!cmd || !*cmd) cmd = getenv("IME_MBT_WORKER_CMD");
  if (cmd && *cmd) {
    desired = (char *)malloc(strlen(cmd) + 1);
    if (desired) strcpy(desired, cmd);
  }
  ime_mbt_mutex_unlock(&g_ime_mbt_async_lock);
  if (!desired) {
    if (g_ime_mbt_worker.alive || g_ime_mbt_worker.cmd != NULL) {
      ime_mbt_worker_shutdown_locked();
    }
    ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
    return NULL;
  }
  if (g_ime_mbt_worker.alive && g_ime_mbt_worker.cmd != NULL &&
      strcmp(g_ime_mbt_worker.cmd, desired) != 0) {
    ime_mbt_worker_shutdown_locked();
  }
  if (!g_ime_mbt_worker.alive) {
    if (!ime_mbt_worker_start_locked(desired)) {
      free(desired);
      ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
      return NULL;
    }
  }
  free(desired);

  ime_mbt_sbuf_t req;
  memset(&req, 0, sizeof(req));
  int built = 0;
  if (ime_mbt_sbuf_append(&req, "{\"tag\":\"", 8) &&
      ime_mbt_json_escape_into(&req, tag) &&
      ime_mbt_sbuf_append(&req, "\",\"payload\":\"", 13) &&
      ime_mbt_json_escape_into(&req, payload) &&
      ime_mbt_sbuf_append(&req, "\"}\n", 3)) {
    built = 1;
  }
  if (!built) {
    free(req.data);
    ime_mbt_worker_shutdown_locked();
    ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
    return NULL;
  }
  int wrote = ime_mbt_worker_write_all_locked(req.data, req.len);
  free(req.data);
  if (!wrote) {
    ime_mbt_worker_shutdown_locked();
    ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
    return NULL;
  }
  char *line = ime_mbt_worker_read_line_locked();
  if (!line) {
    ime_mbt_worker_shutdown_locked();
    ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
    return NULL;
  }
  char *result = ime_mbt_parse_worker_reply(line);
  free(line);
  ime_mbt_mutex_unlock(&g_ime_mbt_worker_lock);
  return result;
}

char *ime_mbt_host_run_async_query(const char *tag, const char *payload) {
  if (!tag) tag = "";
  if (!payload) payload = "";
  ime_mbt_mutex_lock(&g_ime_mbt_async_lock);
  ime_mbt_async_handler_fn fn = g_ime_mbt_async_handler;
  void *user_data = g_ime_mbt_async_user_data;
  ime_mbt_mutex_unlock(&g_ime_mbt_async_lock);
  if (fn) {
    char *result = fn(tag, payload, user_data);
    if (result) return result;
  }
  return ime_mbt_worker_query(tag, payload);
}
