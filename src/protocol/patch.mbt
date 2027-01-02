///|
/// Serialized view of one `Context` transaction. Every offset is provided in
/// both UTF-8 bytes (Wayland/IBus/Fcitx5) and UTF-16 code units (TSF/IMK), so
/// native hosts never need to re-encode text to compute offsets.
#derive(Eq, Debug)
pub(all) struct TurnPatch {
  consumed : Bool
  commit_text : String?
  delete_before_chars : Int32
  delete_after_chars : Int32
  delete_before_utf8 : Int32
  delete_after_utf8 : Int32
  delete_before_utf16 : Int32
  delete_after_utf16 : Int32
  preedit : @ime.Preedit?
  preedit_cursor_utf8 : Int32
  preedit_cursor_utf16 : Int32
  candidates : @ime.CandidateList?
  async_requests : Array[@ime.AsyncRequest]
  storage_writes : Array[@ime.StorageWrite]
}

///|
pub fn TurnPatch::empty() -> TurnPatch {
  {
    consumed: false,
    commit_text: None,
    delete_before_chars: 0,
    delete_after_chars: 0,
    delete_before_utf8: 0,
    delete_after_utf8: 0,
    delete_before_utf16: 0,
    delete_after_utf16: 0,
    preedit: None,
    preedit_cursor_utf8: 0,
    preedit_cursor_utf16: 0,
    candidates: None,
    async_requests: [],
    storage_writes: [],
  }
}

///|
pub fn TurnPatch::from_output(output : @ime.EngineTurnOutput) -> TurnPatch {
  let (cursor8, cursor16) = match output.preedit {
    Some(p) => (p.cursor_utf8(), p.cursor_utf16())
    None => (0, 0)
  }
  {
    consumed: output.consumed,
    commit_text: output.commit_text,
    delete_before_chars: output.delete_before_chars,
    delete_after_chars: output.delete_after_chars,
    delete_before_utf8: output.delete_before_utf8,
    delete_after_utf8: output.delete_after_utf8,
    delete_before_utf16: output.delete_before_utf16,
    delete_after_utf16: output.delete_after_utf16,
    preedit: output.preedit,
    preedit_cursor_utf8: cursor8,
    preedit_cursor_utf16: cursor16,
    candidates: output.candidates,
    async_requests: output.async_requests.copy(),
    storage_writes: output.storage_writes.copy(),
  }
}

///|
fn style_to_string(style : @ime.PreeditStyle) -> String {
  match style {
    @ime.PreeditStyle::Default => "default"
    @ime.PreeditStyle::None => "none"
    @ime.PreeditStyle::Underline => "underline"
    @ime.PreeditStyle::Active => "active"
    @ime.PreeditStyle::Inactive => "inactive"
    @ime.PreeditStyle::Highlight => "highlight"
    @ime.PreeditStyle::Selection => "selection"
    @ime.PreeditStyle::Incorrect => "incorrect"
  }
}

///|
fn style_from_string(text : String) -> @ime.PreeditStyle {
  match text {
    "none" => @ime.PreeditStyle::None
    "underline" => @ime.PreeditStyle::Underline
    "active" => @ime.PreeditStyle::Active
    "inactive" => @ime.PreeditStyle::Inactive
    "highlight" => @ime.PreeditStyle::Highlight
    "selection" => @ime.PreeditStyle::Selection
    "incorrect" => @ime.PreeditStyle::Incorrect
    _ => @ime.PreeditStyle::Default
  }
}

///|
fn preedit_to_json(preedit : @ime.Preedit?) -> @json.Json {
  match preedit {
    None => @json.Json::null()
    Some(p) => {
      let segments : Array[@json.Json] = []
      for seg in p.segments {
        segments.push(
          @json.Json::object({
            "text": @json.Json::string(seg.text),
            "style": @json.Json::string(style_to_string(seg.style)),
          }),
        )
      }
      @json.Json::object({
        "plain_text": @json.Json::string(p.plain_text()),
        "cursor_char": @json.Json::number(p.cursor_char.to_double()),
        "cursor_utf8": @json.Json::number(p.cursor_utf8().to_double()),
        "cursor_utf16": @json.Json::number(p.cursor_utf16().to_double()),
        "segments": @json.Json::array(segments),
      })
    }
  }
}

///|
fn preedit_from_json(json : @json.Json) -> @ime.Preedit? {
  match json {
    @json.Json::Null => None
    @json.Json::Object(map) => {
      let segments : Array[@ime.PreeditSegment] = []
      match map.get("segments") {
        Some(@json.Json::Array(items)) =>
          for item in items {
            match item {
              @json.Json::Object(seg_map) => {
                let text = match seg_map.get("text") {
                  Some(@json.Json::String(s)) => Some(s)
                  _ => None
                }
                match text {
                  Some(t) => {
                    let style = match seg_map.get("style") {
                      Some(@json.Json::String(s)) => style_from_string(s)
                      _ => @ime.PreeditStyle::Default
                    }
                    segments.push({ text: t, style, })
                  }
                  None => ()
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
      let cursor = int_field(map, "cursor_char")
      Some(@ime.Preedit::new(segments, cursor_char=cursor))
    }
    _ => None
  }
}

///|
fn int_field(map : Map[String, @json.Json], key : String) -> Int32 {
  match map.get(key) {
    Some(@json.Json::Number(n, ..)) => {
      let value : Int32 = n.to_int()
      value
    }
    Some(@json.Json::String(s)) => parse_int_opt(s).unwrap_or(0)
    _ => 0
  }
}

///|
fn opt_int_field(map : Map[String, @json.Json], key : String) -> Int32? {
  match map.get(key) {
    Some(@json.Json::Number(n, ..)) => {
      let value : Int32 = n.to_int()
      Some(value)
    }
    Some(@json.Json::String(s)) => parse_int_opt(s)
    _ => None
  }
}

///|
fn bool_field(
  map : Map[String, @json.Json],
  key : String,
  default : Bool,
) -> Bool {
  match map.get(key) {
    Some(@json.Json::True) => true
    Some(@json.Json::False) => false
    _ => default
  }
}

///|
fn string_field(map : Map[String, @json.Json], key : String) -> String? {
  match map.get(key) {
    Some(@json.Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn parse_int_opt(text : String) -> Int32? {
  let chars = text.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut i = 0
  let mut negative = false
  if chars[0] == '-' {
    negative = true
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  if i >= chars.length() {
    return None
  }
  let mut value = 0
  while i < chars.length() {
    let cp = chars[i].to_int()
    if cp < 48 || cp > 57 {
      return None
    }
    value = value * 10 + (cp - 48)
    i = i + 1
  }
  if negative {
    Some(-value)
  } else {
    Some(value)
  }
}

///|
fn parse_uint64_opt(text : String) -> UInt64? {
  let chars = text.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut value = 0UL
  for c in chars {
    let cp = c.to_int()
    if cp < 48 || cp > 57 {
      return None
    }
    value = value * 10UL + (cp - 48).to_uint64()
  }
  Some(value)
}

///|
fn uint64_field(map : Map[String, @json.Json], key : String) -> UInt64 {
  match map.get(key) {
    Some(@json.Json::String(s)) => parse_uint64_opt(s).unwrap_or(0UL)
    Some(@json.Json::Number(n, ..)) => {
      let value : UInt64 = n.to_uint64()
      value
    }
    _ => 0UL
  }
}

///|
fn candidates_to_json(list : @ime.CandidateList?) -> @json.Json {
  match list {
    None => @json.Json::null()
    Some(c) => {
      let items : Array[@json.Json] = []
      for item in c.items {
        let obj : Map[String, @json.Json] = Map([])
        obj.set("text", @json.Json::string(item.text))
        obj.set("id", @json.Json::number(item.id.to_double()))
        match item.label {
          Some(label) => obj.set("label", @json.Json::string(label))
          None => ()
        }
        match item.annotation {
          Some(annotation) =>
            obj.set("annotation", @json.Json::string(annotation))
          None => ()
        }
        items.push(@json.Json::object(obj))
      }
      @json.Json::object({
        "items": @json.Json::array(items),
        "selected": @json.Json::number(c.selected.to_double()),
        "page_size": @json.Json::number(c.page_size.to_double()),
        "visible": @json.Json::boolean(c.visible),
      })
    }
  }
}

///|
fn candidates_from_json(json : @json.Json) -> @ime.CandidateList? {
  match json {
    @json.Json::Null => None
    @json.Json::Object(map) => {
      let items : Array[@ime.Candidate] = []
      match map.get("items") {
        Some(@json.Json::Array(arr)) =>
          for entry in arr {
            match entry {
              @json.Json::Object(item_map) => {
                let text = string_field(item_map, "text").unwrap_or("")
                items.push({
                  text,
                  label: string_field(item_map, "label"),
                  annotation: string_field(item_map, "annotation"),
                  id: int_field(item_map, "id"),
                })
              }
              _ => ()
            }
          }
        _ => ()
      }
      let selected = int_field(map, "selected")
      let page_size = {
        let size = int_field(map, "page_size")
        if size <= 0 {
          9
        } else {
          size
        }
      }
      let visible = bool_field(map, "visible", true)
      Some(@ime.CandidateList::new(items, selected~, page_size~, visible~))
    }
    _ => None
  }
}

///|
fn requests_to_json(requests : Array[@ime.AsyncRequest]) -> @json.Json {
  let out : Array[@json.Json] = []
  for req in requests {
    out.push(
      @json.Json::object({
        "id": @json.Json::string(req.ticket.id.to_string()),
        "generation": @json.Json::string(req.ticket.generation.to_string()),
        "tag": @json.Json::string(req.ticket.tag),
        "request_tag": @json.Json::string(req.tag),
        "payload": @json.Json::string(req.payload),
      }),
    )
  }
  @json.Json::array(out)
}

///|
fn requests_from_json(json : @json.Json) -> Array[@ime.AsyncRequest] {
  let out : Array[@ime.AsyncRequest] = []
  match json {
    @json.Json::Array(items) =>
      for item in items {
        match item {
          @json.Json::Object(map) => {
            let id = uint64_field(map, "id")
            let generation = uint64_field(map, "generation")
            let ticket_tag = string_field(map, "tag").unwrap_or("")
            let tag = string_field(map, "request_tag").unwrap_or(ticket_tag)
            let payload = string_field(map, "payload").unwrap_or("")
            let ticket = @ime.AsyncTicket::new(id, generation, ticket_tag)
            out.push({ ticket, tag, payload, })
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// Encode persisted state writes as `[{"key": "...", "data_b64": "..."}]`.
fn storage_writes_to_json(
  writes : Array[@ime.StorageWrite],
) -> @json.Json {
  let out : Array[@json.Json] = []
  for write in writes {
    out.push(
      @json.Json::object({
        "key": @json.Json::string(write.key),
        "data_b64": @json.Json::string(@encoding.bytes_to_base64(write.data)),
      }),
    )
  }
  @json.Json::array(out)
}

///|
/// Parse persisted state writes. Entries with a missing key, missing/invalid
/// Base64 data are skipped; a missing or non-array field yields an empty list.
fn storage_writes_from_json(json : @json.Json) -> Array[@ime.StorageWrite] {
  let out : Array[@ime.StorageWrite] = []
  match json {
    @json.Json::Array(items) =>
      for item in items {
        match item {
          @json.Json::Object(map) =>
            match (string_field(map, "key"), string_field(map, "data_b64")) {
              (Some(key), Some(b64)) =>
                match @encoding.base64_to_bytes(b64) {
                  Some(data) => out.push({ key, data })
                  None => ()
                }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
pub fn TurnPatch::to_json(self : TurnPatch) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj.set("consumed", @json.Json::boolean(self.consumed))
  match self.commit_text {
    Some(text) => obj.set("commit_text", @json.Json::string(text))
    None => obj.set("commit_text", @json.Json::null())
  }
  obj.set(
    "delete_before_chars",
    @json.Json::number(self.delete_before_chars.to_double()),
  )
  obj.set(
    "delete_after_chars",
    @json.Json::number(self.delete_after_chars.to_double()),
  )
  obj.set(
    "delete_before_utf8",
    @json.Json::number(self.delete_before_utf8.to_double()),
  )
  obj.set(
    "delete_after_utf8",
    @json.Json::number(self.delete_after_utf8.to_double()),
  )
  obj.set(
    "delete_before_utf16",
    @json.Json::number(self.delete_before_utf16.to_double()),
  )
  obj.set(
    "delete_after_utf16",
    @json.Json::number(self.delete_after_utf16.to_double()),
  )
  obj.set("preedit", preedit_to_json(self.preedit))
  obj.set(
    "preedit_cursor_utf8",
    @json.Json::number(self.preedit_cursor_utf8.to_double()),
  )
  obj.set(
    "preedit_cursor_utf16",
    @json.Json::number(self.preedit_cursor_utf16.to_double()),
  )
  obj.set("candidates", candidates_to_json(self.candidates))
  obj.set("async_requests", requests_to_json(self.async_requests))
  obj.set("storage_writes", storage_writes_to_json(self.storage_writes))
  @json.Json::object(obj)
}

///|
pub fn TurnPatch::to_json_string(self : TurnPatch) -> String {
  self.to_json().stringify()
}

///|
pub fn TurnPatch::from_json(json : @json.Json) -> TurnPatch? {
  match json {
    @json.Json::Object(map) => {
      let consumed = bool_field(map, "consumed", false)
      let commit_text = string_field(map, "commit_text")
      let preedit = match map.get("preedit") {
        Some(value) => preedit_from_json(value)
        None => None
      }
      let candidates = match map.get("candidates") {
        Some(value) => candidates_from_json(value)
        None => None
      }
      let async_requests = match map.get("async_requests") {
        Some(value) => requests_from_json(value)
        None => []
      }
      let storage_writes = match map.get("storage_writes") {
        Some(value) => storage_writes_from_json(value)
        None => []
      }
      let parsed : TurnPatch = {
        consumed,
        commit_text,
        delete_before_chars: int_field(map, "delete_before_chars"),
        delete_after_chars: int_field(map, "delete_after_chars"),
        delete_before_utf8: int_field(map, "delete_before_utf8"),
        delete_after_utf8: int_field(map, "delete_after_utf8"),
        delete_before_utf16: int_field(map, "delete_before_utf16"),
        delete_after_utf16: int_field(map, "delete_after_utf16"),
        preedit,
        preedit_cursor_utf8: opt_int_field(map, "preedit_cursor_utf8").unwrap_or(
          0,
        ),
        preedit_cursor_utf16: opt_int_field(map, "preedit_cursor_utf16").unwrap_or(
          0,
        ),
        candidates,
        async_requests,
        storage_writes,
      }
      Some(parsed)
    }
    _ => None
  }
}

///|
pub fn TurnPatch::parse_json(text : String) -> TurnPatch? {
  match (Some(@json.parse(text)) catch { _ => None }) {
    Some(json) => TurnPatch::from_json(json)
    None => None
  }
}
