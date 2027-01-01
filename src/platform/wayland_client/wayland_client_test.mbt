///|
test "wayland_client: zwp_text_input_v3 applies staged commit and preedit on done()" {
  let ti = @wayland_client.WaylandTextInputV3Client::new()
  ti.enable()
  ti.on_preedit_string("にほん", 9)
  assert_true(ti.on_done(1U))
  assert_eq(ti.preedit_text(), "にほん")

  ti.on_commit_string("日本")
  assert_true(ti.on_done(2U))
  assert_eq(ti.text(), "日本")
  assert_eq(ti.preedit_text(), "")
}
