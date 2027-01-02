///|
/// Wayland `zwp_input_method_v2` daemon built on the dlopen-based C shim.
/// Handles activate/deactivate, keyboard grab (xkbcommon keysym translation),
/// surrounding text, preedit/commit/delete requests, virtual-keyboard key
/// forwarding and popup-surface cursor rectangles.

///|
extern "C" fn wl_ime_connect() -> Int32 = "wl_ime_connect"

///|
extern "C" fn wl_ime_next_event() -> Int32 = "wl_ime_next_event"

///|
extern "C" fn wl_ime_event_pop() -> Int32 = "wl_ime_event_pop"

///|
extern "C" fn wl_ime_event_u32(index : Int32) -> Int32 = "wl_ime_event_u32"

///|
extern "C" fn wl_ime_event_text_len() -> Int32 = "wl_ime_event_text_len"

///|
extern "C" fn wl_ime_event_text_byte(index : Int32) -> Int32 = "wl_ime_event_text_byte"

///|
extern "C" fn wl_ime_disconnect() -> Unit = "wl_ime_disconnect"

///|
extern "C" fn wl_ime_commit() -> Unit = "wl_ime_commit"

///|
extern "C" fn wl_ime_delete_surrounding(
  before_bytes : Int32,
  after_bytes : Int32,
) -> Unit = "wl_ime_delete_surrounding"

///|
extern "C" fn wl_ime_forward_key(keycode : UInt32, state : UInt32) -> Unit = "wl_ime_forward_key"

///|
#borrow(text)
extern "C" fn wl_ime_set_preedit(
  text : Bytes,
  len : Int32,
  cursor_begin : Int32,
  cursor_end : Int32,
) -> Unit = "wl_ime_set_preedit"

///|
#borrow(text)
extern "C" fn wl_ime_commit_string(text : Bytes, len : Int32) -> Unit = "wl_ime_commit_string"

///|
/// Engine variants selectable with IME_MBT_ENGINE. The daemon dispatches the
/// same InputMethod trait calls as the native FFI so every bundled engine
/// (romaji, SKK, AI, MIME) works in the Wayland backend.
priv enum WlEngine {
  Romaji(@romaji.RomajiIME)
  Skk(@skk.SkkIME)
  Ai(@ai.AiIME)
  Mime(@mime.MimeIME)
}

///|
impl @ime.InputMethod for WlEngine with fn on_key(self, event, cx) {
  match self {
    WlEngine::Romaji(im) => @ime.InputMethod::on_key(im, event, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_key(im, event, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_key(im, event, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_key(im, event, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_activate(self, cx) {
  match self {
    WlEngine::Romaji(im) => @ime.InputMethod::on_activate(im, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_activate(im, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_activate(im, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_activate(im, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_deactivate(self, cx) {
  match self {
    WlEngine::Romaji(im) => @ime.InputMethod::on_deactivate(im, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_deactivate(im, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_deactivate(im, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_deactivate(im, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_reset(self, cx) {
  match self {
    WlEngine::Romaji(im) => @ime.InputMethod::on_reset(im, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_reset(im, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_reset(im, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_reset(im, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_surrounding_text(self, text, cx) {
  match self {
    WlEngine::Romaji(im) =>
      @ime.InputMethod::on_surrounding_text(im, text, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_surrounding_text(im, text, cx)
    WlEngine::Mime(im) =>
      @ime.InputMethod::on_surrounding_text(im, text, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_candidate_select(self, index, cx) {
  match self {
    WlEngine::Romaji(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_candidate_select(im, index, cx)
    WlEngine::Mime(im) =>
      @ime.InputMethod::on_candidate_select(im, index, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_async_result(self, result, cx) {
  match self {
    WlEngine::Romaji(im) => @ime.InputMethod::on_async_result(im, result, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_async_result(im, result, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_async_result(im, result, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_async_result(im, result, cx)
  }
}

///|
impl @ime.InputMethod for WlEngine with fn on_load_state(self, key, data, cx) {
  match self {
    WlEngine::Romaji(im) =>
      @ime.InputMethod::on_load_state(im, key, data, cx)
    WlEngine::Skk(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    WlEngine::Ai(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
    WlEngine::Mime(im) => @ime.InputMethod::on_load_state(im, key, data, cx)
  }
}

///|
/// Pick the engine from IME_MBT_ENGINE (case-insensitive): mime, romaji, skk,
/// or ai. Unknown or unset values fall back to the romaji-kana engine.
fn wl_select_engine() -> WlEngine {
  let name = match @env.get_env_var("IME_MBT_ENGINE") {
    Some(value) => value.to_lower()
    None => "romaji"
  }
  match name {
    "mime" => WlEngine::Mime(@mime.MimeIME::new())
    "skk" => WlEngine::Skk(@skk.SkkIME::new())
    "ai" => WlEngine::Ai(@ai.AiIME::new())
    _ => WlEngine::Romaji(@romaji.RomajiIME::new())
  }
}

///|
let wl_session : Array[@ime.Session[WlEngine]?] = [None]

///|
fn wl_modifiers(bits : Int32) -> @ime.Modifiers {
  {
    shift: (bits & 1) != 0,
    ctrl: (bits & 2) != 0,
    alt: (bits & 4) != 0,
    super_key: (bits & 8) != 0,
    caps_lock: (bits & 16) != 0,
  }
}

///|
fn wl_purpose(value : Int32) -> @ime.ContentPurpose {
  match value {
    1 => Alpha
    2 => Digits
    3 => Number
    5 => Url
    6 => Email
    7 => Name
    8 => Password
    9 => Pin
    10 => Date
    11 => Time
    13 => Terminal
    _ => Normal
  }
}

///|
fn wl_event_text() -> Bytes {
  let len = wl_ime_event_text_len()
  let arr : Array[Byte] = []
  let mut i = 0
  while i < len {
    arr.push(wl_ime_event_text_byte(i).to_byte())
    i = i + 1
  }
  Bytes::from_array(arr)
}

///|
fn wl_utf8_cstr(text : String) -> Bytes {
  let arr = @encoding.string_to_utf8(text).to_array()
  arr.push(b'\x00')
  Bytes::from_array(arr)
}

///|
/// UTF-8 byte range of the first Active preedit segment, if any. Wayland
/// compositors highlight bytes [cursor_begin, cursor_end) as the focused
/// clause, so the cursor is widened to the whole active clause.
fn wl_active_segment_range(p : @ime.Preedit) -> (Int32, Int32)? {
  let mut offset = 0
  let mut found : (Int32, Int32)? = None
  for seg in p.segments {
    let len = @encoding.utf8_length(seg.text)
    match found {
      None =>
        if seg.style == @ime.PreeditStyle::Active {
          found = Some((offset, offset + len))
        }
      Some(_) => ()
    }
    offset = offset + len
  }
  found
}

///|
/// Send the pending preedit/commit/deletion requests and commit them with the
/// latest serial received from the compositor.
fn wl_flush_turn(session : @ime.Session[WlEngine]) -> Unit {
  match session.take_output() {
    Some(output) => {
      let patch = @protocol.TurnPatch::from_output(output)
      if patch.delete_before_utf8 > 0 || patch.delete_after_utf8 > 0 {
        wl_ime_delete_surrounding(
          patch.delete_before_utf8,
          patch.delete_after_utf8,
        )
      }
      match patch.commit_text {
        Some(text) => {
          let bytes = wl_utf8_cstr(text)
          wl_ime_commit_string(bytes, @encoding.utf8_length(text))
        }
        None => ()
      }
      match patch.preedit {
        Some(p) => {
          let text = p.plain_text()
          let bytes = wl_utf8_cstr(text)
          let (cursor_begin, cursor_end) = match wl_active_segment_range(p) {
            Some(range) => range
            None => {
              let cursor = p.cursor_utf8()
              (cursor, cursor)
            }
          }
          wl_ime_set_preedit(
            bytes,
            @encoding.utf8_length(text),
            cursor_begin,
            cursor_end,
          )
        }
        None => {
          let empty = wl_utf8_cstr("")
          wl_ime_set_preedit(empty, 0, 0, 0)
        }
      }
      wl_ime_commit()
    }
    None => ()
  }
}

///|
fn wl_handle_key(
  keycode : Int32,
  keysym : Int32,
  mods : Int32,
  state : Int32,
) -> Unit {
  match wl_session[0] {
    Some(session) =>
      if state == 1 {
        let event = @ime.KeyEvent::from_xkb(
          keysym.reinterpret_as_uint(),
          modifiers=wl_modifiers(mods),
          raw_keycode=(keycode + 8).reinterpret_as_uint(),
        )
        match session.handle_key(event) {
          @ime.KeyAction::Forward =>
            wl_ime_forward_key(keycode.reinterpret_as_uint(), 1U)
          @ime.KeyAction::Consumed => ()
        }
        wl_flush_turn(session)
      } else {
        wl_ime_forward_key(keycode.reinterpret_as_uint(), 0U)
      }
    None =>
      wl_ime_forward_key(
        keycode.reinterpret_as_uint(),
        state.reinterpret_as_uint(),
      )
  }
}

///|
fn main {
  if wl_ime_connect() == 0 {
    println(
      "ime.mbt wayland backend: unavailable (need Wayland compositor with zwp_input_method_v2 and libwayland-client/libxkbcommon)",
    )
    return
  }
  let session = @ime.Session::new(wl_select_engine())
  wl_session[0] = Some(session)
  let mut running = true
  while running {
    let kind = wl_ime_next_event()
    if kind < 0 {
      running = false
    } else if kind == 0 {
      continue
    } else {
      match kind {
        1 => {
          session.activate()
          wl_flush_turn(session)
        }
        2 => {
          session.deactivate()
          wl_flush_turn(session)
        }
        3 =>
          wl_handle_key(
            wl_ime_event_u32(0),
            wl_ime_event_u32(1),
            wl_ime_event_u32(2),
            wl_ime_event_u32(3),
          )
        4 => {
          let text = @encoding.utf8_to_string(wl_event_text())
          let cursor = wl_ime_event_u32(0)
          let anchor = wl_ime_event_u32(1)
          let st = @ime.SurroundingText::from_utf8(
            text,
            cursor,
            anchor_byte=anchor,
          )
          session.on_surrounding_text(st)
          wl_flush_turn(session)
        }
        5 =>
          session.set_content_type(
            wl_purpose(wl_ime_event_u32(1)),
            @ime.ContentHint::none(),
          )
        7 => {
          println("ime.mbt wayland: input method unavailable")
          running = false
        }
        8 => {
          let x = wl_ime_event_u32(0)
          let y = wl_ime_event_u32(1)
          let w = wl_ime_event_u32(2)
          let h = wl_ime_event_u32(3)
          session.set_cursor_rect(@ime.CursorRect::new(x, y, w, h))
        }
        _ => ()
      }
      ignore(wl_ime_event_pop())
    }
  }
  session.deactivate()
  wl_flush_turn(session)
  wl_ime_disconnect()
}
