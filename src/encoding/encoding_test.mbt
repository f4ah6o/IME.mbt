///|
test "encoding: ASCII, CJK, and astral surrogate pair lengths" {
  let s = "aあ😀𠀋z"
  // 'a' (1 utf8, 1 utf16)
  // 'あ' (3 utf8, 1 utf16)
  // '😀' U+1F600 (4 utf8, 2 utf16)
  // '𠀋' U+2000B (4 utf8, 2 utf16)
  // 'z' (1 utf8, 1 utf16)
  assert_eq(scalar_len(s), 5)
  assert_eq(utf16_len(s), 7)
  assert_eq(utf8_len(s), 13)
}

///|
test "encoding: surrogate pair boundary detection and clamping" {
  let s = "a😀b"
  // utf16 indices: 0='a', 1=high(😀), 2=low(😀), 3='b', 4=end
  assert_false(is_mid_surrogate_pair(s, 0))
  assert_false(is_mid_surrogate_pair(s, 1))
  assert_true(is_mid_surrogate_pair(s, 2))
  assert_false(is_mid_surrogate_pair(s, 3))
  assert_false(is_mid_surrogate_pair(s, 4))
  assert_eq(clamp_utf16_to_scalar_boundary(s, 2), 1)
  assert_eq(clamp_utf16_to_scalar_boundary(s, -5), 0)
  assert_eq(clamp_utf16_to_scalar_boundary(s, 99), 4)
}

///|
test "encoding: bidirectional UTF-8 / UTF-16 / Scalar conversions" {
  let s = "aあ😀b"
  // scalar 0 -> utf16 0, utf8 0
  // scalar 1 -> utf16 1, utf8 1
  // scalar 2 -> utf16 2, utf8 4
  // scalar 3 -> utf16 4, utf8 8
  // scalar 4 -> utf16 5, utf8 9
  assert_eq(scalar_to_utf16_offset(s, 2), 2)
  assert_eq(scalar_to_utf16_offset(s, 3), 4)
  assert_eq(utf16_to_scalar_offset(s, 3), 2) // mid-surrogate backs up to scalar 2
  assert_eq(utf16_to_scalar_offset(s, 4), 3)
  assert_eq(scalar_to_utf8_offset(s, 3), 8)
  assert_eq(utf8_to_scalar_offset(s, 6), 2) // mid-4-byte emoji backs up to scalar 2
  assert_eq(utf8_to_utf16_offset(s, 8), 4)
  assert_eq(utf16_to_utf8_offset(s, 4), 8)
  assert_eq(utf16_to_utf8_offset(s, 3), 4) // mid-surrogate backs up to byte 4
}

///|
test "encoding: UTF-8 round-trip and safe UTF-16 slicing" {
  let s = "日本語🚀テスト𠀋!"
  let bytes = string_to_utf8_bytes(s)
  assert_eq(bytes.length(), utf8_len(s))
  assert_eq(utf8_bytes_to_string(bytes), s)
  // Slicing across a mid-surrogate boundary safely backs up
  let s2 = "A😀B"
  assert_eq(slice_utf16_safe(s2, 0, 2), "A")
  assert_eq(slice_utf16_safe(s2, 1, 3), "😀")
  assert_eq(slice_utf16_safe(s2, 2, 4), "😀B")
}
