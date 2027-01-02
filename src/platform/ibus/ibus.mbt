///|
/// IBus D-Bus engine daemon (`org.freedesktop.IBus.Engine`).
/// Uses the dlopen-based C shim so it builds without Linux headers; at runtime
/// it connects to the session bus, owns an engine object path, translates
/// ProcessKeyEvent/FocusIn/FocusOut/Reset/SetCursorLocation/SetSurroundingText/
/// PageUp/PageDown/CandidateClicked into session calls, and emits CommitText /
/// UpdatePreeditText / UpdateLookupTable / HideLookupTable signals.

///|
#borrow(service_name, path)
extern "C" fn ibus_ime_connect(service_name : Bytes, path : Bytes) -> Int32 = "ibus_ime_connect"

///|
extern "C" fn ibus_ime_next_event() -> Int32 = "ibus_ime_next_event"

///|
extern "C" fn ibus_ime_event_pop() -> Unit = "ibus_ime_event_pop"

///|
extern "C" fn ibus_ime_event_u32(index : Int32) -> Int32 = "ibus_ime_event_u32"

///|
extern "C" fn ibus_ime_event_text_len() -> Int32 = "ibus_ime_event_text_len"

///|
extern "C" fn ibus_ime_event_text_byte(index : Int32) -> Int32 = "ibus_ime_event_text_byte"

///|
extern "C" fn ibus_ime_reply_key(consumed : Int32) -> Unit = "ibus_ime_reply_key"

///|
extern "C" fn ibus_ime_disconnect() -> Unit = "ibus_ime_disconnect"

///|
extern "C" fn ibus_ime_hide_candidates() -> Unit = "ibus_ime_hide_candidates"

///|
#borrow(text)
extern "C" fn ibus_ime_commit_text(text : Bytes, len : Int32) -> Unit = "ibus_ime_commit_text"

///|
#borrow(text, starts, ends, kinds)
extern "C" fn ibus_ime_update_preedit(
  text : Bytes,
  len : Int32,
  cursor : Int32,
  visible : Int32,
  starts : Bytes,
  ends : Bytes,
  kinds : Bytes,
  count : Int32,
) -> Unit = "ibus_ime_update_preedit"

///|
extern "C" fn ibus_ime_lookup_begin(
  page_size : Int32,
  cursor_pos : Int32,
  visible : Int32,
) -> Unit = "ibus_ime_lookup_begin"

///|
#borrow(text)
extern "C" fn ibus_ime_lookup_append(text : Bytes, len : Int32) -> Unit = "ibus_ime_lookup_append"

///|
extern "C" fn ibus_ime_lookup_end() -> Unit = "ibus_ime_lookup_end"

///|
fn ibus_utf8_cstr(text : String) -> Bytes {
  let arr = @encoding.string_to_utf8(text).to_array()
  arr.push(b'\x00')
  Bytes::from_array(arr)
}

///|
/// Append a little-endian Int32 to a byte buffer. The C shim decodes the
/// parallel starts/ends buffers as little-endian int32 values, avoiding ABI
/// assumptions about MoonBit's Int32 array layout or host endianness.
fn ibus_push_i32_le(out : Array[Byte], value : Int32) -> Unit {
  out.push((value & 0xFF).to_byte())
  out.push(((value >> 8) & 0xFF).to_byte())
  out.push(((value >> 16) & 0xFF).to_byte())
  out.push(((value >> 24) & 0xFF).to_byte())
}

///|
/// Build IBus preedit attributes from styled segments. Offsets are Unicode
/// scalar indices into the plain text, as IBusAttribute expects. Active,
/// Highlight and Selection segments get a thick underline (kind 1); other
/// styled segments get a single underline (kind 0); None segments get none.
fn ibus_preedit_attrs(
  p : @ime.Preedit,
) -> (Bytes, Bytes, Bytes, Int32) {
  let starts : Array[Byte] = []
  let ends : Array[Byte] = []
  let kinds : Array[Byte] = []
  let mut offset = 0
  let mut count = 0
  for seg in p.segments {
    let len = seg.text.char_length()
    match seg.style {
      @ime.PreeditStyle::None => ()
      @ime.PreeditStyle::Default => ()
      style => {
        if len > 0 {
          let thick = match style {
            @ime.PreeditStyle::Active
            | @ime.PreeditStyle::Highlight
            | @ime.PreeditStyle::Selection => 1
            _ => 0
          }
          ibus_push_i32_le(starts, offset)
          ibus_push_i32_le(ends, offset + len)
          kinds.push(thick.to_byte())
          count = count + 1
        }
      }
    }
    offset = offset + len
  }
  (Bytes::from_array(starts), Bytes::from_array(ends), Bytes::from_array(kinds), count)
}

///|
/// Engine variants selectable with IME_MBT_ENGINE. Mirrors the native FFI
/// dispatch so every bundled engine works in the IBus daemon.
priv enum IbusEngine {
  Romaji(@romaji.RomajiIME)
  Skk(@skk.SkkIME)
  Ai(@ai.AiIME)
  Mime(@mime.MimeIME)
}

///|
impl @ime.InputMethod for IbusEngine with fn on_key(self, event, cx) {
  match self {
    IbusEngine::Romaji(im) => @ime.InputMethod::on_key(im, event, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_key(im, event, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_key(im, event, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_key(im, event, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_activate(self, cx) {
  match self {
    IbusEngine::Romaji(im) => @ime.InputMethod::on_activate(im, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_activate(im, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_activate(im, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_activate(im, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_deactivate(self, cx) {
  match self {
    IbusEngine::Romaji(im) => @ime.InputMethod::on_deactivate(im, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_deactivate(im, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_deactivate(im, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_deactivate(im, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_reset(self, cx) {
  match self {
    IbusEngine::Romaji(im) => @ime.InputMethod::on_reset(im, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_reset(im, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_reset(im, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_reset(im, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_surrounding_text(self, text, cx) {
  match self {
    IbusEngine::Romaji(im) =>
      @ime.InputMethod::on_surrounding_text(im, text, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    IbusEngine::Mime(im) =>
      @ime.InputMethod::on_surrounding_text(im, text, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_candidate_select(self, index, cx) {
  match self {
    IbusEngine::Romaji(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    IbusEngine::Mime(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_async_result(self, result, cx) {
  match self {
    IbusEngine::Romaji(im) => @ime.InputMethod::on_async_result(im, result, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_async_result(im, result, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_async_result(im, result, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_async_result(im, result, cx)
  }
}

///|
impl @ime.InputMethod for IbusEngine with fn on_load_state(self, key, data, cx) {
  match self {
    IbusEngine::Romaji(im) =>
      @ime.InputMethod::on_load_state(im, key, data, cx)
    IbusEngine::Skk(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    IbusEngine::Ai(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    IbusEngine::Mime(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
  }
}

///|
/// Pick the engine from IME_MBT_ENGINE (case-insensitive): mime, romaji, skk,
/// or ai. Unknown or unset values fall back to the romaji-kana engine.
fn ibus_select_engine() -> IbusEngine {
  let name = match @env.get_env_var("IME_MBT_ENGINE") {
    Some(value) => value.to_lower()
    None => "romaji"
  }
  match name {
    "mime" => IbusEngine::Mime(@mime.MimeIME::new())
    "skk" => IbusEngine::Skk(@skk.SkkIME::new())
    "ai" => IbusEngine::Ai(@ai.AiIME::new())
    _ => IbusEngine::Romaji(@romaji.RomajiIME::new())
  }
}

///|
fn ibus_modifiers(state : Int32) -> @ime.Modifiers {
  {
    shift: (state & 1) != 0,
    caps_lock: (state & 2) != 0,
    ctrl: (state & 4) != 0,
    alt: (state & 8) != 0,
    super_key: (state & 64) != 0,
  }
}

///|
fn ibus_event_text() -> Bytes {
  let len = ibus_ime_event_text_len()
  let arr : Array[Byte] = []
  let mut i = 0
  while i < len {
    arr.push(ibus_ime_event_text_byte(i).to_byte())
    i = i + 1
  }
  Bytes::from_array(arr)
}

///|
fn ibus_flush_turn(session : @ime.Session[IbusEngine]) -> Unit {
  match session.take_output() {
    Some(output) => {
      let patch = @protocol.TurnPatch::from_output(output)
      if patch.delete_before_utf8 > 0 || patch.delete_after_utf8 > 0 {
        // The IBus C shim does not expose delete separately; engines should
        // commit replacement text instead. Keep the patch log visible to hosts
        // through the shared protocol layer.
        ()
      }
      match patch.commit_text {
        Some(text) => {
          let bytes = ibus_utf8_cstr(text)
          ibus_ime_commit_text(bytes, @encoding.utf8_length(text))
        }
        None => ()
      }
      match patch.preedit {
        Some(p) => {
          let text = p.plain_text()
          let bytes = ibus_utf8_cstr(text)
          let (starts, ends, kinds, attr_count) = ibus_preedit_attrs(p)
          ibus_ime_update_preedit(
            bytes,
            @encoding.utf8_length(text),
            p.cursor_char,
            1,
            starts,
            ends,
            kinds,
            attr_count,
          )
        }
        None => {
          let empty = ibus_utf8_cstr("")
          ibus_ime_update_preedit(
            empty,
            0,
            0,
            0,
            empty,
            empty,
            empty,
            0,
          )
        }
      }
      match patch.candidates {
        Some(list) => {
          let page_size = list.page_size
          // IBus computes the displayed page from cursor_pos / page_size, so
          // send the global selected index rather than a page-local one.
          let cursor_pos = list.selected
          ibus_ime_lookup_begin(
            page_size,
            cursor_pos,
            if list.visible {
              1
            } else {
              0
            },
          )
          for item in list.items {
            let bytes = ibus_utf8_cstr(item.text)
            ibus_ime_lookup_append(bytes, @encoding.utf8_length(item.text))
          }
          ibus_ime_lookup_end()
        }
        None => ibus_ime_hide_candidates()
      }
    }
    None => ()
  }
}

///|
fn main {
  let service = match @env.get_env_var("IME_MBT_IBUS_NAME") {
    Some(value) => value
    None => "org.freedesktop.IBus.ime_mbt"
  }
  let path = match @env.get_env_var("IME_MBT_IBUS_PATH") {
    Some(value) => value
    None => "/org/freedesktop/IBus/Engine/0"
  }
  let service_bytes = ibus_utf8_cstr(service)
  let path_bytes = ibus_utf8_cstr(path)
  if ibus_ime_connect(service_bytes, path_bytes) == 0 {
    println(
      "ime.mbt ibus backend: unavailable (need a D-Bus session bus and libdbus-1)",
    )
    return
  }
  let session = @ime.Session::new(ibus_select_engine())
  let mut running = true
  let mut page = 0
  while running {
    let kind = ibus_ime_next_event()
    if kind < 0 {
      running = false
    } else if kind == 0 {
      continue
    } else {
      match kind {
        1 => {
          let state = ibus_ime_event_u32(2)
          // IBus sends both press and release events. IBUS_RELEASE_MASK is
          // bit 30; releases must never reach the engine or keys double-fire.
          if (state & 0x40000000) != 0 {
            ibus_ime_reply_key(0)
          } else {
            let event = @ime.KeyEvent::from_xkb(
              ibus_ime_event_u32(0).reinterpret_as_uint(),
              modifiers=ibus_modifiers(state),
              raw_keycode=ibus_ime_event_u32(1).reinterpret_as_uint(),
            )
            let consumed = match session.handle_key(event) {
              @ime.KeyAction::Consumed => 1
              @ime.KeyAction::Forward => 0
            }
            ibus_ime_reply_key(consumed)
            ibus_flush_turn(session)
          }
        }
        2 => {
          session.activate()
          ibus_flush_turn(session)
        }
        3 => {
          session.deactivate()
          ibus_flush_turn(session)
        }
        4 => {
          session.reset()
          ibus_flush_turn(session)
        }
        5 => {
          let x = ibus_ime_event_u32(0)
          let y = ibus_ime_event_u32(1)
          let w = ibus_ime_event_u32(2)
          let h = ibus_ime_event_u32(3)
          session.set_cursor_rect(@ime.CursorRect::new(x, y, w, h))
        }
        6 => {
          let text = @encoding.utf8_to_string(ibus_event_text())
          let cursor = ibus_ime_event_u32(0)
          let anchor = ibus_ime_event_u32(1)
          // IBus reports cursor/anchor as Unicode character offsets.
          let st = @ime.SurroundingText::new(text, cursor, anchor_char=anchor)
          session.on_surrounding_text(st)
          ibus_flush_turn(session)
        }
        7 | 8 => {
          // PageUp / PageDown flip through candidate pages by selecting an
          // item one page away.
          match session.candidates() {
            Some(list) => {
              let delta = if kind == 8 {
                list.page_size
              } else {
                -list.page_size
              }
              let n = list.items.length()
              if n > 0 {
                let next = ((list.selected + delta) % n + n) % n
                session.select_candidate(next)
                ibus_flush_turn(session)
              }
            }
            None => ()
          }
          let _ = page
        }
        9 =>
          // CandidateClicked index is relative to the current page.
          match session.candidates() {
            Some(list) => {
              let index = list.current_page() * list.page_size +
                ibus_ime_event_u32(0)
              if index >= 0 && index < list.items.length() {
                session.select_candidate(index)
                ibus_flush_turn(session)
              }
            }
            None => ()
          }
        _ => ()
      }
      ibus_ime_event_pop()
      page = page + 1
    }
  }
  ibus_ime_disconnect()
}
