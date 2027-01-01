///|
/// Returns the number of UTF-16 code units in `s`.
pub fn utf16_len(s : String) -> Int {
  s.length()
}

///|
/// Returns the number of Unicode scalar values (`Char`) in `s`.
pub fn scalar_len(s : String) -> Int {
  let mut count = 0
  for _ in s {
    count = count + 1
  }
  count
}

///|
/// Returns the UTF-8 byte length of a single Unicode scalar value.
pub fn scalar_utf8_len(c : Char) -> Int {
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
/// Returns the UTF-16 code unit length of a single Unicode scalar value (1 for BMP, 2 for astral).
pub fn scalar_utf16_len(c : Char) -> Int {
  if c.to_int() > 0xFFFF {
    2
  } else {
    1
  }
}

///|
/// Returns the total UTF-8 byte length of `s`.
pub fn utf8_len(s : String) -> Int {
  let mut total = 0
  for c in s {
    total = total + scalar_utf8_len(c)
  }
  total
}

///|
/// Encodes a MoonBit `String` (UTF-16) into UTF-8 bytes.
pub fn string_to_utf8_bytes(s : String) -> Bytes {
  let buf : Array[Byte] = []
  for c in s {
    let cp = c.to_int()
    if cp <= 0x7F {
      buf.push(cp.to_byte())
    } else if cp <= 0x7FF {
      buf.push((0xC0 | (cp >> 6)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp <= 0xFFFF {
      buf.push((0xE0 | (cp >> 12)).to_byte())
      buf.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      buf.push((0xF0 | (cp >> 18)).to_byte())
      buf.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      buf.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(buf)
}

///|
/// Decodes UTF-8 bytes into a MoonBit `String`, replacing invalid sequences with U+FFFD.
pub fn utf8_bytes_to_string(bytes : Bytes) -> String {
  let sb = StringBuilder::new()
  let len = bytes.length()
  let mut i = 0
  while i < len {
    let b0 = bytes[i].to_int()
    if b0 <= 0x7F {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < len {
      let b1 = bytes[i + 1].to_int()
      if (b1 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
        if cp >= 0x80 {
          sb.write_char(cp.unsafe_to_char())
        } else {
          sb.write_char('\u{FFFD}')
        }
        i = i + 2
      } else {
        sb.write_char('\u{FFFD}')
        i = i + 1
      }
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < len {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        if cp >= 0x800 && !(cp >= 0xD800 && cp <= 0xDFFF) {
          sb.write_char(cp.unsafe_to_char())
        } else {
          sb.write_char('\u{FFFD}')
        }
        i = i + 3
      } else {
        sb.write_char('\u{FFFD}')
        i = i + 1
      }
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < len {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let b3 = bytes[i + 3].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F)
        if cp >= 0x10000 && cp <= 0x10FFFF {
          sb.write_char(cp.unsafe_to_char())
        } else {
          sb.write_char('\u{FFFD}')
        }
        i = i + 4
      } else {
        sb.write_char('\u{FFFD}')
        i = i + 1
      }
    } else {
      sb.write_char('\u{FFFD}')
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// Returns true if `utf16_offset` lands in the middle of a surrogate pair.
pub fn is_mid_surrogate_pair(s : String, utf16_offset : Int) -> Bool {
  let len = s.length()
  if utf16_offset <= 0 || utf16_offset >= len {
    return false
  }
  let prev = s.code_unit_at(utf16_offset - 1).to_int()
  let curr = s.code_unit_at(utf16_offset).to_int()
  prev >= 0xD800 && prev <= 0xDBFF && curr >= 0xDC00 && curr <= 0xDFFF
}

///|
/// Clamps a UTF-16 offset to `[0, s.length()]` and backs up by 1 if it falls inside a surrogate pair.
pub fn clamp_utf16_to_scalar_boundary(s : String, utf16_offset : Int) -> Int {
  let len = s.length()
  let clamped = if utf16_offset < 0 {
    0
  } else if utf16_offset > len {
    len
  } else {
    utf16_offset
  }
  if is_mid_surrogate_pair(s, clamped) {
    clamped - 1
  } else {
    clamped
  }
}

///|
/// Converts a Unicode scalar index to a UTF-16 code unit offset.
pub fn scalar_to_utf16_offset(s : String, scalar_offset : Int) -> Int {
  if scalar_offset <= 0 {
    return 0
  }
  let mut scalars = 0
  let mut utf16 = 0
  for c in s {
    if scalars >= scalar_offset {
      break
    }
    scalars = scalars + 1
    utf16 = utf16 + scalar_utf16_len(c)
  }
  utf16
}

///|
/// Converts a UTF-16 code unit offset to a Unicode scalar index (backing up on mid-surrogate).
pub fn utf16_to_scalar_offset(s : String, utf16_offset : Int) -> Int {
  let target = clamp_utf16_to_scalar_boundary(s, utf16_offset)
  let mut scalars = 0
  let mut utf16 = 0
  for c in s {
    if utf16 >= target {
      break
    }
    utf16 = utf16 + scalar_utf16_len(c)
    scalars = scalars + 1
  }
  scalars
}

///|
/// Converts a Unicode scalar index to a UTF-8 byte offset.
pub fn scalar_to_utf8_offset(s : String, scalar_offset : Int) -> Int {
  if scalar_offset <= 0 {
    return 0
  }
  let mut scalars = 0
  let mut utf8 = 0
  for c in s {
    if scalars >= scalar_offset {
      break
    }
    scalars = scalars + 1
    utf8 = utf8 + scalar_utf8_len(c)
  }
  utf8
}

///|
/// Converts a UTF-8 byte offset to a Unicode scalar index (clamping to prior boundary if mid-sequence).
pub fn utf8_to_scalar_offset(s : String, utf8_offset : Int) -> Int {
  if utf8_offset <= 0 {
    return 0
  }
  let mut scalars = 0
  let mut utf8 = 0
  for c in s {
    let step = scalar_utf8_len(c)
    if utf8 + step > utf8_offset {
      break
    }
    utf8 = utf8 + step
    scalars = scalars + 1
  }
  scalars
}

///|
/// Converts a UTF-8 byte offset to a UTF-16 code unit offset.
pub fn utf8_to_utf16_offset(s : String, utf8_offset : Int) -> Int {
  scalar_to_utf16_offset(s, utf8_to_scalar_offset(s, utf8_offset))
}

///|
/// Converts a UTF-16 code unit offset to a UTF-8 byte offset.
pub fn utf16_to_utf8_offset(s : String, utf16_offset : Int) -> Int {
  scalar_to_utf8_offset(s, utf16_to_scalar_offset(s, utf16_offset))
}

///|
/// Extracts a substring by UTF-16 offsets, safely clamping to scalar boundaries.
pub fn slice_utf16_safe(s : String, start_utf16 : Int, end_utf16 : Int) -> String {
  let a = clamp_utf16_to_scalar_boundary(s, start_utf16)
  let b = clamp_utf16_to_scalar_boundary(s, end_utf16)
  if b <= a {
    return ""
  }
  let sb = StringBuilder::new()
  let mut pos = 0
  for c in s {
    let step = scalar_utf16_len(c)
    if pos >= a && pos + step <= b {
      sb.write_char(c)
    }
    pos = pos + step
    if pos >= b {
      break
    }
  }
  sb.to_string()
}
