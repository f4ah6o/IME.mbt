///|
/// Cross-platform normalized key representation.
#derive(Eq, Debug)
pub(all) enum Key {
  Char(Char)
  Space
  Enter
  Backspace
  Delete
  Escape
  Tab
  Left
  Right
  Up
  Down
  Home
  End
  PageUp
  PageDown
  Convert
  NonConvert
  Kana
  Eisu
  ZenHan
  F(Int32)
  Unknown(UInt32)
}

///|
/// Modifier state at the time of a key event.
#derive(Eq, Debug)
pub(all) struct Modifiers {
  shift : Bool
  ctrl : Bool
  alt : Bool
  super_key : Bool
  caps_lock : Bool
}

///|
pub fn Modifiers::none() -> Modifiers {
  { shift: false, ctrl: false, alt: false, super_key: false, caps_lock: false, }
}

///|
pub fn Modifiers::shift() -> Modifiers {
  { shift: true, ctrl: false, alt: false, super_key: false, caps_lock: false, }
}

///|
pub fn Modifiers::ctrl() -> Modifiers {
  { shift: false, ctrl: true, alt: false, super_key: false, caps_lock: false, }
}

///|
pub fn Modifiers::alt() -> Modifiers {
  { shift: false, ctrl: false, alt: true, super_key: false, caps_lock: false, }
}

///|
pub fn Modifiers::with_shift(self : Modifiers, value : Bool) -> Modifiers {
  { ..self, shift: value, }
}

///|
pub fn Modifiers::with_ctrl(self : Modifiers, value : Bool) -> Modifiers {
  { ..self, ctrl: value, }
}

///|
pub fn Modifiers::with_alt(self : Modifiers, value : Bool) -> Modifiers {
  { ..self, alt: value, }
}

///|
pub fn Modifiers::with_super(self : Modifiers, value : Bool) -> Modifiers {
  { ..self, super_key: value, }
}

///|
pub fn Modifiers::with_caps_lock(self : Modifiers, value : Bool) -> Modifiers {
  { ..self, caps_lock: value, }
}

///|
#derive(Eq, Debug)
pub(all) enum KeyPhase {
  Press
  Repeat
  Release
}

///|
#derive(Eq, Debug)
pub(all) struct KeyEvent {
  key : Key
  modifiers : Modifiers
  phase : KeyPhase
  raw_keycode : UInt32
  raw_keysym : UInt32
}

///|
pub fn KeyEvent::new(
  key : Key,
  modifiers? : Modifiers,
  phase? : KeyPhase,
  raw_keycode? : UInt32,
  raw_keysym? : UInt32,
) -> KeyEvent {
  {
    key,
    modifiers: modifiers.unwrap_or(Modifiers::none()),
    phase: phase.unwrap_or(KeyPhase::Press),
    raw_keycode: raw_keycode.unwrap_or(0U),
    raw_keysym: raw_keysym.unwrap_or(0U),
  }
}

///|
pub fn KeyEvent::char(c : Char, modifiers? : Modifiers) -> KeyEvent {
  KeyEvent::new(Char(c), modifiers=modifiers.unwrap_or(Modifiers::none()))
}

///|
#derive(Eq, Debug)
pub(all) enum KeyAction {
  Consumed
  Forward
}

///|
fn ascii_letter(c : Char, modifiers : Modifiers) -> Char {
  if modifiers.shift && !modifiers.caps_lock {
    c.to_ascii_uppercase()
  } else if !modifiers.shift && modifiers.caps_lock {
    c.to_ascii_uppercase()
  } else {
    c.to_ascii_lowercase()
  }
}

///|
fn digit_or_shifted(d : Char, modifiers : Modifiers) -> Char {
  if !modifiers.shift {
    return d
  }
  match d {
    '1' => '!'
    '2' => '@'
    '3' => '#'
    '4' => '$'
    '5' => '%'
    '6' => '^'
    '7' => '&'
    '8' => '*'
    '9' => '('
    '0' => ')'
    _ => d
  }
}

///|
fn shift_punctuation(c : Char, shifted : Char, modifiers : Modifiers) -> Char {
  if modifiers.shift {
    shifted
  } else {
    c
  }
}

///|
fn xkb_printable(cp : Int32, modifiers : Modifiers) -> Key {
  if cp == 0x20 {
    return Space
  }
  if cp >= 0x21 && cp <= 0x7E {
    let c = cp.unsafe_to_char()
    if c.is_ascii_lowercase() {
      return Char(ascii_letter(c, modifiers))
    }
    return Char(c)
  }
  if cp >= 0xA0 && cp <= 0x10FFFF {
    return Char(cp.unsafe_to_char())
  }
  Unknown(cp.reinterpret_as_uint())
}

///|
/// Normalize an XKB keysym (plus state modifiers) into a KeyEvent.
pub fn KeyEvent::from_xkb(
  keysym : UInt32,
  modifiers? : Modifiers,
  phase? : KeyPhase,
  raw_keycode? : UInt32,
) -> KeyEvent {
  let mods = modifiers.unwrap_or(Modifiers::none())
  let ks = keysym.reinterpret_as_int()
  let key = if ks >= 0x20 && ks <= 0x7E {
    xkb_printable(ks, mods)
  } else if ks >= 0x01000000 && ks <= 0x0110FFFF {
    xkb_printable(ks - 0x01000000, mods)
  } else {
    match ks {
      0xFF08 => Backspace
      0xFF09 | 0xFE20 => Tab
      0xFF0D | 0xFF8D => Enter
      0xFF1B => Escape
      0xFFFF => Delete
      0xFF50 => Home
      0xFF51 => Left
      0xFF52 => Up
      0xFF53 => Right
      0xFF54 => Down
      0xFF55 => PageUp
      0xFF56 => PageDown
      0xFF57 => End
      0xFF22 => NonConvert
      0xFF23 => Convert
      0xFF25 | 0xFF26 | 0xFF27 | 0xFF2D | 0xFF2E => Kana
      0xFF2F => ZenHan
      0xFF30 => Eisu
      0xFFBE => F(1)
      0xFFBF => F(2)
      0xFFC0 => F(3)
      0xFFC1 => F(4)
      0xFFC2 => F(5)
      0xFFC3 => F(6)
      0xFFC4 => F(7)
      0xFFC5 => F(8)
      0xFFC6 => F(9)
      0xFFC7 => F(10)
      0xFFC8 => F(11)
      0xFFC9 => F(12)
      _ => Unknown(keysym)
    }
  }
  KeyEvent::new(
    key,
    modifiers=mods,
    phase=phase.unwrap_or(KeyPhase::Press),
    raw_keycode=raw_keycode.unwrap_or(0U),
    raw_keysym=keysym,
  )
}

///|
fn win32_printable(vk : Int32, modifiers : Modifiers) -> Key? {
  if vk >= 0x41 && vk <= 0x5A {
    let base = (vk + 0x20).unsafe_to_char()
    return Some(Char(ascii_letter(base, modifiers)))
  }
  if vk >= 0x30 && vk <= 0x39 {
    return Some(Char(digit_or_shifted(vk.unsafe_to_char(), modifiers)))
  }
  if vk >= 0x60 && vk <= 0x69 {
    return Some(Char((vk - 0x60 + 0x30).unsafe_to_char()))
  }
  match vk {
    0x20 => Some(Space)
    0xBA => Some(Char(shift_punctuation(';', ':', modifiers)))
    0xBB => Some(Char(shift_punctuation('=', '+', modifiers)))
    0xBC => Some(Char(shift_punctuation(',', '<', modifiers)))
    0xBD => Some(Char(shift_punctuation('-', '_', modifiers)))
    0xBE => Some(Char(shift_punctuation('.', '>', modifiers)))
    0xBF => Some(Char(shift_punctuation('/', '?', modifiers)))
    0xC0 => Some(Char(shift_punctuation('`', '~', modifiers)))
    0xDB => Some(Char(shift_punctuation('[', '{', modifiers)))
    0xDC => Some(Char(shift_punctuation('\\', '|', modifiers)))
    0xDD => Some(Char(shift_punctuation(']', '}', modifiers)))
    0xDE => Some(Char(shift_punctuation('\'', '"', modifiers)))
    _ => None
  }
}

///|
/// Normalize a Windows Virtual-Key code into a KeyEvent.
pub fn KeyEvent::from_win32_vk(
  vk : UInt32,
  modifiers? : Modifiers,
  phase? : KeyPhase,
  raw_keycode? : UInt32,
) -> KeyEvent {
  let mods = modifiers.unwrap_or(Modifiers::none())
  let code = vk.reinterpret_as_int()
  let key = match win32_printable(code, mods) {
    Some(k) => k
    None =>
      match code {
        0x08 => Backspace
        0x09 => Tab
        0x0D => Enter
        0x1B => Escape
        0x21 => PageUp
        0x22 => PageDown
        0x23 => End
        0x24 => Home
        0x25 => Left
        0x26 => Up
        0x27 => Right
        0x28 => Down
        0x2E => Delete
        0x1C | 0x18 => Convert
        0x1D | 0x17 => NonConvert
        0x15 | 0xF2 => Kana
        0x19 | 0xF0 => Eisu
        0xF3 | 0xF4 => ZenHan
        0x70 => F(1)
        0x71 => F(2)
        0x72 => F(3)
        0x73 => F(4)
        0x74 => F(5)
        0x75 => F(6)
        0x76 => F(7)
        0x77 => F(8)
        0x78 => F(9)
        0x79 => F(10)
        0x7A => F(11)
        0x7B => F(12)
        _ => Unknown(vk)
      }
  }
  KeyEvent::new(
    key,
    modifiers=mods,
    phase=phase.unwrap_or(KeyPhase::Press),
    raw_keycode=raw_keycode.unwrap_or(vk),
    raw_keysym=0U,
  )
}

///|
fn macos_printable(code : Int32, modifiers : Modifiers) -> Key? {
  let letter = match code {
    0x00 => Some('a')
    0x01 => Some('s')
    0x02 => Some('d')
    0x03 => Some('f')
    0x04 => Some('h')
    0x05 => Some('g')
    0x06 => Some('z')
    0x07 => Some('x')
    0x08 => Some('c')
    0x09 => Some('v')
    0x0B => Some('b')
    0x0C => Some('q')
    0x0D => Some('w')
    0x0E => Some('e')
    0x0F => Some('r')
    0x10 => Some('y')
    0x11 => Some('t')
    0x12 => Some('1')
    0x13 => Some('2')
    0x14 => Some('3')
    0x15 => Some('4')
    0x16 => Some('6')
    0x17 => Some('5')
    0x19 => Some('9')
    0x1A => Some('7')
    0x1C => Some('8')
    0x1D => Some('0')
    0x1F => Some('o')
    0x20 => Some('u')
    0x22 => Some('i')
    0x23 => Some('p')
    0x25 => Some('l')
    0x26 => Some('j')
    0x28 => Some('k')
    0x2D => Some('n')
    0x2E => Some('m')
    _ => None
  }
  match letter {
    Some(c) =>
      if c.is_ascii_lowercase() {
        Some(Char(ascii_letter(c, modifiers)))
      } else {
        Some(Char(digit_or_shifted(c, modifiers)))
      }
    None =>
      match code {
        0x18 => Some(Char(shift_punctuation('=', '+', modifiers)))
        0x1B => Some(Char(shift_punctuation('-', '_', modifiers)))
        0x1E => Some(Char(shift_punctuation(']', '}', modifiers)))
        0x21 => Some(Char(shift_punctuation('[', '{', modifiers)))
        0x27 => Some(Char(shift_punctuation('\'', '"', modifiers)))
        0x29 => Some(Char(shift_punctuation(';', ':', modifiers)))
        0x2A => Some(Char(shift_punctuation('\\', '|', modifiers)))
        0x2B => Some(Char(shift_punctuation(',', '<', modifiers)))
        0x2C => Some(Char(shift_punctuation('/', '?', modifiers)))
        0x2F => Some(Char(shift_punctuation('.', '>', modifiers)))
        0x32 => Some(Char(shift_punctuation('`', '~', modifiers)))
        _ => None
      }
  }
}

///|
/// Normalize a macOS virtual key code into a KeyEvent.
pub fn KeyEvent::from_macos_keycode(
  keycode : UInt32,
  modifiers? : Modifiers,
  phase? : KeyPhase,
  raw_keysym? : UInt32,
) -> KeyEvent {
  let mods = modifiers.unwrap_or(Modifiers::none())
  let code = keycode.reinterpret_as_int()
  let key = match macos_printable(code, mods) {
    Some(k) => k
    None =>
      match code {
        0x24 | 0x4C => Enter
        0x30 => Tab
        0x31 => Space
        0x33 => Backspace
        0x35 => Escape
        0x75 => Delete
        0x73 => Home
        0x77 => End
        0x74 => PageUp
        0x79 => PageDown
        0x7B => Left
        0x7C => Right
        0x7D => Down
        0x7E => Up
        0x66 => Eisu
        0x68 => Kana
        0x7A => F(1)
        0x78 => F(2)
        0x63 => F(3)
        0x76 => F(4)
        0x60 => F(5)
        0x61 => F(6)
        0x62 => F(7)
        0x64 => F(8)
        0x65 => F(9)
        0x6D => F(10)
        0x67 => F(11)
        0x6F => F(12)
        _ => Unknown(keycode)
      }
  }
  KeyEvent::new(
    key,
    modifiers=mods,
    phase=phase.unwrap_or(KeyPhase::Press),
    raw_keycode=keycode,
    raw_keysym=raw_keysym.unwrap_or(0U),
  )
}
