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
#borrow(text)
extern "C" fn ibus_ime_update_preedit(
  text : Bytes,
  len : Int32,
  cursor : Int32,
  visible : Int32,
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
fn ibus_flush_turn(session : @ime.Session[@romaji.RomajiIME]) -> Unit {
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
          ibus_ime_update_preedit(
            bytes,
            @encoding.utf8_length(text),
            p.cursor_char,
            1,
          )
        }
        None => {
          let empty = ibus_utf8_cstr("")
          ibus_ime_update_preedit(empty, 0, 0, 0)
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
  let session = @ime.Session::new(@romaji.RomajiIME::new())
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
