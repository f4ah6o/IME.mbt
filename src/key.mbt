///|
pub(all) struct Modifiers {
  shift : Bool
  ctrl : Bool
  alt : Bool
  meta : Bool
  caps_lock : Bool
} derive(Show, Eq)

///|
pub fn Modifiers::none() -> Modifiers {
  { shift: false, ctrl: false, alt: false, meta: false, caps_lock: false }
}

///|
pub fn Modifiers::with_shift() -> Modifiers {
  { shift: true, ctrl: false, alt: false, meta: false, caps_lock: false }
}

///|
pub fn Modifiers::with_ctrl() -> Modifiers {
  { shift: false, ctrl: true, alt: false, meta: false, caps_lock: false }
}

///|
pub(all) enum KeyCode {
  Enter
  Escape
  Backspace
  Tab
  Space
  Delete
  Up
  Down
  Left
  Right
  PageUp
  PageDown
  Home
  End
  Char(Char)
  Unknown(Int)
} derive(Show, Eq)

///|
pub(all) struct KeyEvent {
  code : KeyCode
  modifiers : Modifiers
  text : String?
  is_repeat : Bool
} derive(Show, Eq)

///|
pub fn KeyEvent::new(
  code : KeyCode,
  modifiers? : Modifiers = Modifiers::none(),
  text? : String? = None,
  is_repeat? : Bool = false,
) -> KeyEvent {
  { code, modifiers, text, is_repeat }
}

///|
pub fn KeyEvent::char(c : Char, modifiers? : Modifiers = Modifiers::none()) -> KeyEvent {
  let sb = StringBuilder::new()
  sb.write_char(c)
  { code: KeyCode::Char(c), modifiers, text: Some(sb.to_string()), is_repeat: false }
}

///|
/// Normalizes an XKB keysym (Wayland / IBus / Fcitx5) into a platform-independent KeyEvent.
pub fn KeyEvent::from_xkb_keysym(
  keysym : Int,
  modifiers : Modifiers,
  text? : String? = None,
) -> KeyEvent {
  let code = match keysym {
    0xFF0D | 0xFF8D => KeyCode::Enter
    0xFF1B => KeyCode::Escape
    0xFF08 => KeyCode::Backspace
    0xFF09 => KeyCode::Tab
    0x0020 => KeyCode::Space
    0xFFFF => KeyCode::Delete
    0xFF52 => KeyCode::Up
    0xFF54 => KeyCode::Down
    0xFF51 => KeyCode::Left
    0xFF53 => KeyCode::Right
    0xFF55 => KeyCode::PageUp
    0xFF56 => KeyCode::PageDown
    0xFF50 => KeyCode::Home
    0xFF57 => KeyCode::End
    k if k >= 0x0021 && k <= 0x007E => KeyCode::Char(k.unsafe_to_char())
    k if (k & 0x01000000) != 0 => {
      let cp = k & 0x00FFFFFF
      if cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF) {
        KeyCode::Char(cp.unsafe_to_char())
      } else {
        KeyCode::Unknown(k)
      }
    }
    k => KeyCode::Unknown(k)
  }
  let resolved_text = match text {
    Some(_) => text
    None =>
      match code {
        KeyCode::Char(c) => {
          let sb = StringBuilder::new()
          sb.write_char(c)
          Some(sb.to_string())
        }
        KeyCode::Space => Some(" ")
        _ => None
      }
  }
  { code, modifiers, text: resolved_text, is_repeat: false }
}

///|
/// Normalizes a macOS Carbon/IMK virtual keycode into a platform-independent KeyEvent.
pub fn KeyEvent::from_macos_keycode(
  keycode : Int,
  modifiers : Modifiers,
  text? : String? = None,
) -> KeyEvent {
  let code = match keycode {
    0x24 | 0x4C => KeyCode::Enter
    0x35 => KeyCode::Escape
    0x33 => KeyCode::Backspace
    0x30 => KeyCode::Tab
    0x31 => KeyCode::Space
    0x75 => KeyCode::Delete
    0x7E => KeyCode::Up
    0x7D => KeyCode::Down
    0x7B => KeyCode::Left
    0x7C => KeyCode::Right
    0x74 => KeyCode::PageUp
    0x79 => KeyCode::PageDown
    0x73 => KeyCode::Home
    0x77 => KeyCode::End
    _ =>
      match text {
        Some(t) if t.length() > 0 => {
          let mut first : Char? = None
          for c in t {
            first = Some(c)
            break
          }
          match first {
            Some(c) => KeyCode::Char(c)
            None => KeyCode::Unknown(keycode)
          }
        }
        _ => KeyCode::Unknown(keycode)
      }
  }
  let resolved_text = match text {
    Some(_) => text
    None =>
      match code {
        KeyCode::Space => Some(" ")
        _ => None
      }
  }
  { code, modifiers, text: resolved_text, is_repeat: false }
}

///|
/// Normalizes a Windows Win32 virtual-key code (VK_*) into a platform-independent KeyEvent.
pub fn KeyEvent::from_win32_vk(
  vk : Int,
  modifiers : Modifiers,
  text? : String? = None,
) -> KeyEvent {
  let code = match vk {
    0x0D => KeyCode::Enter
    0x1B => KeyCode::Escape
    0x08 => KeyCode::Backspace
    0x09 => KeyCode::Tab
    0x20 => KeyCode::Space
    0x2E => KeyCode::Delete
    0x26 => KeyCode::Up
    0x28 => KeyCode::Down
    0x25 => KeyCode::Left
    0x27 => KeyCode::Right
    0x21 => KeyCode::PageUp
    0x22 => KeyCode::PageDown
    0x24 => KeyCode::Home
    0x23 => KeyCode::End
    k if k >= 0x30 && k <= 0x39 => KeyCode::Char(k.unsafe_to_char())
    k if k >= 0x41 && k <= 0x5A => {
      let c_int = if modifiers.shift { k } else { k + 32 }
      KeyCode::Char(c_int.unsafe_to_char())
    }
    _ =>
      match text {
        Some(t) if t.length() > 0 => {
          let mut first : Char? = None
          for c in t {
            first = Some(c)
            break
          }
          match first {
            Some(c) => KeyCode::Char(c)
            None => KeyCode::Unknown(vk)
          }
        }
        _ => KeyCode::Unknown(vk)
      }
  }
  let resolved_text = match text {
    Some(_) => text
    None =>
      match code {
        KeyCode::Char(c) => {
          let sb = StringBuilder::new()
          sb.write_char(c)
          Some(sb.to_string())
        }
        KeyCode::Space => Some(" ")
        _ => None
      }
  }
  { code, modifiers, text: resolved_text, is_repeat: false }
}
