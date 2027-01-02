///|
test "empty string offsets are zero" {
  assert_eq(string_to_utf8("").length(), 0)
  assert_eq(utf8_to_string(b""), "")
  assert_eq(utf8_length(""), 0)
  assert_eq(utf16_length(""), 0)
  assert_eq(char_to_utf8_byte("", 5), 0)
  assert_eq(utf8_byte_to_char("", 5), 0)
  assert_eq(char_to_utf16_unit("", 5), 0)
  assert_eq(utf16_unit_to_char("", 5), 0)
}

///|
test "ascii conversion and clamping" {
  let s = "abc"
  assert_eq(string_to_utf8(s), b"abc")
  assert_eq(utf8_to_string(b"abc"), s)
  assert_eq(char_to_utf8_byte(s, -3), 0)
  assert_eq(char_to_utf8_byte(s, 0), 0)
  assert_eq(char_to_utf8_byte(s, 2), 2)
  assert_eq(char_to_utf8_byte(s, 3), 3)
  assert_eq(char_to_utf8_byte(s, 99), 3)
  assert_eq(utf8_byte_to_char(s, -1), 0)
  assert_eq(utf8_byte_to_char(s, 2), 2)
  assert_eq(utf8_byte_to_char(s, 99), 3)
}

///|
test "japanese three-byte scalars" {
  let s = "あいう"
  assert_eq(string_to_utf8(s).length(), 9)
  assert_eq(utf8_to_string(string_to_utf8(s)), s)
  assert_eq(char_to_utf8_byte(s, 0), 0)
  assert_eq(char_to_utf8_byte(s, 1), 3)
  assert_eq(char_to_utf8_byte(s, 2), 6)
  assert_eq(char_to_utf8_byte(s, 3), 9)
  // Byte offsets inside a scalar round down to the scalar start.
  assert_eq(utf8_byte_to_char(s, 1), 0)
  assert_eq(utf8_byte_to_char(s, 2), 0)
  assert_eq(utf8_byte_to_char(s, 3), 1)
  assert_eq(utf8_byte_to_char(s, 5), 1)
  assert_eq(utf8_byte_to_char(s, 6), 2)
  assert_eq(utf8_byte_to_char(s, 8), 2)
  assert_eq(utf8_byte_to_char(s, 9), 3)
  assert_eq(utf8_byte_to_char(s, 999), 3)
  assert_eq(utf16_length(s), 3)
  assert_eq(char_to_utf16_unit(s, 2), 2)
  assert_eq(utf16_unit_to_char(s, 2), 2)
}

///|
test "emoji surrogate pair offsets" {
  let s = "a\u{1F600}b"
  assert_eq(scalar_length(s), 3)
  assert_eq(utf8_length(s), 6)
  assert_eq(utf16_length(s), 4)
  assert_eq(string_to_utf8(s).length(), 6)
  assert_eq(utf8_to_string(string_to_utf8(s)), s)
  assert_eq(char_to_utf8_byte(s, 0), 0)
  assert_eq(char_to_utf8_byte(s, 1), 1)
  assert_eq(char_to_utf8_byte(s, 2), 5)
  assert_eq(char_to_utf8_byte(s, 3), 6)
  assert_eq(char_to_utf16_unit(s, 0), 0)
  assert_eq(char_to_utf16_unit(s, 1), 1)
  assert_eq(char_to_utf16_unit(s, 2), 3)
  assert_eq(char_to_utf16_unit(s, 3), 4)
  assert_eq(utf8_byte_to_char(s, 0), 0)
  assert_eq(utf8_byte_to_char(s, 1), 1)
  assert_eq(utf8_byte_to_char(s, 3), 1)
  assert_eq(utf8_byte_to_char(s, 5), 2)
  assert_eq(utf8_byte_to_char(s, 6), 3)
  assert_eq(utf16_unit_to_char(s, 0), 0)
  assert_eq(utf16_unit_to_char(s, 1), 1)
  assert_eq(utf16_unit_to_char(s, 2), 1)
  assert_eq(utf16_unit_to_char(s, 3), 2)
  assert_eq(utf16_unit_to_char(s, 4), 3)
  assert_eq(utf8_byte_to_utf16_unit(s, 0), 0)
  assert_eq(utf8_byte_to_utf16_unit(s, 1), 1)
  assert_eq(utf8_byte_to_utf16_unit(s, 2), 1)
  assert_eq(utf8_byte_to_utf16_unit(s, 4), 1)
  assert_eq(utf8_byte_to_utf16_unit(s, 5), 3)
  assert_eq(utf8_byte_to_utf16_unit(s, 6), 4)
  assert_eq(utf16_unit_to_utf8_byte(s, 0), 0)
  assert_eq(utf16_unit_to_utf8_byte(s, 1), 1)
  assert_eq(utf16_unit_to_utf8_byte(s, 2), 1)
  assert_eq(utf16_unit_to_utf8_byte(s, 3), 5)
  assert_eq(utf16_unit_to_utf8_byte(s, 4), 6)
}

///|
test "cjk extension b scalar" {
  let s = "\u{20BB7}"
  assert_eq(scalar_length(s), 1)
  assert_eq(utf8_length(s), 4)
  assert_eq(utf16_length(s), 2)
  assert_eq(string_to_utf8(s), b"\xF0\xA0\xAE\xB7")
  assert_eq(utf8_to_string(b"\xF0\xA0\xAE\xB7"), s)
  assert_eq(char_to_utf8_byte(s, 1), 4)
  assert_eq(char_to_utf16_unit(s, 1), 2)
}

///|
test "malformed utf8 is replaced and decoding continues" {
  assert_eq(utf8_to_string(b"\xFFa"), "\u{FFFD}a")
  assert_eq(utf8_to_string(b"\xE3\x81"), "\u{FFFD}\u{FFFD}")
  assert_eq(utf8_to_string(b"\xC0\xAF"), "\u{FFFD}\u{FFFD}")
}

///|
test "slice by scalar" {
  let s = "a\u{1F600}bc"
  assert_eq(slice_chars(s, 1, 1), "\u{1F600}")
  assert_eq(slice_chars(s, 2, 2), "bc")
  assert_eq(slice_chars(s, -5, 2), "a\u{1F600}")
  assert_eq(slice_chars(s, 3, 99), "c")
  assert_eq(slice_chars(s, 99, 2), "")
  assert_eq(slice_chars(s, 0, 0), "")
}

///|
test "offset map and utf8 buffer wrappers" {
  let map = OffsetMap::new("a\u{1F600}b")
  assert_eq(map.char_to_utf8(2), 5)
  assert_eq(map.utf8_to_char(5), 2)
  assert_eq(map.char_to_utf16(2), 3)
  assert_eq(map.utf16_to_char(3), 2)
  assert_eq(map.utf8_to_utf16(5), 3)
  assert_eq(map.utf16_to_utf8(3), 5)
  let buf = Utf8Buffer::from_utf8(b"abc")
  assert_eq(buf.text, "abc")
  assert_eq(buf.to_utf8(), b"abc")
  assert_eq(buf.char_to_byte(2), 2)
  assert_eq(buf.byte_to_char(2), 2)
  assert_eq(Utf8Buffer::new("あ").char_to_byte(1), 3)
}

///|
test "base64 known vectors" {
  assert_eq(bytes_to_base64(b""), "")
  assert_eq(bytes_to_base64(b"f"), "Zg==")
  assert_eq(bytes_to_base64(b"fo"), "Zm8=")
  assert_eq(bytes_to_base64(b"foo"), "Zm9v")
  assert_eq(bytes_to_base64(b"foob"), "Zm9vYg==")
  assert_eq(bytes_to_base64(b"fooba"), "Zm9vYmE=")
  assert_eq(bytes_to_base64(b"foobar"), "Zm9vYmFy")
  assert_eq(bytes_to_base64(b"\x00\xff"), "AP8=")
  assert_eq(bytes_to_base64(b"\xff\xff\xff"), "////")
  assert_eq(base64_to_bytes(""), Some(b""))
  assert_eq(base64_to_bytes("Zg=="), Some(b"f"))
  assert_eq(base64_to_bytes("Zm8="), Some(b"fo"))
  assert_eq(base64_to_bytes("Zm9v"), Some(b"foo"))
  assert_eq(base64_to_bytes("Zm9vYg=="), Some(b"foob"))
  assert_eq(base64_to_bytes("Zm9vYmE="), Some(b"fooba"))
  assert_eq(base64_to_bytes("Zm9vYmFy"), Some(b"foobar"))
  assert_eq(base64_to_bytes("AP8="), Some(b"\x00\xff"))
  assert_eq(base64_to_bytes("////"), Some(b"\xff\xff\xff"))
}

///|
test "base64 roundtrips every byte value" {
  let all : Array[Byte] = []
  let mut i = 0
  while i < 256 {
    all.push(i.to_byte())
    i = i + 1
  }
  let data = Bytes::from_array(all)
  let encoded = bytes_to_base64(data)
  assert_eq(encoded.length(), 344)
  assert_eq(base64_to_bytes(encoded), Some(data))
  // Exercise all three padding remainders over the same high-byte range.
  let mut len = 1
  while len <= 8 {
    let slice = Bytes::from_array(all[:len])
    assert_eq(base64_to_bytes(bytes_to_base64(slice)), Some(slice))
    len = len + 1
  }
}

///|
test "base64 rejects malformed input" {
  // Wrong length.
  assert_eq(base64_to_bytes("A"), None)
  assert_eq(base64_to_bytes("Zg="), None)
  assert_eq(base64_to_bytes("Zm9vY"), None)
  // Invalid alphabet characters and whitespace.
  assert_eq(base64_to_bytes("!!!!"), None)
  assert_eq(base64_to_bytes("Zm9v!A=="), None)
  assert_eq(base64_to_bytes("Zm9v YmFy"), None)
  assert_eq(base64_to_bytes("Zm9v\n"), None)
  assert_eq(base64_to_bytes("ああああ"), None)
  // Padding only in the final quartet, and never four-wide.
  assert_eq(base64_to_bytes("=== "), None)
  assert_eq(base64_to_bytes("===="), None)
  assert_eq(base64_to_bytes("Z==="), None)
  assert_eq(base64_to_bytes("Zg==Zg=="), None)
  assert_eq(base64_to_bytes("Zm8=Zm8="), None)
  assert_eq(base64_to_bytes("Zm9v=AAA"), None)
  // Non-zero unused trailing bits are not canonical Base64.
  assert_eq(base64_to_bytes("Zh=="), None)
  assert_eq(base64_to_bytes("Zm9="), None)
}
