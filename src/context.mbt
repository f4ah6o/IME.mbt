///|
/// All side effects collected during one event dispatch. The session turns
/// this into a `TurnPatch` (in `f4ah6o/ime/protocol`) and commits the final
/// preedit/candidate state.
#derive(Eq, Debug)
pub(all) struct EngineTurnOutput {
  mut consumed : Bool
  mut commit_text : String?
  mut delete_before_chars : Int32
  mut delete_after_chars : Int32
  mut delete_before_utf8 : Int32
  mut delete_after_utf8 : Int32
  mut delete_before_utf16 : Int32
  mut delete_after_utf16 : Int32
  mut preedit : Preedit?
  mut candidates : CandidateList?
  async_requests : Array[AsyncRequest]
  mut storage_writes : Array[StorageWrite]
  mut next_async_id : UInt64
  mut generation : UInt64
}

///|
pub fn EngineTurnOutput::new(
  generation : UInt64,
  next_async_id : UInt64,
  preedit : Preedit?,
  candidates : CandidateList?,
) -> EngineTurnOutput {
  {
    consumed: false,
    commit_text: None,
    delete_before_chars: 0,
    delete_after_chars: 0,
    delete_before_utf8: 0,
    delete_after_utf8: 0,
    delete_before_utf16: 0,
    delete_after_utf16: 0,
    preedit,
    candidates,
    async_requests: [],
    storage_writes: [],
    next_async_id,
    generation,
  }
}

///|
pub fn EngineTurnOutput::empty() -> EngineTurnOutput {
  EngineTurnOutput::new(0UL, 1UL, None, None)
}

///|
/// Per-turn transaction passed to `InputMethod` callbacks. Mutating the context
/// never touches the client directly; the session applies the resulting patch
/// atomically after the callback returns.
pub struct Context {
  output : EngineTurnOutput
  surrounding : SurroundingText?
  rect : CursorRect?
  purpose : ContentPurpose
  hint : ContentHint
  generation : UInt64
}

///|
fn Context::new(
  output : EngineTurnOutput,
  surrounding : SurroundingText?,
  rect : CursorRect?,
  purpose : ContentPurpose,
  hint : ContentHint,
  generation : UInt64,
) -> Context {
  { output, surrounding, rect, purpose, hint, generation, }
}

///|
/// Set a single-segment preedit. An empty string clears the preedit. The cursor
/// defaults to the end and is clamped to the preedit length.
pub fn Context::set_preedit(
  self : Context,
  text : String,
  cursor? : Int32,
) -> Unit {
  if text == "" {
    self.clear_preedit()
    return
  }
  let total = text.char_length()
  let cursor_char = match cursor {
    Some(c) => clamp_index(c, 0, total)
    None => total
  }
  self.output.preedit = Some(Preedit::single(text, cursor_char~))
}

///|
/// Replace the preedit with styled segments. An empty segment array clears it.
pub fn Context::set_preedit_segments(
  self : Context,
  segments : Array[PreeditSegment],
  cursor? : Int32,
) -> Unit {
  if segments.length() == 0 {
    self.clear_preedit()
    return
  }
  let total = Preedit::segments_scalar_length(segments)
  let cursor_char = clamp_index(cursor.unwrap_or(total), 0, total)
  self.output.preedit = Some(Preedit::new(segments, cursor_char~))
}

///|
pub fn Context::clear_preedit(self : Context) -> Unit {
  self.output.preedit = None
}

///|
/// Show candidates using the default page size of 9.
pub fn[T : ToCandidate] Context::show_candidates(
  self : Context,
  candidates : Array[T],
  selected? : Int32,
  page_size? : Int32,
) -> Unit {
  let items : Array[Candidate] = []
  for candidate in candidates {
    items.push(candidate.to_candidate())
  }
  if items.length() == 0 {
    self.output.candidates = None
    return
  }
  self.output.candidates = Some(
    CandidateList::new(
      items,
      selected=selected.unwrap_or(0),
      page_size=page_size.unwrap_or(9),
    ),
  )
}

///|
pub fn Context::select_candidate(self : Context, index : Int32) -> Unit {
  match self.output.candidates {
    Some(list) =>
      if index >= 0 && index < list.items.length() {
        self.output.candidates = Some(list.with_selected(index))
      }
    None => ()
  }
}

///|
pub fn Context::hide_candidates(self : Context) -> Unit {
  self.output.candidates = None
}

///|
/// Commit text and end the current composition. Consecutive commits in the
/// same turn are concatenated.
pub fn Context::commit(self : Context, text : String) -> Unit {
  self.output.commit_text = match self.output.commit_text {
    Some(previous) => Some(previous + text)
    None => Some(text)
  }
  self.output.preedit = None
  self.output.candidates = None
}

///|
/// Cancel the current composition without committing anything.
pub fn Context::cancel(self : Context) -> Unit {
  self.output.preedit = None
  self.output.candidates = None
  self.output.consumed = true
}

///|
/// Request deletion around the cursor. Counts are Unicode scalars; UTF-8 and
/// UTF-16 offsets are computed from the surrounding text snapshot. Without
/// surrounding text, one byte/unit per scalar is assumed (ASCII fallback).
pub fn Context::delete_surrounding(
  self : Context,
  before_chars : Int32,
  after_chars : Int32,
) -> Unit {
  let before = if before_chars < 0 { 0 } else { before_chars }
  let after = if after_chars < 0 { 0 } else { after_chars }
  if before == 0 && after == 0 {
    return
  }
  let mut before_utf8 = before
  let mut after_utf8 = after
  let mut before_utf16 = before
  let mut after_utf16 = after
  match self.surrounding {
    Some(st) => {
      let total = st.text.char_length()
      let cursor = clamp_index(st.cursor_char, 0, total)
      let take_before = if before < cursor { before } else { cursor }
      let prefix = @encoding.slice_chars(
        st.text,
        cursor - take_before,
        take_before,
      )
      let available_after = total - cursor
      let take_after = if after < available_after {
        after
      } else {
        available_after
      }
      let suffix = @encoding.slice_chars(st.text, cursor, take_after)
      before_utf8 = @encoding.utf8_length(prefix)
      after_utf8 = @encoding.utf8_length(suffix)
      before_utf16 = @encoding.utf16_length(prefix)
      after_utf16 = @encoding.utf16_length(suffix)
    }
    None => ()
  }
  self.output.delete_before_chars = self.output.delete_before_chars + before
  self.output.delete_after_chars = self.output.delete_after_chars + after
  self.output.delete_before_utf8 = self.output.delete_before_utf8 + before_utf8
  self.output.delete_after_utf8 = self.output.delete_after_utf8 + after_utf8
  self.output.delete_before_utf16 = self.output.delete_before_utf16 +
    before_utf16
  self.output.delete_after_utf16 = self.output.delete_after_utf16 + after_utf16
}

///|
/// Issue an asynchronous request. The returned ticket identifies the request
/// and captures the current input generation; deliver its result through the
/// session/host so stale generations can be rejected automatically.
pub fn Context::request_async(
  self : Context,
  tag : String,
  payload : String,
) -> AsyncTicket {
  let ticket = AsyncTicket::new(self.output.next_async_id, self.generation, tag)
  self.output.next_async_id = self.output.next_async_id + 1UL
  self.output.async_requests.push({ ticket, tag, payload, })
  ticket
}

///|
pub fn Context::surrounding_text(self : Context) -> SurroundingText? {
  self.surrounding
}

///|
/// Persist a key/value blob for this IME. Multiple writes to the same key in a
/// single turn are deduplicated in place: the latest data wins while keeping
/// the key's first-seen position. Hosts record these writes and later replay
/// them through `InputMethod::on_load_state`.
pub fn Context::save_state(
  self : Context,
  key : String,
  data : Bytes,
) -> Unit {
  let writes = self.output.storage_writes
  let mut i = 0
  while i < writes.length() {
    if writes[i].key == key {
      writes[i] = { key, data }
      return
    }
    i = i + 1
  }
  writes.push({ key, data })
}

///|
pub fn Context::cursor_rect(self : Context) -> CursorRect? {
  self.rect
}

///|
pub fn Context::content_purpose(self : Context) -> ContentPurpose {
  self.purpose
}

///|
pub fn Context::content_hint(self : Context) -> ContentHint {
  self.hint
}

///|
/// Input generation this callback runs in.
pub fn Context::generation(self : Context) -> UInt64 {
  self.generation
}
