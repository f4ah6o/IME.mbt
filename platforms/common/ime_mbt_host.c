/*
 * Host-side helpers shared by every native ime.mbt backend.
 *
 * This file links against the MoonBit runtime (moonbit.h) and the foreign
 * library archive. It is deliberately C11 with a small Windows branch so it
 * can be dropped into a C, C++, Swift (bridging header) or COM host.
 */
#include <moonbit.h>

#include "ime_mbt.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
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
  int32_t pending = worker->count + worker->active;
  LeaveCriticalSection(&worker->lock);
#else
  pthread_mutex_lock(&worker->lock);
  int32_t pending = worker->count + worker->active;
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
