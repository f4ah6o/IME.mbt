///|
/// Non-blocking AI-assisted IME example.
/// `on_key` immediately updates preedit and emits a generation-stamped `AsyncTicket`
/// without blocking the UI thread; late responses are discarded automatically by `SessionManager`.
pub struct AiIme {
  mut buffer : String
}

///|
pub fn AiIme::new() -> AiIme {
  { buffer: "" }
}

///|
pub impl @ime.InputMethod for AiIme with name(_self) {
  "ai-ime"
}

///|
pub impl @ime.InputMethod for AiIme with on_key(self, event, ctx) {
  match event.code {
    @ime.KeyCode::Char(c) => {
      let sb = StringBuilder::new()
      sb.write_string(self.buffer)
      sb.write_char(c)
      self.buffer = sb.to_string()
      let ticket : @ime.AsyncTicket = {
        ticket_id: 0UL,
        session_id: ctx.session_id,
        generation: ctx.generation,
        payload: self.buffer,
      }
      {
        ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain(self.buffer)),
        pending_ticket: Some(ticket),
      }
    }
    @ime.KeyCode::Enter => {
      let out = self.buffer
      self.buffer = ""
      if out.length() > 0 {
        @ime.TurnPatch::commit(out)
      } else {
        @ime.TurnPatch::noop()
      }
    }
    @ime.KeyCode::Escape => {
      self.buffer = ""
      @ime.TurnPatch::clear_all()
    }
    _ => @ime.TurnPatch::noop()
  }
}

///|
pub impl @ime.InputMethod for AiIme with on_reset(self, _ctx) {
  self.buffer = ""
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for AiIme with on_focus_in(_self, _ctx) {
  @ime.TurnPatch::noop()
}

///|
pub impl @ime.InputMethod for AiIme with on_focus_out(self, _ctx) {
  self.buffer = ""
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for AiIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}
