///|
struct PatchTestIME {
  mut text : String
}

///|
impl @ime.InputMethod for PatchTestIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      self.text = self.text + String::from_array([c])
      cx.set_preedit(self.text)
      @ime.KeyAction::Consumed
    }
    @ime.Key::Space => {
      cx.show_candidates(["候補1", "候補2"], selected=1)
      ignore(cx.request_async("llm", "payload"))
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      cx.commit(self.text)
      self.text = ""
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

///|
test "turn patch from output computes utf8 and utf16 cursors" {
  let session = @ime.Session::new({ text: "", })
  ignore(session.handle_key(@ime.KeyEvent::char('a')))
  ignore(session.handle_key(@ime.KeyEvent::char('\u{1F600}')))
  let output = session.last_output().unwrap()
  let patch = TurnPatch::from_output(output)
  assert_true(patch.consumed)
  assert_eq(patch.preedit_cursor_utf8, 5)
  assert_eq(patch.preedit_cursor_utf16, 3)
  assert_eq(patch.preedit.unwrap().plain_text(), "a\u{1F600}")
  let json_text = patch.to_json_string()
  let parsed = TurnPatch::parse_json(json_text).unwrap()
  assert_eq(parsed.preedit.unwrap().plain_text(), "a\u{1F600}")
  assert_eq(parsed.preedit_cursor_utf8, 5)
  assert_eq(parsed.preedit_cursor_utf16, 3)
  assert_eq(parsed.consumed, true)
}

///|
test "turn patch roundtrips candidates and async tickets" {
  let session = @ime.Session::new({ text: "", })
  ignore(session.handle_key(@ime.KeyEvent::char('x')))
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let output = session.last_output().unwrap()
  let patch = TurnPatch::from_output(output)
  assert_eq(patch.candidates.unwrap().selected, 1)
  assert_eq(patch.async_requests.length(), 1)
  let big_ticket = @ime.AsyncTicket::new(18446744073709551615UL, 42UL, "tag")
  let big : @ime.AsyncRequest = {
    ticket: big_ticket,
    tag: "tag",
    payload: "payload",
  }
  let patch2 : TurnPatch = { ..patch, async_requests: [big], }
  let parsed = TurnPatch::parse_json(patch2.to_json_string()).unwrap()
  assert_eq(parsed.async_requests.length(), 1)
  assert_eq(parsed.async_requests[0].ticket.id, 18446744073709551615UL)
  assert_eq(parsed.async_requests[0].ticket.generation, 42UL)
  assert_eq(parsed.async_requests[0].payload, "payload")
  assert_eq(parsed.candidates.unwrap().items[0].text, "候補1")
  assert_eq(parsed.candidates.unwrap().page_size, 9)
  assert_true(parsed.candidates.unwrap().visible)
}

///|
test "turn patch roundtrips commit text and deletion offsets" {
  let session = @ime.Session::new({ text: "", })
  ignore(session.handle_key(@ime.KeyEvent::char('z')))
  let output = session.last_output().unwrap()
  let with_delete : @ime.EngineTurnOutput = {
    ..output,
    delete_before_chars: 2,
    delete_before_utf8: 6,
    delete_before_utf16: 2,
    delete_after_chars: 1,
    delete_after_utf8: 3,
    delete_after_utf16: 1,
  }
  let patch = TurnPatch::from_output(with_delete)
  let parsed = TurnPatch::parse_json(patch.to_json_string()).unwrap()
  assert_eq(parsed.delete_before_utf8, 6)
  assert_eq(parsed.delete_before_utf16, 2)
  assert_eq(parsed.delete_after_utf8, 3)
  assert_eq(parsed.delete_after_utf16, 1)
  assert_eq(parsed.commit_text, None)
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Enter)))
  let committed = TurnPatch::from_output(session.last_output().unwrap())
  let commit_parsed = TurnPatch::parse_json(committed.to_json_string()).unwrap()
  assert_eq(commit_parsed.commit_text, Some("z"))
  assert_true(commit_parsed.preedit is None)
  assert_true(commit_parsed.candidates is None)
  assert_true(TurnPatch::parse_json("not json") is None)
}
