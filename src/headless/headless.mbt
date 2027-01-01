///|
pub struct HeadlessHost[M] {
  ime : M
  manager : @ime.SessionManager
  session_id : UInt64
  field : @client.VirtualTextField
  pending_tickets : Array[@ime.AsyncTicket]
  patch_log : Array[String]
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::new(ime : M) -> HeadlessHost[M] {
  let manager = @ime.SessionManager::new()
  let session_id = manager.create_session()
  let _ = manager.dispatch_focus_in(ime, session_id)
  {
    ime,
    manager,
    session_id,
    field: @client.VirtualTextField::new(),
    pending_tickets: [],
    patch_log: [],
  }
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::send_key(
  self : HeadlessHost[M],
  event : @ime.KeyEvent,
) -> @ime.TurnPatch {
  self.manager.update_surrounding(self.session_id, self.field.surrounding())
  self.manager.update_caret(self.session_id, self.field.caret())
  let patch = self.manager.dispatch_key(self.ime, self.session_id, event)
  @client.apply_turn_patch(self.field, patch)
  match patch.pending_ticket {
    Some(t) => self.pending_tickets.push(t)
    None => ()
  }
  self.patch_log.push(@protocol.turn_patch_to_json(patch))
  patch
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::type_text(
  self : HeadlessHost[M],
  text : String,
) -> Unit {
  for c in text {
    let _ = self.send_key(@ime.KeyEvent::char(c))
  }
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::reset(self : HeadlessHost[M]) -> @ime.TurnPatch {
  let patch = self.manager.dispatch_reset(self.ime, self.session_id)
  @client.apply_turn_patch(self.field, patch)
  self.patch_log.push(@protocol.turn_patch_to_json(patch))
  patch
}

///|
pub fn[M : @ime.InputMethod] HeadlessHost::resolve_async(
  self : HeadlessHost[M],
  ticket : @ime.AsyncTicket,
  patch : @ime.TurnPatch,
) -> @ime.TurnPatch {
  let resp : @ime.AsyncResponse = { ticket, patch }
  let applied = self.manager.dispatch_async_response(self.ime, resp)
  @client.apply_turn_patch(self.field, applied)
  self.patch_log.push(@protocol.turn_patch_to_json(applied))
  applied
}

///|
pub fn[M] HeadlessHost::committed_text(self : HeadlessHost[M]) -> String {
  self.field.text()
}

///|
pub fn[M] HeadlessHost::preedit_text(self : HeadlessHost[M]) -> String {
  self.field.preedit_text()
}

///|
#derive(Debug, Eq)
pub(all) struct ScenarioStepResult {
  index : Int
  op : String
  passed : Bool
  detail : String
}

///|
#derive(Debug, Eq)
pub(all) struct ScenarioReport {
  total : Int
  passed : Int
  failed : Int
  steps : Array[ScenarioStepResult]
}

///|
pub fn ScenarioReport::is_ok(self : ScenarioReport) -> Bool {
  self.failed == 0
}

///|
fn parse_key_name(name : String) -> @ime.KeyEvent {
  match name {
    "Enter" => @ime.KeyEvent::new(@ime.KeyCode::Enter)
    "Escape" => @ime.KeyEvent::new(@ime.KeyCode::Escape)
    "Backspace" => @ime.KeyEvent::new(@ime.KeyCode::Backspace)
    "Tab" => @ime.KeyEvent::new(@ime.KeyCode::Tab)
    "Space" => @ime.KeyEvent::new(@ime.KeyCode::Space, text=Some(" "))
    "Up" => @ime.KeyEvent::new(@ime.KeyCode::Up)
    "Down" => @ime.KeyEvent::new(@ime.KeyCode::Down)
    "Left" => @ime.KeyEvent::new(@ime.KeyCode::Left)
    "Right" => @ime.KeyEvent::new(@ime.KeyCode::Right)
    _ => {
      let mut first : Char? = None
      for c in name {
        first = Some(c)
        break
      }
      match first {
        Some(c) => @ime.KeyEvent::char(c)
        None => @ime.KeyEvent::new(@ime.KeyCode::Unknown(0))
      }
    }
  }
}

///|
/// Runs a JSON scenario against a `HeadlessHost`.
/// Expected JSON format: `[{"op":"type","value":"ka"}, {"op":"key","value":"Enter"}, {"op":"assert_text","value":"か"}]`.
pub fn[M : @ime.InputMethod] run_scenario_json(
  host : HeadlessHost[M],
  json_str : String,
) -> ScenarioReport {
  let steps_res : Array[ScenarioStepResult] = []
  let mut passed = 0
  let mut failed = 0
  let parsed = try Ok(@json.parse(json_str)) catch { e => Err(e) }
  match parsed {
    Err(_) => {
      steps_res.push({
        index: 0,
        op: "parse",
        passed: false,
        detail: "invalid JSON scenario",
      })
      return { total: 1, passed: 0, failed: 1, steps: steps_res }
    }
    Ok(Array(items)) => {
      for i = 0; i < items.length(); i = i + 1 {
        match items[i] {
          Object(obj) => {
            let op = match obj.get("op") {
              Some(String(s)) => s
              _ => ""
            }
            let val = match obj.get("value") {
              Some(String(s)) => s
              _ => ""
            }
            match op {
              "type" => {
                host.type_text(val)
                passed = passed + 1
                steps_res.push({ index: i, op, passed: true, detail: val })
              }
              "key" => {
                let _ = host.send_key(parse_key_name(val))
                passed = passed + 1
                steps_res.push({ index: i, op, passed: true, detail: val })
              }
              "reset" => {
                let _ = host.reset()
                passed = passed + 1
                steps_res.push({ index: i, op, passed: true, detail: "reset" })
              }
              "assert_text" => {
                let actual = host.committed_text()
                if actual == val {
                  passed = passed + 1
                  steps_res.push({ index: i, op, passed: true, detail: actual })
                } else {
                  failed = failed + 1
                  steps_res.push({
                    index: i,
                    op,
                    passed: false,
                    detail: "expected=" + val + " actual=" + actual,
                  })
                }
              }
              "assert_preedit" => {
                let actual = host.preedit_text()
                if actual == val {
                  passed = passed + 1
                  steps_res.push({ index: i, op, passed: true, detail: actual })
                } else {
                  failed = failed + 1
                  steps_res.push({
                    index: i,
                    op,
                    passed: false,
                    detail: "expected=" + val + " actual=" + actual,
                  })
                }
              }
              _ => {
                failed = failed + 1
                steps_res.push({
                  index: i,
                  op,
                  passed: false,
                  detail: "unknown op: " + op,
                })
              }
            }
          }
          _ => {
            failed = failed + 1
            steps_res.push({
              index: i,
              op: "step",
              passed: false,
              detail: "step is not an object",
            })
          }
        }
      }
    }
    Ok(_) => {
      steps_res.push({
        index: 0,
        op: "parse",
        passed: false,
        detail: "scenario root must be a JSON array",
      })
      return { total: 1, passed: 0, failed: 1, steps: steps_res }
    }
  }
  { total: steps_res.length(), passed, failed, steps: steps_res }
}
