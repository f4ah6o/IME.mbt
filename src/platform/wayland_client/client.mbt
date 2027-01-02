///|
/// App-side Wayland text input client using `zwp_text_input_v3`.
/// `WaylandTextInput` wraps a `VirtualTextField`-style buffer and applies
/// `preedit_string` / `commit_string` / `delete_surrounding_text` events from
/// the compositor, while sending `set_surrounding_text`, `set_cursor_rectangle`,
/// `enable`, `disable` and `commit` requests back.

///|
extern "C" fn ti_connect() -> Int32 = "ti_connect"

///|
extern "C" fn ti_next_event() -> Int32 = "ti_next_event"

///|
extern "C" fn ti_event_pop() -> Unit = "ti_event_pop"

///|
extern "C" fn ti_event_u32(index : Int32) -> Int32 = "ti_event_u32"

///|
extern "C" fn ti_event_text_len() -> Int32 = "ti_event_text_len"

///|
extern "C" fn ti_event_text_byte(index : Int32) -> Int32 = "ti_event_text_byte"

///|
extern "C" fn ti_disconnect() -> Unit = "ti_disconnect"

///|
extern "C" fn ti_enable() -> Unit = "ti_enable"

///|
extern "C" fn ti_disable() -> Unit = "ti_disable"

///|
extern "C" fn ti_commit() -> Unit = "ti_commit"

///|
#borrow(text)
extern "C" fn ti_set_surrounding_text(
  text : Bytes,
  cursor : Int32,
  anchor : Int32,
) -> Unit = "ti_set_surrounding_text"

///|
extern "C" fn ti_set_cursor_rectangle(
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> Unit = "ti_set_cursor_rectangle"

///|
pub struct WaylandTextInput {
  field : @client.VirtualTextField
  mut enabled : Bool
  mut has_pending_preedit : Bool
  mut pending_preedit : @ime.Preedit?
  mut has_pending_commit : Bool
  mut pending_commit : String
  mut pending_delete_before : Int32
  mut pending_delete_after : Int32
}

///|
pub fn WaylandTextInput::new() -> WaylandTextInput {
  {
    field: @client.VirtualTextField::new(),
    enabled: false,
    has_pending_preedit: false,
    pending_preedit: None,
    has_pending_commit: false,
    pending_commit: "",
    pending_delete_before: 0,
    pending_delete_after: 0,
  }
}

///|
pub fn WaylandTextInput::connect() -> WaylandTextInput? {
  if ti_connect() == 0 {
    None
  } else {
    Some(WaylandTextInput::new())
  }
}

///|
pub fn WaylandTextInput::field(
  self : WaylandTextInput,
) -> @client.VirtualTextField {
  self.field
}

///|
pub fn WaylandTextInput::enable(self : WaylandTextInput) -> Unit {
  self.enabled = true
  self.field.on_enter()
  ti_enable()
  self.commit_state()
}

///|
pub fn WaylandTextInput::disable(self : WaylandTextInput) -> Unit {
  self.enabled = false
  self.clear_pending()
  ti_disable()
  ti_commit()
  self.field.on_leave()
}

///|
pub fn WaylandTextInput::set_cursor_rectangle(
  self : WaylandTextInput,
  rect : @ime.CursorRect,
) -> Unit {
  self.field.set_cursor_rect(rect)
  ti_set_cursor_rectangle(rect.x, rect.y, rect.width, rect.height)
}

///|
/// Send the current surrounding text, cursor rectangle and content type, then
/// commit the state (Wayland double-buffers text-input state until commit).
pub fn WaylandTextInput::commit_state(self : WaylandTextInput) -> Unit {
  let st = self.field.surrounding_text()
  let arr = @encoding.string_to_utf8(st.text).to_array()
  arr.push(b'\x00')
  let bytes = Bytes::from_array(arr)
  ti_set_surrounding_text(bytes, st.cursor_utf8(), st.anchor_utf8())
  let rect = self.field.cursor_rect()
  ti_set_cursor_rectangle(rect.x, rect.y, rect.width, rect.height)
  ti_commit()
}

///|
/// Poll one compositor event and apply it to the virtual field. Returns true
/// while the connection is alive.
pub fn WaylandTextInput::poll_once(self : WaylandTextInput) -> Bool {
  let kind = ti_next_event()
  if kind < 0 {
    return false
  }
  if kind == 0 {
    return true
  }
  match kind {
    1 => {
      self.field.on_enter()
      self.commit_state()
    }
    2 => {
      self.field.on_leave()
      self.clear_pending()
    }
    3 => {
      let text = event_text()
      let cursor_begin = ti_event_u32(0)
      let _ = ti_event_u32(1)
      let decoded = @encoding.utf8_to_string(text)
      let cursor_char = @encoding.utf8_byte_to_char(decoded, cursor_begin)
      // zwp_text_input_v3 state is double-buffered: hold the preedit until
      // the following done event. An empty string clears the preedit.
      if decoded == "" {
        self.pending_preedit = None
      } else {
        self.pending_preedit = Some(@ime.Preedit::single(decoded, cursor_char~))
      }
      self.has_pending_preedit = true
    }
    4 => {
      let text = @encoding.utf8_to_string(event_text())
      if self.has_pending_commit {
        self.pending_commit = self.pending_commit + text
      } else {
        self.pending_commit = text
      }
      self.has_pending_commit = true
    }
    5 => {
      let before_bytes = ti_event_u32(0)
      let after_bytes = ti_event_u32(1)
      self.pending_delete_before = self.pending_delete_before + before_bytes
      self.pending_delete_after = self.pending_delete_after + after_bytes
    }
    6 => self.apply_pending()
    _ => ()
  }
  ti_event_pop()
  true
}

///|
fn WaylandTextInput::clear_pending(self : WaylandTextInput) -> Unit {
  self.has_pending_preedit = false
  self.pending_preedit = None
  self.has_pending_commit = false
  self.pending_commit = ""
  self.pending_delete_before = 0
  self.pending_delete_after = 0
}

///|
/// Apply the state accumulated since the previous done event, in protocol
/// order: delete surrounding text, insert commit text, then set preedit.
fn WaylandTextInput::apply_pending(self : WaylandTextInput) -> Unit {
  if self.pending_delete_before > 0 || self.pending_delete_after > 0 {
    let st = self.field.surrounding_text()
    let cursor_byte = st.cursor_utf8()
    let start_byte = if cursor_byte - self.pending_delete_before < 0 {
      0
    } else {
      cursor_byte - self.pending_delete_before
    }
    let end_byte = cursor_byte + self.pending_delete_after
    let start_char = @encoding.utf8_byte_to_char(st.text, start_byte)
    let end_char = @encoding.utf8_byte_to_char(st.text, end_byte)
    let before_chars = st.cursor_char - start_char
    let after_chars = end_char - st.cursor_char
    self.field.on_delete_surrounding(before_chars, after_chars)
  }
  if self.has_pending_commit && self.pending_commit != "" {
    self.field.on_commit(self.pending_commit)
  }
  if self.has_pending_preedit {
    match self.pending_preedit {
      Some(p) => self.field.on_preedit(p)
      None => self.field.on_preedit_clear()
    }
  }
  self.clear_pending()
}

///|
fn event_text() -> Bytes {
  let len = ti_event_text_len()
  let arr : Array[Byte] = []
  let mut i = 0
  while i < len {
    arr.push(ti_event_text_byte(i).to_byte())
    i = i + 1
  }
  Bytes::from_array(arr)
}

///|
pub fn WaylandTextInput::disconnect(self : WaylandTextInput) -> Unit {
  let _ = self
  ti_disconnect()
}
