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
/* MIME learning IME: engines created with the same `engine_id` (and sessions
 * derived from them) share candidate/commit history through the engine. */
#define IME_MBT_ENGINE_MIME 3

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
/* Replace a session's persisted state. `key_utf8` names the state blob (for
 * example "history", the key used by MimeIME) and `data` is the opaque UTF-8
 * payload previously saved by ime_mbt_host_storage_save / returned by
 * ime_mbt_host_storage_load. Both arguments are borrowed; the library copies
 * what it retains. Unknown session ids are ignored. `key_utf8` and `data`
 * must be non-NULL MoonBit Bytes values: the MoonBit foreign library has no
 * null-Bytes representation, so passing NULL is not a defined call. */
void ime_mbt_session_load_state(
    int32_t session_id,
    ime_mbt_bytes_t key_utf8,
    ime_mbt_bytes_t data);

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

/* ---- Asynchronous query dispatch (callback or warm subprocess worker) -- */

/* Callback invoked by ime_mbt_host_run_async_query when registered.
 * `tag` and `payload` are NUL-terminated UTF-8 strings owned by the caller and
 * valid only for the duration of the call. Return a malloc'ed UTF-8 result
 * string (the host takes ownership and frees it with free()); returning NULL
 * falls back to the subprocess worker when one is configured, otherwise the
 * query returns NULL. The callback must not call ime_mbt_host_shutdown_worker
 * or change the registered handler re-entrantly. */
typedef char *(*ime_mbt_async_handler_fn)(
    const char *tag,
    const char *payload,
    void *user_data);

/* Register (or clear, with fn == NULL) the global async handler. When set, the
 * handler is preferred over the subprocess worker. Thread-safe. */
void ime_mbt_host_set_async_handler(
    ime_mbt_async_handler_fn fn,
    void *user_data);

/* Configure the persistent worker command used by
 * ime_mbt_host_run_async_query when no callback handler is registered (or the
 * handler returns NULL). A non-empty command stores it and returns 1; an empty
 * string or NULL clears it and returns 0. Changing the command shuts down any
 * running worker so the next query starts the new command. The command is run
 * through the platform shell (`/bin/sh -c` on POSIX, `cmd.exe /c` on Windows)
 * and speaks JSON lines on stdin/stdout: one request line
 * `{"tag":"...","payload":"..."}\n` and one reply line, either a JSON object
 * with a "result" string or a plain result line. If no command is stored, the
 * IME_MBT_WORKER_CMD environment variable is consulted. */
int32_t ime_mbt_host_set_worker_command(const char *cmd);

/* Stop the warm worker subprocess (close stdin, wait, then terminate) and
 * release its pipes. Idempotent. The configured command is kept, so a later
 * ime_mbt_host_run_async_query may restart it. */
void ime_mbt_host_shutdown_worker(void);

/* Run one asynchronous query. Returns a malloc'ed NUL-terminated UTF-8 result
 * (free with ime_mbt_host_free_cstr or free()), or NULL when no handler and no
 * worker are available, the worker fails to start, or I/O fails. NULL tag or
 * payload is treated as the empty string. Calls are serialized across threads
 * when using the subprocess worker. */
char *ime_mbt_host_run_async_query(const char *tag, const char *payload);

/* ---- Persistent state storage (Zstd with raw fallback) ---------------- */

/* Returns 1 when a Zstd shared library was loaded dynamically, 0 otherwise.
 * Storage transparently falls back to raw IMR0 blobs when Zstd is absent. */
int32_t ime_mbt_host_zstd_available(void);

/* Write the default per-user state directory for `ime_id` into `buf`
 * (NUL-terminated). Returns 1 on success, 0 when arguments are invalid or the
 * buffer is too small. Layout:
 *   macOS:  $HOME/Library/Application Support/ime.mbt/<ime_id>
 *   Linux:  $XDG_STATE_HOME/ime.mbt/<ime_id> or $HOME/.local/state/ime.mbt/<ime_id>
 *   Windows: %LOCALAPPDATA%\ime.mbt\<ime_id>
 * `ime_id` is sanitized to [A-Za-z0-9._-]; when it sanitizes to nothing the
 * function returns 0. */
int32_t ime_mbt_host_default_state_dir(
    const char *ime_id,
    char *buf,
    size_t cap);

/* Persist `len` bytes of `data` under `key` in `state_dir`. `prefer_zstd`
 * non-zero compresses with Zstd (magic "IMZ1" + little-endian uint32 original
 * size + zstd frame); zero, an unavailable Zstd library, or a compression
 * failure stores a raw blob (magic "IMR0" + little-endian uint32 size + raw
 * bytes). Files are named <sanitized_key>.imz, written to a temporary file and
 * atomically renamed; parent directories are created as needed. Returns 1 on
 * success, 0 on failure (invalid arguments, NULL data with len > 0, unsafe
 * key, allocation or I/O error). */
int32_t ime_mbt_host_storage_save(
    const char *state_dir,
    const char *key,
    const uint8_t *data,
    int32_t len,
    int32_t prefer_zstd);

/* Load the blob saved under `key` in `state_dir`. Returns a malloc'ed buffer
 * (free with free() or ime_mbt_host_free_cstr) and sets `*out_len` to its
 * size; returns NULL and sets `*out_len` to 0 when the key is missing, the
 * file is corrupt, or the arguments are invalid. The buffer is not
 * NUL-terminated (it may contain arbitrary bytes). */
uint8_t *ime_mbt_host_storage_load(
    const char *state_dir,
    const char *key,
    int32_t *out_len);

/* Extract the TurnPatch's top-level "storage_writes" array and persist each
 * {"key": string, "data_b64": base64 string} object with
 * ime_mbt_host_storage_save(..., prefer_zstd=1). Returns the number of writes
 * saved: 0 when the field is absent or the array is empty, and -1 for invalid
 * arguments, malformed JSON, or when any write fails to save. Missing/unknown
 * fields and whitespace are tolerated; writes that fail stop the scan and
 * return -1. `patch_json` may be the text returned by
 * ime_mbt_host_patch_to_cstr. */
int32_t ime_mbt_host_apply_patch_storage(
    int32_t session_id,
    const char *patch_json,
    const char *state_dir);

/* Load `key` from `state_dir` and hand the bytes to
 * ime_mbt_session_load_state(session_id, key, data). Returns 1 when a blob was
 * found and delivered, 0 when the key is missing, unreadable, or arguments are
 * invalid (unknown session ids are ignored by the library; the return value
 * still reflects that the blob was loaded). Temporaries are released before
 * returning. */
int32_t ime_mbt_host_autoload_session_key(
    int32_t session_id,
    const char *state_dir,
    const char *key);

#ifdef __cplusplus
}
#endif

#endif /* IME_MBT_H */
