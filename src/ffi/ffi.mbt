///|
priv struct FfiRuntime {
  manager : @ime.SessionManager
  romaji : @romaji_kana.RomajiKanaIme
  skk : @skk.SkkIme
  ai : @ai_ime.AiIme
  mut active_engine : Int
  mut last_patch_utf8 : Bytes
  mut async_buf : Array[Byte]
}

///|
let rt : FfiRuntime = {
  manager: @ime.SessionManager::new(),
  romaji: @romaji_kana.RomajiKanaIme::new(),
  skk: @skk.SkkIme::new(),
  ai: @ai_ime.AiIme::new(),
  active_engine: 0,
  last_patch_utf8: Bytes::make(0, b'\x00'),
  async_buf: [],
}

///|
fn decode_modifiers(bits : Int) -> @ime.Modifiers {
  {
    shift: (bits & 1) != 0,
    ctrl: (bits & 2) != 0,
    alt: (bits & 4) != 0,
    meta: (bits & 8) != 0,
    caps_lock: (bits & 16) != 0,
  }
}

///|
fn scalar_to_opt_string(scalar : Int) -> String? {
  if scalar > 0 && scalar <= 0x10FFFF && !(scalar >= 0xD800 && scalar <= 0xDFFF) {
    let sb = StringBuilder()
    sb.write_char(scalar.unsafe_to_char())
    Some(sb.to_string())
  } else {
    None
  }
}

///|
fn store_patch(patch : @ime.TurnPatch) -> Int {
  let json = @protocol.turn_patch_to_json(patch)
  let bytes = @encoding.string_to_utf8_bytes(json)
  rt.last_patch_utf8 = bytes
  bytes.length()
}

///|
fn dispatch_key_active(session_id : UInt64, event : @ime.KeyEvent) -> @ime.TurnPatch {
  match rt.active_engine {
    1 => rt.manager.dispatch_key(rt.skk, session_id, event)
    2 => rt.manager.dispatch_key(rt.ai, session_id, event)
    _ => rt.manager.dispatch_key(rt.romaji, session_id, event)
  }
}

///|
#export_name("ime_mbt_select_engine")
pub fn ime_mbt_select_engine(engine_kind : Int) -> Int {
  if engine_kind >= 0 && engine_kind <= 2 {
    rt.active_engine = engine_kind
    1
  } else {
    0
  }
}

///|
#export_name("ime_mbt_create_session")
pub fn ime_mbt_create_session() -> UInt64 {
  rt.manager.create_session()
}

///|
#export_name("ime_mbt_destroy_session")
pub fn ime_mbt_destroy_session(session_id : UInt64) -> Int {
  if rt.manager.destroy_session(session_id) {
    1
  } else {
    0
  }
}

///|
#export_name("ime_mbt_generation")
pub fn ime_mbt_generation(session_id : UInt64) -> UInt64 {
  match rt.manager.generation(session_id) {
    Some(g) => g
    None => 0UL
  }
}

///|
#export_name("ime_mbt_on_key_xkb")
pub fn ime_mbt_on_key_xkb(session_id : UInt64, keysym : Int, mods : Int) -> Int {
  let ev = @ime.KeyEvent::from_xkb_keysym(keysym, decode_modifiers(mods))
  store_patch(dispatch_key_active(session_id, ev))
}

///|
#export_name("ime_mbt_on_key_macos")
pub fn ime_mbt_on_key_macos(
  session_id : UInt64,
  keycode : Int,
  mods : Int,
  scalar : Int,
) -> Int {
  let ev = @ime.KeyEvent::from_macos_keycode(
    keycode,
    decode_modifiers(mods),
    text=scalar_to_opt_string(scalar),
  )
  store_patch(dispatch_key_active(session_id, ev))
}

///|
#export_name("ime_mbt_on_key_win32")
pub fn ime_mbt_on_key_win32(
  session_id : UInt64,
  vk : Int,
  mods : Int,
  scalar : Int,
) -> Int {
  let ev = @ime.KeyEvent::from_win32_vk(
    vk,
    decode_modifiers(mods),
    text=scalar_to_opt_string(scalar),
  )
  store_patch(dispatch_key_active(session_id, ev))
}

///|
#export_name("ime_mbt_reset")
pub fn ime_mbt_reset(session_id : UInt64) -> Int {
  let patch = match rt.active_engine {
    1 => rt.manager.dispatch_reset(rt.skk, session_id)
    2 => rt.manager.dispatch_reset(rt.ai, session_id)
    _ => rt.manager.dispatch_reset(rt.romaji, session_id)
  }
  store_patch(patch)
}

///|
#export_name("ime_mbt_focus_in")
pub fn ime_mbt_focus_in(session_id : UInt64) -> Int {
  let patch = match rt.active_engine {
    1 => rt.manager.dispatch_focus_in(rt.skk, session_id)
    2 => rt.manager.dispatch_focus_in(rt.ai, session_id)
    _ => rt.manager.dispatch_focus_in(rt.romaji, session_id)
  }
  store_patch(patch)
}

///|
#export_name("ime_mbt_focus_out")
pub fn ime_mbt_focus_out(session_id : UInt64) -> Int {
  let patch = match rt.active_engine {
    1 => rt.manager.dispatch_focus_out(rt.skk, session_id)
    2 => rt.manager.dispatch_focus_out(rt.ai, session_id)
    _ => rt.manager.dispatch_focus_out(rt.romaji, session_id)
  }
  store_patch(patch)
}

///|
#export_name("ime_mbt_patch_json_len")
pub fn ime_mbt_patch_json_len() -> Int {
  rt.last_patch_utf8.length()
}

///|
#export_name("ime_mbt_patch_json_byte")
pub fn ime_mbt_patch_json_byte(index : Int) -> Int {
  if index < 0 || index >= rt.last_patch_utf8.length() {
    -1
  } else {
    rt.last_patch_utf8[index].to_int()
  }
}

///|
#export_name("ime_mbt_clear_patch_json")
pub fn ime_mbt_clear_patch_json() -> Int {
  rt.last_patch_utf8 = Bytes::make(0, b'\x00')
  1
}

///|
#export_name("ime_mbt_async_begin")
pub fn ime_mbt_async_begin() -> Int {
  rt.async_buf = []
  1
}

///|
#export_name("ime_mbt_async_push_byte")
pub fn ime_mbt_async_push_byte(byte : Int) -> Int {
  rt.async_buf.push((byte & 0xFF).to_byte())
  rt.async_buf.length()
}

///|
#export_name("ime_mbt_dispatch_async_response")
pub fn ime_mbt_dispatch_async_response(
  session_id : UInt64,
  ticket_id : UInt64,
  generation : UInt64,
) -> Int {
  let bytes = Bytes::from_array(rt.async_buf)
  rt.async_buf = []
  let text = @encoding.utf8_bytes_to_string(bytes)
  let list = if text.length() > 0 {
    @ime.CandidateList::new([@ime.Candidate::new(text, label="1")], selected_index=0)
  } else {
    @ime.CandidateList::empty()
  }
  let resp : @ime.AsyncResponse = {
    ticket: { ticket_id, session_id, generation, payload: "" },
    patch: { ..@ime.TurnPatch::noop(), consumed: true, candidates: Some(list) },
  }
  let patch = match rt.active_engine {
    1 => rt.manager.dispatch_async_response(rt.skk, resp)
    2 => rt.manager.dispatch_async_response(rt.ai, resp)
    _ => rt.manager.dispatch_async_response(rt.romaji, resp)
  }
  store_patch(patch)
}
