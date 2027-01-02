///|
struct EchoIME {
  mut text : String
}

///|
fn EchoIME::new() -> EchoIME {
  { text: "", }
}

///|
impl InputMethod for EchoIME with fn on_key(self, event, cx) {
  match event.key {
    Char(c) => {
      self.text = self.text + String::from_array([c])
      cx.set_preedit(self.text)
      Consumed
    }
    Space => {
      cx.show_candidates(["候補A", "候補B", "候補C"], page_size=2)
      Consumed
    }
    Enter => {
      cx.commit(self.text)
      self.text = ""
      Consumed
    }
    Escape => {
      self.text = ""
      cx.cancel()
      Consumed
    }
    Backspace => {
      let n = self.text.char_length()
      if n > 0 {
        self.text = @encoding.slice_chars(self.text, 0, n - 1)
      }
      if self.text == "" {
        cx.clear_preedit()
      } else {
        cx.set_preedit(self.text)
      }
      Consumed
    }
    _ => Forward
  }
}

///|
test "key normalization from xkb win32 and macos" {
  assert_eq(KeyEvent::from_xkb(0xFF0DU).key, Enter)
  assert_eq(KeyEvent::from_xkb(0xFF08U).key, Backspace)
  assert_eq(KeyEvent::from_xkb(0xFF23U).key, Convert)
  assert_eq(KeyEvent::from_xkb(0xFF22U).key, NonConvert)
  assert_eq(KeyEvent::from_xkb(0xFF25U).key, Kana)
  assert_eq(KeyEvent::from_xkb(0xFF30U).key, Eisu)
  assert_eq(KeyEvent::from_xkb(0xFF2FU).key, ZenHan)
  assert_eq(KeyEvent::from_xkb(0xFFBEU).key, F(1))
  assert_eq(KeyEvent::from_xkb(0xFFC9U).key, F(12))
  assert_eq(
    KeyEvent::from_xkb(0x61U, modifiers=Modifiers::shift()).key,
    Char('A'),
  )
  assert_eq(KeyEvent::from_xkb(0x20U).key, Space)
  assert_eq(KeyEvent::from_xkb(0x010000E3U).key, Char('ã'))
  assert_eq(KeyEvent::from_win32_vk(0x41U).key, Char('a'))
  assert_eq(
    KeyEvent::from_win32_vk(0x41U, modifiers=Modifiers::shift()).key,
    Char('A'),
  )
  assert_eq(
    KeyEvent::from_win32_vk(0x31U, modifiers=Modifiers::shift()).key,
    Char('!'),
  )
  assert_eq(
    KeyEvent::from_win32_vk(0xBAU, modifiers=Modifiers::shift()).key,
    Char(':'),
  )
  assert_eq(KeyEvent::from_win32_vk(0x1CU).key, Convert)
  assert_eq(KeyEvent::from_win32_vk(0x1DU).key, NonConvert)
  // JIS 106/109 mode keys: VK_KANA/VK_DBE_HIRAGANA -> Kana, VK_KANJI/VK_DBE_ALPHANUMERIC -> Eisu.
  assert_eq(KeyEvent::from_win32_vk(0x15U).key, Kana)
  assert_eq(KeyEvent::from_win32_vk(0xF2U).key, Kana)
  assert_eq(KeyEvent::from_win32_vk(0x19U).key, Eisu)
  assert_eq(KeyEvent::from_win32_vk(0xF0U).key, Eisu)
  assert_eq(KeyEvent::from_win32_vk(0x70U).key, F(1))
  assert_eq(KeyEvent::from_win32_vk(0x7BU).key, F(12))
  assert_eq(KeyEvent::from_macos_keycode(0x00U).key, Char('a'))
  assert_eq(KeyEvent::from_macos_keycode(0x22U).key, Char('i'))
  assert_eq(KeyEvent::from_macos_keycode(0x26U).key, Char('j'))
  assert_eq(KeyEvent::from_macos_keycode(0x28U).key, Char('k'))
  assert_eq(
    KeyEvent::from_macos_keycode(0x22U, modifiers=Modifiers::shift()).key,
    Char('I'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x26U, modifiers=Modifiers::shift()).key,
    Char('J'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x28U, modifiers=Modifiers::shift()).key,
    Char('K'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x00U, modifiers=Modifiers::shift()).key,
    Char('A'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x12U, modifiers=Modifiers::shift()).key,
    Char('!'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x18U, modifiers=Modifiers::shift()).key,
    Char('+'),
  )
  assert_eq(
    KeyEvent::from_macos_keycode(0x29U, modifiers=Modifiers::shift()).key,
    Char(':'),
  )
  assert_eq(KeyEvent::from_macos_keycode(0x24U).key, Enter)
  assert_eq(KeyEvent::from_macos_keycode(0x33U).key, Backspace)
  assert_eq(KeyEvent::from_macos_keycode(0x7AU).key, F(1))
  assert_eq(KeyEvent::from_macos_keycode(0x68U).key, Kana)
  assert_eq(KeyEvent::from_macos_keycode(0x66U).key, Eisu)
  assert_eq(KeyEvent::from_xkb(0x1234U).key, Unknown(0x1234U))
}

///|
test "preedit cursor offsets and candidate pagination" {
  let p = Preedit::single("a\u{1F600}b", cursor_char=2)
  assert_eq(p.plain_text(), "a\u{1F600}b")
  assert_eq(p.cursor_utf8(), 5)
  assert_eq(p.cursor_utf16(), 3)
  assert_eq(
    Preedit::new([
      { text: "ab", style: Underline, },
      { text: "cd", style: Active, },
    ]).cursor_char,
    4,
  )
  let list = CandidateList::new(
    [Candidate::new("a"), Candidate::new("b"), Candidate::new("c")],
    page_size=2,
  )
  assert_eq(list.page_count(), 2)
  assert_eq(list.current_page(), 0)
  assert_eq(list.page_indicator(), "1/2")
  assert_eq(list.page_items().length(), 2)
  let second = list.with_selected(2)
  assert_eq(second.current_page(), 1)
  assert_eq(second.page_indicator(), "2/2")
  assert_eq(second.page_items().length(), 1)
  assert_eq(second.page_items()[0].text, "c")
}

///|
test "surrounding text constructors and hints" {
  let s = "a\u{1F600}b"
  let from8 = SurroundingText::from_utf8(s, 5, anchor_byte=0)
  assert_eq(from8.cursor_char, 2)
  assert_eq(from8.anchor_char, 0)
  assert_eq(from8.cursor_utf8(), 5)
  assert_eq(from8.cursor_utf16(), 3)
  let from16 = SurroundingText::from_utf16(s, 3, anchor_u16=1)
  assert_eq(from16.cursor_char, 2)
  assert_eq(from16.anchor_char, 1)
  assert_eq(from16.anchor_utf8(), 1)
  let hint = ContentHint::completion().combine(ContentHint::spellcheck())
  assert_true(hint.contains(CONTENT_HINT_COMPLETION))
  assert_true(hint.contains(CONTENT_HINT_SPELLCHECK))
  assert_false(hint.contains(CONTENT_HINT_SENSITIVE_DATA))
}

///|
test "session key transaction commit and cancel" {
  let session = Session::new(EchoIME::new())
  session.activate()
  assert_true(session.is_activated())
  let action = session.handle_key(KeyEvent::char('a'))
  assert_eq(action, Consumed)
  let out1 = session.last_output().unwrap()
  assert_true(out1.consumed)
  assert_eq(out1.preedit.unwrap().plain_text(), "a")
  assert_eq(session.handle_key(KeyEvent::char('b')), Consumed)
  let out2 = session.last_output().unwrap()
  assert_eq(out2.preedit.unwrap().plain_text(), "ab")
  assert_eq(session.handle_key(KeyEvent::new(Space)), Consumed)
  let out3 = session.last_output().unwrap()
  assert_eq(out3.candidates.unwrap().items.length(), 3)
  assert_eq(session.handle_key(KeyEvent::new(Enter)), Consumed)
  let out4 = session.last_output().unwrap()
  assert_eq(out4.commit_text, Some("ab"))
  assert_true(out4.preedit is None)
  assert_true(out4.candidates is None)
  assert_eq(session.handle_key(KeyEvent::char('x')), Consumed)
  assert_eq(session.handle_key(KeyEvent::new(Escape)), Consumed)
  let out5 = session.last_output().unwrap()
  assert_true(out5.preedit is None)
  assert_true(out5.candidates is None)
  assert_eq(session.handle_key(KeyEvent::new(Left)), Forward)
}

///|
test "session deletion uses utf8 and utf16 offsets of surrounding text" {
  let session = Session::new(EchoIME::new())
  session.sync_surrounding_text(SurroundingText::new("a\u{1F600}b", 2))
  // Delete one scalar before the cursor (the emoji): 4 UTF-8 bytes, 2 UTF-16 units.
  let out = EngineTurnOutput::empty()
  let cx = Context::new(
    out,
    session.surrounding_text(),
    None,
    Normal,
    ContentHint::none(),
    1UL,
  )
  cx.delete_surrounding(1, 1)
  assert_eq(out.delete_before_chars, 1)
  assert_eq(out.delete_before_utf8, 4)
  assert_eq(out.delete_before_utf16, 2)
  assert_eq(out.delete_after_chars, 1)
  assert_eq(out.delete_after_utf8, 1)
  assert_eq(out.delete_after_utf16, 1)
}

///|
struct AsyncProbeIME {
  mut value : String
}

///|
fn AsyncProbeIME::new() -> AsyncProbeIME {
  { value: "", }
}

///|
impl InputMethod for AsyncProbeIME with fn on_key(_self, event, cx) {
  match event.key {
    Space => {
      ignore(cx.request_async("probe", "payload"))
      cx.set_preedit("waiting")
      Consumed
    }
    _ => Forward
  }
}

///|
impl InputMethod for AsyncProbeIME with fn on_async_result(self, result, cx) {
  if !result.is_stale {
    self.value = result.payload
    cx.set_preedit(result.payload)
  }
}

///|
test "async tickets detect stale generations and discard their mutations" {
  let session = Session::new(AsyncProbeIME::new())
  ignore(session.handle_key(KeyEvent::new(Space)))
  let out = session.last_output().unwrap()
  assert_eq(out.async_requests.length(), 1)
  let ticket = out.async_requests[0].ticket
  assert_eq(ticket.generation, session.generation())
  // A fresh delivery applies the payload.
  let fresh = session.deliver_async(ticket, "fresh")
  assert_false(fresh.is_stale)
  assert_eq(session.im.value, "fresh")
  assert_eq(
    session.last_output().unwrap().preedit.unwrap().plain_text(),
    "fresh",
  )
  // A new request followed by more input makes the earlier response stale.
  ignore(session.handle_key(KeyEvent::new(Space)))
  let old_ticket = session.last_output().unwrap().async_requests[0].ticket
  ignore(session.handle_key(KeyEvent::char('x')))
  let stale = session.deliver_async(old_ticket, "stale")
  assert_true(stale.is_stale)
  let out_after = session.last_output().unwrap()
  assert_eq(out_after.preedit.unwrap().plain_text(), "waiting")
  assert_true(out_after.commit_text is None)
  assert_eq(session.pending_tickets().length(), 0)
  // Unknown tickets are stale too.
  let unknown = session.deliver_async(
    AsyncTicket::new(999UL, session.generation(), "x"),
    "nope",
  )
  assert_true(unknown.is_stale)
}

///|
test "session manager isolates contexts" {
  let manager : SessionManager[EchoIME] = SessionManager::new()
  let a = manager.create_session(EchoIME::new())
  let b = manager.create_session(EchoIME::new())
  assert_true(a != b)
  assert_eq(manager.count(), 2)
  let sa = manager.get(a).unwrap()
  ignore(sa.handle_key(KeyEvent::char('a')))
  let sb = manager.get(b).unwrap()
  assert_true(sb.preedit() is None)
  assert_true(manager.remove_session(a))
  assert_false(manager.remove_session(a))
  assert_eq(manager.count(), 1)
}
