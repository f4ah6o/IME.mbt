///|
/// Result of running one declarative scenario.
#derive(Eq, Debug)
pub(all) struct ScenarioReport {
  name : String
  passed : Bool
  failures : Array[String]
  steps_run : Int32
}

///|
pub fn ScenarioReport::failed(
  name : String,
  message : String,
) -> ScenarioReport {
  { name, passed: false, failures: [message], steps_run: 0, }
}

///|
pub fn ScenarioReport::summary(self : ScenarioReport) -> String {
  if self.passed {
    "PASS \{self.name} (\{self.steps_run} steps)"
  } else {
    "FAIL \{self.name} (\{self.steps_run} steps): \{self.failures.join("; ")}"
  }
}

///|
fn sc_string(map : Map[String, @json.Json], key : String) -> String? {
  match map.get(key) {
    Some(@json.Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn sc_int(map : Map[String, @json.Json], key : String) -> Int32? {
  match map.get(key) {
    Some(@json.Json::Number(n, ..)) => {
      let value : Int32 = n.to_int()
      Some(value)
    }
    Some(@json.Json::String(s)) => sc_parse_int(s)
    _ => None
  }
}

///|
fn sc_parse_int(text : String) -> Int32? {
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
fn sc_bool(map : Map[String, @json.Json], key : String) -> Bool? {
  match map.get(key) {
    Some(@json.Json::True) => Some(true)
    Some(@json.Json::False) => Some(false)
    _ => None
  }
}

///|
fn sc_base_key(token : String) -> @ime.Key? {
  match token.to_lower() {
    "space" => Some(@ime.Key::Space)
    "enter" | "return" => Some(@ime.Key::Enter)
    "backspace" | "bs" => Some(@ime.Key::Backspace)
    "delete" | "del" => Some(@ime.Key::Delete)
    "escape" | "esc" => Some(@ime.Key::Escape)
    "tab" => Some(@ime.Key::Tab)
    "left" => Some(@ime.Key::Left)
    "right" => Some(@ime.Key::Right)
    "up" => Some(@ime.Key::Up)
    "down" => Some(@ime.Key::Down)
    "home" => Some(@ime.Key::Home)
    "end" => Some(@ime.Key::End)
    "pageup" => Some(@ime.Key::PageUp)
    "pagedown" => Some(@ime.Key::PageDown)
    "convert" => Some(@ime.Key::Convert)
    "nonconvert" => Some(@ime.Key::NonConvert)
    "kana" => Some(@ime.Key::Kana)
    "eisu" => Some(@ime.Key::Eisu)
    "zenhan" => Some(@ime.Key::ZenHan)
    "f1" => Some(@ime.Key::F(1))
    "f2" => Some(@ime.Key::F(2))
    "f3" => Some(@ime.Key::F(3))
    "f4" => Some(@ime.Key::F(4))
    "f5" => Some(@ime.Key::F(5))
    "f6" => Some(@ime.Key::F(6))
    "f7" => Some(@ime.Key::F(7))
    "f8" => Some(@ime.Key::F(8))
    "f9" => Some(@ime.Key::F(9))
    "f10" => Some(@ime.Key::F(10))
    "f11" => Some(@ime.Key::F(11))
    "f12" => Some(@ime.Key::F(12))
    _ => {
      let chars = token.to_array()
      if chars.length() == 1 {
        Some(@ime.Key::Char(chars[0]))
      } else {
        None
      }
    }
  }
}

///|
/// Canonical modifier name for a chord token, or `None` for unknown tokens.
fn sc_modifier_kind(token : String) -> String? {
  match token.to_lower() {
    "shift" => Some("shift")
    "ctrl" | "control" => Some("ctrl")
    "alt" | "option" => Some("alt")
    "super" | "cmd" | "meta" => Some("super")
    _ => None
  }
}

///|
/// Parse a scenario key name. A key is an optional case-insensitive modifier
/// chord separated by `+` (`Shift`, `Ctrl`/`Control`, `Alt`/`Option`,
/// `Super`/`Cmd`/`Meta`, in any order) followed by a named key (`Space`,
/// `Enter`, `Convert`, `F1`..`F12`, ...) or a single character, for example
/// `Shift+Left`, `Shift+Space`, `Ctrl+j` or `Ctrl+Shift+Z`. Named keys become
/// `KeyEvent::new(key, modifiers=mods)`; single characters become
/// `KeyEvent::char(c, modifiers=mods)` where `c` is the character written in
/// the scenario (casing preserved) and the shift state is carried by the
/// modifiers. Unknown tokens return `None`.
pub fn parse_scenario_key(name : String) -> @ime.KeyEvent? {
  if name == "" {
    return None
  }
  let parts : Array[String] = []
  for part in name.split("+") {
    parts.push(part.to_owned())
  }
  if parts.length() == 0 {
    return None
  }
  let mut mods = @ime.Modifiers::none()
  let mut i = 0
  while i < parts.length() - 1 {
    match sc_modifier_kind(parts[i]) {
      Some("shift") => mods = mods.with_shift(true)
      Some("ctrl") => mods = mods.with_ctrl(true)
      Some("alt") => mods = mods.with_alt(true)
      Some("super") => mods = mods.with_super(true)
      _ => return None
    }
    i = i + 1
  }
  let base = parts[parts.length() - 1]
  if base == "" {
    return None
  }
  match sc_base_key(base) {
    Some(@ime.Key::Char(c)) => Some(@ime.KeyEvent::char(c, modifiers=mods))
    Some(key) => Some(@ime.KeyEvent::new(key, modifiers=mods))
    None => None
  }
}

///|
fn sc_candidate_texts(list : @ime.CandidateList) -> Array[String] {
  let out : Array[String] = []
  for item in list.items {
    out.push(item.text)
  }
  out
}

///|
/// Style name for scenario expectations, matching `protocol`'s `style_to_string`.
fn sc_style_to_string(style : @ime.PreeditStyle) -> String {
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
fn[M] sc_check_expect(
  host : HeadlessHost[M],
  expect : Map[String, @json.Json],
  step_no : Int32,
  failures : Array[String],
) -> Unit {
  let prefix = "step \{step_no + 1} (expect): "
  match sc_string(expect, "buffer") {
    Some(expected) => {
      let actual = host.buffer()
      if actual != expected {
        failures.push(
          prefix + "buffer expected \"\{expected}\", got \"\{actual}\"",
        )
      }
    }
    None => ()
  }
  match sc_int(expect, "cursor") {
    Some(expected) => {
      let actual = host.cursor_char()
      if actual != expected {
        failures.push(prefix + "cursor expected \{expected}, got \{actual}")
      }
    }
    None => ()
  }
  match expect.get("preedit") {
    Some(@json.Json::Null) =>
      match host.preedit() {
        Some(p) =>
          failures.push(
            prefix + "preedit expected none, got \"\{p.plain_text()}\"",
          )
        None => ()
      }
    Some(@json.Json::String(expected)) =>
      match host.preedit() {
        Some(p) => {
          let actual = p.plain_text()
          if actual != expected {
            failures.push(
              prefix + "preedit expected \"\{expected}\", got \"\{actual}\"",
            )
          }
        }
        None =>
          failures.push(prefix + "preedit expected \"\{expected}\", got none")
      }
    Some(@json.Json::Object(pmap)) =>
      match sc_string(pmap, "text") {
        Some(expected) =>
          match host.preedit() {
            Some(p) => {
              let actual = p.plain_text()
              if actual != expected {
                failures.push(
                  prefix + "preedit expected \"\{expected}\", got \"\{actual}\"",
                )
              }
            }
            None =>
              failures.push(
                prefix + "preedit expected \"\{expected}\", got none",
              )
          }
        None => failures.push(prefix + "preedit object requires text")
      }
    _ => ()
  }
  match sc_int(expect, "preedit_cursor") {
    Some(expected) =>
      match host.preedit() {
        Some(p) =>
          if p.cursor_char != expected {
            failures.push(
              prefix +
              "preedit cursor expected \{expected}, got \{p.cursor_char}",
            )
          }
        None =>
          failures.push(
            prefix + "preedit cursor expected \{expected}, got no preedit",
          )
      }
    None => ()
  }
  match expect.get("segments") {
    Some(@json.Json::Array(items)) => {
      let expected : Array[(String, String)] = []
      let mut valid = true
      let mut i = 0
      while i < items.length() {
        match items[i] {
          @json.Json::Object(smap) =>
            match (sc_string(smap, "text"), sc_string(smap, "style")) {
              (Some(text), Some(style)) => expected.push((text, style))
              (None, _) => {
                failures.push(prefix + "segments[\{i}] requires 'text'")
                valid = false
              }
              (_, None) => {
                failures.push(prefix + "segments[\{i}] requires 'style'")
                valid = false
              }
            }
          _ => {
            failures.push(prefix + "segments[\{i}] must be an object")
            valid = false
          }
        }
        i = i + 1
      }
      if valid {
        match host.preedit() {
          None =>
            failures.push(
              prefix +
              "segments expected \{expected.length()} segment(s), got no preedit",
            )
          Some(p) => {
            let actual = p.segments
            if actual.length() != expected.length() {
              failures.push(
                prefix +
                "segments count expected \{expected.length()}, got \{actual.length()}",
              )
            } else {
              let mut j = 0
              while j < expected.length() {
                let (expected_text, expected_style) = expected[j]
                let segment = actual[j]
                if segment.text != expected_text {
                  failures.push(
                    prefix +
                    "segments[\{j}] text expected \"\{expected_text}\", got \"\{segment.text}\"",
                  )
                }
                let actual_style = sc_style_to_string(segment.style)
                if actual_style != expected_style {
                  failures.push(
                    prefix +
                    "segments[\{j}] style expected \"\{expected_style}\", got \"\{actual_style}\"",
                  )
                }
                j = j + 1
              }
            }
          }
        }
      }
    }
    _ => ()
  }
  match expect.get("candidates") {
    Some(@json.Json::Null) =>
      match host.candidates() {
        Some(list) =>
          if list.visible && list.items.length() > 0 {
            failures.push(
              prefix +
              "candidates expected none, got [\{sc_candidate_texts(list).join(", ")}]",
            )
          }
        None => ()
      }
    Some(@json.Json::Array(items)) => {
      let expected : Array[String] = []
      for item in items {
        match item {
          @json.Json::String(s) => expected.push(s)
          _ => failures.push(prefix + "candidates entries must be strings")
        }
      }
      match host.candidates() {
        Some(list) => {
          let actual = sc_candidate_texts(list)
          if actual != expected {
            failures.push(
              prefix +
              "candidates expected [\{expected.join(", ")}], got [\{actual.join(", ")}]",
            )
          }
        }
        None =>
          failures.push(
            prefix + "candidates expected [\{expected.join(", ")}], got none",
          )
      }
    }
    _ => ()
  }
  match sc_int(expect, "selected") {
    Some(expected) =>
      match host.candidates() {
        Some(list) =>
          if list.selected != expected {
            failures.push(
              prefix + "selected expected \{expected}, got \{list.selected}",
            )
          }
        None =>
          failures.push(
            prefix + "selected expected \{expected}, got no candidates",
          )
      }
    None => ()
  }
  match sc_string(expect, "page") {
    Some(expected) =>
      match host.candidates() {
        Some(list) => {
          let actual = list.page_indicator()
          if actual != expected {
            failures.push(
              prefix + "page expected \"\{expected}\", got \"\{actual}\"",
            )
          }
        }
        None =>
          failures.push(
            prefix + "page expected \"\{expected}\", got no candidates",
          )
      }
    None => ()
  }
  match sc_int(expect, "pending") {
    Some(expected) => {
      let actual = host.tickets().length()
      if actual != expected {
        failures.push(
          prefix + "pending async tickets expected \{expected}, got \{actual}",
        )
      }
    }
    None => ()
  }
  match sc_int(expect, "patches") {
    Some(expected) => {
      let actual = host.patch_log().length()
      if actual != expected {
        failures.push(
          prefix + "patch count expected \{expected}, got \{actual}",
        )
      }
    }
    None => ()
  }
  match sc_bool(expect, "consumed") {
    Some(expected) =>
      match host.last_patch() {
        Some(patch) =>
          if patch.consumed != expected {
            failures.push(
              prefix + "consumed expected \{expected}, got \{patch.consumed}",
            )
          }
        None => failures.push(prefix + "consumed: no patch recorded")
      }
    None => ()
  }
  match expect.get("last_commit") {
    Some(@json.Json::Null) =>
      match host.last_patch() {
        Some(patch) =>
          match patch.commit_text {
            Some(text) =>
              failures.push(
                prefix + "last commit expected none, got \"\{text}\"",
              )
            None => ()
          }
        None => ()
      }
    Some(@json.Json::String(expected)) =>
      match host.last_patch() {
        Some(patch) =>
          match patch.commit_text {
            Some(text) =>
              if text != expected {
                failures.push(
                  prefix +
                  "last commit expected \"\{expected}\", got \"\{text}\"",
                )
              }
            None =>
              failures.push(
                prefix + "last commit expected \"\{expected}\", got none",
              )
          }
        None => failures.push(prefix + "last commit: no patch recorded")
      }
    _ => ()
  }
}

///|
/// Run a declarative JSON scenario against an in-memory host.
///
/// Schema (all fields except `steps` are optional):
/// ```json
/// {
///   "name": "basic",
///   "initial_buffer": "",
///   "initial_cursor": 0,
///   "steps": [
///     {"type": "ascii", "text": "konnichiha"},
///     {"type": "key", "key": "Space"},
///     {"type": "expect", "preedit": "こんにちは", "candidates": ["..."]},
///     {"type": "async", "ticket_index": -1, "payload": "候補A|候補B"},
///     {"type": "cursor_rect", "x": 0, "y": 0, "width": 8, "height": 20},
///     {"type": "set_buffer", "text": "abc", "cursor": 3},
///     {"type": "reset"},
///     {"type": "restart_session"},
///     {"type": "expect", "buffer": "...", "preedit": null, "cursor": 3}
///   ]
/// }
/// ```
/// `preedit` is `null` when no preedit should be active and a string for the
/// plain-text match. `candidates` is `null` or an array of candidate texts.
/// `segments` is an array of `{"text": "...", "style": "..."}` entries
/// compared in order against the preedit segments. `restart_session` creates a
/// fresh engine from `make_engine`, carries over the host's persisted storage,
/// keeps the committed client buffer/cursor (preedit and candidates are
/// dropped), loads persisted state and continues on the new host.
pub fn[M : @ime.InputMethod] run_scenario_json(
  json : String,
  make_engine : () -> M,
) -> ScenarioReport {
  match (Some(@json.parse(json)) catch { _ => None }) {
    Some(@json.Json::Object(root)) => {
      let name = sc_string(root, "name").unwrap_or("unnamed")
      let steps = match root.get("steps") {
        Some(@json.Json::Array(items)) => items
        _ =>
          return ScenarioReport::failed(
            name, "scenario requires a 'steps' array",
          )
      }
      if steps.length() == 0 {
        return ScenarioReport::failed(name, "scenario has no steps")
      }
      let mut host = HeadlessHost::new(make_engine())
      match sc_string(root, "initial_buffer") {
        Some(text) =>
          match sc_int(root, "initial_cursor") {
            Some(c) => host.set_buffer(text, cursor=c)
            None => host.set_buffer(text)
          }
        None => ()
      }
      let failures : Array[String] = []
      let mut steps_run = 0
      let mut si = 0
      while si < steps.length() {
        steps_run = si + 1
        match steps[si] {
          @json.Json::Object(step) => {
            let kind = sc_string(step, "type").unwrap_or("")
            match kind {
              "ascii" =>
                match sc_string(step, "text") {
                  Some(text) => host.type_ascii(text)
                  None =>
                    failures.push("step \{si + 1} (ascii): requires 'text'")
                }
              "key" =>
                match sc_string(step, "key") {
                  Some(key_name) =>
                    match parse_scenario_key(key_name) {
                      Some(event) => host.press_key_event(event)
                      None =>
                        failures.push(
                          "step \{si + 1} (key): unknown key '\{key_name}'",
                        )
                    }
                  None => failures.push("step \{si + 1} (key): requires 'key'")
                }
              "async" => {
                let payload = sc_string(step, "payload").unwrap_or("")
                let idx = sc_int(step, "ticket_index").unwrap_or(-1)
                match host.deliver_async_at(idx, payload) {
                  Some(_) => ()
                  None =>
                    failures.push(
                      "step \{si + 1} (async): no pending ticket at index \{idx}",
                    )
                }
              }
              "cursor_rect" =>
                host.set_cursor_rect(
                  sc_int(step, "x").unwrap_or(0),
                  sc_int(step, "y").unwrap_or(0),
                  sc_int(step, "width").unwrap_or(8),
                  sc_int(step, "height").unwrap_or(20),
                )
              "set_buffer" =>
                match sc_string(step, "text") {
                  Some(text) =>
                    match sc_int(step, "cursor") {
                      Some(c) => host.set_buffer(text, cursor=c)
                      None => host.set_buffer(text)
                    }
                  None =>
                    failures.push(
                      "step \{si + 1} (set_buffer): requires 'text'",
                    )
                }
              "reset" => {
                host.session().reset()
                host.apply_last_output()
              }
              "restart_session" => {
                let saved_buffer = host.buffer()
                let saved_cursor = host.cursor_char()
                let carried = host.storage()
                host = HeadlessHost::new_with_storage(make_engine(), carried)
                host.set_buffer(saved_buffer, cursor=saved_cursor)
              }
              "expect" => sc_check_expect(host, step, si, failures)
              _ => failures.push("step \{si + 1}: unknown step type '\{kind}'")
            }
          }
          _ => failures.push("step \{si + 1}: step must be an object")
        }
        si = si + 1
      }
      { name, passed: failures.length() == 0, failures, steps_run, }
    }
    Some(_) =>
      ScenarioReport::failed("unknown", "scenario root must be a JSON object")
    None => ScenarioReport::failed("unknown", "invalid scenario JSON")
  }
}
