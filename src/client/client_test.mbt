///|
test "client: VirtualTextField commit, preedit, and surrogate-safe delete_surrounding" {
  let field = VirtualTextField::new()
  apply_turn_patch(field, @ime.TurnPatch::commit("a😀b"))
  assert_eq(field.text(), "a😀b")
  assert_eq(field.surrounding_text().cursor_utf16, 4)
  // Delete 2 UTF-16 units before cursor ('b' + low surrogate -> backs up to before '😀')
  apply_turn_patch(field, {
    ..@ime.TurnPatch::noop(consumed=true),
    delete_surrounding: Some({ before_utf16: 2, after_utf16: 0 }),
  })
  assert_eq(field.text(), "a")
}
