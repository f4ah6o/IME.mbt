///|
test "encoding: ASCII, CJK, and astral surrogate pair lengths" {
  let s = "aあ😀𠀋z"
  assert_eq(@encoding.scalar_len(s), 5)
  assert_eq(@encoding.utf16_len(s), 7)
  assert_eq(@encoding.utf8_len(s), 13)
}

///|
test "encoding: surrogate pair boundary detection and clamping" {
  let s = "a😀b"
  assert_false(@encoding.is_mid_surrogate_pair(s, 0))
  assert_false(@encoding.is_mid_surrogate_pair(s, 1))
  assert_true(@encoding.is_mid_surrogate_pair(s, 2))
  assert_false(@encoding.is_mid_surrogate_pair(s, 3))
  assert_false(@encoding.is_mid_surrogate_pair(s, 4))
  assert_eq(@encoding.clamp_utf16_to_scalar_boundary(s, 2), 1)
  assert_eq(@encoding.clamp_utf16_to_scalar_boundary(s, -5), 0)
  assert_eq(@encoding.clamp_utf16_to_scalar_boundary(s, 99), 4)
}

///|
test "encoding: bidirectional UTF-8 / UTF-16 / Scalar conversions" {
  let s = "aあ😀b"
  assert_eq(@encoding.scalar_to_utf16_offset(s, 2), 2)
  assert_eq(@encoding.scalar_to_utf16_offset(s, 3), 4)
  assert_eq(@encoding.utf16_to_scalar_offset(s, 3), 2)
  assert_eq(@encoding.utf16_to_scalar_offset(s, 4), 3)
  assert_eq(@encoding.scalar_to_utf8_offset(s, 3), 8)
  assert_eq(@encoding.utf8_to_scalar_offset(s, 6), 2)
  assert_eq(@encoding.utf8_to_utf16_offset(s, 8), 4)
  assert_eq(@encoding.utf16_to_utf8_offset(s, 4), 8)
  assert_eq(@encoding.utf16_to_utf8_offset(s, 3), 4)
}

///|
test "encoding: UTF-8 round-trip and safe UTF-16 slicing" {
  let s = "日本語🚀テスト𠀋!"
  let bytes = @encoding.string_to_utf8_bytes(s)
  assert_eq(bytes.length(), @encoding.utf8_len(s))
  assert_eq(@encoding.utf8_bytes_to_string(bytes), s)
  let s2 = "A😀B"
  assert_eq(@encoding.slice_utf16_safe(s2, 0, 2), "A")
  assert_eq(@encoding.slice_utf16_safe(s2, 1, 3), "😀")
  assert_eq(@encoding.slice_utf16_safe(s2, 2, 4), "😀B")
}
