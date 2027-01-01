# IME.mbt (`f4ah6o/ime`)

Cross-platform Input Method Editor (IME) framework for MoonBit `1.0.0-rc1`.

## Architecture

- **Pure MoonBit Core** (`src/`, `src/encoding`, `src/protocol`, `src/client`, `src/headless`, `src/gpui`, `src/examples/*`): 100% Pure MoonBit with zero C stubs, OS headers, or external UI dependencies. Builds and tests on `native`, `wasm-gc`, and `js`.
- **Common C ABI** (`src/ffi`, `include/ime_mbt.h`, `platforms/common/ime_mbt_host.c`): `pkgtype(kind: "foreign_library")` static archive exposing scalar C symbols (`moonbit_init` -> `ime_mbt_on_key_*` -> `ime_mbt_take_patch_json`).
- **Linux Native Backends**: Wayland (`src/platform/wayland`, `src/platform/wayland_client`), IBus (`src/platform/ibus`), and Fcitx5 C++20 `InputMethodEngineV2` addon (`platforms/linux-fcitx5`).
- **macOS & Windows Native Backends**: macOS InputMethodKit `.app` (`platforms/macos-imk` with `IMKServer` / `IMKInputController` and main-queue async patch reflection) and Windows TSF C++17 in-process COM `.dll` (`platforms/windows-tsf` with `HWND_MESSAGE` STA async dispatch and `install.ps1.in`).
- **Multi-OS CI** (`.github/workflows/ci.yml`): Automated `pure-core` (`native`, `wasm-gc`, `js`), `linux-native`, `macos-imk`, and `windows-tsf` build & link verification gates.
- **Integrated CLI** (`src/cmd/ime`): `ime.toml` manifest parser plus `ime new`, `ime run`, `ime test`, `ime install`, and `ime package`.
- **Non-blocking Async Generation Safety**: `on_key` never blocks; asynchronous requests carry an `AsyncTicket` with monotonic `generation: UInt64`, and `SessionManager` automatically discards stale responses (`is_stale`).
- **3-System KeyEvent Normalization**: Unified `KeyEvent` conversion from XKB keysyms (Linux Wayland/IBus/Fcitx5), macOS virtual keycodes (IMK), and Win32 `VK_*` codes (TSF).
- **Unicode Boundary Safety**: Bidirectional UTF-8 / UTF-16 / Scalar offset conversion with surrogate-pair clamping.
- **Examples**: `romaji_kana`, `skk`, and `ai_ime` (async ticket demonstration).

## Quickstart

```bash
moon check --deny-warn --target native
moon test --target native
moon test --target wasm-gc
moon test --target js
```

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE).
