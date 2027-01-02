///|
/// Per-input-context state machine: owns the engine instance, input generation,
/// pending async tickets, cached surrounding text and the latest turn output.
pub struct Session[M] {
  im : M
  mut generation : UInt64
  mut next_async_id : UInt64
  mut preedit : Preedit?
  mut candidates : CandidateList?
  mut surrounding : SurroundingText?
  mut rect : CursorRect?
  mut purpose : ContentPurpose
  mut hint : ContentHint
  pending : Array[AsyncTicket]
  mut last_output : EngineTurnOutput?
  mut activated : Bool
}

///|
pub fn[M] Session::new(im : M) -> Session[M] {
  {
    im,
    generation: 0UL,
    next_async_id: 1UL,
    preedit: None,
    candidates: None,
    surrounding: None,
    rect: None,
    purpose: ContentPurpose::Normal,
    hint: ContentHint::none(),
    pending: [],
    last_output: None,
    activated: false,
  }
}

///|
pub fn[M] Session::generation(self : Session[M]) -> UInt64 {
  self.generation
}

///|
pub fn[M] Session::is_activated(self : Session[M]) -> Bool {
  self.activated
}

///|
pub fn[M] Session::preedit(self : Session[M]) -> Preedit? {
  self.preedit
}

///|
pub fn[M] Session::candidates(self : Session[M]) -> CandidateList? {
  self.candidates
}

///|
pub fn[M] Session::surrounding_text(self : Session[M]) -> SurroundingText? {
  self.surrounding
}

///|
pub fn[M] Session::cursor_rect(self : Session[M]) -> CursorRect? {
  self.rect
}

///|
pub fn[M] Session::pending_tickets(self : Session[M]) -> Array[AsyncTicket] {
  self.pending.copy()
}

///|
pub fn[M] Session::last_output(self : Session[M]) -> EngineTurnOutput? {
  self.last_output
}

///|
pub fn[M] Session::take_output(self : Session[M]) -> EngineTurnOutput? {
  let out = self.last_output
  self.last_output = None
  out
}

///|
fn[M] Session::make_context(self : Session[M], clear : Bool) -> Context {
  let preedit : Preedit? = if clear { None } else { self.preedit }
  let candidates : CandidateList? = if clear { None } else { self.candidates }
  let out = EngineTurnOutput::new(
    self.generation,
    self.next_async_id,
    preedit,
    candidates,
  )
  Context::new(
    out,
    self.surrounding,
    self.rect,
    self.purpose,
    self.hint,
    self.generation,
  )
}

///|
fn[M] Session::finish(self : Session[M], out : EngineTurnOutput) -> Unit {
  self.next_async_id = out.next_async_id
  self.preedit = out.preedit
  self.candidates = out.candidates
  for request in out.async_requests {
    self.pending.push(request.ticket)
  }
  self.last_output = Some(out)
}

///|
/// Update the cached surrounding text without dispatching a callback or
/// advancing the generation. Hosts call this after applying a patch.
pub fn[M] Session::sync_surrounding_text(
  self : Session[M],
  text : SurroundingText,
) -> Unit {
  self.surrounding = Some(text)
}

///|
/// Update the cached cursor rectangle without dispatching a callback.
pub fn[M] Session::set_cursor_rect(
  self : Session[M],
  rect : CursorRect,
) -> Unit {
  self.rect = Some(rect)
}

///|
/// Update content purpose/hint without dispatching a callback.
pub fn[M] Session::set_content_type(
  self : Session[M],
  purpose : ContentPurpose,
  hint : ContentHint,
) -> Unit {
  self.purpose = purpose
  self.hint = hint
}

///|
pub fn[M : InputMethod] Session::activate(self : Session[M]) -> Unit {
  self.generation = self.generation + 1UL
  self.activated = true
  let cx = self.make_context(false)
  self.im.on_activate(cx)
  self.finish(cx.output)
}

///|
/// Dispatch persisted state to `InputMethod::on_load_state` and store the turn
/// output. State restoration is not user input, so the generation does not
/// advance and previously pending async tickets keep their staleness behavior.
pub fn[M : InputMethod] Session::load_state(
  self : Session[M],
  key : String,
  data : Bytes,
) -> Unit {
  let cx = self.make_context(false)
  self.im.on_load_state(key, data, cx)
  self.finish(cx.output)
}

///|
pub fn[M : InputMethod] Session::deactivate(self : Session[M]) -> Unit {
  self.generation = self.generation + 1UL
  let cx = self.make_context(false)
  self.im.on_deactivate(cx)
  cx.output.preedit = None
  cx.output.candidates = None
  self.activated = false
  self.finish(cx.output)
}

///|
pub fn[M : InputMethod] Session::reset(self : Session[M]) -> Unit {
  self.generation = self.generation + 1UL
  let cx = self.make_context(true)
  self.im.on_reset(cx)
  cx.output.preedit = None
  cx.output.candidates = None
  self.finish(cx.output)
}

///|
/// Handle a key event. Advances the generation, dispatches `on_key`, and stores
/// the turn output. The returned action tells the host whether to forward the
/// key to the application.
pub fn[M : InputMethod] Session::handle_key(
  self : Session[M],
  event : KeyEvent,
) -> KeyAction {
  self.generation = self.generation + 1UL
  let cx = self.make_context(false)
  let action = self.im.on_key(event, cx)
  cx.output.consumed = match action {
    Consumed => true
    Forward => false
  }
  self.finish(cx.output)
  action
}

///|
/// Update surrounding text and notify the engine. Advances the generation so
/// pending async results from before the update become stale.
pub fn[M : InputMethod] Session::on_surrounding_text(
  self : Session[M],
  text : SurroundingText,
) -> Unit {
  self.generation = self.generation + 1UL
  self.surrounding = Some(text)
  let cx = self.make_context(false)
  self.im.on_surrounding_text(text, cx)
  self.finish(cx.output)
}

///|
/// Select a candidate by index and notify the engine.
pub fn[M : InputMethod] Session::select_candidate(
  self : Session[M],
  index : Int32,
) -> Unit {
  self.generation = self.generation + 1UL
  let cx = self.make_context(false)
  cx.select_candidate(index)
  self.im.on_candidate_select(index, cx)
  self.finish(cx.output)
}

///|
/// Deliver an async result. The ticket is resolved against the pending list;
/// unknown tickets and tickets from an older generation are marked stale. A
/// stale result is still delivered to `on_async_result` with `is_stale = true`,
/// but its UI mutations are discarded by the framework.
pub fn[M : InputMethod] Session::deliver_async(
  self : Session[M],
  ticket : AsyncTicket,
  payload : String,
) -> AsyncResult {
  let mut found : AsyncTicket? = None
  let mut found_index = -1
  let mut i = 0
  while i < self.pending.length() {
    if self.pending[i].id == ticket.id {
      found = Some(self.pending[i])
      found_index = i
      break
    }
    i = i + 1
  }
  let canonical = match found {
    Some(t) => t
    None => ticket
  }
  if found_index >= 0 {
    let _ = self.pending.remove(found_index)
  }
  let is_stale = found_index < 0 || canonical.generation != self.generation
  let result = AsyncResult::with_stale(canonical, payload, is_stale)
  let cx = self.make_context(false)
  self.im.on_async_result(result, cx)
  if is_stale {
    // Discard all UI mutations from an outdated response. The callback still
    // observed `is_stale = true` so engines can clean up their own state.
    cx.output.commit_text = None
    cx.output.delete_before_chars = 0
    cx.output.delete_after_chars = 0
    cx.output.delete_before_utf8 = 0
    cx.output.delete_after_utf8 = 0
    cx.output.delete_before_utf16 = 0
    cx.output.delete_after_utf16 = 0
    cx.output.async_requests.clear()
    cx.output.storage_writes.clear()
    cx.output.consumed = false
    cx.output.preedit = self.preedit
    cx.output.candidates = self.candidates
  }
  self.finish(cx.output)
  result
}

///|
/// Manages multiple sessions (one per focused window/input context).
pub struct SessionManager[M] {
  mut next_id : Int32
  ids : Array[Int32]
  sessions : Array[Session[M]]
}

///|
pub fn[M] SessionManager::new() -> SessionManager[M] {
  { next_id: 1, ids: [], sessions: [], }
}

///|
/// Create a session for an engine instance and return its stable id.
pub fn[M] SessionManager::create_session(
  self : SessionManager[M],
  im : M,
) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  self.ids.push(id)
  self.sessions.push(Session::new(im))
  id
}

///|
pub fn[M] SessionManager::get(
  self : SessionManager[M],
  id : Int32,
) -> Session[M]? {
  let mut i = 0
  while i < self.ids.length() {
    if self.ids[i] == id {
      return Some(self.sessions[i])
    }
    i = i + 1
  }
  None
}

///|
pub fn[M] SessionManager::remove_session(
  self : SessionManager[M],
  id : Int32,
) -> Bool {
  let mut i = 0
  while i < self.ids.length() {
    if self.ids[i] == id {
      let _ = self.ids.remove(i)
      let _ = self.sessions.remove(i)
      return true
    }
    i = i + 1
  }
  false
}

///|
pub fn[M] SessionManager::count(self : SessionManager[M]) -> Int32 {
  self.ids.length()
}
