///|
struct DummyAsyncIme {}

///|
impl @ime.InputMethod for DummyAsyncIme with name(_self) {
  "dummy-async"
}

///|
impl @ime.InputMethod for DummyAsyncIme with on_key(_self, event, ctx) {
  match event.code {
    @ime.KeyCode::Char(c) => {
      let sb = StringBuilder()
      sb.write_string(ctx.preedit.text)
      sb.write_char(c)
      let next_text = sb.to_string()
      let ticket : @ime.AsyncTicket = {
        ticket_id: 0UL,
        session_id: ctx.session_id,
        generation: ctx.generation,
        payload: next_text,
      }
      {
        ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain(next_text)),
        pending_ticket: Some(ticket),
      }
    }
    _ => @ime.TurnPatch::noop()
  }
}

///|
impl @ime.InputMethod for DummyAsyncIme with on_reset(_self, _ctx) {
  @ime.TurnPatch::clear_all()
}

///|
impl @ime.InputMethod for DummyAsyncIme with on_focus_in(_self, _ctx) {
  @ime.TurnPatch::noop()
}

///|
impl @ime.InputMethod for DummyAsyncIme with on_focus_out(_self, _ctx) {
  @ime.TurnPatch::clear_all()
}

///|
impl @ime.InputMethod for DummyAsyncIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}

///|
test "key: 3-system normalization parity (XKB / macOS / Win32)" {
  let xkb_enter = @ime.KeyEvent::from_xkb_keysym(0xFF0D, @ime.Modifiers::none())
  let mac_enter = @ime.KeyEvent::from_macos_keycode(0x24, @ime.Modifiers::none())
  let win_enter = @ime.KeyEvent::from_win32_vk(0x0D, @ime.Modifiers::none())
  assert_eq(xkb_enter.code, @ime.KeyCode::Enter)
  assert_eq(mac_enter.code, @ime.KeyCode::Enter)
  assert_eq(win_enter.code, @ime.KeyCode::Enter)

  let xkb_a = @ime.KeyEvent::from_xkb_keysym(0x0061, @ime.Modifiers::none())
  let mac_a = @ime.KeyEvent::from_macos_keycode(0x00, @ime.Modifiers::none(), text=Some("a"))
  let win_a = @ime.KeyEvent::from_win32_vk(0x41, @ime.Modifiers::none())
  assert_eq(xkb_a.code, @ime.KeyCode::Char('a'))
  assert_eq(mac_a.code, @ime.KeyCode::Char('a'))
  assert_eq(win_a.code, @ime.KeyCode::Char('a'))

  let win_shift_a = @ime.KeyEvent::from_win32_vk(0x41, @ime.Modifiers::with_shift())
  assert_eq(win_shift_a.code, @ime.KeyCode::Char('A'))
}

///|
test "session: async ticket is_stale automatically discards outdated responses" {
  let mgr = @ime.SessionManager::new()
  let sid = mgr.create_session()
  let ime = DummyAsyncIme::{}

  let p1 = mgr.dispatch_key(ime, sid, @ime.KeyEvent::char('a'))
  let ticket1 = p1.pending_ticket.unwrap()
  assert_eq(ticket1.generation, 1UL)
  assert_false(ticket1.is_stale(1UL))

  let p2 = mgr.dispatch_key(ime, sid, @ime.KeyEvent::char('b'))
  let ticket2 = p2.pending_ticket.unwrap()
  assert_eq(ticket2.generation, 2UL)
  assert_true(ticket1.is_stale(2UL))
  assert_false(ticket2.is_stale(2UL))

  let stale_resp : @ime.AsyncResponse = {
    ticket: ticket1,
    patch: @ime.TurnPatch::commit("STALE_COMMIT"),
  }
  let res_stale = mgr.dispatch_async_response(ime, stale_resp)
  assert_eq(res_stale, @ime.TurnPatch::noop())
  assert_eq(mgr.get_session(sid).unwrap().preedit.text, "ab")

  let fresh_resp : @ime.AsyncResponse = {
    ticket: ticket2,
    patch: @ime.TurnPatch::commit("FRESH_COMMIT"),
  }
  let res_fresh = mgr.dispatch_async_response(ime, fresh_resp)
  assert_eq(res_fresh.commit_text, Some("FRESH_COMMIT"))
  assert_eq(mgr.get_session(sid).unwrap().preedit.text, "")
}
