///|
fn is_ai_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn trim_ai_text(text : String) -> String {
  let chars = text.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_ai_space(chars[start]) {
    start = start + 1
  }
  while end > start && is_ai_space(chars[end - 1]) {
    end = end - 1
  }
  let out : Array[Char] = []
  let mut i = start
  while i < end {
    out.push(chars[i])
    i = i + 1
  }
  String::from_array(out)
}

///|
fn split_ai_by_char(text : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut cur : Array[Char] = []
  for c in text.to_array() {
    if c == sep {
      out.push(String::from_array(cur))
      cur = []
    } else {
      cur.push(c)
    }
  }
  out.push(String::from_array(cur))
  out
}

///|
fn strip_ai_quotes(text : String) -> String {
  let chars = text.to_array()
  let n = chars.length()
  if n >= 2 && chars[0] == '"' && chars[n - 1] == '"' {
    let out : Array[Char] = []
    let mut i = 1
    while i < n - 1 {
      out.push(chars[i])
      i = i + 1
    }
    String::from_array(out)
  } else {
    text
  }
}

///|
/// Parse an LLM rerank payload into candidate strings.
///
/// Supported formats:
/// - pipe separated: `"候補A|候補B|候補C"`
/// - JSON array of strings: `["候補A", "候補B"]`
///
/// Whitespace around items and surrounding double quotes are trimmed; empty
/// items are skipped.
fn parse_ai_candidates(payload : String) -> Array[String] {
  let text = trim_ai_text(payload)
  let out : Array[String] = []
  if text == "" {
    return out
  }
  let chars = text.to_array()
  if chars.length() >= 2 && chars[0] == '[' && chars[chars.length() - 1] == ']' {
    let inner : Array[Char] = []
    let mut i = 1
    while i < chars.length() - 1 {
      inner.push(chars[i])
      i = i + 1
    }
    let body = String::from_array(inner)
    for piece in split_ai_by_char(body, ',') {
      let item = strip_ai_quotes(trim_ai_text(piece))
      if item != "" {
        out.push(item)
      }
    }
  } else {
    for piece in split_ai_by_char(text, '|') {
      let item = trim_ai_text(piece)
      if item != "" {
        out.push(item)
      }
    }
  }
  out
}

///|
/// Local dictionary used to show a first candidate immediately on Space,
/// before the asynchronous LLM rerank result arrives.
fn ai_dictionary(query : String) -> Array[String] {
  match query {
    "ai" => ["AI", "愛", "あい"]
    "kanji" => ["漢字", "感じ", "かんじ"]
    "nihongo" => ["日本語", "にほんご"]
    "kana" => ["かな", "仮名"]
    "hello" => ["こんにちは", "Hello", "ハロー"]
    "skk" => ["SKK", "すっk"]
    _ => [query]
  }
}

///|
/// Sample AI-assisted IME.
///
/// Typing builds a query preedit. Space immediately shows the first local
/// dictionary candidate and issues `cx.request_async("llm_rerank", payload)`
/// where the payload is `query=<query>|context=<surrounding text>`. When the
/// asynchronous result arrives, `on_async_result` replaces the candidate list
/// and the preedit with the reranked payload unless the result is stale.
/// Stale results (an older input generation) are ignored, so a late response
/// can never overwrite the display for newer input.
pub struct AiIME {
  mut query : String
  mut composing : Bool
  mut candidates : Array[String]
  mut selected : Int32
  mut showing : Bool
}

///|
pub fn AiIME::new() -> AiIME {
  { query: "", composing: false, candidates: [], selected: 0, showing: false, }
}

///|
fn AiIME::reset(self : AiIME) -> Unit {
  self.query = ""
  self.composing = false
  self.candidates = []
  self.selected = 0
  self.showing = false
}

///|
fn AiIME::drop_query_last(self : AiIME) -> Unit {
  let chars = self.query.to_array()
  let _ = chars.pop()
  self.query = String::from_array(chars)
}

///|
fn AiIME::move_selection(
  self : AiIME,
  delta : Int32,
  cx : @ime.Context,
) -> Unit {
  let n = self.candidates.length()
  if n == 0 {
    return
  }
  let next = ((self.selected + delta) % n + n) % n
  self.selected = next
  cx.select_candidate(next)
  cx.set_preedit(self.candidates[next])
}

///|
fn AiIME::handle_key(
  self : AiIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match event.key {
    @ime.Char(c) => {
      if event.modifiers.ctrl {
        return @ime.Forward
      }
      if self.showing {
        self.showing = false
        self.candidates = []
        self.selected = 0
        cx.hide_candidates()
      }
      self.query = self.query + c.to_string()
      self.composing = true
      cx.set_preedit(self.query)
      @ime.Consumed
    }
    @ime.Space =>
      if self.showing {
        self.move_selection(1, cx)
        @ime.Consumed
      } else if self.composing && self.query != "" {
        let items = ai_dictionary(self.query)
        self.candidates = items
        self.selected = 0
        self.showing = true
        cx.show_candidates(items, selected=0)
        cx.set_preedit(items[0])
        let context = match cx.surrounding_text() {
          Some(st) => st.text
          None => ""
        }
        let payload = "query=" + self.query + "|context=" + context
        ignore(cx.request_async("llm_rerank", payload))
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Down =>
      if self.showing {
        self.move_selection(1, cx)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Up =>
      if self.showing {
        self.move_selection(-1, cx)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Enter =>
      if self.showing && self.candidates.length() > 0 {
        let text = self.candidates[self.selected]
        self.reset()
        cx.commit(text)
        @ime.Consumed
      } else if self.composing && self.query != "" {
        let text = self.query
        self.reset()
        cx.commit(text)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Escape =>
      if self.showing || self.composing {
        self.reset()
        cx.cancel()
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Backspace =>
      if self.showing {
        self.showing = false
        self.candidates = []
        self.selected = 0
        cx.hide_candidates()
        self.drop_query_last()
        if self.query == "" {
          self.reset()
          cx.clear_preedit()
        } else {
          cx.set_preedit(self.query)
        }
        @ime.Consumed
      } else if self.composing {
        self.drop_query_last()
        if self.query == "" {
          self.reset()
          cx.clear_preedit()
        } else {
          cx.set_preedit(self.query)
        }
        @ime.Consumed
      } else {
        @ime.Forward
      }
    _ => @ime.Forward
  }
}

///|
pub impl @ime.InputMethod for AiIME with fn on_key(self, event, cx) {
  self.handle_key(event, cx)
}

///|
pub impl @ime.InputMethod for AiIME with fn on_reset(self, _cx) {
  self.reset()
}

///|
pub impl @ime.InputMethod for AiIME with fn on_deactivate(self, _cx) {
  self.reset()
}

///|
pub impl @ime.InputMethod for AiIME with fn on_candidate_select(self, index, cx) {
  if self.showing && index >= 0 && index < self.candidates.length() {
    self.selected = index
    cx.set_preedit(self.candidates[index])
  }
}

///|
pub impl @ime.InputMethod for AiIME with fn on_async_result(self, result, cx) {
  // Stale results belong to an older input generation: never touch the UI.
  if result.is_stale {
    return
  }
  if result.ticket.tag != "llm_rerank" {
    return
  }
  let items = parse_ai_candidates(result.payload)
  if items.length() == 0 {
    return
  }
  self.candidates = items
  self.selected = 0
  self.showing = true
  self.composing = true
  cx.show_candidates(items, selected=0)
  cx.set_preedit(items[0])
}
