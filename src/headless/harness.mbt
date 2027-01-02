///|
/// In-memory IME host: connects an `InputMethod` session to a
/// `VirtualTextField` without any compositor, window server or OS headers.
/// Every key turn produces a `TurnPatch` that is applied to the client and
/// recorded in the patch log, making tests fully deterministic.
pub struct HeadlessHost[M] {
  session : @ime.Session[M]
  client : @client.VirtualTextField
  patches : Array[@protocol.TurnPatch]
  tickets : Array[@ime.AsyncTicket]
  storage : Map[String, Bytes]
}

///|
fn[M : @ime.InputMethod] headless_host_fresh(
  im : M,
  storage : Map[String, Bytes],
) -> HeadlessHost[M] {
  let client = @client.VirtualTextField::new()
  client.on_enter()
  let session = @ime.Session::new(im)
  session.sync_surrounding_text(client.surrounding_text())
  session.set_cursor_rect(client.cursor_rect())
  let host : HeadlessHost[M] = { session, client, patches: [], tickets: [], storage }
  session.activate()
  host.apply_last_output()
  host
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::new(im : M) -> HeadlessHost[M] {
  let empty : Map[String, Bytes] = Map([])
  headless_host_fresh(im, empty)
}

///|
/// Create a fresh host whose in-memory storage starts with a copy of `storage`,
/// then replay every persisted entry into the engine via `load_persisted`.
/// Activation/load patches are recorded in the new host's patch log.
pub fn[M : @ime.InputMethod] HeadlessHost::new_with_storage(
  im : M,
  storage : Map[String, Bytes],
) -> HeadlessHost[M] {
  let host = HeadlessHost::new(im)
  for pair in storage.to_array() {
    let (key, data) = pair
    host.storage.set(key, data)
  }
  host.load_persisted()
  host
}

///|
/// Persisted in-memory storage. Returns a copy, so mutating it does not
/// affect the host.
pub fn[M] HeadlessHost::storage(self : HeadlessHost[M]) -> Map[String, Bytes] {
  self.storage.copy()
}

///|
/// Dispatch every persisted entry to `Session::load_state` in sorted key
/// order and apply each resulting output (activating the engine, recording
/// patches and writing any new state).
pub fn[M : @ime.InputMethod] HeadlessHost::load_persisted(
  self : HeadlessHost[M],
) -> Unit {
  let keys : Array[String] = []
  for pair in self.storage.to_array() {
    let (key, _) = pair
    keys.push(key)
  }
  keys.sort()
  for key in keys {
    match self.storage.get(key) {
      Some(data) => {
        self.session.load_state(key, data)
        self.apply_last_output()
      }
      None => ()
    }
  }
}

///|
/// Underlying session (for tests that need generation numbers or raw output).
pub fn[M] HeadlessHost::session(self : HeadlessHost[M]) -> @ime.Session[M] {
  self.session
}

///|
/// Underlying virtual text field.
pub fn[M] HeadlessHost::client(
  self : HeadlessHost[M],
) -> @client.VirtualTextField {
  self.client
}

///|
pub fn[M] HeadlessHost::buffer(self : HeadlessHost[M]) -> String {
  self.client.buffer()
}

///|
pub fn[M] HeadlessHost::cursor_char(self : HeadlessHost[M]) -> Int32 {
  self.client.cursor_char()
}

///|
pub fn[M] HeadlessHost::preedit(self : HeadlessHost[M]) -> @ime.Preedit? {
  self.session.preedit()
}

///|
pub fn[M] HeadlessHost::candidates(
  self : HeadlessHost[M],
) -> @ime.CandidateList? {
  self.session.candidates()
}

///|
/// Every patch produced since host creation, including the activation turn.
pub fn[M] HeadlessHost::patch_log(
  self : HeadlessHost[M],
) -> Array[@protocol.TurnPatch] {
  self.patches.copy()
}

///|
pub fn[M] HeadlessHost::last_patch(
  self : HeadlessHost[M],
) -> @protocol.TurnPatch? {
  let n = self.patches.length()
  if n == 0 {
    None
  } else {
    Some(self.patches[n - 1])
  }
}

///|
/// Async tickets that have not been resolved yet.
pub fn[M] HeadlessHost::tickets(
  self : HeadlessHost[M],
) -> Array[@ime.AsyncTicket] {
  self.tickets.copy()
}

///|
pub fn[M] HeadlessHost::apply_last_output(self : HeadlessHost[M]) -> Unit {
  match self.session.take_output() {
    Some(output) => {
      let patch = @protocol.TurnPatch::from_output(output)
      if patch.delete_before_chars > 0 || patch.delete_after_chars > 0 {
        self.client.on_delete_surrounding(
          patch.delete_before_chars,
          patch.delete_after_chars,
        )
      }
      match patch.commit_text {
        Some(text) => self.client.on_commit(text)
        None => ()
      }
      match patch.preedit {
        Some(p) => self.client.on_preedit(p)
        None => self.client.on_preedit_clear()
      }
      self.session.sync_surrounding_text(self.client.surrounding_text())
      self.session.set_cursor_rect(self.client.cursor_rect())
      for write in patch.storage_writes {
        self.storage.set(write.key, write.data)
      }
      for request in patch.async_requests {
        self.tickets.push(request.ticket)
      }
      self.patches.push(patch)
    }
    None => ()
  }
}

///|
/// Type ASCII text. Spaces become `Key::Space` and newlines become `Key::Enter`,
/// so conversion-commit sequences behave like real typing.
pub fn[M : @ime.InputMethod] HeadlessHost::type_ascii(
  self : HeadlessHost[M],
  text : String,
) -> Unit {
  for c in text {
    match c {
      ' ' => self.press_key(@ime.Key::Space)
      '\n' | '\r' => self.press_key(@ime.Key::Enter)
      _ => self.press_key_event(@ime.KeyEvent::char(c))
    }
  }
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::press_key(
  self : HeadlessHost[M],
  key : @ime.Key,
) -> Unit {
  self.press_key_event(@ime.KeyEvent::new(key))
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::press_key_event(
  self : HeadlessHost[M],
  event : @ime.KeyEvent,
) -> Unit {
  ignore(self.session.handle_key(event))
  self.apply_last_output()
}

///|
/// Update the client cursor rectangle and the session cache without emitting a
/// turn (hosts do this when the window moves).
pub fn[M] HeadlessHost::set_cursor_rect(
  self : HeadlessHost[M],
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  let rect = @ime.CursorRect::new(x, y, width, height)
  self.client.set_cursor_rect(rect)
  self.session.set_cursor_rect(rect)
}

///|
/// Replace the virtual field's committed text and cursor position. This also
/// refreshes the session's surrounding-text snapshot.
pub fn[M] HeadlessHost::set_buffer(
  self : HeadlessHost[M],
  text : String,
  cursor? : Int32,
) -> Unit {
  match cursor {
    Some(c) => self.client.set_text(text, cursor=c)
    None => self.client.set_text(text)
  }
  self.session.sync_surrounding_text(self.client.surrounding_text())
}

///|
/// Deliver an async result using the exact ticket returned from
/// `request_async`. Returns the `AsyncResult` so callers can inspect `is_stale`.
pub fn[M : @ime.InputMethod] HeadlessHost::deliver_async(
  self : HeadlessHost[M],
  ticket : @ime.AsyncTicket,
  payload : String,
) -> @ime.AsyncResult {
  let mut index = -1
  let mut i = 0
  while i < self.tickets.length() {
    if self.tickets[i].id == ticket.id {
      index = i
      break
    }
    i = i + 1
  }
  if index >= 0 {
    let _ = self.tickets.remove(index)
  }
  let result = self.session.deliver_async(ticket, payload)
  self.apply_last_output()
  result
}

///|
/// Deliver a result to the ticket at `index` (-1 means the most recent
/// pending ticket). Returns `None` when no such pending ticket exists.
pub fn[M : @ime.InputMethod] HeadlessHost::deliver_async_at(
  self : HeadlessHost[M],
  index : Int32,
  payload : String,
) -> @ime.AsyncResult? {
  let n = self.tickets.length()
  if n == 0 {
    return None
  }
  let resolved = if index < 0 {
    if index == -1 {
      n - 1
    } else {
      n + index
    }
  } else {
    index
  }
  if resolved < 0 || resolved >= n {
    return None
  }
  let ticket = self.tickets[resolved]
  Some(self.deliver_async(ticket, payload))
}
