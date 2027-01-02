///|
/// UTF-8 / UTF-16 / Unicode-scalar offset conversion.
///
/// The operating systems disagree on how text offsets are counted:
/// Wayland, IBus and Fcitx5 use UTF-8 byte offsets, Windows TSF and macOS
/// `NSRange` use UTF-16 code units, while IME logic counts Unicode scalars.
/// All helpers clamp out-of-range offsets to the nearest valid boundary and
/// round offsets inside a multi-unit character down to that character's start.

///|
fn char_utf8_units(c : Char) -> Int32 {
  let cp = c.to_int()
  if cp <= 0x7F {
    1
  } else if cp <= 0x7FF {
    2
  } else if cp <= 0xFFFF {
    3
  } else {
    4
  }
}

///|
fn char_utf16_units(c : Char) -> Int32 {
  if c.to_int() > 0xFFFF {
    2
  } else {
    1
  }
}

///|
/// Encode a MoonBit string as UTF-8 bytes.
pub fn string_to_utf8(s : String) -> Bytes {
  let out : Array[Byte] = []
  for c in s {
    let cp = c.to_int()
    if cp <= 0x7F {
      out.push(cp.to_byte())
    } else if cp <= 0x7FF {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp <= 0xFFFF {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn continuation(b : Byte) -> Bool {
  let v = b.to_int()
  v >= 0x80 && v <= 0xBF
}

///|
fn replacement_char() -> Char {
  let cp : Int32 = 0xFFFD
  cp.unsafe_to_char()
}

///|
/// Decode UTF-8 bytes to a MoonBit string. Malformed input is replaced with
/// U+FFFD and decoding resumes at the next byte, matching common OS behavior.
pub fn utf8_to_string(bytes : Bytes) -> String {
  let chars : Array[Char] = []
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i].to_int()
    if b0 < 0x80 {
      chars.push(b0.unsafe_to_char())
      i = i + 1
    } else if b0 >= 0xC2 &&
      b0 <= 0xDF &&
      i + 1 < n &&
      continuation(bytes[i + 1]) {
      let cp = ((b0 & 0x1F) << 6) | (bytes[i + 1].to_int() & 0x3F)
      chars.push(cp.unsafe_to_char())
      i = i + 2
    } else if b0 >= 0xE0 &&
      b0 <= 0xEF &&
      i + 2 < n &&
      continuation(bytes[i + 1]) &&
      continuation(bytes[i + 2]) {
      let b1 = bytes[i + 1].to_int()
      let cp = ((b0 & 0x0F) << 12) |
        ((b1 & 0x3F) << 6) |
        (bytes[i + 2].to_int() & 0x3F)
      // Reject overlong encodings and UTF-16 surrogate code points.
      if cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF) {
        chars.push(replacement_char())
        i = i + 1
      } else {
        chars.push(cp.unsafe_to_char())
        i = i + 3
      }
    } else if b0 >= 0xF0 &&
      b0 <= 0xF4 &&
      i + 3 < n &&
      continuation(bytes[i + 1]) &&
      continuation(bytes[i + 2]) &&
      continuation(bytes[i + 3]) {
      let b1 = bytes[i + 1].to_int()
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((bytes[i + 2].to_int() & 0x3F) << 6) |
        (bytes[i + 3].to_int() & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        chars.push(replacement_char())
        i = i + 1
      } else {
        chars.push(cp.unsafe_to_char())
        i = i + 4
      }
    } else {
      chars.push(replacement_char())
      i = i + 1
    }
  }
  String::from_array(chars)
}

///|
/// UTF-8 byte length of a string.
pub fn utf8_length(s : String) -> Int32 {
  let mut total = 0
  for c in s {
    total = total + char_utf8_units(c)
  }
  total
}

///|
/// UTF-16 code-unit length of a string.
pub fn utf16_length(s : String) -> Int32 {
  let mut total = 0
  for c in s {
    total = total + char_utf16_units(c)
  }
  total
}

///|
/// Number of Unicode scalar values in a string.
pub fn scalar_length(s : String) -> Int32 {
  s.char_length()
}

///|
/// Convert a Unicode-scalar index to a UTF-8 byte offset.
pub fn char_to_utf8_byte(s : String, char_idx : Int32) -> Int32 {
  if char_idx <= 0 {
    return 0
  }
  let chars = s.to_array()
  let n = chars.length()
  let limit = if char_idx < n { char_idx } else { n }
  let mut total = 0
  let mut i = 0
  while i < limit {
    total = total + char_utf8_units(chars[i])
    i = i + 1
  }
  total
}

///|
/// Convert a UTF-8 byte offset to a Unicode-scalar index. Offsets inside a
/// multi-byte character round down to that character's start.
pub fn utf8_byte_to_char(s : String, byte_idx : Int32) -> Int32 {
  if byte_idx <= 0 {
    return 0
  }
  let chars = s.to_array()
  let n = chars.length()
  let mut bytes = 0
  let mut i = 0
  while i < n {
    let w = char_utf8_units(chars[i])
    if bytes + w > byte_idx {
      break
    }
    bytes = bytes + w
    i = i + 1
  }
  i
}

///|
/// Convert a Unicode-scalar index to a UTF-16 code-unit offset.
pub fn char_to_utf16_unit(s : String, char_idx : Int32) -> Int32 {
  if char_idx <= 0 {
    return 0
  }
  let chars = s.to_array()
  let n = chars.length()
  let limit = if char_idx < n { char_idx } else { n }
  let mut total = 0
  let mut i = 0
  while i < limit {
    total = total + char_utf16_units(chars[i])
    i = i + 1
  }
  total
}

///|
/// Convert a UTF-16 code-unit offset to a Unicode-scalar index. Offsets inside
/// a surrogate pair round down to the start of the pair.
pub fn utf16_unit_to_char(s : String, unit_idx : Int32) -> Int32 {
  if unit_idx <= 0 {
    return 0
  }
  let chars = s.to_array()
  let n = chars.length()
  let mut units = 0
  let mut i = 0
  while i < n {
    let w = char_utf16_units(chars[i])
    if units + w > unit_idx {
      break
    }
    units = units + w
    i = i + 1
  }
  i
}

///|
/// Convert a UTF-8 byte offset directly to a UTF-16 code-unit offset.
pub fn utf8_byte_to_utf16_unit(s : String, byte_idx : Int32) -> Int32 {
  char_to_utf16_unit(s, utf8_byte_to_char(s, byte_idx))
}

///|
/// Convert a UTF-16 code-unit offset directly to a UTF-8 byte offset.
pub fn utf16_unit_to_utf8_byte(s : String, unit_idx : Int32) -> Int32 {
  char_to_utf8_byte(s, utf16_unit_to_char(s, unit_idx))
}

///|
/// Slice by Unicode-scalar index with clamping. A negative start is treated
/// as zero and a length past the end is truncated.
pub fn slice_chars(s : String, start : Int32, length : Int32) -> String {
  if length <= 0 {
    return ""
  }
  let chars = s.to_array()
  let n = chars.length()
  let begin = if start < 0 { 0 } else if start > n { n } else { start }
  let mut end = begin + length
  if end > n {
    end = n
  }
  let out : Array[Char] = []
  let mut i = begin
  while i < end {
    out.push(chars[i])
    i = i + 1
  }
  String::from_array(out)
}

///|
/// A string paired with lossless UTF-8/UTF-16 offset conversion helpers.
pub(all) struct Utf8Buffer {
  text : String
}

///|
pub fn Utf8Buffer::new(text : String) -> Utf8Buffer {
  { text, }
}

///|
pub fn Utf8Buffer::from_utf8(bytes : Bytes) -> Utf8Buffer {
  { text: utf8_to_string(bytes), }
}

///|
pub fn Utf8Buffer::to_utf8(self : Utf8Buffer) -> Bytes {
  string_to_utf8(self.text)
}

///|
pub fn Utf8Buffer::char_to_byte(self : Utf8Buffer, char_idx : Int32) -> Int32 {
  char_to_utf8_byte(self.text, char_idx)
}

///|
pub fn Utf8Buffer::byte_to_char(self : Utf8Buffer, byte_idx : Int32) -> Int32 {
  utf8_byte_to_char(self.text, byte_idx)
}

///|
/// Named offset map for converting among scalar, UTF-8 and UTF-16 offsets.
pub(all) struct OffsetMap {
  text : String
}

///|
pub fn OffsetMap::new(text : String) -> OffsetMap {
  { text, }
}

///|
pub fn OffsetMap::char_to_utf8(self : OffsetMap, char_idx : Int32) -> Int32 {
  char_to_utf8_byte(self.text, char_idx)
}

///|
pub fn OffsetMap::utf8_to_char(self : OffsetMap, byte_idx : Int32) -> Int32 {
  utf8_byte_to_char(self.text, byte_idx)
}

///|
pub fn OffsetMap::char_to_utf16(self : OffsetMap, char_idx : Int32) -> Int32 {
  char_to_utf16_unit(self.text, char_idx)
}

///|
pub fn OffsetMap::utf16_to_char(self : OffsetMap, unit_idx : Int32) -> Int32 {
  utf16_unit_to_char(self.text, unit_idx)
}

///|
pub fn OffsetMap::utf8_to_utf16(self : OffsetMap, byte_idx : Int32) -> Int32 {
  utf8_byte_to_utf16_unit(self.text, byte_idx)
}

///|
pub fn OffsetMap::utf16_to_utf8(self : OffsetMap, unit_idx : Int32) -> Int32 {
  utf16_unit_to_utf8_byte(self.text, unit_idx)
}

///|
/// Base64 alphabet value for a character, or -1 when not in the standard
/// alphabet (`A-Z`, `a-z`, `0-9`, `+`, `/`).
fn base64_value(c : Char) -> Int32 {
  let cp = c.to_int()
  if cp >= 65 && cp <= 90 {
    cp - 65
  } else if cp >= 97 && cp <= 122 {
    cp - 97 + 26
  } else if cp >= 48 && cp <= 57 {
    cp - 48 + 52
  } else if cp == 43 {
    62
  } else if cp == 47 {
    63
  } else {
    -1
  }
}

///|
/// Encode arbitrary bytes with the standard Base64 alphabet (`+` and `/`) and
/// `=` padding. Pure MoonBit, no dependencies beyond the core library.
pub fn bytes_to_base64(data : Bytes) -> String {
  let table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".to_array()
  let out : Array[Char] = []
  let n = data.length()
  let mut i = 0
  while i + 2 < n {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let b2 = data[i + 2].to_int()
    out.push(table[(b0 >> 2) & 0x3F])
    out.push(table[((b0 & 0x03) << 4) | ((b1 >> 4) & 0x0F)])
    out.push(table[((b1 & 0x0F) << 2) | ((b2 >> 6) & 0x03)])
    out.push(table[b2 & 0x3F])
    i = i + 3
  }
  let rem = n - i
  if rem == 1 {
    let b0 = data[i].to_int()
    out.push(table[(b0 >> 2) & 0x3F])
    out.push(table[(b0 & 0x03) << 4])
    out.push('=')
    out.push('=')
  } else if rem == 2 {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    out.push(table[(b0 >> 2) & 0x3F])
    out.push(table[((b0 & 0x03) << 4) | ((b1 >> 4) & 0x0F)])
    out.push(table[(b1 & 0x0F) << 2])
    out.push('=')
  }
  String::from_array(out)
}

///|
/// Strictly decode Base64 produced by `bytes_to_base64`. Returns `None` for any
/// non-alphabet character, a length that is not a multiple of four, padding in
/// a non-final position, or non-zero unused trailing bits.
pub fn base64_to_bytes(text : String) -> Bytes? {
  let chars = text.to_array()
  let n = chars.length()
  if n % 4 != 0 {
    return None
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < n {
    let is_last = i + 4 == n
    let c2 = chars[i + 2]
    let c3 = chars[i + 3]
    let v0 = base64_value(chars[i])
    let v1 = base64_value(chars[i + 1])
    if v0 < 0 || v1 < 0 {
      return None
    }
    if c2 == '=' {
      if !is_last || c3 != '=' {
        return None
      }
      if (v1 & 0x0F) != 0 {
        return None
      }
      out.push(((v0 << 2) | ((v1 >> 4) & 0x03)).to_byte())
    } else if c3 == '=' {
      if !is_last {
        return None
      }
      let v2 = base64_value(c2)
      if v2 < 0 || (v2 & 0x03) != 0 {
        return None
      }
      out.push(((v0 << 2) | ((v1 >> 4) & 0x03)).to_byte())
      out.push((((v1 & 0x0F) << 4) | ((v2 >> 2) & 0x0F)).to_byte())
    } else {
      let v2 = base64_value(c2)
      let v3 = base64_value(c3)
      if v2 < 0 || v3 < 0 {
        return None
      }
      out.push(((v0 << 2) | ((v1 >> 4) & 0x03)).to_byte())
      out.push((((v1 & 0x0F) << 4) | ((v2 >> 2) & 0x0F)).to_byte())
      out.push((((v2 & 0x03) << 6) | v3).to_byte())
    }
    i = i + 4
  }
  Some(Bytes::from_array(out))
}
