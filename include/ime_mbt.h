#ifndef IME_MBT_H
#define IME_MBT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Modifier bitflags shared across Linux/macOS/Windows hosts */
#define IME_MBT_MOD_SHIFT     (1 << 0)
#define IME_MBT_MOD_CTRL      (1 << 1)
#define IME_MBT_MOD_ALT       (1 << 2)
#define IME_MBT_MOD_META      (1 << 3)
#define IME_MBT_MOD_CAPS_LOCK (1 << 4)

/* Built-in engine selectors */
#define IME_MBT_ENGINE_ROMAJI_KANA 0
#define IME_MBT_ENGINE_SKK         1
#define IME_MBT_ENGINE_AI_IME      2

/* MoonBit foreign_library runtime initializer (provided by MoonBit runtime) */
extern void moonbit_init(void);

/* Exported MoonBit C ABI symbols (src/ffi) */
extern int32_t  ime_mbt_select_engine(int32_t engine_kind);
extern uint64_t ime_mbt_create_session(void);
extern int32_t  ime_mbt_destroy_session(uint64_t session_id);
extern uint64_t ime_mbt_generation(uint64_t session_id);
extern int32_t  ime_mbt_on_key_xkb(uint64_t session_id, int32_t keysym, int32_t mods);
extern int32_t  ime_mbt_on_key_macos(uint64_t session_id, int32_t keycode, int32_t mods, int32_t scalar);
extern int32_t  ime_mbt_on_key_win32(uint64_t session_id, int32_t vk, int32_t mods, int32_t scalar);
extern int32_t  ime_mbt_reset(uint64_t session_id);
extern int32_t  ime_mbt_focus_in(uint64_t session_id);
extern int32_t  ime_mbt_focus_out(uint64_t session_id);
extern int32_t  ime_mbt_patch_json_len(void);
extern int32_t  ime_mbt_patch_json_byte(int32_t index);
extern int32_t  ime_mbt_clear_patch_json(void);
extern int32_t  ime_mbt_async_begin(void);
extern int32_t  ime_mbt_async_push_byte(int32_t byte);
extern int32_t  ime_mbt_dispatch_async_response(uint64_t session_id, uint64_t ticket_id, uint64_t generation);

/* Common C host helpers (platforms/common/ime_mbt_host.c) */
int     ime_mbt_host_init(void);
int32_t ime_mbt_take_patch_json(char *out_buf, size_t out_cap);
int32_t ime_mbt_host_dispatch_async(
    uint64_t session_id,
    uint64_t ticket_id,
    uint64_t generation,
    const char *candidate_utf8);

#ifdef __cplusplus
}
#endif

#endif /* IME_MBT_H */
