///|
#derive(Debug, Eq)
pub(all) struct CaretRect {
  x : Int
  y : Int
  width : Int
  height : Int
}

///|
pub fn CaretRect::zero() -> CaretRect {
  { x: 0, y: 0, width: 1, height: 18 }
}

///|
#derive(Debug, Eq)
pub(all) struct SurroundingText {
  text : String
  cursor_utf16 : Int
  anchor_utf16 : Int
}

///|
pub fn SurroundingText::empty() -> SurroundingText {
  { text: "", cursor_utf16: 0, anchor_utf16: 0 }
}

///|
#derive(Debug, Eq)
pub(all) struct AsyncTicket {
  ticket_id : UInt64
  session_id : UInt64
  generation : UInt64
  payload : String
}

///|
/// Returns true if the ticket's generation no longer matches the session's current generation.
pub fn AsyncTicket::is_stale(self : AsyncTicket, current_generation : UInt64) -> Bool {
  self.generation != current_generation
}

///|
#derive(Debug, Eq)
pub(all) struct DeleteSurrounding {
  before_utf16 : Int
  after_utf16 : Int
}

///|
#derive(Debug, Eq)
pub(all) struct TurnPatch {
  consumed : Bool
  commit_text : String?
  preedit : Preedit?
  clear_preedit : Bool
  candidates : CandidateList?
  clear_candidates : Bool
  delete_surrounding : DeleteSurrounding?
  pending_ticket : AsyncTicket?
}

///|
pub fn TurnPatch::noop(consumed? : Bool = false) -> TurnPatch {
  {
    consumed,
    commit_text: None,
    preedit: None,
    clear_preedit: false,
    candidates: None,
    clear_candidates: false,
    delete_surrounding: None,
    pending_ticket: None,
  }
}

///|
pub fn TurnPatch::commit(text : String) -> TurnPatch {
  {
    consumed: true,
    commit_text: Some(text),
    preedit: None,
    clear_preedit: true,
    candidates: None,
    clear_candidates: true,
    delete_surrounding: None,
    pending_ticket: None,
  }
}

///|
pub fn TurnPatch::set_preedit(preedit : Preedit) -> TurnPatch {
  {
    consumed: true,
    commit_text: None,
    preedit: Some(preedit),
    clear_preedit: false,
    candidates: None,
    clear_candidates: false,
    delete_surrounding: None,
    pending_ticket: None,
  }
}

///|
pub fn TurnPatch::clear_all() -> TurnPatch {
  {
    consumed: true,
    commit_text: None,
    preedit: None,
    clear_preedit: true,
    candidates: None,
    clear_candidates: true,
    delete_surrounding: None,
    pending_ticket: None,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct AsyncResponse {
  ticket : AsyncTicket
  patch : TurnPatch
}

///|
#derive(Debug, Eq)
pub(all) struct Context {
  session_id : UInt64
  generation : UInt64
  surrounding : SurroundingText
  caret : CaretRect
  preedit : Preedit
  candidates : CandidateList
  input_mode : String
}

///|
pub fn Context::new(session_id : UInt64) -> Context {
  {
    session_id,
    generation: 0UL,
    surrounding: SurroundingText::empty(),
    caret: CaretRect::zero(),
    preedit: Preedit::empty(),
    candidates: CandidateList::empty(),
    input_mode: "default",
  }
}

///|
pub(open) trait InputMethod {
  name(Self) -> String
  on_key(Self, KeyEvent, Context) -> TurnPatch
  on_reset(Self, Context) -> TurnPatch
  on_focus_in(Self, Context) -> TurnPatch
  on_focus_out(Self, Context) -> TurnPatch
  on_async_response(Self, AsyncResponse, Context) -> TurnPatch
}
