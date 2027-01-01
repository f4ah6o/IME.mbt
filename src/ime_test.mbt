///|
struct DummyAsyncIme {}

///|
impl InputMethod for DummyAsyncIme with name(_self) {
  "dummy-async"
}

///|
impl InputMethod for DummyAsyncIme with on_key(_self, event, ctx) {
  match event.code {
    KeyCode::Char(c) => {
      let sb = StringBuilder::new()
      sb.write_string(ctx.preedit.text)
      sb.write_char(c)
      let next_text = sb.to_string()
      let ticket : AsyncTicket = {
        ticket_id: 0UL,
        session_id: ctx.session_id,
        generation: ctx.generation,
        payload: next_text,
      }
      {
        ..TurnPatch::set_preedit(Preedit::plain(next_text)),
        pending_ticket: Some(ticket),
      }
    }
    _ => TurnPatch::noop()
  }
}

///|
impl InputMethod for DummyAsyncIme with on_reset(_self, _ctx) {
  TurnPatch::clear_all()
}

///|
impl InputMethod for DummyAsyncIme with on_focus_in(_self, _ctx) {
  TurnPatch::noop()
}

///|
impl InputMethod for DummyAsyncIme with on_focus_out(_self, _ctx) {
  TurnPatch::clear_all()
}

///|
impl InputMethod for DummyAsyncIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}

///|
test "key: 3-system normalization parity (XKB / macOS / Win32)" {
  let xkb_enter = KeyEvent::from_xkb_keysym(0xFF0D, Modifiers::none())
  let mac_enter = KeyEvent::from_macos_keycode(0x24, Modifiers::none())
  let win_enter = KeyEvent::from_win32_vk(0x0D, Modifiers::none())
  assert_eq(xkb_enter.code, KeyCode::Enter)
  assert_eq(mac_enter.code, KeyCode::Enter)
  assert_eq(win_enter.code, KeyCode::Enter)

  let xkb_a = KeyEvent::from_xkb_keysym(0x0061, Modifiers::none())
  let mac_a = KeyEvent::from_macos_keycode(0x00, Modifiers::none(), text=Some("a"))
  let win_a = KeyEvent::from_win32_vk(0x41, Modifiers::none())
  assert_eq(xkb_a.code, KeyCode::Char('a'))
  assert_eq(mac_a.code, KeyCode::Char('a'))
  assert_eq(win_a.code, KeyCode::Char('a'))

  let win_shift_a = KeyEvent::from_win32_vk(0x41, Modifiers::with_shift())
  assert_eq(win_shift_a.code, KeyCode::Char('A'))
}

///|
test "session: async ticket is_stale automatically discards outdated responses" {
  let mgr = SessionManager::new()
  let sid = mgr.create_session()
  let ime : DummyAsyncIme = {}

  // Key 1 -> generation 1, issues ticket1
  let p1 = mgr.dispatch_key(ime, sid, KeyEvent::char('a'))
  let ticket1 = p1.pending_ticket.unwrap()
  assert_eq(ticket1.generation, 1UL)
  assert_false(ticket1.is_stale(1UL))

  // Key 2 -> generation 2, issues ticket2 (invalidates ticket1)
  let p2 = mgr.dispatch_key(ime, sid, KeyEvent::char('b'))
  let ticket2 = p2.pending_ticket.unwrap()
  assert_eq(ticket2.generation, 2UL)
  assert_true(ticket1.is_stale(2UL))
  assert_false(ticket2.is_stale(2UL))

  // Stale response for ticket1 MUST be discarded
  let stale_resp : AsyncResponse = {
    ticket: ticket1,
    patch: TurnPatch::commit("STALE_COMMIT"),
  }
  let res_stale = mgr.dispatch_async_response(ime, stale_resp)
  assert_eq(res_stale, TurnPatch::noop())
  assert_eq(mgr.get_session(sid).unwrap().preedit.text, "ab")

  // Fresh response for ticket2 MUST be applied
  let fresh_resp : AsyncResponse = {
    ticket: ticket2,
    patch: TurnPatch::commit("FRESH_COMMIT"),
  }
  let res_fresh = mgr.dispatch_async_response(ime, fresh_resp)
  assert_eq(res_fresh.commit_text, Some("FRESH_COMMIT"))
  assert_eq(mgr.get_session(sid).unwrap().preedit.text, "")
}
