///|
/// Common C ABI for native host shims (Windows TSF, macOS IMK, Fcitx5).
///
/// Hosts call `moonbit_init()` once, then use opaque integer handles returned
/// by `ime_mbt_engine_new` / `ime_mbt_session_new`. Text crossing the ABI as
/// `Bytes` is UTF-8; `String` arguments are MoonBit UTF-16 strings. Patch output
/// is a UTF-8 JSON `TurnPatch` so host code never depends on MoonBit struct
/// layout.

///|
priv enum FfiEngine {
  Romaji(@romaji.RomajiIME)
  Skk(@skk.SkkIME)
  Ai(@ai.AiIME)
  Mime(@mime.MimeIME)
}

///|
impl @ime.InputMethod for FfiEngine with fn on_key(self, event, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_key(im, event, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_key(im, event, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_key(im, event, cx)
    FfiEngine::Mime(im) => @ime.InputMethod::on_key(im, event, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_activate(self, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_activate(im, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_activate(im, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_activate(im, cx)
    FfiEngine::Mime(im) => @ime.InputMethod::on_activate(im, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_deactivate(self, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_deactivate(im, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_deactivate(im, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_deactivate(im, cx)
    FfiEngine::Mime(im) => @ime.InputMethod::on_deactivate(im, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_reset(self, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_reset(im, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_reset(im, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_reset(im, cx)
    FfiEngine::Mime(im) => @ime.InputMethod::on_reset(im, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_surrounding_text(self, text, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    FfiEngine::Mime(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_candidate_select(self, index, cx) {
  match self {
    FfiEngine::Romaji(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    FfiEngine::Mime(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_async_result(self, result, cx) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_async_result(im, result, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_async_result(im, result, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_async_result(im, result, cx)
    FfiEngine::Mime(im) =>
      @ime.InputMethod::on_async_result(im, result, cx)
  }
}

///|
impl @ime.InputMethod for FfiEngine with fn on_load_state(
  self,
  key,
  data,
  cx,
) {
  match self {
    FfiEngine::Romaji(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    FfiEngine::Skk(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    FfiEngine::Ai(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    FfiEngine::Mime(im) =>
      @ime.InputMethod::on_load_state(im, key, data, cx)
  }
}

///|
/// Engine templates (handle 0 is reserved as an invalid sentinel).
let ffi_engines : Array[FfiEngine?] = [None]

///|
/// Live sessions by handle (index 0 is reserved).
let ffi_sessions : Array[@ime.Session[FfiEngine]?] = [None]

///|
fn ffi_make_engine(kind : Int32) -> FfiEngine {
  match kind {
    1 => FfiEngine::Skk(@skk.SkkIME::new())
    2 => FfiEngine::Ai(@ai.AiIME::new())
    3 => FfiEngine::Mime(@mime.MimeIME::new())
    _ => FfiEngine::Romaji(@romaji.RomajiIME::new())
  }
}

///|
fn ffi_alloc_engine_slot(kind : Int32) -> Int32 {
  let mut i = 1
  while i < ffi_engines.length() {
    match ffi_engines[i] {
      None => {
        ffi_engines[i] = Some(ffi_make_engine(kind))
        return i
      }
      Some(_) => ()
    }
    i = i + 1
  }
  ffi_engines.push(Some(ffi_make_engine(kind)))
  ffi_engines.length() - 1
}

///|
fn ffi_alloc_session_slot(fresh : FfiEngine) -> Int32 {
  let mut i = 1
  while i < ffi_sessions.length() {
    match ffi_sessions[i] {
      None => {
        ffi_sessions[i] = Some(@ime.Session::new(fresh))
        return i
      }
      Some(_) => ()
    }
    i = i + 1
  }
  ffi_sessions.push(Some(@ime.Session::new(fresh)))
  ffi_sessions.length() - 1
}

///|
/// Create an engine template (default: Romaji-Kana). Returns a handle > 0.
#export_name("ime_mbt_engine_new")
pub fn ime_mbt_engine_new() -> Int32 {
  ime_mbt_engine_new_kind(0)
}

///|
/// Extended constructor: kind 0 = Romaji-Kana, 1 = SKK, 2 = AI, 3 = MIME.
#export_name("ime_mbt_engine_new_kind")
pub fn ime_mbt_engine_new_kind(kind : Int32) -> Int32 {
  ffi_alloc_engine_slot(kind)
}

///|
#export_name("ime_mbt_engine_free")
pub fn ime_mbt_engine_free(engine_id : Int32) -> Unit {
  if engine_id > 0 && engine_id < ffi_engines.length() {
    ffi_engines[engine_id] = None
  }
}

///|
/// Create a session bound to an engine template. Returns a handle > 0, or 0 on
/// an invalid engine handle.
#export_name("ime_mbt_session_new")
pub fn ime_mbt_session_new(engine_id : Int32) -> Int32 {
  if engine_id <= 0 || engine_id >= ffi_engines.length() {
    return 0
  }
  match ffi_engines[engine_id] {
    None => 0
    Some(template) => {
      let fresh = match template {
        FfiEngine::Romaji(_) => FfiEngine::Romaji(@romaji.RomajiIME::new())
        FfiEngine::Skk(_) => FfiEngine::Skk(@skk.SkkIME::new())
        FfiEngine::Ai(_) => FfiEngine::Ai(@ai.AiIME::new())
        // Sessions forked from one MimeIME template share its learned
        // HistoryStore, so persistence/learning carries across windows.
        FfiEngine::Mime(im) => FfiEngine::Mime(im.fork_session())
      }
      ffi_alloc_session_slot(fresh)
    }
  }
}

///|
#export_name("ime_mbt_session_free")
pub fn ime_mbt_session_free(session_id : Int32) -> Unit {
  if session_id > 0 && session_id < ffi_sessions.length() {
    ffi_sessions[session_id] = None
  }
}

///|
fn ffi_session(session_id : Int32) -> @ime.Session[FfiEngine]? {
  if session_id <= 0 || session_id >= ffi_sessions.length() {
    return None
  }
  ffi_sessions[session_id]
}

///|
fn ffi_modifiers(bits : UInt32) -> @ime.Modifiers {
  {
    shift: (bits & 1U) != 0U,
    ctrl: (bits & 2U) != 0U,
    alt: (bits & 4U) != 0U,
    super_key: (bits & 8U) != 0U,
    caps_lock: (bits & 16U) != 0U,
  }
}

///|
fn ffi_phase(phase : Int32) -> @ime.KeyPhase {
  match phase {
    1 => @ime.KeyPhase::Repeat
    2 => @ime.KeyPhase::Release
    _ => @ime.KeyPhase::Press
  }
}

///|
fn ffi_key_from_scalar(scalar : UInt32) -> @ime.Key {
  match scalar.reinterpret_as_int() {
    0x20 => @ime.Key::Space
    0x09 => @ime.Key::Tab
    0x08 => @ime.Key::Backspace
    0x0A | 0x0D => @ime.Key::Enter
    0x1B => @ime.Key::Escape
    0x7F => @ime.Key::Delete
    cp =>
      if cp < 0 || cp > 0x10FFFF {
        @ime.Key::Unknown(scalar)
      } else {
        @ime.Key::Char(cp.unsafe_to_char())
      }
  }
}

///|
fn ffi_build_key_event(
  key_source : Int32,
  raw_code : UInt32,
  raw_sym : UInt32,
  unicode_scalar : UInt32,
  mods : @ime.Modifiers,
  phase : @ime.KeyPhase,
) -> @ime.KeyEvent {
  match key_source {
    1 =>
      @ime.KeyEvent::from_xkb(
        raw_sym,
        modifiers=mods,
        phase~,
        raw_keycode=raw_code,
      )
    2 => @ime.KeyEvent::from_win32_vk(raw_code, modifiers=mods, phase~)
    3 =>
      @ime.KeyEvent::from_macos_keycode(
        raw_code,
        modifiers=mods,
        phase~,
        raw_keysym=raw_sym,
      )
    _ =>
      if unicode_scalar != 0U {
        @ime.KeyEvent::new(
          ffi_key_from_scalar(unicode_scalar),
          modifiers=mods,
          phase~,
          raw_keycode=raw_code,
          raw_keysym=raw_sym,
        )
      } else if raw_sym != 0U {
        @ime.KeyEvent::from_xkb(
          raw_sym,
          modifiers=mods,
          phase~,
          raw_keycode=raw_code,
        )
      } else {
        @ime.KeyEvent::from_win32_vk(raw_code, modifiers=mods, phase~)
      }
  }
}

///|
#export_name("ime_mbt_session_activate")
pub fn ime_mbt_session_activate(session_id : Int32) -> Unit {
  match ffi_session(session_id) {
    Some(s) => s.activate()
    None => ()
  }
}

///|
#export_name("ime_mbt_session_deactivate")
pub fn ime_mbt_session_deactivate(session_id : Int32) -> Unit {
  match ffi_session(session_id) {
    Some(s) => s.deactivate()
    None => ()
  }
}

///|
#export_name("ime_mbt_session_reset")
pub fn ime_mbt_session_reset(session_id : Int32) -> Unit {
  match ffi_session(session_id) {
    Some(s) => s.reset()
    None => ()
  }
}

///|
/// Restore persisted state for a session (for example the MIME history blob).
/// `key_utf8` is UTF-8 encoded; `data` is passed through to the engine.
#export_name("ime_mbt_session_load_state")
pub fn ime_mbt_session_load_state(
  session_id : Int32,
  key_utf8 : Bytes,
  data : Bytes,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => {
      let key = @encoding.utf8_to_string(key_utf8)
      s.load_state(key, data)
    }
    None => ()
  }
}

///|
/// Set surrounding text using Wayland/IBus/Fcitx5 UTF-8 byte offsets.
#export_name("ime_mbt_session_set_surrounding_utf8")
pub fn ime_mbt_session_set_surrounding_utf8(
  session_id : Int32,
  text : Bytes,
  cursor_byte : Int32,
  anchor_byte : Int32,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => {
      let decoded = @encoding.utf8_to_string(text)
      let st = @ime.SurroundingText::from_utf8(
        decoded,
        cursor_byte,
        anchor_byte~,
      )
      s.on_surrounding_text(st)
    }
    None => ()
  }
}

///|
/// Set surrounding text using Windows TSF / macOS NSRange UTF-16 offsets.
#export_name("ime_mbt_session_set_surrounding_utf16")
pub fn ime_mbt_session_set_surrounding_utf16(
  session_id : Int32,
  text : String,
  cursor_u16 : Int32,
  anchor_u16 : Int32,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => {
      let st = @ime.SurroundingText::from_utf16(text, cursor_u16, anchor_u16~)
      s.on_surrounding_text(st)
    }
    None => ()
  }
}

///|
#export_name("ime_mbt_session_set_cursor_rect")
pub fn ime_mbt_session_set_cursor_rect(
  session_id : Int32,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => s.set_cursor_rect(@ime.CursorRect::new(x, y, w, h))
    None => ()
  }
}

///|
/// Process one key event. Returns 1 when the IME consumed the key and 0 when the
/// host should forward it to the application.
///
/// `key_source`: 0 = Unicode scalar (or raw_sym/raw_code fallback), 1 = XKB,
/// 2 = Win32 VK, 3 = macOS virtual key code. `mods` bits: shift=1, ctrl=2,
/// alt=4, super=8, caps_lock=16. `phase`: 0 press, 1 repeat, 2 release.
#export_name("ime_mbt_session_process_key")
pub fn ime_mbt_session_process_key(
  session_id : Int32,
  key_source : Int32,
  raw_code : UInt32,
  raw_sym : UInt32,
  unicode_scalar : UInt32,
  mods : UInt32,
  phase : Int32,
) -> Int32 {
  match ffi_session(session_id) {
    None => 0
    Some(s) => {
      let event = ffi_build_key_event(
        key_source,
        raw_code,
        raw_sym,
        unicode_scalar,
        ffi_modifiers(mods),
        ffi_phase(phase),
      )
      match s.handle_key(event) {
        @ime.KeyAction::Consumed => 1
        @ime.KeyAction::Forward => 0
      }
    }
  }
}

///|
#export_name("ime_mbt_session_select_candidate")
pub fn ime_mbt_session_select_candidate(
  session_id : Int32,
  index : Int32,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => s.select_candidate(index)
    None => ()
  }
}

///|
/// Deliver an asynchronous worker result. The 64-bit ticket id and generation
/// are split into low/high 32-bit halves so Swift/COM/C callers avoid ABI
/// ambiguity for 64-bit integers.
#export_name("ime_mbt_session_deliver_async")
pub fn ime_mbt_session_deliver_async(
  session_id : Int32,
  ticket_id_lo : UInt32,
  ticket_id_hi : UInt32,
  generation_lo : UInt32,
  generation_hi : UInt32,
  payload_utf8 : Bytes,
) -> Unit {
  match ffi_session(session_id) {
    Some(s) => {
      let id = ticket_id_lo.to_uint64() | (ticket_id_hi.to_uint64() << 32)
      let generation = generation_lo.to_uint64() |
        (generation_hi.to_uint64() << 32)
      let payload = @encoding.utf8_to_string(payload_utf8)
      let ticket = @ime.AsyncTicket::new(id, generation, "")
      ignore(s.deliver_async(ticket, payload))
    }
    None => ()
  }
}

///|
/// Return the most recent turn as UTF-8 JSON (`TurnPatch`), or an empty byte
/// string for an unknown session. The returned `Bytes` is MoonBit-managed;
/// release it with `ime_mbt_host_free_bytes` when done.
#export_name("ime_mbt_session_take_patch_json")
pub fn ime_mbt_session_take_patch_json(session_id : Int32) -> Bytes {
  match ffi_session(session_id) {
    None => @encoding.string_to_utf8("")
    Some(s) =>
      match s.last_output() {
        Some(output) => {
          let patch = @protocol.TurnPatch::from_output(output)
          @encoding.string_to_utf8(patch.to_json_string())
        }
        None => @encoding.string_to_utf8("{}")
      }
  }
}

///|
/// Current input generation of a session (0 for an unknown handle). Useful for
/// hosts that tag async worker requests.
#export_name("ime_mbt_session_generation")
pub fn ime_mbt_session_generation(session_id : Int32) -> UInt64 {
  match ffi_session(session_id) {
    Some(s) => s.generation()
    None => 0UL
  }
}
