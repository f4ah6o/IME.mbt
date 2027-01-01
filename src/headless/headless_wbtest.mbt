///|
struct HeadlessTestIME {
  mut text : String
}

///|
fn HeadlessTestIME::new() -> HeadlessTestIME {
  { text: "", }
}

///|
impl @ime.InputMethod for HeadlessTestIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      self.text = self.text + String::from_array([c])
      cx.set_preedit(self.text)
      @ime.KeyAction::Consumed
    }
    @ime.Key::Space => {
      if self.text != "" {
        cx.show_candidates(["候補A", "候補B"], selected=0)
        ignore(cx.request_async("test_tag", self.text))
      }
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      cx.commit(self.text)
      self.text = ""
      @ime.KeyAction::Consumed
    }
    @ime.Key::Escape => {
      self.text = ""
      cx.cancel()
      @ime.KeyAction::Consumed
    }
    @ime.Key::Backspace => {
      if self.text != "" {
        let chars = self.text.to_array()
        let _ = chars.pop()
        self.text = String::from_array(chars)
        if self.text == "" {
          cx.clear_preedit()
        } else {
          cx.set_preedit(self.text)
        }
      } else {
        cx.delete_surrounding(1, 0)
      }
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

///|
impl @ime.InputMethod for HeadlessTestIME with fn on_async_result(
  self,
  result,
  cx,
) {
  if result.is_stale {
    return
  }
  if result.payload != "" {
    self.text = result.payload
    cx.set_preedit(result.payload)
    cx.show_candidates([result.payload + "1", result.payload + "2"], selected=1)
  }
}

///|
test "headless host types converts commits and records patches" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  assert_eq(host.patch_log().length(), 1)
  host.type_ascii("ab")
  assert_eq(host.buffer(), "")
  assert_eq(host.cursor_char(), 0)
  assert_eq(host.preedit().unwrap().plain_text(), "ab")
  assert_eq(host.client().preedit().unwrap().plain_text(), "ab")
  host.press_key(@ime.Key::Space)
  assert_eq(host.candidates().unwrap().items.length(), 2)
  assert_eq(host.tickets().length(), 1)
  assert_eq(host.last_patch().unwrap().consumed, true)
  assert_eq(host.last_patch().unwrap().async_requests.length(), 1)
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "ab")
  assert_eq(host.cursor_char(), 2)
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  let patches = host.patch_log()
  assert_eq(patches.length(), 5)
  assert_eq(patches[4].commit_text, Some("ab"))
}

///|
test "headless host applies delete_surrounding to the virtual field" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  host.set_buffer("abc", cursor=3)
  host.press_key(@ime.Key::Backspace)
  assert_eq(host.buffer(), "ab")
  assert_eq(host.cursor_char(), 2)
  assert_eq(host.last_patch().unwrap().delete_before_chars, 1)
  assert_eq(host.last_patch().unwrap().delete_before_utf8, 1)
  // Emoji deletion must report 4 UTF-8 bytes and 2 UTF-16 units.
  host.set_buffer("x\u{1F600}", cursor=2)
  host.press_key(@ime.Key::Backspace)
  assert_eq(host.buffer(), "x")
  assert_eq(host.last_patch().unwrap().delete_before_utf8, 4)
  assert_eq(host.last_patch().unwrap().delete_before_utf16, 2)
}

///|
test "headless host async delivery and generation staleness" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  host.type_ascii("x")
  host.press_key(@ime.Key::Space)
  assert_eq(host.tickets().length(), 1)
  let result = host.deliver_async_at(-1, "AI").unwrap()
  assert_false(result.is_stale)
  assert_eq(host.tickets().length(), 0)
  assert_eq(host.preedit().unwrap().plain_text(), "AI")
  assert_eq(host.candidates().unwrap().selected, 1)
  // Request again, then type more input before the response arrives.
  host.press_key(@ime.Key::Space)
  let old_ticket = host.tickets()[0]
  host.type_ascii("y")
  let stale = host.deliver_async(old_ticket, "OLD")
  assert_true(stale.is_stale)
  assert_eq(host.session().generation() > 0UL, true)
  // Stale response must not overwrite the newer preedit.
  assert_eq(host.preedit().unwrap().plain_text(), "AIy")
  assert_eq(host.tickets().length(), 0)
  // Delivering with no pending ticket returns None.
  assert_true(host.deliver_async_at(-1, "x") is None)
  assert_true(host.session().generation() > 0UL)
  assert_true(!host.session().pending_tickets().contains(old_ticket))
}

///|
test "headless scenario JSON passes and fails with readable diffs" {
  let ok = run_scenario_json(
    "{\"name\":\"ok\",\"steps\":[{\"type\":\"ascii\",\"text\":\"ab\"},{\"type\":\"expect\",\"preedit\":\"ab\",\"buffer\":\"\",\"cursor\":0,\"pending\":0},{\"type\":\"key\",\"key\":\"Space\"},{\"type\":\"expect\",\"candidates\":[\"候補A\",\"候補B\"],\"selected\":0,\"pending\":1},{\"type\":\"async\",\"payload\":\"AI\"},{\"type\":\"expect\",\"preedit\":\"AI\",\"candidates\":[\"AI1\",\"AI2\"],\"selected\":1},{\"type\":\"key\",\"key\":\"Enter\"},{\"type\":\"expect\",\"buffer\":\"AI\",\"cursor\":2,\"preedit\":null,\"candidates\":null}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_true(ok.passed)
  assert_eq(ok.steps_run, 8)
  assert_eq(ok.failures.length(), 0)
  let bad = run_scenario_json(
    "{\"name\":\"bad\",\"steps\":[{\"type\":\"ascii\",\"text\":\"ab\"},{\"type\":\"expect\",\"preedit\":\"zz\",\"buffer\":\"nope\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_false(bad.passed)
  assert_eq(bad.failures.length(), 2)
  assert_true(bad.failures[0].contains("buffer"))
  assert_true(bad.failures[1].contains("preedit"))
  let invalid = run_scenario_json("{", fn() { HeadlessTestIME::new() })
  assert_false(invalid.passed)
  let unknown = run_scenario_json(
    "{\"name\":\"u\",\"steps\":[{\"type\":\"key\",\"key\":\"NotAKey\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_false(unknown.passed)
  assert_true(unknown.failures[0].contains("unknown key"))
}

///|
test "headless scenario supports set_buffer reset and cursor_rect" {
  let report = run_scenario_json(
    "{\"name\":\"misc\",\"initial_buffer\":\"hello\",\"initial_cursor\":5,\"steps\":[{\"type\":\"expect\",\"buffer\":\"hello\",\"cursor\":5},{\"type\":\"cursor_rect\",\"x\":5,\"y\":6,\"width\":7,\"height\":8},{\"type\":\"set_buffer\",\"text\":\"ab\",\"cursor\":1},{\"type\":\"ascii\",\"text\":\"x\"},{\"type\":\"expect\",\"preedit\":\"x\"},{\"type\":\"reset\"},{\"type\":\"expect\",\"preedit\":null,\"buffer\":\"ab\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_true(report.passed)
  assert_eq(report.failures.join("; "), "")
}
