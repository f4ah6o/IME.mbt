///|
struct EchoIme {}

///|
impl @ime.InputMethod for EchoIme with name(_self) {
  "echo"
}

///|
impl @ime.InputMethod for EchoIme with on_key(_self, event, ctx) {
  match event.code {
    @ime.KeyCode::Char(c) => {
      let sb = StringBuilder()
      sb.write_string(ctx.preedit.text)
      sb.write_char(c)
      @ime.TurnPatch::set_preedit(@ime.Preedit::plain(sb.to_string()))
    }
    @ime.KeyCode::Enter => @ime.TurnPatch::commit(ctx.preedit.text)
    _ => @ime.TurnPatch::noop()
  }
}

///|
impl @ime.InputMethod for EchoIme with on_reset(_self, _ctx) {
  @ime.TurnPatch::clear_all()
}

///|
impl @ime.InputMethod for EchoIme with on_focus_in(_self, _ctx) {
  @ime.TurnPatch::noop()
}

///|
impl @ime.InputMethod for EchoIme with on_focus_out(_self, _ctx) {
  @ime.TurnPatch::clear_all()
}

///|
impl @ime.InputMethod for EchoIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}

///|
test "headless: JSON scenario runner executes type, key, and assertions" {
  let host = @headless.HeadlessHost::new(EchoIme::{})
  let scenario =
    #|[
    #|  {"op": "type", "value": "hello"},
    #|  {"op": "assert_preedit", "value": "hello"},
    #|  {"op": "key", "value": "Enter"},
    #|  {"op": "assert_text", "value": "hello"},
    #|  {"op": "assert_preedit", "value": ""}
    #|]
  let report = @headless.run_scenario_json(host, scenario)
  assert_true(report.is_ok())
  assert_eq(report.total, 5)
  assert_eq(report.passed, 5)
}
