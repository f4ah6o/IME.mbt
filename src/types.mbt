///|
/// Style of a preedit segment, mapped to TSF/IMK/Fcitx5 underline attributes.
#derive(Eq, Debug)
pub(all) enum PreeditStyle {
  Default
  None
  Underline
  Active
  Inactive
  Highlight
  Selection
  Incorrect
}

///|
#derive(Eq, Debug)
pub(all) struct PreeditSegment {
  text : String
  style : PreeditStyle
}

///|
/// Preedit text split into styled segments. `cursor_char` is a Unicode-scalar
/// index; UTF-8 and UTF-16 offsets are computed on demand.
#derive(Eq, Debug)
pub(all) struct Preedit {
  segments : Array[PreeditSegment]
  cursor_char : Int32
}

///|
fn clamp_index(index : Int32, low : Int32, high : Int32) -> Int32 {
  if index < low {
    low
  } else if index > high {
    high
  } else {
    index
  }
}

///|
pub fn Preedit::new(
  segments : Array[PreeditSegment],
  cursor_char? : Int32,
) -> Preedit {
  let total = Preedit::segments_scalar_length(segments)
  let cursor = clamp_index(cursor_char.unwrap_or(total), 0, total)
  { segments, cursor_char: cursor, }
}

///|
fn Preedit::segments_scalar_length(segments : Array[PreeditSegment]) -> Int32 {
  let mut total = 0
  for segment in segments {
    total = total + segment.text.char_length()
  }
  total
}

///|
/// Build a single-segment preedit.
pub fn Preedit::single(
  text : String,
  style? : PreeditStyle,
  cursor_char? : Int32,
) -> Preedit {
  Preedit::new(
    [{ text, style: style.unwrap_or(PreeditStyle::Underline), }],
    cursor_char=cursor_char.unwrap_or(text.char_length()),
  )
}

///|
/// An empty preedit with the cursor at zero.
pub fn Preedit::empty() -> Preedit {
  { segments: [], cursor_char: 0, }
}

///|
/// Concatenate all segment texts.
pub fn Preedit::plain_text(self : Preedit) -> String {
  let mut out = ""
  for segment in self.segments {
    out = out + segment.text
  }
  out
}

///|
pub fn Preedit::length(self : Preedit) -> Int32 {
  self.plain_text().char_length()
}

///|
/// Cursor position as a UTF-8 byte offset.
pub fn Preedit::cursor_utf8(self : Preedit) -> Int32 {
  @encoding.char_to_utf8_byte(self.plain_text(), self.cursor_char)
}

///|
/// Cursor position as a UTF-16 code-unit offset.
pub fn Preedit::cursor_utf16(self : Preedit) -> Int32 {
  @encoding.char_to_utf16_unit(self.plain_text(), self.cursor_char)
}

///|
#derive(Eq, Debug)
pub(all) struct Candidate {
  text : String
  label : String?
  annotation : String?
  id : Int32
}

///|
pub fn Candidate::new(
  text : String,
  label? : String,
  annotation? : String,
  id? : Int32,
) -> Candidate {
  { text, label, annotation, id: id.unwrap_or(0), }
}

///|
/// Anything that can be shown as a candidate. Implemented for `String` and
/// `Candidate`, so `cx.show_candidates(["候補"])` and `cx.show_candidates([c])`
/// both work.
pub(open) trait ToCandidate {
  fn to_candidate(Self) -> Candidate
}

///|
pub impl ToCandidate for Candidate with fn to_candidate(self) {
  self
}

///|
pub impl ToCandidate for String with fn to_candidate(self) {
  Candidate::new(self)
}

///|
/// Candidate list with selection and pagination.
#derive(Eq, Debug)
pub(all) struct CandidateList {
  items : Array[Candidate]
  selected : Int32
  page_size : Int32
  visible : Bool
}

///|
pub fn CandidateList::new(
  items : Array[Candidate],
  selected? : Int32,
  page_size? : Int32,
  visible? : Bool,
) -> CandidateList {
  let size = if page_size.unwrap_or(9) < 1 { 1 } else { page_size.unwrap_or(9) }
  let max_selected = if items.length() == 0 { 0 } else { items.length() - 1 }
  {
    items,
    selected: clamp_index(selected.unwrap_or(0), 0, max_selected),
    page_size: size,
    visible: visible.unwrap_or(true),
  }
}

///|
pub fn CandidateList::len(self : CandidateList) -> Int32 {
  self.items.length()
}

///|
pub fn CandidateList::is_empty(self : CandidateList) -> Bool {
  self.items.length() == 0
}

///|
pub fn CandidateList::page_count(self : CandidateList) -> Int32 {
  let n = self.items.length()
  if n == 0 {
    0
  } else {
    (n + self.page_size - 1) / self.page_size
  }
}

///|
pub fn CandidateList::current_page(self : CandidateList) -> Int32 {
  self.selected / self.page_size
}

///|
/// Candidates on the page containing the current selection.
pub fn CandidateList::page_items(self : CandidateList) -> Array[Candidate] {
  let out : Array[Candidate] = []
  let start = self.current_page() * self.page_size
  let mut i = start
  let end = if start + self.page_size < self.items.length() {
    start + self.page_size
  } else {
    self.items.length()
  }
  while i < end {
    out.push(self.items[i])
    i = i + 1
  }
  out
}

///|
pub fn CandidateList::with_selected(
  self : CandidateList,
  index : Int32,
) -> CandidateList {
  let max_selected = if self.items.length() == 0 {
    0
  } else {
    self.items.length() - 1
  }
  { ..self, selected: clamp_index(index, 0, max_selected), }
}

///|
/// `1/5` style page indicator, or an empty string when there are no candidates.
pub fn CandidateList::page_indicator(self : CandidateList) -> String {
  let pages = self.page_count()
  if pages == 0 {
    ""
  } else {
    "\{self.current_page() + 1}/\{pages}"
  }
}

///|
/// Surrounding application text. Offsets are Unicode-scalar indices; use the
/// `from_utf8` / `from_utf16` constructors for OS-native offsets.
#derive(Eq, Debug)
pub(all) struct SurroundingText {
  text : String
  cursor_char : Int32
  anchor_char : Int32
}

///|
pub fn SurroundingText::new(
  text : String,
  cursor_char : Int32,
  anchor_char? : Int32,
) -> SurroundingText {
  let total = text.char_length()
  let cursor = clamp_index(cursor_char, 0, total)
  let anchor = clamp_index(anchor_char.unwrap_or(cursor), 0, total)
  { text, cursor_char: cursor, anchor_char: anchor, }
}

///|
/// Build from Wayland/IBus/Fcitx5-style UTF-8 byte offsets.
pub fn SurroundingText::from_utf8(
  text : String,
  cursor_byte : Int32,
  anchor_byte? : Int32,
) -> SurroundingText {
  let cursor = @encoding.utf8_byte_to_char(text, cursor_byte)
  let anchor = @encoding.utf8_byte_to_char(
    text,
    anchor_byte.unwrap_or(cursor_byte),
  )
  SurroundingText::new(text, cursor, anchor_char=anchor)
}

///|
/// Build from Windows TSF / macOS NSRange-style UTF-16 code-unit offsets.
pub fn SurroundingText::from_utf16(
  text : String,
  cursor_u16 : Int32,
  anchor_u16? : Int32,
) -> SurroundingText {
  let cursor = @encoding.utf16_unit_to_char(text, cursor_u16)
  let anchor = @encoding.utf16_unit_to_char(
    text,
    anchor_u16.unwrap_or(cursor_u16),
  )
  SurroundingText::new(text, cursor, anchor_char=anchor)
}

///|
pub fn SurroundingText::cursor_utf8(self : SurroundingText) -> Int32 {
  @encoding.char_to_utf8_byte(self.text, self.cursor_char)
}

///|
pub fn SurroundingText::cursor_utf16(self : SurroundingText) -> Int32 {
  @encoding.char_to_utf16_unit(self.text, self.cursor_char)
}

///|
pub fn SurroundingText::anchor_utf8(self : SurroundingText) -> Int32 {
  @encoding.char_to_utf8_byte(self.text, self.anchor_char)
}

///|
pub fn SurroundingText::anchor_utf16(self : SurroundingText) -> Int32 {
  @encoding.char_to_utf16_unit(self.text, self.anchor_char)
}

///|
/// Semantic purpose of the focused input field (IBus/Fcitx5 content purpose).
#derive(Eq, Debug)
pub(all) enum ContentPurpose {
  Normal
  Alpha
  Digits
  Number
  Url
  Email
  Password
  Pin
  Terminal
  Name
  Date
  Time
}

///|
/// Bit flags mirroring the Wayland `zwp_text_input_v3` content hints.
#derive(Eq, Debug)
pub(all) struct ContentHint {
  bits : UInt32
}

///|
pub const CONTENT_HINT_COMPLETION : UInt32 = 1U

///|
pub const CONTENT_HINT_SPELLCHECK : UInt32 = 2U

///|
pub const CONTENT_HINT_AUTO_CAPITALIZATION : UInt32 = 4U

///|
pub const CONTENT_HINT_LOWERCASE : UInt32 = 8U

///|
pub const CONTENT_HINT_UPPERCASE : UInt32 = 16U

///|
pub const CONTENT_HINT_TITLECASE : UInt32 = 32U

///|
pub const CONTENT_HINT_HIDDEN : UInt32 = 64U

///|
pub const CONTENT_HINT_SENSITIVE_DATA : UInt32 = 128U

///|
pub fn ContentHint::none() -> ContentHint {
  { bits: 0U, }
}

///|
pub fn ContentHint::completion() -> ContentHint {
  { bits: CONTENT_HINT_COMPLETION, }
}

///|
pub fn ContentHint::spellcheck() -> ContentHint {
  { bits: CONTENT_HINT_SPELLCHECK, }
}

///|
pub fn ContentHint::sensitive_data() -> ContentHint {
  { bits: CONTENT_HINT_SENSITIVE_DATA, }
}

///|
pub fn ContentHint::combine(
  self : ContentHint,
  other : ContentHint,
) -> ContentHint {
  { bits: self.bits | other.bits, }
}

///|
pub fn ContentHint::contains(self : ContentHint, flag : UInt32) -> Bool {
  (self.bits & flag) != 0U
}

///|
/// Cursor rectangle in screen coordinates. Units are platform logical pixels
/// (Wayland/IBus) or the host's native coordinate space (TSF/IMK).
#derive(Eq, Debug)
pub(all) struct CursorRect {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
pub fn CursorRect::new(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> CursorRect {
  { x, y, width, height, }
}

///|
pub fn CursorRect::right(self : CursorRect) -> Int32 {
  self.x + self.width
}

///|
pub fn CursorRect::bottom(self : CursorRect) -> Int32 {
  self.y + self.height
}

///|
/// Identifier returned by `cx.request_async`. The generation records the input
/// generation that created the request; a later input makes the result stale.
#derive(Eq, Debug)
pub(all) struct AsyncTicket {
  id : UInt64
  generation : UInt64
  tag : String
}

///|
pub fn AsyncTicket::new(
  id : UInt64,
  generation : UInt64,
  tag : String,
) -> AsyncTicket {
  { id, generation, tag, }
}

///|
#derive(Eq, Debug)
pub(all) struct AsyncRequest {
  ticket : AsyncTicket
  tag : String
  payload : String
}

///|
#derive(Eq, Debug)
pub(all) struct AsyncResult {
  ticket : AsyncTicket
  payload : String
  is_stale : Bool
}

///|
pub fn AsyncResult::new(
  ticket : AsyncTicket,
  payload : String,
  current_generation : UInt64,
) -> AsyncResult {
  { ticket, payload, is_stale: ticket.generation != current_generation, }
}

///|
pub fn AsyncResult::with_stale(
  ticket : AsyncTicket,
  payload : String,
  is_stale : Bool,
) -> AsyncResult {
  { ticket, payload, is_stale, }
}

///|
/// Persistent state written by an engine during a turn (`Context::save_state`).
/// Hosts record these in storage and replay them through `on_load_state` later.
#derive(Eq, Debug)
pub(all) struct StorageWrite {
  key : String
  data : Bytes
}
