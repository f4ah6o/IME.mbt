///|
/// App-side text input contract. A GUI widget or terminal editor implements
/// this to receive preedit, commits and surrounding-text deletions from an IME.
pub(open) trait TextInputClient {
  fn on_enter(Self) -> Unit
  fn on_leave(Self) -> Unit
  fn on_preedit(Self, @ime.Preedit) -> Unit
  fn on_preedit_clear(Self) -> Unit = _
  fn on_commit(Self, String) -> Unit
  fn on_delete_surrounding(Self, Int32, Int32) -> Unit
  fn surrounding_text(Self) -> @ime.SurroundingText
  fn cursor_rect(Self) -> @ime.CursorRect
}

///|
/// Default: clearing a preedit is a no-op unless the client overrides it.
impl TextInputClient with fn on_preedit_clear(_self) {
  ()
}

///|
/// In-memory text field used by the headless harness and reference apps.
/// Preedit is kept separate from the committed buffer; commits are inserted at
/// the cursor and surrounding deletions remove Unicode scalars on both sides.
pub struct VirtualTextField {
  mut chars : Array[Char]
  mut cursor : Int32
  mut current_preedit : @ime.Preedit?
  mut rect : @ime.CursorRect
  mut active : Bool
}

///|
pub fn VirtualTextField::new() -> VirtualTextField {
  {
    chars: [],
    cursor: 0,
    current_preedit: None,
    rect: @ime.CursorRect::new(0, 0, 8, 20),
    active: false,
  }
}

///|
pub fn VirtualTextField::with_text(
  text : String,
  cursor? : Int32,
) -> VirtualTextField {
  let chars = text.to_array()
  let pos = clamp_field(cursor.unwrap_or(chars.length()), 0, chars.length())
  {
    chars,
    cursor: pos,
    current_preedit: None,
    rect: @ime.CursorRect::new(0, 0, 8, 20),
    active: false,
  }
}

///|
fn clamp_field(value : Int32, low : Int32, high : Int32) -> Int32 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// Committed text (never includes the active preedit).
pub fn VirtualTextField::buffer(self : VirtualTextField) -> String {
  String::from_array(self.chars)
}

///|
pub fn VirtualTextField::cursor_char(self : VirtualTextField) -> Int32 {
  self.cursor
}

///|
pub fn VirtualTextField::preedit(self : VirtualTextField) -> @ime.Preedit? {
  self.current_preedit
}

///|
pub fn VirtualTextField::is_active(self : VirtualTextField) -> Bool {
  self.active
}

///|
pub fn VirtualTextField::set_cursor_rect(
  self : VirtualTextField,
  rect : @ime.CursorRect,
) -> Unit {
  self.rect = rect
}

///|
pub fn VirtualTextField::set_cursor(
  self : VirtualTextField,
  char_index : Int32,
) -> Unit {
  self.cursor = clamp_field(char_index, 0, self.chars.length())
}

///|
pub fn VirtualTextField::set_text(
  self : VirtualTextField,
  text : String,
  cursor? : Int32,
) -> Unit {
  self.chars = text.to_array()
  self.cursor = clamp_field(
    cursor.unwrap_or(self.chars.length()),
    0,
    self.chars.length(),
  )
}

///|
pub fn VirtualTextField::insert_text(
  self : VirtualTextField,
  text : String,
) -> Unit {
  let incoming = text.to_array()
  let n = incoming.length()
  let out : Array[Char] = []
  let mut i = 0
  while i < self.cursor && i < self.chars.length() {
    out.push(self.chars[i])
    i = i + 1
  }
  for c in incoming {
    out.push(c)
  }
  while i < self.chars.length() {
    out.push(self.chars[i])
    i = i + 1
  }
  self.chars = out
  self.cursor = self.cursor + n
}

///|
pub impl TextInputClient for VirtualTextField with fn on_enter(self) {
  self.active = true
}

///|
pub impl TextInputClient for VirtualTextField with fn on_leave(self) {
  self.active = false
  self.current_preedit = None
}

///|
pub impl TextInputClient for VirtualTextField with fn on_preedit(self, preedit) {
  self.current_preedit = Some(preedit)
}

///|
pub impl TextInputClient for VirtualTextField with fn on_preedit_clear(self) {
  self.current_preedit = None
}

///|
pub impl TextInputClient for VirtualTextField with fn on_commit(self, text) {
  self.insert_text(text)
  self.current_preedit = None
}

///|
pub impl TextInputClient for VirtualTextField with fn on_delete_surrounding(
  self,
  before_chars,
  after_chars,
) {
  let before = if before_chars < 0 { 0 } else { before_chars }
  let after = if after_chars < 0 { 0 } else { after_chars }
  let n = self.chars.length()
  let start = clamp_field(self.cursor - before, 0, n)
  let end = clamp_field(self.cursor + after, 0, n)
  let out : Array[Char] = []
  let mut i = 0
  while i < n {
    if i < start || i >= end {
      out.push(self.chars[i])
    }
    i = i + 1
  }
  self.chars = out
  self.cursor = start
}

///|
pub impl TextInputClient for VirtualTextField with fn surrounding_text(self) {
  @ime.SurroundingText::new(self.buffer(), self.cursor, anchor_char=self.cursor)
}

///|
pub impl TextInputClient for VirtualTextField with fn cursor_rect(self) {
  self.rect
}

///|
/// Promote the trait methods so callers can invoke them directly on a
/// `VirtualTextField` (e.g. `field.on_commit("x")`).
pub extend VirtualTextField with TextInputClient::{
  on_enter,
  on_leave,
  on_preedit,
  on_preedit_clear,
  on_commit,
  on_delete_surrounding,
  surrounding_text,
  cursor_rect,
}
