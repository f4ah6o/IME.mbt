# ime.mbt — Cross-Platform Input Method Framework for MoonBit

`ime.mbt` (`f4ah6o/ime`) is a framework for building native input methods in Pure MoonBit.
Write an `InputMethod` conversion engine once and run it through:

- **Headless CI tests** (`ime test` / `moon test` on `native`, `wasm-gc`, and `js`)
- **Interactive terminal inspector** (`ime run`)
- **Native OS integration** — Windows TSF, macOS Input Method Kit, Linux Wayland
  `zwp_input_method_v2`, IBus D-Bus, and Fcitx5
- **Distribution packaging** (`ime package`)

All user-facing core packages (`f4ah6o/ime`, `encoding`, `protocol`, `client`,
`headless`, `gpui`, `ja`, `examples`) contain **no C stubs**. Native code lives
only in thin host shims under `src/ffi`, `src/platform/*`, and `platforms/*`.

## Architecture

```mermaid
flowchart TD
    subgraph UserIMEs["IME Implementations (Pure MoonBit)"]
        MIME_IMPL["MIME (examples/mime_ime)"]
        KIT["f4ah6o/ime/ja (EditableRomaji / HistoryStore / ConversionState)"]
        ROMAJI["Romaji-Kana IME"]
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
        JA["f4ah6o/ime/ja"]
    end

    subgraph Native["Thin Native FFI & OS Adapters"]
        FFI["f4ah6o/ime/ffi (foreign_library + ime_mbt.h)"]
        HOST["platforms/common/ime_mbt_host.c (Zstd storage + JSONL worker)"]
        WL["wayland (zwp_input_method_v2 + xkbcommon)"]
        IBUS["ibus (org.freedesktop.IBus.Engine)"]
        WLC["wayland_client (zwp_text_input_v3)"]
        FCITX["platforms/linux-fcitx5 (.so)"]
        IMK["platforms/macos-imk (.app)"]
        TSF["platforms/windows-tsf (.dll)"]
    end

    CLI["cmd/ime (new | run | test | install | package)"]

    MIME_IMPL --> KIT
    MIME_IMPL --> API
    KIT --> JA
    JA --> API
    ROMAJI --> API
    SKK --> API
    AI --> API
    API --> ENC
    API --> PROTO
    API --> UI
    API --> HL
    HL <--> CL
    PROTO --> FFI
    FFI --> HOST
    HOST <--> WORKER["zenz-v3.5-xsmall worker (stdio JSONL or C callback)"]
    HOST <--> DISK[("history.imz (Zstd, raw fallback)")]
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
moon run src/cmd/ime -- run --engine mime --script 'MIME<Shift+Space>desu<Space><Tab><Enter>'

# 3. Scaffold a new project, test it, and produce a package
moon run src/cmd/ime -- new /tmp/my-ime --name "My IME"
moon run src/cmd/ime -- new /tmp/my-mime --name "My MIME" --template mime
moon run src/cmd/ime -- test --project /tmp/my-ime
moon run src/cmd/ime -- package --project /tmp/my-ime --target linux --out /tmp/my-ime/dist
moon run src/cmd/ime -- install --project /tmp/my-ime --target fcitx5 --dry-run

# 4. Inside a generated project, Makefile targets wrap the same CLI
make -C /tmp/my-mime test
make -C /tmp/my-mime package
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
deletion/preedit offsets, commit text, candidate list, async requests, and
optional `storage_writes`) that the headless harness or native host applies
atomically.

### Asynchronous results and generations

`cx.request_async(tag, payload)` increments the ticket id and captures the
current input `generation`. `Session::deliver_async` (used by `HeadlessHost`,
FFI and native hosts) compares the ticket's generation with the latest one,
sets `AsyncResult::is_stale`, and discards all UI mutations from stale results.
Late LLM/dictionary responses therefore cannot overwrite newer input.

### Host-delegated persistence

Pure MoonBit engines never touch the filesystem. They emit binary state through
`cx.save_state(key, bytes)` (deduplicated per key, latest value wins) and receive
it back through the optional `on_load_state(key, bytes, cx)` callback. The
corresponding `TurnPatch` field is `storage_writes`, serialized as
`[{"key":"history","data_b64":"..."}]`. `f4ah6o/ime/encoding` provides
`bytes_to_base64` / `base64_to_bytes` for lossless transport.

Native hosts decode `storage_writes` and persist them as
`<state_dir>/<key>.imz` using dynamically loaded Zstd (`IMZ1` header) with a raw
`IMR0` fallback when `libzstd` is unavailable. On startup the host loads the
saved blob and calls `ime_mbt_session_load_state`, which dispatches
`InputMethod::on_load_state`. `HeadlessHost` mirrors the same contract in memory
for CI: it records writes, exposes `storage()`, and restores them via
`load_persisted()` / `new_with_storage()`.

### Local LLM / Zenzai worker

The host offers two asynchronous inference routes, both driven by
`cx.request_async(tag, payload)` and delivered back through
`ime_mbt_session_deliver_async` so generation staleness still applies:

1. **In-process C/Swift callback** — register
   `ime_mbt_host_set_async_handler(fn, user_data)`; the callback receives
   `(tag, payload)` and returns a `malloc`'ed result string.
2. **Warm stdio JSONL subprocess** — set `worker_cmd` in `ime.toml` (or the
   `IME_MBT_WORKER_CMD` environment variable) to a long-lived worker such as
   `python3 /path/to/project/scripts/zenz_worker_example.py --model /path/to/zenz-v3.5-xsmall.gguf`.
   Use absolute paths: native hosts may be launched with a different working
   directory than the project.
   The worker is started once, keeps model weights warm, and exchanges one JSON
   line per query: `{"tag":"...","payload":"..."}` → `{"result":"..."}`.
   A reply wait is bounded by `IME_MBT_WORKER_TIMEOUT_MS` (default 60000 ms);
   a timeout or a structured `{"error": ...}` reply is treated as a failed
   query and is never inserted as a conversion candidate.

`scripts/zenz_worker_example.py --mock` returns deterministic candidates for
tests and CI. Without `--mock`, it loads `llama-cpp-python` and the HuggingFace
`Miwa-Keita/zenz-v3.5-xsmall` GGUF (or a local `--model`), and converts using
the Zenzai prompt `\uEE02<left context>\uEE00<katakana reading>\uEE01`. The
`f4ah6o/ime/ja` kit builds that structured payload for the focused clause,
including surrounding text and learning hints.

## MIME and `f4ah6o/ime/ja`

> The reference implementation in this repository is called **MIME**. It is an
> independent sample built on the framework, not a claim to reproduce any
> particular external IME's behavior. The MoonBit type is `MimeIME` and the
> package is `f4ah6o/ime/examples/mime_ime`.

`f4ah6o/ime/ja` is a reusable, Pure MoonBit Japanese IME kit:

- **`EditableRomaji`** — rewrites the whole raw romaji run around a raw cursor,
  so a typo followed by Backspace can reconnect (`kyp` → Backspace → `ou` =
  `きょう`), cursor edits rejoin neighbouring syllables, and uppercase English
  tokens and half-width spaces stay literal.
- **Typo tolerance** — `normalize_romaji_typo` absorbs triple consonants
  (`kkka` → `っか`), `nn` boundary variants, `shsi` → `し`, and
  `konnnitiha` / `konncihiha` → `こんにちは`; fuzzy dictionary lookup handles
  edit-distance-1 readings.
- **`HistoryStore`** — candidate counts, previous-surface bigrams, and learned
  clause boundaries (`record_range` / `preferred_char_len`) with an LRU cap and
  compact `MHST` binary encoding (magic + varints + UTF-8 tables). Copies share
  mutable state, which makes `fork_session` share learning across windows.
- **`ConversionState` / `Segmenter`** — builds `Bunsetsu` segments from learned
  boundaries, dictionary matches, and character-class boundaries. It supports
  `Tab` / `Shift+Tab` candidate cycling, `Left` / `Right` focus movement,
  `Shift+Left` / `Shift+Right` clause resizing, `Shift+Space` literal spaces,
  multi-segment `PreeditStyle::Active` / `Inactive` output, and merging async
  Zenzai candidates into history candidates.

`MIME` (`src/examples/mime_ime`) is the reference implementation that
combines the kit with `on_load_state` / `save_state` and `zenz_convert` async
requests. `MimeIME::fork_session()` shares the same `HistoryStore` between
sessions. The engine is also exposed through the C ABI as
`IME_MBT_ENGINE_MIME` (kind 3).

```bash
# Built-in reference engine: Shift+Space is a half-width space,
# Tab cycles candidates, Shift+Left/Right resize the active clause.
moon run src/cmd/ime -- run --engine mime \
  --script 'MIME<Shift+Space>desu<Space><Tab><Enter>'

# Run the declarative scenarios (including scenarios/mime.json)
moon run src/cmd/ime -- test --skip-moon-test
```

## Core Packages

| Package | Purpose |
| --- | --- |
| `f4ah6o/ime` | `InputMethod`, `Context`, `Session`, `SessionManager`, normalized `KeyEvent` tables for XKB / Win32 VK / macOS key codes, preedit/candidate/types, async tickets |
| `f4ah6o/ime/encoding` | Lossless UTF-8 / UTF-16 / Unicode-scalar offset conversion with clamping and surrogate-pair handling |
| `f4ah6o/ime/protocol` | `TurnPatch` → JSON (`to_json_string` / `parse_json`) for IPC, C ABI and test inspection |
| `f4ah6o/ime/client` | `TextInputClient` trait and `VirtualTextField` app-side implementation |
| `f4ah6o/ime/headless` | `HeadlessHost` in-memory host, `patch_log`, `deliver_async_at`, declarative `run_scenario_json` |
| `f4ah6o/ime/gpui` | Popup placement (`compute_popup_placement`), `PopupTheme`, declarative `SceneNode` layout, `PopupRenderer` trait, `AsciiPopupRenderer` / `MockPopupRenderer` |
| `f4ah6o/ime/ja` | Reusable Japanese kit: `EditableRomaji`, `HistoryStore`, `FuzzyDict`, `Segmenter` / `ConversionState`, Zenzai payloads |
| `f4ah6o/ime/examples/mime_ime` | `MIME` reference IME (`MimeIME` type) using `f4ah6o/ime/ja`, shared history, async `zenz_convert`, and `history` state persistence |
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
`set_buffer`, `reset`, `restart_session`, `expect` (`buffer`, `cursor`,
`preedit`, `preedit_cursor`, `segments`, `candidates`, `selected`, `page`,
`pending`, `patches`, `consumed`, `last_commit`). `key` accepts modifier chords
such as `Shift+Space`, `Shift+Left`, `Shift+Right`, `Shift+Tab`, and `Ctrl+j`.
`segments` compares the styled preedit, for example
`[{"text":"餅","style":"active"},{"text":"です","style":"inactive"}]`.
`restart_session` constructs a fresh engine instance, carries over the host's
persisted storage (and committed buffer), and replays `on_load_state` to verify
restart persistence. `engine` selects a built-in engine for the CLI runner
(`romaji`, `skk`, `ai`, `mime`). Generated projects additionally run the same
scenario against their own engine through `moon test`.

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
patch copying, a C11 worker thread pool, Zstd/raw persistent state storage, and
the dual-mode async worker bridge (C/Swift callback or warm stdio JSONL
subprocess). Every native host calls the idempotent `ime_mbt_host_init()`,
which invokes `moonbit_init()` exactly once.

All native bridges consume the same `preedit.segments` data: the focused clause
is rendered with a thick underline/selection in IMK, Fcitx5, TSF, Wayland and
IBus. Surrounding text is synchronized before conversion so async Zenzai
requests can use the left context. `storage_writes` from each patch are saved
automatically to the per-user state directory, and `history` is auto-loaded on
session creation. Set `worker_cmd` in `ime.toml` to enable the warm local LLM
worker; leave it empty when no worker is available. `ime install` forwards
`worker_cmd` to Fcitx5/TSF CMake builds as `IME_MBT_WORKER_CMD_DEFAULT` and to
macOS `Info.plist` as `IMEWorkerCommand`; `IME_MBT_WORKER_CMD` overrides it at
runtime. Manual CMake builds can pass `-DIME_MBT_WORKER_CMD=...`.

### Build & verify native pieces

```bash
# Common C ABI + C test (works on macOS and Linux)
moon build --target native --release
sh tests/c_abi/run_c_abi_test.sh

# macOS InputMethodKit bundle (verified on macOS arm64)
sh platforms/macos-imk/build.sh
# Project-local native sources are included automatically:
#   <project>/native/macos/*.swift and <project>/native/*.c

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
> arm64): 138 Pure MoonBit tests pass and `--deny-warn` checks succeed on
> `native`, `wasm-gc` and `js`; all scenarios in `scenarios/` (including the
> 62-step `mime.json`) pass. The C ABI test (Zstd `IMZ1` and raw `IMR0`
> storage, async callback and warm JSONL worker), the CI AddressSanitizer
> build, CLI E2E (`new` → `test` → `package` → `install --dry-run`, minimal and
> MIME templates), generated `make test`, Wayland/IBus build and graceful
> fallback, and the macOS IMK Swift `.app` build are executed here. On this
> macOS host `libzstd` is in `/opt/homebrew/lib`, so the `IMZ1` path is
> validated with `DYLD_LIBRARY_PATH=/opt/homebrew/lib`; without that path the
> host transparently exercises `IMR0`. Linux Fcitx5, live Wayland/IBus
> sessions, and Windows TSF compilation require their respective OS toolchains
> and are covered by the CI jobs in `.github/workflows/ci.yml`; they have not
> been runtime-tested on those OSes in this environment.

## CLI Reference

```text
ime new <dir> [--name NAME] [--template minimal|mime] [--force]
ime run [--engine romaji|skk|ai|mime] [--script SCRIPT] [--demo] [--project DIR]
ime test [--project DIR] [--skip-moon-test]
ime install [--target auto|fcitx5|ibus|wayland|macos|windows] [--dry-run] [--project DIR]
ime package [--target linux|macos|windows|all] [--out DIR] [--project DIR] [--dry-run]
```

`ime new` generates `moon.mod`, `moon.work`, `ime.toml` (with auto-generated
TSF CLSID / profile GUID), an `InputMethod` implementation, an FFI wrapper, a
headless daemon entry point, a `Makefile` (`make test`, `make package`,
`make install`), and scenarios. Set `IME_MBT_HOME` to the framework checkout
when the generated project is outside this tree. `--template mime` generates a
starter built on `f4ah6o/ime/ja` and MIME (`MimeIME` type) with a shared
`HistoryStore`, `fork_session` FFI exports, persistence hooks, and a MIME scenario. The
default `minimal` template keeps the small hello engine while also generating
the `Makefile` and persistence-capable FFI export `ime_mbt_session_load_state`.

Generated projects have this layout:

```text
ime.toml                   manifest (id, bundle_id, worker_cmd, TSF GUIDs)
Makefile                   test / package / install targets
moon.mod, moon.work        module and framework workspace link
src/input_method.mbt       Pure MoonBit engine
src/ffi/                   project ime_mbt_* C ABI (fork_session, load_state)
src/daemon/                headless smoke-test daemon
src/scenarios_wbtest.mbt   scenario regression test run by `moon test`
scenarios/*.json           declarative repo of reproducible Japanese input
scripts/zenz_worker_example.py  (MIME template) local LLM worker example
```

Set `worker_cmd` in `ime.toml` for real local LLM conversion:

```toml
worker_cmd = "python3 /absolute/path/to/project/scripts/zenz_worker_example.py --model /path/to/zenz-v3.5-xsmall.gguf"
```

Use `python3 scripts/zenz_worker_example.py --mock` for a deterministic worker
without a model. Worker commands run through the platform shell and speak JSON
lines on stdin/stdout; keep the process warm and return one result line per
request.

`ime package` writes `dist/linux/<id>-<version>-linux.tar.gz` (plus Fcitx5
addon conf, IBus component XML and `install.sh`), `dist/macos/<Name>.app` +
`.zip` (with a build script), and `dist/windows/<id>-<version>-windows.zip`
(`install.ps1`, `.iss` template, DLL placeholder slot).

## Repository Layout

```text
src/
  moon.pkg, *.mbt          f4ah6o/ime core
  encoding/                UTF-8/UTF-16/scalar conversion, Base64
  protocol/                TurnPatch JSON (including storage_writes)
  client/                  TextInputClient + VirtualTextField
  headless/                HeadlessHost + scenario runner (storage/restart/segments)
  gpui/                    popup placement, scene graph, ASCII renderer
  ja/                      Pure MoonBit Japanese IME kit (romaji/history/segments/dictionary)
  ffi/                     foreign_library + include/ime_mbt.h
  platform/wayland/        zwp_input_method_v2 daemon
  platform/wayland_client/ zwp_text_input_v3 client
  platform/ibus/           IBus D-Bus engine
  examples/romaji_kana/    Romaji-Kana reference IME
  examples/skk/            SKK modal reference IME
  examples/ai_ime/         async LLM rerank reference IME
  examples/mime_ime/      MIME reference IME (ja kit + Zenzai + history)
  cmd/ime/                 integrated CLI
platforms/                 native host templates (fcitx5, macOS IMK, Windows TSF)
scripts/                   zenz_worker_example.py (stdio JSONL worker)
tests/c_abi/               C ABI driver + CMake/ctest
scenarios/                 sample declarative scenarios (incl. mime.json)
.github/workflows/ci.yml   multi-OS CI
```

## License

MIT OR Apache-2.0. See `LICENSE-MIT` and `LICENSE-APACHE`.
