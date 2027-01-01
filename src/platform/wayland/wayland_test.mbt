///|
test "wayland: zwp_input_method_v2 bridge encodes UTF-8 cursor and commit serial" {
  let bridge = @wayland.WaylandImBridge::new()
  bridge.on_activate()
  bridge.on_surrounding_text("あ😀い", 7, 7)
  let serial = bridge.on_done()
  assert_eq(serial, 1U)
  assert_eq(bridge.pending_surrounding.cursor_utf16, 3)

  let reqs = bridge.apply_patch(@ime.TurnPatch::set_preedit(@ime.Preedit::plain("か")))
  assert_eq(reqs.length(), 2)
  assert_eq(reqs[0], @wayland.WaylandImRequest::SetPreeditString("か", 3, 3))
  assert_eq(reqs[1], @wayland.WaylandImRequest::Commit(1U))
}
