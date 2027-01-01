# ime.mbt — Cross-Platform Input Method Framework for MoonBit

`ime.mbt` (`f4ah6o/ime`) is a framework for building native input methods in Pure MoonBit.
Write an `InputMethod` conversion engine once and run it through:

- **Headless CI tests** (`ime test` / `moon test` on `native`, `wasm-gc`, and `js`)
- **Interactive terminal inspector** (`ime run`)
- **Native OS integration** — Windows TSF, macOS Input Method Kit, Linux Wayland
  `zwp_input_method_v2`, IBus D-Bus, and Fcitx5
- **Distribution packaging** (`ime package`)

All user-facing core packages (`f4ah6o/ime`, `encoding`, `protocol`, `client`,
`headless`, `gpui`) contain **no C stubs**. Native code lives only in thin host
shims under `src/ffi`, `src/platform/*`, and `platforms/*`.

## Architecture

```mermaid
flowchart TD
    subgraph UserIMEs["IME Implementations (Pure MoonBit)"]
        JA["Romaji-Kana IME"]
        SKK["SKK Modal IME"]
        AI["Async AI / LLM IME"]
    end

    subgraph Core["ime.mbt Core (Pure MoonBit)"]
        API["f4ah6o/ime (InputMethod Trait & Context)"]
        ENC["f4ah6o/ime/encoding"]
        HL["f4ah6o/ime/headless"]
        CL["f4ah6o/ime/client"]
        UI["f4ah6o/ime/gpui"]
        PROTO["f4ah6o/ime/protocol"]
    end

    subgraph Native["Thin Native FFI & OS Adapters"]
        FFI["f4ah6o/ime/ffi (foreign_library + ime_mbt.h)"]
        WL["wayland (zwp_input_method_v2 + xkbcommon)"]
        IBUS["ibus (org.freedesktop.IBus.Engine)"]
        WLC["wayland_client (zwp_text_input_v3)"]
        FCITX["platforms/linux-fcitx5 (.so)"]
        IMK["platforms/macos-imk (.app)"]
        TSF["platforms/windows-tsf (.dll)"]
    end

    CLI["cmd/ime (new | run | test | install | package)"]

    JA --> API
    SKK --> API
    AI --> API
    API --> ENC
    API --> PROTO
    API --> UI
    API --> HL
    HL <--> CL
    PROTO --> FFI
    PROTO --> WL
    PROTO --> IBUS
    CL --> WLC
    FFI --> FCITX
    FFI --> IMK
    FFI --> TSF
    CLI --> HL
    CLI --> FFI
```

## Quick Start

```bash
# 1. Verify the framework and examples
moon check --deny-warn
moon test --target native
moon test --target wasm-gc
moon test --target js

# 2. Try the interactive IME inspector (no OS installation needed)
moon run src/cmd/ime -- run --engine romaji
moon run src/cmd/ime -- run --engine skk --script 'kana<Space><Enter>'
moon run src/cmd/ime -- run --engine ai --script 'ai<Space><Async>'

# 3. Scaffold a new project, test it, and produce a package
moon run src/cmd/ime -- new /tmp/my-ime --name "My IME"
moon run src/cmd/ime -- test --project /tmp/my-ime
moon run src/cmd/ime -- package --project /tmp/my-ime --target linux --out /tmp/my-ime/dist
moon run src/cmd/ime -- install --project /tmp/my-ime --target fcitx5 --dry-run
```

The CLI binary is also built at
`_build/native/release/build/cmd/ime/ime.exe` (`moon build --target native --release`).

## Writing an Input Method

An IME is a MoonBit type implementing `f4ah6o/ime`'s `InputMethod` trait.
`on_key` is the only required method; activation, reset, surrounding-text,
candidate selection, and asynchronous results have no-op defaults.

```moonbit
pub impl @ime.InputMethod for MyIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      self.text = self.text + String::from_array([c])
      cx.set_preedit(self.text)
      @ime.KeyAction::Consumed
    }
    @ime.Key::Space => {
      cx.show_candidates(["候補A", "候補B"])
      let ticket = cx.request_async("llm_rerank", "query=" + self.text)
      let _ = ticket
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      cx.commit(self.text)
      self.text = ""
      @ime.KeyAction::Consumed
    }
    @ime.Key::Escape => {
      self.text = ""
      cx.cancel()
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

pub impl @ime.InputMethod for MyIME with fn on_async_result(self, result, cx) {
  if result.is_stale { return }
  cx.set_preedit(result.payload)
}
```

Every callback mutates a transactional `Context`. After the callback returns,
the session turns accumulated side effects into a `TurnPatch` (UTF-8 and UTF-16
deletion/preedit offsets, commit text, candidate list, async requests) that the
headless harness or native host applies atomically.

### Asynchronous results and generations

`cx.request_async(tag, payload)` increments the ticket id and captures the
current input `generation`. `Session::deliver_async` (used by `HeadlessHost`,
FFI and native hosts) compares the ticket's generation with the latest one,
sets `AsyncResult::is_stale`, and discards all UI mutations from stale results.
Late LLM/dictionary responses therefore cannot overwrite newer input.

## Core Packages

| Package | Purpose |
| --- | --- |
| `f4ah6o/ime` | `InputMethod`, `Context`, `Session`, `SessionManager`, normalized `KeyEvent` tables for XKB / Win32 VK / macOS key codes, preedit/candidate/types, async tickets |
| `f4ah6o/ime/encoding` | Lossless UTF-8 / UTF-16 / Unicode-scalar offset conversion with clamping and surrogate-pair handling |
| `f4ah6o/ime/protocol` | `TurnPatch` → JSON (`to_json_string` / `parse_json`) for IPC, C ABI and test inspection |
| `f4ah6o/ime/client` | `TextInputClient` trait and `VirtualTextField` app-side implementation |
| `f4ah6o/ime/headless` | `HeadlessHost` in-memory host, `patch_log`, `deliver_async_at`, declarative `run_scenario_json` |
| `f4ah6o/ime/gpui` | Popup placement (`compute_popup_placement`), `PopupTheme`, declarative `SceneNode` layout, `PopupRenderer` trait, `AsciiPopupRenderer` / `MockPopupRenderer` |
| `f4ah6o/ime/ffi` | `foreign_library` exporting the stable `ime_mbt_*` C ABI |

### Scenario JSON (`scenarios/*.json`)

```json
{
  "name": "romaji_basic",
  "engine": "romaji",
  "steps": [
    {"type": "ascii", "text": "konnichiha"},
    {"type": "expect", "preedit": "こんにちは", "buffer": "", "cursor": 0},
    {"type": "key", "key": "Space"},
    {"type": "expect", "candidates": ["こんにちは", "今日は", "こんにちは。"], "selected": 0},
    {"type": "key", "key": "Enter"},
    {"type": "expect", "buffer": "こんにちは", "cursor": 5, "preedit": null}
  ]
}
```

Step types: `ascii`, `key`, `async` (`ticket_index`, `payload`), `cursor_rect`,
`set_buffer`, `reset`, `expect` (`buffer`, `cursor`, `preedit`, `preedit_cursor`,
`candidates`, `selected`, `page`, `pending`, `patches`, `consumed`,
`last_commit`). `engine` selects a built-in engine for the CLI runner
(`romaji`, `skk`, `ai`). Generated projects additionally run the same scenario
against their own engine through `moon test`.

## Native Backends

| Target | Implementation | Entry point / artifact |
| --- | --- | --- |
| Linux Wayland | `src/platform/wayland` — `zwp_input_method_v2`, keyboard grab + xkbcommon (dlopen), `zwp_virtual_keyboard_v1`, popup surface | `wayland` executable daemon |
| Linux IBus | `src/platform/ibus` — `org.freedesktop.IBus.Engine` D-Bus object + signals | `ibus` executable daemon |
| Linux Fcitx5 | `platforms/linux-fcitx5` — `fcitx::InputMethodEngineV2` addon linked against `ffi.a` | `libime_mbt_<id>.so` |
| macOS IMK | `platforms/macos-imk` — Swift `IMKServer` + `IMKInputController` app bundle | `<Name>.app` |
| Windows TSF | `platforms/windows-tsf` — C++17 in-process COM DLL (`ITfKeyEventSink`, `ITfTextInputProcessorEx`, edit sessions, hidden `HWND_MESSAGE` async dispatch) | `ime_mbt_tsf.dll` |
| App-side Wayland | `src/platform/wayland_client` — `zwp_text_input_v3` client wrapper | `WaylandTextInput` |

`src/ffi/include/ime_mbt.h` defines the shared C ABI, and
`platforms/common/ime_mbt_host.c` provides UTF-8/UTF-16 conversion helpers,
patch copying, and a C11 worker thread pool. Every native host calls the
idempotent `ime_mbt_host_init()`, which invokes `moonbit_init()` exactly once.

### Build & verify native pieces

```bash
# Common C ABI + C test (works on macOS and Linux)
moon build --target native --release
sh tests/c_abi/run_c_abi_test.sh

# macOS InputMethodKit bundle (verified on macOS arm64)
sh platforms/macos-imk/build.sh

# Linux Fcitx5 addon (Ubuntu 24.04 with libfcitx5core-dev, pkg-config, cmake)
cmake -S platforms/linux-fcitx5 -B build/fcitx5 -DIME_MBT_ROOT="$PWD" \
  -DIME_MBT_ID=ime-mbt -DIME_MBT_FFI_C="$_build/native/release/build/ffi/ffi.c" \
  -DIME_MBT_MOON_HOME="$HOME/.moon"
cmake --build build/fcitx5

# Windows TSF DLL (Windows, MSVC or clang-cl)
cmake -S platforms/windows-tsf -B build/windows-tsf -DIME_MBT_ROOT=.\
cmake --build build/windows-tsf --config Release
```

Wayland and IBus daemons resolve `libwayland-client`, `libxkbcommon` and
`libdbus-1` with `dlopen`, so they build on hosts without Linux headers and
print a clear message when no compositor/session bus is available.

> [!NOTE]
> Verification status in this repository's development environment (macOS
> arm64): Pure MoonBit core/protocol/client/headless/gpui/examples pass all
> tests on `native`, `wasm-gc` and `js`; the C ABI test, CLI E2E
> (`new` → `test` → `package` → `install --dry-run`), Wayland/IBus build and
> graceful fallback, and the macOS IMK Swift `.app` build are executed here.
> Linux Fcitx5, live Wayland/IBus sessions, and Windows TSF compilation require
> their respective OS toolchains and are covered by the CI jobs in
> `.github/workflows/ci.yml`; they have not been runtime-tested on those OSes
> in this environment.

## CLI Reference

```text
ime new <dir> [--name NAME] [--force]
ime run [--engine romaji|skk|ai] [--script SCRIPT] [--demo] [--project DIR]
ime test [--project DIR] [--skip-moon-test]
ime install [--target auto|fcitx5|ibus|wayland|macos|windows] [--dry-run] [--project DIR]
ime package [--target linux|macos|windows|all] [--out DIR] [--project DIR] [--dry-run]
```

`ime new` generates `moon.mod`, `moon.work`, `ime.toml` (with auto-generated
TSF CLSID / profile GUID), an `InputMethod` implementation, an FFI wrapper, a
headless daemon entry point, and `scenarios/basic.json`. Set `IME_MBT_HOME` to
the framework checkout when the generated project is outside this tree.

`ime package` writes `dist/linux/<id>-<version>-linux.tar.gz` (plus Fcitx5
addon conf, IBus component XML and `install.sh`), `dist/macos/<Name>.app` +
`.zip` (with a build script), and `dist/windows/<id>-<version>-windows.zip`
(`install.ps1`, `.iss` template, DLL placeholder slot).

## Repository Layout

```text
src/
  moon.pkg, *.mbt          f4ah6o/ime core
  encoding/                UTF-8/UTF-16/scalar conversion
  protocol/                TurnPatch JSON
  client/                  TextInputClient + VirtualTextField
  headless/                HeadlessHost + scenario runner
  gpui/                    popup placement, scene graph, ASCII renderer
  ffi/                     foreign_library + include/ime_mbt.h
  platform/wayland/        zwp_input_method_v2 daemon
  platform/wayland_client/ zwp_text_input_v3 client
  platform/ibus/           IBus D-Bus engine
  examples/romaji_kana/    Romaji-Kana reference IME
  examples/skk/            SKK modal reference IME
  examples/ai_ime/         async LLM rerank reference IME
  cmd/ime/                 integrated CLI
platforms/                 native host templates (fcitx5, macOS IMK, Windows TSF)
tests/c_abi/               C ABI driver + CMake/ctest
scenarios/                 sample declarative scenarios
.github/workflows/ci.yml   multi-OS CI
```

## License

MIT OR Apache-2.0. See `LICENSE-MIT` and `LICENSE-APACHE`.
