///|
fn mime_test_shift(host : @headless.HeadlessHost[MimeIME], key : @ime.Key) -> Unit {
  host.press_key_event(@ime.KeyEvent::new(key, modifiers=@ime.Modifiers::shift()))
}

///|
fn mime_test_expect_forward(
  host : @headless.HeadlessHost[MimeIME],
  event : @ime.KeyEvent,
) -> Unit raise {
  host.press_key_event(event)
  assert_false(host.last_patch().unwrap().consumed)
}

///|
fn mime_test_candidate_texts(
  host : @headless.HeadlessHost[MimeIME],
) -> Array[String] {
  let out : Array[String] = []
  match host.candidates() {
    Some(list) => {
      for item in list.items {
        out.push(item.text)
      }
    }
    None => ()
  }
  out
}

///|
fn mime_test_preedit_text(host : @headless.HeadlessHost[MimeIME]) -> String {
  match host.preedit() {
    Some(p) => p.plain_text()
    None => ""
  }
}

///|
fn mime_test_style_name(style : @ime.PreeditStyle) -> String {
  match style {
    @ime.PreeditStyle::Active => "active"
    @ime.PreeditStyle::Inactive => "inactive"
    @ime.PreeditStyle::Underline => "underline"
    @ime.PreeditStyle::Default => "default"
    @ime.PreeditStyle::None => "none"
    @ime.PreeditStyle::Highlight => "highlight"
    @ime.PreeditStyle::Selection => "selection"
    @ime.PreeditStyle::Incorrect => "incorrect"
  }
}

///|
fn mime_test_segments(
  host : @headless.HeadlessHost[MimeIME],
) -> Array[String] {
  let out : Array[String] = []
  match host.preedit() {
    Some(p) => {
      for segment in p.segments {
        out.push(segment.text + ":" + mime_test_style_name(segment.style))
      }
    }
    None => ()
  }
  out
}

///|
fn mime_test_selected(host : @headless.HeadlessHost[MimeIME]) -> Int32 {
  match host.candidates() {
    Some(list) => list.selected
    None => -1
  }
}

///|
fn mime_test_bytes_equal(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut i = 0
  while i < a.length() {
    if a[i] != b[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn mime_test_session_type(
  session : @ime.Session[MimeIME],
  text : String,
) -> Unit {
  for c in text {
    ignore(session.handle_key(@ime.KeyEvent::char(c)))
  }
}

///|
test "MIME types MIME です via half-width space and commits 今日" {
  let im = MimeIME::new()
  let host = @headless.HeadlessHost::new(im)
  host.type_ascii("MIME")
  assert_eq(mime_test_preedit_text(host), "MIME")
  assert_eq(mime_test_segments(host), ["MIME:underline"])
  assert_eq(host.preedit().unwrap().cursor_char, 4)
  mime_test_shift(host, @ime.Key::Space)
  assert_eq(mime_test_preedit_text(host), "MIME ")
  assert_eq(host.preedit().unwrap().cursor_char, 5)
  host.type_ascii("desu")
  assert_eq(mime_test_preedit_text(host), "MIME です")
  assert_eq(host.preedit().unwrap().cursor_char, 7)
  host.press_key(@ime.Key::Space)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :inactive", "です:active"],
  )
  assert_eq(host.preedit().unwrap().cursor_char, 7)
  assert_eq(mime_test_candidate_texts(host), ["です", "デス"])
  assert_eq(mime_test_selected(host), 0)
  assert_eq(host.tickets().length(), 1)
  assert_eq(host.tickets()[0].tag, "zenz_convert")
  let request = host.last_patch().unwrap().async_requests[0]
  assert_eq(request.tag, "zenz_convert")
  assert_true(request.payload.contains("reading=です"))
  assert_true(request.payload.contains("katakana=デス"))
  assert_true(request.payload.contains("left_context="))
  assert_true(request.payload.contains("prompt=\u{EE02}MIME \u{EE00}デス\u{EE01}"))
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "MIME です")
  assert_eq(host.cursor_char(), 7)
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  let patch = host.last_patch().unwrap()
  assert_eq(patch.commit_text, Some("MIME です"))
  assert_eq(patch.consumed, true)
  assert_eq(im.history().candidates("です"), ["です"])
  assert_eq(im.history().bigram_candidate("MIME", "です"), Some("です"))
  host.type_ascii("kyou")
  assert_eq(mime_test_preedit_text(host), "きょう")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(host), ["今日:active"])
  assert_eq(host.preedit().unwrap().cursor_char, 2)
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
  let request2 = host.last_patch().unwrap().async_requests[0]
  assert_true(request2.payload.contains("reading=きょう"))
  assert_true(request2.payload.contains("left_context=MIME です"))
  assert_true(
    request2.payload.contains("prompt=\u{EE02}MIME です\u{EE00}キョウ\u{EE01}"),
  )
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "MIME です今日")
  assert_eq(host.cursor_char(), 9)
  assert_eq(im.history().candidates("きょう"), ["今日"])
  assert_eq(im.history().bigram_candidate("です", "きょう"), Some("今日"))
}

///|
test "MIME repairs kyp with backspace and reconnects cursor edits" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("kyp")
  assert_eq(mime_test_preedit_text(host), "kyp")
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  host.press_key(@ime.Key::Backspace)
  assert_eq(mime_test_preedit_text(host), "ky")
  assert_eq(host.preedit().unwrap().cursor_char, 2)
  host.type_ascii("o")
  assert_eq(mime_test_preedit_text(host), "きょ")
  host.type_ascii("u")
  assert_eq(mime_test_preedit_text(host), "きょう")
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  let host2 = @headless.HeadlessHost::new(MimeIME::new())
  host2.type_ascii("kyou")
  assert_eq(host2.preedit().unwrap().cursor_char, 3)
  host2.press_key(@ime.Key::Left)
  assert_eq(host2.preedit().unwrap().cursor_char, 2)
  host2.press_key(@ime.Key::Left)
  assert_eq(host2.preedit().unwrap().cursor_char, 1)
  host2.type_ascii("a")
  assert_eq(mime_test_preedit_text(host2), "きゃおう")
  assert_eq(host2.preedit().unwrap().cursor_char, 2)
  host2.press_key(@ime.Key::Right)
  assert_eq(mime_test_preedit_text(host2), "きゃおう")
  assert_eq(host2.preedit().unwrap().cursor_char, 3)
  host2.press_key(@ime.Key::Right)
  assert_eq(host2.preedit().unwrap().cursor_char, 4)
}

///|
test "MIME shift+right merge learns range and restart auto-segments" {
  let im = MimeIME::new()
  let host = @headless.HeadlessHost::new(im)
  host.type_ascii("kyouha")
  assert_eq(mime_test_preedit_text(host), "きょうは")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(host), ["今日:active", "は:inactive"])
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "今日は", "きょうは"],
  )
  mime_test_shift(host, @ime.Key::Left)
  assert_eq(mime_test_segments(host), ["今日:active", "は:inactive"])
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "きょ"],
  )
  mime_test_shift(host, @ime.Key::Right)
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "今日は", "きょうは"],
  )
  mime_test_shift(host, @ime.Key::Right)
  assert_eq(mime_test_segments(host), ["今日は:active"])
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日は", "きょうは", "今日", "京", "きょう"],
  )
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "今日は")
  assert_eq(im.history().preferred_char_len("きょうは"), Some(4))
  let restored = @headless.HeadlessHost::new_with_storage(
    MimeIME::new(),
    host.storage(),
  )
  restored.type_ascii("kyouha")
  restored.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(restored), ["今日は:active"])
  assert_eq(restored.preedit().unwrap().cursor_char, 3)
  assert_eq(
    mime_test_candidate_texts(restored),
    ["今日は", "きょうは", "今日", "京", "きょう"],
  )
}

///|
test "MIME shift+left shrinks active clause" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(host), ["今日:active"])
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "今日は", "きょうは"],
  )
  mime_test_shift(host, @ime.Key::Left)
  assert_eq(mime_test_segments(host), ["今日:active", "は:inactive"])
  assert_eq(host.preedit().unwrap().plain_text(), "今日は")
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "きょ"],
  )
  mime_test_shift(host, @ime.Key::Right)
  assert_eq(mime_test_segments(host), ["今日:active"])
  assert_eq(host.preedit().unwrap().plain_text(), "今日")
  assert_eq(
    mime_test_candidate_texts(host),
    ["今日", "京", "きょう", "今日は", "きょうは"],
  )
}

///|
test "MIME tab shift+tab space down up cycle active candidates" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_selected(host), 0)
  assert_eq(mime_test_preedit_text(host), "今日")
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 1)
  assert_eq(mime_test_preedit_text(host), "京")
  assert_eq(host.preedit().unwrap().cursor_char, 1)
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 2)
  assert_eq(mime_test_preedit_text(host), "きょう")
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 3)
  assert_eq(mime_test_preedit_text(host), "今日は")
  mime_test_shift(host, @ime.Key::Tab)
  assert_eq(mime_test_selected(host), 2)
  assert_eq(mime_test_preedit_text(host), "きょう")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_selected(host), 3)
  assert_eq(mime_test_preedit_text(host), "今日は")
  host.press_key(@ime.Key::Down)
  assert_eq(mime_test_selected(host), 4)
  assert_eq(mime_test_preedit_text(host), "きょうは")
  host.press_key(@ime.Key::Up)
  assert_eq(mime_test_selected(host), 3)
  assert_eq(mime_test_preedit_text(host), "今日は")
  host.press_key(@ime.Key::Up)
  assert_eq(mime_test_selected(host), 2)
  assert_eq(mime_test_preedit_text(host), "きょう")
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
}

///|
test "MIME async zenz merge replaces active candidates and preedit" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("MIME")
  mime_test_shift(host, @ime.Key::Space)
  host.type_ascii("desu")
  host.press_key(@ime.Key::Space)
  assert_eq(host.last_patch().unwrap().async_requests[0].tag, "zenz_convert")
  assert_eq(host.tickets().length(), 1)
  let fresh = host.deliver_async_at(-1, "今日|京").unwrap()
  assert_false(fresh.is_stale)
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "です", "デス"])
  assert_eq(mime_test_selected(host), 0)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :inactive", "今日:active"],
  )
  assert_eq(host.preedit().unwrap().plain_text(), "MIME 今日")
  assert_eq(host.preedit().unwrap().cursor_char, 7)
  assert_eq(host.tickets().length(), 0)
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 1)
  assert_eq(mime_test_preedit_text(host), "MIME 京")
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 2)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :inactive", "です:active"],
  )
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "MIME です")
}

///|
test "MIME stale async result is discarded and fresh result applies" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  let ticket = host.tickets()[0]
  assert_eq(ticket.tag, "zenz_convert")
  host.press_key(@ime.Key::Tab)
  assert_eq(mime_test_selected(host), 1)
  assert_eq(mime_test_preedit_text(host), "京")
  let stale = host.deliver_async(ticket, "古い|候補")
  assert_true(stale.is_stale)
  assert_eq(mime_test_preedit_text(host), "京")
  assert_eq(mime_test_segments(host), ["京:active"])
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_selected(host), 1)
  assert_false(mime_test_preedit_text(host).contains("古い"))
  assert_true(host.last_patch().unwrap().commit_text is None)
  assert_eq(host.tickets().length(), 0)
  host.press_key(@ime.Key::Escape)
  assert_eq(mime_test_preedit_text(host), "きょう")
  host.press_key(@ime.Key::Space)
  let ticket2 = host.tickets()[0]
  assert_false(ticket2.id == ticket.id)
  let fresh = host.deliver_async(ticket2, "元気|きょう")
  assert_false(fresh.is_stale)
  assert_eq(mime_test_candidate_texts(host), ["元気", "今日", "京", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_selected(host), 0)
  assert_eq(mime_test_preedit_text(host), "元気")
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "元気")
}

///|
test "MIME commit writes history state into patch and storage" {
  let im = MimeIME::new()
  let host = @headless.HeadlessHost::new(im)
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  host.press_key(@ime.Key::Down)
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "京")
  let patch = host.last_patch().unwrap()
  assert_eq(patch.commit_text, Some("京"))
  assert_eq(patch.storage_writes.length(), 1)
  assert_eq(patch.storage_writes[0].key, "history")
  let data = patch.storage_writes[0].data
  assert_true(data.length() > 6)
  assert_eq(data[0].to_int(), 0x4D)
  assert_eq(data[1].to_int(), 0x48)
  assert_eq(data[2].to_int(), 0x53)
  assert_eq(data[3].to_int(), 0x54)
  assert_true(mime_test_bytes_equal(data, im.history().encode_binary()))
  let json = patch.to_json_string()
  assert_true(
    json.contains("\"storage_writes\":[{\"key\":\"history\",\"data_b64\":\""),
  )
  match host.storage().get("history") {
    Some(stored) => assert_true(mime_test_bytes_equal(stored, data))
    None => fail("storage should record history")
  }
  assert_eq(im.history().candidates("きょう"), ["京"])
}

///|
test "MIME fork_session shares history across sessions" {
  let im = MimeIME::new()
  let host1 = @headless.HeadlessHost::new(im)
  host1.type_ascii("kyou")
  host1.press_key(@ime.Key::Space)
  assert_true(im.is_converting())
  let fork = im.fork_session()
  assert_false(fork.is_converting())
  assert_true(im.is_converting())
  assert_eq(mime_test_candidate_texts(host1), ["今日", "京", "きょう", "今日は", "きょうは"])
  host1.press_key(@ime.Key::Down)
  assert_eq(mime_test_selected(host1), 1)
  host1.press_key(@ime.Key::Enter)
  assert_eq(host1.buffer(), "京")
  assert_eq(im.history().candidates("きょう"), ["京"])
  let host2 = @headless.HeadlessHost::new(fork)
  host2.type_ascii("kyou")
  host2.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(host2), ["京", "今日", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_selected(host2), 0)
  assert_eq(mime_test_preedit_text(host2), "京")
  host2.press_key(@ime.Key::Down)
  host2.press_key(@ime.Key::Down)
  assert_eq(mime_test_preedit_text(host2), "きょう")
  host2.press_key(@ime.Key::Enter)
  assert_eq(host2.buffer(), "きょう")
  assert_eq(im.history().candidates("きょう"), ["きょう", "京"])
  host1.type_ascii("kyou")
  host1.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(host1), ["きょう", "京", "今日", "今日は", "きょうは"])
  assert_eq(mime_test_preedit_text(host1), "きょう")
}

///|
test "MIME on_load_state restores history binary in place" {
  let im1 = MimeIME::new()
  let host1 = @headless.HeadlessHost::new(im1)
  host1.type_ascii("kyou")
  host1.press_key(@ime.Key::Space)
  host1.press_key(@ime.Key::Down)
  host1.press_key(@ime.Key::Enter)
  assert_eq(host1.buffer(), "京")
  let saved = match host1.storage().get("history") {
    Some(data) => data
    None => b""
  }
  assert_true(saved.length() > 6)
  let restored = @headless.HeadlessHost::new_with_storage(
    MimeIME::new(),
    host1.storage(),
  )
  restored.type_ascii("kyou")
  restored.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(restored), ["京", "今日", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_selected(restored), 0)
  assert_eq(mime_test_preedit_text(restored), "京")
  let session = @ime.Session::new(MimeIME::new())
  session.activate()
  session.load_state("history", saved)
  mime_test_session_type(session, "kyou")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let list = session.candidates().unwrap()
  assert_eq(list.items[0].text, "京")
  assert_eq(list.selected, 0)
  assert_eq(session.preedit().unwrap().plain_text(), "京")
  let base = MimeIME::new()
  let shared_session = @ime.Session::new(base.fork_session())
  shared_session.activate()
  shared_session.load_state("history", saved)
  assert_eq(base.history().candidates("きょう"), ["京"])
  let fresh_host = @headless.HeadlessHost::new(MimeIME::new())
  fresh_host.session().load_state("unrelated", b"ignored")
  fresh_host.apply_last_output()
  fresh_host.session().load_state("history", b"not-a-valid-history")
  fresh_host.apply_last_output()
  fresh_host.type_ascii("kyou")
  fresh_host.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(fresh_host), ["今日", "京", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_preedit_text(fresh_host), "今日")
}

///|
test "MIME forwards app shortcuts and handles plain input keys" {
  let empty = @headless.HeadlessHost::new(MimeIME::new())
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Space))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Enter))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Backspace))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Left))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Right))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Escape))
  mime_test_expect_forward(empty, @ime.KeyEvent::new(@ime.Key::Tab))
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("MIME")
  assert_eq(mime_test_preedit_text(host), "MIME")
  mime_test_expect_forward(
    host,
    @ime.KeyEvent::new(@ime.Key::Left, modifiers=@ime.Modifiers::shift()),
  )
  assert_eq(mime_test_preedit_text(host), "MIME")
  assert_eq(host.preedit().unwrap().cursor_char, 4)
  mime_test_expect_forward(
    host,
    @ime.KeyEvent::new(@ime.Key::Right, modifiers=@ime.Modifiers::shift()),
  )
  assert_eq(host.preedit().unwrap().cursor_char, 4)
  mime_test_expect_forward(host, @ime.KeyEvent::new(@ime.Key::Tab))
  mime_test_expect_forward(host, @ime.KeyEvent::char('j', modifiers=@ime.Modifiers::ctrl()))
  mime_test_expect_forward(host, @ime.KeyEvent::char('a', modifiers=@ime.Modifiers::alt()))
  mime_test_expect_forward(
    host,
    @ime.KeyEvent::char('k', modifiers=@ime.Modifiers::none().with_super(true)),
  )
  assert_eq(mime_test_preedit_text(host), "MIME")
  host.press_key(@ime.Key::Left)
  assert_true(host.last_patch().unwrap().consumed)
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  host.press_key(@ime.Key::Right)
  assert_true(host.last_patch().unwrap().consumed)
  assert_eq(host.preedit().unwrap().cursor_char, 4)
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "MIME")
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  assert_eq(host.last_patch().unwrap().consumed, true)
  let n_host = @headless.HeadlessHost::new(MimeIME::new())
  n_host.type_ascii("n")
  assert_eq(mime_test_preedit_text(n_host), "ん")
  mime_test_shift(n_host, @ime.Key::Space)
  assert_eq(mime_test_preedit_text(n_host), "ん ")
  assert_eq(n_host.preedit().unwrap().cursor_char, 2)
  n_host.type_ascii("a")
  assert_eq(mime_test_preedit_text(n_host), "ん あ")
  n_host.press_key(@ime.Key::Enter)
  assert_eq(n_host.buffer(), "ん あ")
  let esc_host = @headless.HeadlessHost::new(MimeIME::new())
  esc_host.type_ascii("kyou")
  esc_host.press_key(@ime.Key::Escape)
  assert_true(esc_host.preedit() is None)
  assert_true(esc_host.candidates() is None)
  assert_eq(esc_host.last_patch().unwrap().consumed, true)
  mime_test_expect_forward(esc_host, @ime.KeyEvent::new(@ime.Key::Escape))
}

///|
test "MIME moves focus across clauses and cancels conversion" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("MIME")
  mime_test_shift(host, @ime.Key::Space)
  host.type_ascii("desu")
  host.press_key(@ime.Key::Space)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :inactive", "です:active"],
  )
  host.press_key(@ime.Key::Left)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :active", "です:inactive"],
  )
  assert_eq(mime_test_candidate_texts(host), [" "])
  assert_eq(mime_test_selected(host), 0)
  host.press_key(@ime.Key::Left)
  assert_eq(
    mime_test_segments(host),
    ["MIME:active", " :inactive", "です:inactive"],
  )
  assert_eq(mime_test_candidate_texts(host), ["MIME"])
  host.press_key(@ime.Key::Right)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :active", "です:inactive"],
  )
  host.press_key(@ime.Key::Right)
  assert_eq(
    mime_test_segments(host),
    ["MIME:inactive", " :inactive", "です:active"],
  )
  assert_eq(mime_test_candidate_texts(host), ["です", "デス"])
  host.press_key(@ime.Key::Escape)
  assert_eq(mime_test_preedit_text(host), "MIME です")
  assert_eq(mime_test_segments(host), ["MIME です:underline"])
  assert_true(host.candidates() is None)
  assert_eq(host.last_patch().unwrap().consumed, true)
  host.press_key(@ime.Key::Escape)
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  let h2 = @headless.HeadlessHost::new(MimeIME::new())
  h2.type_ascii("kyou")
  h2.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(h2), ["今日:active"])
  assert_eq(h2.last_patch().unwrap().consumed, true)
  h2.press_key(@ime.Key::Backspace)
  assert_eq(mime_test_preedit_text(h2), "きょ")
  assert_eq(mime_test_segments(h2), ["きょ:underline"])
  assert_true(h2.candidates() is None)
  assert_eq(h2.last_patch().unwrap().consumed, true)
}

///|
test "MIME shift+space in conversion inserts literal clause" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_segments(host), ["今日:active"])
  mime_test_shift(host, @ime.Key::Space)
  assert_eq(mime_test_segments(host), ["今日:active", " :inactive"])
  assert_eq(host.preedit().unwrap().plain_text(), "今日 ")
  assert_eq(host.preedit().unwrap().cursor_char, 3)
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "今日 ")
  assert_eq(host.last_patch().unwrap().commit_text, Some("今日 "))
}

///|
test "MIME candidate selection and converting state sync" {
  let im = MimeIME::new()
  let host = @headless.HeadlessHost::new(im)
  assert_false(im.is_converting())
  host.type_ascii("kyou")
  assert_false(im.is_converting())
  host.press_key(@ime.Key::Space)
  assert_true(im.is_converting())
  host.session().select_candidate(1)
  host.apply_last_output()
  assert_eq(mime_test_preedit_text(host), "京")
  assert_eq(mime_test_segments(host), ["京:active"])
  assert_eq(mime_test_selected(host), 1)
  assert_eq(mime_test_candidate_texts(host), ["今日", "京", "きょう", "今日は", "きょうは"])
  host.press_key(@ime.Key::Enter)
  assert_false(im.is_converting())
  assert_eq(host.buffer(), "京")
  host.type_ascii("mo")
  host.session().select_candidate(0)
  host.apply_last_output()
  assert_eq(mime_test_preedit_text(host), "も")
  assert_eq(host.last_patch().unwrap().consumed, false)
}

///|
test "MIME reset and deactivate clear composition but keep history" {
  let im = MimeIME::new()
  let host = @headless.HeadlessHost::new(im)
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  host.press_key(@ime.Key::Down)
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "京")
  host.type_ascii("mo")
  assert_eq(mime_test_preedit_text(host), "も")
  host.session().reset()
  host.apply_last_output()
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(host), ["京", "今日", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_preedit_text(host), "京")
  host.session().deactivate()
  host.apply_last_output()
  host.session().activate()
  host.apply_last_output()
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  assert_eq(mime_test_candidate_texts(host), ["京", "今日", "きょう", "今日は", "きょうは"])
  assert_eq(mime_test_preedit_text(host), "京")
}

///|
test "MIME zenz payload bounds left context to 64 chars" {
  let host = @headless.HeadlessHost::new(MimeIME::new())
  let mut long = ""
  let mut last64 = ""
  let mut i = 0
  while i < 70 {
    long = long + "a"
    if i >= 6 {
      last64 = last64 + "a"
    }
    i = i + 1
  }
  host.set_buffer(long, cursor=70)
  host.type_ascii("kyou")
  host.press_key(@ime.Key::Space)
  let payload = host.last_patch().unwrap().async_requests[0].payload
  assert_true(payload.contains("left_context=" + last64))
  assert_false(payload.contains(long))
  assert_true(
    payload.contains("prompt=\u{EE02}" + last64 + "\u{EE00}キョウ\u{EE01}"),
  )
}
