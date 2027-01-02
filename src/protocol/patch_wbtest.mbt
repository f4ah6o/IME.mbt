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

///|
test "turn patch roundtrips storage writes including binary data" {
  let session = @ime.Session::new({ text: "", })
  ignore(session.handle_key(@ime.KeyEvent::char('a')))
  let output = session.last_output().unwrap()
  let binary = b"\x00\x01\xff\xfe\x80\x7f"
  let writes : Array[@ime.StorageWrite] = [
    { key: "history", data: binary },
    { key: "empty", data: b"" },
    { key: "text", data: b"\xe9\xa4\x85\xe3\x81\xa7\xe3\x81\x99" },
  ]
  let with_writes : @ime.EngineTurnOutput = { ..output, storage_writes: writes }
  let patch = TurnPatch::from_output(with_writes)
  assert_eq(patch.storage_writes.length(), 3)
  let json_text = patch.to_json_string()
  assert_true(json_text.contains("storage_writes"))
  assert_true(json_text.contains("data_b64"))
  let parsed = TurnPatch::parse_json(json_text).unwrap()
  assert_eq(parsed.storage_writes.length(), 3)
  assert_eq(parsed.storage_writes[0].key, "history")
  assert_eq(parsed.storage_writes[0].data, binary)
  assert_eq(parsed.storage_writes[1].key, "empty")
  assert_eq(parsed.storage_writes[1].data, b"")
  assert_eq(parsed.storage_writes[2].key, "text")
  assert_eq(parsed.storage_writes[2].data, b"\xe9\xa4\x85\xe3\x81\xa7\xe3\x81\x99")
  // An empty write list is still serialized explicitly and roundtrips.
  let empty : @ime.EngineTurnOutput = { ..output, storage_writes: [] }
  let empty_patch = TurnPatch::from_output(empty)
  let empty_json = empty_patch.to_json_string()
  assert_true(empty_json.contains("storage_writes"))
  assert_eq(empty_json.contains("data_b64"), false)
  assert_eq(TurnPatch::parse_json(empty_json).unwrap().storage_writes.length(), 0)
  // `TurnPatch::empty` and `from_json` both tolerate the field being absent.
  assert_eq(TurnPatch::empty().storage_writes.length(), 0)
}

///|
test "old turn patch JSON without storage_writes parses as empty" {
  let old_json = "{\"consumed\":true,\"commit_text\":\"x\",\"delete_before_chars\":1,\"preedit\":null,\"candidates\":null,\"async_requests\":[]}"
  let parsed = TurnPatch::parse_json(old_json).unwrap()
  assert_true(parsed.consumed)
  assert_eq(parsed.commit_text, Some("x"))
  assert_eq(parsed.delete_before_chars, 1)
  assert_true(parsed.preedit is None)
  assert_eq(parsed.storage_writes.length(), 0)
  // Non-array or malformed entries degrade gracefully instead of failing.
  let weird = "{\"consumed\":false,\"storage_writes\":{\"key\":\"a\"}}"
  assert_eq(TurnPatch::parse_json(weird).unwrap().storage_writes.length(), 0)
  let bad_entry = "{\"consumed\":false,\"storage_writes\":[{\"key\":\"a\",\"data_b64\":\"!!!\"},{\"key\":\"b\"},{\"data_b64\":\"AA==\"},{\"key\":\"c\",\"data_b64\":\"AA==\"}]}"
  let parsed_bad = TurnPatch::parse_json(bad_entry).unwrap()
  assert_eq(parsed_bad.storage_writes.length(), 1)
  assert_eq(parsed_bad.storage_writes[0].key, "c")
  assert_eq(parsed_bad.storage_writes[0].data, b"\x00")
}
