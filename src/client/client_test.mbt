///|
test "client: VirtualTextField commit, preedit, and surrogate-safe delete_surrounding" {
  let field = @client.VirtualTextField::new()
  @client.apply_turn_patch(field, @ime.TurnPatch::commit("a😀b"))
  assert_eq(field.text(), "a😀b")
  assert_eq(field.surrounding().cursor_utf16, 4)
  @client.apply_turn_patch(field, {
    ..@ime.TurnPatch::noop(consumed=true),
    delete_surrounding: Some({ before_utf16: 2, after_utf16: 0 }),
  })
  assert_eq(field.text(), "a")
}
