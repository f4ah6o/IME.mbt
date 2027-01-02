///|
/// True when the event is an app shortcut chord (Ctrl/Alt/Super) that the IME
/// must not swallow.
fn mime_is_shortcut(event : @ime.KeyEvent) -> Bool {
  event.modifiers.ctrl || event.modifiers.alt || event.modifiers.super_key
}

///|
/// Printable ASCII characters that the editable romaji buffer can consume.
fn mime_is_ascii_printable(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 0x21 && cp <= 0x7E
}

///|
/// Surrounding text before the cursor, bounded to the last 64 scalars for the
/// zenz context payload.
fn mime_left_context(cx : @ime.Context) -> String {
  match cx.surrounding_text() {
    Some(st) => {
      let chars = st.text.to_array()
      let total = chars.length()
      let cursor = if st.cursor_char < 0 {
        0
      } else if st.cursor_char > total {
        total
      } else {
        st.cursor_char
      }
      let bound = 64
      let start = if cursor - bound > 0 { cursor - bound } else { 0 }
      let out : Array[Char] = []
      let mut i = start
      while i < cursor {
        out.push(chars[i])
        i = i + 1
      }
      String::from_array(out)
    }
    None => ""
  }
}

///|
/// Reference MimeIME built on the Pure MoonBit Japanese kit (`@ja`).
///
/// Typing romaji builds an editable preedit. Plain Space starts conversion with
/// history-influenced segmentation; candidates cycle with Tab/Space/Down/Up,
/// focus moves with Left/Right, and Shift+Left/Right resizes the active
/// bunsetsu. Enter commits, learns into the shared `HistoryStore`, and persists
/// the encoded history through `Context::save_state`. Zenz candidates arrive
/// asynchronously via `on_async_result`; stale generations are ignored.
pub(all) struct MimeIME {
  priv history : @ja.HistoryStore
  priv mut editable : @ja.EditableRomaji
  priv mut conversion : @ja.ConversionState?
  priv mut prev_surface : String
}

///|
pub fn MimeIME::new() -> MimeIME {
  {
    history: @ja.HistoryStore::new(),
    editable: @ja.EditableRomaji::new(),
    conversion: None,
    prev_surface: "",
  }
}

///|
/// Create an engine for another input context. The new session shares the
/// same mutable `HistoryStore` cell but starts with empty composition state.
pub fn MimeIME::fork_session(self : MimeIME) -> MimeIME {
  {
    history: self.history,
    editable: @ja.EditableRomaji::new(),
    conversion: None,
    prev_surface: "",
  }
}

///|
/// Shared history store (copies share the underlying mutable cell).
pub fn MimeIME::history(self : MimeIME) -> @ja.HistoryStore {
  self.history
}

///|
pub fn MimeIME::is_converting(self : MimeIME) -> Bool {
  self.conversion is Some(_)
}

///|
fn MimeIME::clear_transient(self : MimeIME) -> Unit {
  self.editable = @ja.EditableRomaji::new()
  self.conversion = None
  self.prev_surface = ""
}

///|
/// Render the editable (input-state) composition into preedit/candidates.
fn MimeIME::refresh_input(self : MimeIME, cx : @ime.Context) -> Unit {
  let text = self.editable.text()
  if text == "" {
    cx.clear_preedit()
  } else {
    cx.set_preedit(text, cursor=self.editable.preedit_cursor())
  }
  cx.hide_candidates()
}

///|
/// Render the current conversion segments and active-segment candidates.
/// Candidates shown always use the active segment's selected index.
fn MimeIME::refresh_conversion(self : MimeIME, cx : @ime.Context) -> Unit {
  match self.conversion {
    Some(conv) => {
      let preedit = conv.to_preedit()
      cx.set_preedit_segments(preedit.segments, cursor=preedit.cursor_char)
      let candidates = conv.current_candidates()
      if candidates.length() == 0 {
        cx.hide_candidates()
      } else {
        cx.show_candidates(candidates, selected=conv.active_selected())
      }
    }
    None => ()
  }
}

///|
fn MimeIME::start_conversion(
  self : MimeIME,
  cx : @ime.Context,
) -> @ime.KeyAction {
  let reading = self.editable.text()
  if reading == "" {
    return @ime.Forward
  }
  let conv = @ja.ConversionState::start(reading, self.history)
  self.conversion = Some(conv)
  self.refresh_conversion(cx)
  let left_context = mime_left_context(cx)
  match self.conversion {
    Some(current) => {
      let payload = current.zenz_payload(left_context)
      ignore(cx.request_async("zenz_convert", payload))
    }
    None => ()
  }
  @ime.Consumed
}

///|
fn MimeIME::conversion_cycle(
  self : MimeIME,
  delta : Int32,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match self.conversion {
    Some(conv) => {
      conv.cycle_candidate(delta)
      self.refresh_conversion(cx)
      @ime.Consumed
    }
    None => @ime.Forward
  }
}

///|
fn MimeIME::conversion_focus(
  self : MimeIME,
  delta : Int32,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match self.conversion {
    Some(conv) => {
      ignore(conv.move_focus(delta))
      self.refresh_conversion(cx)
      @ime.Consumed
    }
    None => @ime.Forward
  }
}

///|
fn MimeIME::conversion_resize(
  self : MimeIME,
  delta : Int32,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match self.conversion {
    Some(conv) => {
      ignore(conv.resize_active(delta))
      self.refresh_conversion(cx)
      @ime.Consumed
    }
    None => @ime.Forward
  }
}

///|
fn MimeIME::conversion_insert_literal(
  self : MimeIME,
  text : String,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match self.conversion {
    Some(conv) => {
      ignore(conv.insert_literal(text))
      self.refresh_conversion(cx)
      @ime.Consumed
    }
    None => @ime.Forward
  }
}

///|
fn MimeIME::commit_conversion(
  self : MimeIME,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match self.conversion {
    Some(conv) => {
      let text = conv.commit_text()
      conv.learn(self.history, self.prev_surface)
      cx.save_state("history", self.history.encode_binary())
      cx.commit(text)
      let segments = conv.segments()
      let last = segments.length() - 1
      self.prev_surface = if last >= 0 { segments[last].surface } else { "" }
      self.conversion = None
      self.editable.clear()
      @ime.Consumed
    }
    None => @ime.Forward
  }
}

///|
fn MimeIME::cancel_conversion(
  self : MimeIME,
  cx : @ime.Context,
) -> @ime.KeyAction {
  self.conversion = None
  if self.editable.text() == "" {
    cx.cancel()
  } else {
    self.refresh_input(cx)
  }
  @ime.Consumed
}

///|
fn MimeIME::handle_input_key(
  self : MimeIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match event.key {
    @ime.Char(c) => {
      if mime_is_shortcut(event) || !mime_is_ascii_printable(c) {
        return @ime.Forward
      }
      self.editable.insert_char(c)
      self.refresh_input(cx)
      @ime.Consumed
    }
    @ime.Space => {
      if event.modifiers.shift {
        self.editable.insert_literal(" ")
        self.refresh_input(cx)
        @ime.Consumed
      } else if self.editable.text() != "" {
        self.start_conversion(cx)
      } else {
        @ime.Forward
      }
    }
    @ime.Left => {
      if event.modifiers.shift || self.editable.text() == "" {
        @ime.Forward
      } else {
        let _ = self.editable.move_left()
        self.refresh_input(cx)
        @ime.Consumed
      }
    }
    @ime.Right => {
      if event.modifiers.shift || self.editable.text() == "" {
        @ime.Forward
      } else {
        let _ = self.editable.move_right()
        self.refresh_input(cx)
        @ime.Consumed
      }
    }
    @ime.Backspace => {
      if self.editable.text() == "" {
        @ime.Forward
      } else {
        let _ = self.editable.backspace()
        self.refresh_input(cx)
        @ime.Consumed
      }
    }
    @ime.Escape => {
      if self.editable.text() == "" {
        @ime.Forward
      } else {
        self.editable.clear()
        cx.cancel()
        @ime.Consumed
      }
    }
    @ime.Enter => {
      if self.editable.text() == "" {
        @ime.Forward
      } else {
        let text = self.editable.text()
        self.editable.clear()
        cx.commit(text)
        @ime.Consumed
      }
    }
    _ => @ime.Forward
  }
}

///|
fn MimeIME::handle_conversion_key(
  self : MimeIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  if mime_is_shortcut(event) && event.key is @ime.Char(_) {
    return @ime.Forward
  }
  match event.key {
    @ime.Space => {
      if event.modifiers.shift {
        self.conversion_insert_literal(" ", cx)
      } else {
        self.conversion_cycle(1, cx)
      }
    }
    @ime.Tab => {
      if event.modifiers.shift {
        self.conversion_cycle(-1, cx)
      } else {
        self.conversion_cycle(1, cx)
      }
    }
    @ime.Down => self.conversion_cycle(1, cx)
    @ime.Up => self.conversion_cycle(-1, cx)
    @ime.Left => {
      if event.modifiers.shift {
        self.conversion_resize(-1, cx)
      } else {
        self.conversion_focus(-1, cx)
      }
    }
    @ime.Right => {
      if event.modifiers.shift {
        self.conversion_resize(1, cx)
      } else {
        self.conversion_focus(1, cx)
      }
    }
    @ime.Enter => self.commit_conversion(cx)
    @ime.Escape => self.cancel_conversion(cx)
    @ime.Backspace => {
      self.conversion = None
      let _ = self.editable.backspace()
      self.refresh_input(cx)
      @ime.Consumed
    }
    @ime.Char(_) => @ime.Consumed
    _ => @ime.Forward
  }
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_key(self, event, cx) {
  if self.is_converting() {
    self.handle_conversion_key(event, cx)
  } else {
    self.handle_input_key(event, cx)
  }
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_activate(self, _cx) {
  self.clear_transient()
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_reset(self, _cx) {
  self.clear_transient()
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_deactivate(self, _cx) {
  self.clear_transient()
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_load_state(
  self,
  key,
  data,
  _cx,
) {
  if key == "history" {
    let _ = self.history.load_binary(data)
  }
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_candidate_select(
  self,
  index,
  cx,
) {
  match self.conversion {
    Some(conv) => {
      let _ = conv.select_candidate(index)
      self.refresh_conversion(cx)
    }
    None => ()
  }
}

///|
pub impl @ime.InputMethod for MimeIME with fn on_async_result(
  self,
  result,
  cx,
) {
  if result.is_stale {
    return
  }
  if result.ticket.tag != "zenz_convert" {
    return
  }
  match self.conversion {
    Some(conv) => {
      let _ = conv.merge_async_candidates(result.payload)
      self.refresh_conversion(cx)
    }
    None => ()
  }
}
