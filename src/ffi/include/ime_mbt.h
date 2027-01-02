/*
 * ime.mbt common C ABI.
 *
 * The MoonBit foreign library (src/ffi) exports the functions below with
 * stable `ime_mbt_*` names. Host shims (Windows TSF DLL, macOS InputMethodKit
 * bundle, Linux Fcitx5 addon, Wayland/IBus daemons) link the static archive
 * and the MoonBit runtime objects, then call `moonbit_init()` exactly once
 * before using any other function.
 *
 * Text conventions:
 *   - `ime_mbt_bytes_t` arguments are UTF-8 byte buffers allocated by the
 *     MoonBit runtime (use `ime_mbt_host_bytes_from_utf8`).
 *   - `ime_mbt_string_t` arguments are MoonBit UTF-16 strings (use
 *     `ime_mbt_host_string_from_utf8`).
 *   - `ime_mbt_session_take_patch_json` returns MoonBit-managed UTF-8 bytes;
 *     release with `ime_mbt_host_free_bytes` (or copy with
 *     `ime_mbt_host_patch_to_cstr`).
 *   - Handles are opaque positive integers; 0 means invalid.
 *
 * Ownership of MoonBit-managed arguments (Bytes / String): exported
 * `ime_mbt_*` functions treat their arguments as borrowed. MoonBit increments
 * the reference count only when it stores the value (for example the
 * surrounding-text snapshot). The caller keeps its own reference and must
 * release it with `moonbit_decref` (or `ime_mbt_host_free_bytes`) once the
 * call returns. The host helpers in platforms/common/ime_mbt_host.c follow
 * this rule.
 */
#ifndef IME_MBT_H
#define IME_MBT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef moonbit_h_INCLUDED
typedef uint8_t *moonbit_bytes_t;
typedef uint16_t *moonbit_string_t;
void moonbit_init(void);
moonbit_bytes_t moonbit_make_bytes_raw(int32_t size);
moonbit_string_t moonbit_make_string_raw(int32_t size);
void moonbit_decref(void *obj);
#endif

typedef moonbit_bytes_t ime_mbt_bytes_t;
typedef moonbit_string_t ime_mbt_string_t;

/* Idempotent host initializer: calls moonbit_init() exactly once and returns
 * 1. Every native host must call this before any ime_mbt_* function. */
int ime_mbt_host_init(void);

/* Engine kinds for ime_mbt_engine_new_kind. */
#define IME_MBT_ENGINE_ROMAJI 0
#define IME_MBT_ENGINE_SKK 1
#define IME_MBT_ENGINE_AI 2

/* key_source values for ime_mbt_session_process_key. */
#define IME_MBT_KEY_UNICODE 0
#define IME_MBT_KEY_XKB 1
#define IME_MBT_KEY_WIN32_VK 2
#define IME_MBT_KEY_MACOS 3

/* Modifier bits for the `mods` argument. */
#define IME_MBT_MOD_SHIFT (1u << 0)
#define IME_MBT_MOD_CTRL (1u << 1)
#define IME_MBT_MOD_ALT (1u << 2)
#define IME_MBT_MOD_SUPER (1u << 3)
#define IME_MBT_MOD_CAPS_LOCK (1u << 4)

/* Key phases. */
#define IME_MBT_PHASE_PRESS 0
#define IME_MBT_PHASE_REPEAT 1
#define IME_MBT_PHASE_RELEASE 2

/* ---- Raw ABI exported by the MoonBit foreign library ------------------ */

int32_t ime_mbt_engine_new(void);
int32_t ime_mbt_engine_new_kind(int32_t kind);
void ime_mbt_engine_free(int32_t engine_id);

int32_t ime_mbt_session_new(int32_t engine_id);
void ime_mbt_session_free(int32_t session_id);
void ime_mbt_session_activate(int32_t session_id);
void ime_mbt_session_deactivate(int32_t session_id);
void ime_mbt_session_reset(int32_t session_id);
void ime_mbt_session_set_surrounding_utf8(
    int32_t session_id,
    ime_mbt_bytes_t text,
    int32_t cursor_byte,
    int32_t anchor_byte);
void ime_mbt_session_set_surrounding_utf16(
    int32_t session_id,
    ime_mbt_string_t text,
    int32_t cursor_u16,
    int32_t anchor_u16);
void ime_mbt_session_set_cursor_rect(
    int32_t session_id,
    int32_t x,
    int32_t y,
    int32_t w,
    int32_t h);
/* Returns 1 when consumed by the IME, 0 when the host should forward the key. */
int32_t ime_mbt_session_process_key(
    int32_t session_id,
    int32_t key_source,
    uint32_t raw_code,
    uint32_t raw_sym,
    uint32_t unicode_scalar,
    uint32_t mods,
    int32_t phase);
void ime_mbt_session_select_candidate(int32_t session_id, int32_t index);
void ime_mbt_session_deliver_async(
    int32_t session_id,
    uint32_t ticket_id_lo,
    uint32_t ticket_id_hi,
    uint32_t generation_lo,
    uint32_t generation_hi,
    ime_mbt_bytes_t payload_utf8);
/* Most recent TurnPatch as UTF-8 JSON; release with ime_mbt_host_free_bytes. */
ime_mbt_bytes_t ime_mbt_session_take_patch_json(int32_t session_id);
uint64_t ime_mbt_session_generation(int32_t session_id);

/* ---- Host convenience helpers (platforms/common/ime_mbt_host.c) ------- */

/* Allocate MoonBit bytes from UTF-8. `len < 0` means NUL-terminated. */
ime_mbt_bytes_t ime_mbt_host_bytes_from_utf8(const char *utf8, int32_t len);
/* Convert UTF-8 (NUL-terminated) to a MoonBit UTF-16 string. */
ime_mbt_string_t ime_mbt_host_string_from_utf8(const char *utf8);
/* Release a MoonBit-managed bytes value returned by the library. */
void ime_mbt_host_free_bytes(ime_mbt_bytes_t bytes);
/* Copy the latest patch JSON into a malloc'ed NUL-terminated string.
 * Free with ime_mbt_host_free_cstr. Returns NULL on allocation failure. */
char *ime_mbt_host_patch_to_cstr(int32_t session_id, int32_t *out_len);
void ime_mbt_host_free_cstr(char *ptr);

/* Convenience wrappers that allocate/free temporary MoonBit values. */
int32_t ime_mbt_host_set_surrounding_utf8(
    int32_t session_id,
    const char *utf8,
    int32_t cursor_byte,
    int32_t anchor_byte);
int32_t ime_mbt_host_deliver_async(
    int32_t session_id,
    uint64_t ticket_id,
    uint64_t generation,
    const char *payload_utf8);
int32_t ime_mbt_host_process_key(
    int32_t session_id,
    int32_t key_source,
    uint32_t raw_code,
    uint32_t raw_sym,
    uint32_t unicode_scalar,
    uint32_t mods,
    int32_t phase);

/* ---- Lightweight asynchronous worker pool ----------------------------- */

typedef void (*ime_mbt_worker_fn)(void *user_data);
typedef struct ime_mbt_host_worker ime_mbt_host_worker_t;

/* Create a pool with `threads` workers (<= 0 picks 1, capped at 8). */
ime_mbt_host_worker_t *ime_mbt_host_worker_new(int32_t threads);
/* Wait for queued jobs, stop workers and free the pool. */
void ime_mbt_host_worker_free(ime_mbt_host_worker_t *worker);
/* Enqueue work. Returns 1 on success, 0 if the queue is full or invalid. */
int32_t ime_mbt_host_worker_submit(
    ime_mbt_host_worker_t *worker,
    ime_mbt_worker_fn fn,
    void *user_data);
/* Jobs currently queued (not counting running ones). */
int32_t ime_mbt_host_worker_pending(ime_mbt_host_worker_t *worker);

#ifdef __cplusplus
}
#endif

#endif /* IME_MBT_H */
