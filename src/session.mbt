///|
#derive(Debug, Eq)
pub(all) struct Session {
  session_id : UInt64
  mut generation : UInt64
  mut focused : Bool
  mut surrounding : SurroundingText
  mut caret : CaretRect
  mut preedit : Preedit
  mut candidates : CandidateList
  mut input_mode : String
}

///|
pub fn Session::context(self : Session) -> Context {
  {
    session_id: self.session_id,
    generation: self.generation,
    surrounding: self.surrounding,
    caret: self.caret,
    preedit: self.preedit,
    candidates: self.candidates,
    input_mode: self.input_mode,
  }
}

///|
fn Session::apply_patch_state(self : Session, patch : TurnPatch) -> Unit {
  if patch.clear_preedit {
    self.preedit = Preedit::empty()
  }
  match patch.preedit {
    Some(p) => self.preedit = p
    None => ()
  }
  if patch.clear_candidates {
    self.candidates = CandidateList::empty()
  }
  match patch.candidates {
    Some(c) => self.candidates = c
    None => ()
  }
}

///|
pub struct SessionManager {
  sessions : Map[UInt64, Session]
  mut next_session_id : UInt64
  mut next_ticket_id : UInt64
  mut active_session_id : UInt64?
}

///|
pub fn SessionManager::new() -> SessionManager {
  {
    sessions: Map::new(),
    next_session_id: 1UL,
    next_ticket_id: 1UL,
    active_session_id: None,
  }
}

///|
pub fn SessionManager::create_session(self : SessionManager) -> UInt64 {
  let id = self.next_session_id
  self.next_session_id = self.next_session_id + 1UL
  let session : Session = {
    session_id: id,
    generation: 0UL,
    focused: false,
    surrounding: SurroundingText::empty(),
    caret: CaretRect::zero(),
    preedit: Preedit::empty(),
    candidates: CandidateList::empty(),
    input_mode: "default",
  }
  self.sessions[id] = session
  if self.active_session_id is None {
    self.active_session_id = Some(id)
  }
  id
}

///|
pub fn SessionManager::destroy_session(self : SessionManager, session_id : UInt64) -> Bool {
  if self.sessions.contains(session_id) {
    self.sessions.remove(session_id)
    if self.active_session_id == Some(session_id) {
      self.active_session_id = None
    }
    true
  } else {
    false
  }
}

///|
pub fn SessionManager::get_session(self : SessionManager, session_id : UInt64) -> Session? {
  self.sessions.get(session_id)
}

///|
pub fn SessionManager::generation(self : SessionManager, session_id : UInt64) -> UInt64? {
  match self.sessions.get(session_id) {
    Some(s) => Some(s.generation)
    None => None
  }
}

///|
pub fn SessionManager::update_surrounding(
  self : SessionManager,
  session_id : UInt64,
  surrounding : SurroundingText,
) -> Unit {
  match self.sessions.get(session_id) {
    Some(s) => s.surrounding = surrounding
    None => ()
  }
}

///|
pub fn SessionManager::update_caret(
  self : SessionManager,
  session_id : UInt64,
  caret : CaretRect,
) -> Unit {
  match self.sessions.get(session_id) {
    Some(s) => s.caret = caret
    None => ()
  }
}

///|
pub fn SessionManager::issue_ticket(
  self : SessionManager,
  session_id : UInt64,
  payload : String,
) -> AsyncTicket? {
  match self.sessions.get(session_id) {
    Some(s) => {
      let tid = self.next_ticket_id
      self.next_ticket_id = self.next_ticket_id + 1UL
      Some({
        ticket_id: tid,
        session_id,
        generation: s.generation,
        payload,
      })
    }
    None => None
  }
}

///|
/// Processes a key event synchronously without blocking; advances session generation first.
pub fn[M : InputMethod] SessionManager::dispatch_key(
  self : SessionManager,
  ime : M,
  session_id : UInt64,
  event : KeyEvent,
) -> TurnPatch {
  match self.sessions.get(session_id) {
    Some(s) => {
      s.generation = s.generation + 1UL
      let ctx = s.context()
      let raw_patch = ime.on_key(event, ctx)
      // Ensure any pending_ticket issued inside on_key is stamped with current generation & unique ID.
      let patch = match raw_patch.pending_ticket {
        Some(t) => {
          let tid = if t.ticket_id == 0UL {
            let id = self.next_ticket_id
            self.next_ticket_id = self.next_ticket_id + 1UL
            id
          } else {
            t.ticket_id
          }
          let stamped : AsyncTicket = {
            ticket_id: tid,
            session_id: s.session_id,
            generation: s.generation,
            payload: t.payload,
          }
          { ..raw_patch, pending_ticket: Some(stamped) }
        }
        None => raw_patch
      }
      s.apply_patch_state(patch)
      patch
    }
    None => TurnPatch::noop()
  }
}

///|
pub fn[M : InputMethod] SessionManager::dispatch_reset(
  self : SessionManager,
  ime : M,
  session_id : UInt64,
) -> TurnPatch {
  match self.sessions.get(session_id) {
    Some(s) => {
      s.generation = s.generation + 1UL
      let patch = ime.on_reset(s.context())
      s.apply_patch_state(patch)
      patch
    }
    None => TurnPatch::noop()
  }
}

///|
pub fn[M : InputMethod] SessionManager::dispatch_focus_in(
  self : SessionManager,
  ime : M,
  session_id : UInt64,
) -> TurnPatch {
  match self.sessions.get(session_id) {
    Some(s) => {
      s.focused = true
      self.active_session_id = Some(session_id)
      let patch = ime.on_focus_in(s.context())
      s.apply_patch_state(patch)
      patch
    }
    None => TurnPatch::noop()
  }
}

///|
pub fn[M : InputMethod] SessionManager::dispatch_focus_out(
  self : SessionManager,
  ime : M,
  session_id : UInt64,
) -> TurnPatch {
  match self.sessions.get(session_id) {
    Some(s) => {
      s.focused = false
      s.generation = s.generation + 1UL
      let patch = ime.on_focus_out(s.context())
      s.apply_patch_state(patch)
      patch
    }
    None => TurnPatch::noop()
  }
}

///|
/// Delivers an asynchronous response. Automatically discards stale responses whose
/// ticket generation does not match the session's current generation.
pub fn[M : InputMethod] SessionManager::dispatch_async_response(
  self : SessionManager,
  ime : M,
  response : AsyncResponse,
) -> TurnPatch {
  match self.sessions.get(response.ticket.session_id) {
    Some(s) => {
      if response.ticket.is_stale(s.generation) {
        return TurnPatch::noop()
      }
      let patch = ime.on_async_response(response, s.context())
      s.apply_patch_state(patch)
      patch
    }
    None => TurnPatch::noop()
  }
}
