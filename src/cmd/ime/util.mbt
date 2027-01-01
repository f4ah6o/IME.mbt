///|
/// Native helper bindings. Text arguments are UTF-8 bytes so the C boundary
/// does not depend on MoonBit's internal string representation.
#borrow(command)
extern "C" fn cli_run_command(command : Bytes) -> Int32 = "cli_run_command"

///|
#borrow(dir, command)
extern "C" fn cli_run_command_in(dir : Bytes, command : Bytes) -> Int32 = "cli_run_command_in"

///|
#borrow(path)
extern "C" fn cli_mkdir_p(path : Bytes) -> Int32 = "cli_mkdir_p"

///|
#borrow(src, dst)
extern "C" fn cli_copy_file(src : Bytes, dst : Bytes) -> Int32 = "cli_copy_file"

///|
#borrow(path)
extern "C" fn cli_chmod_exec(path : Bytes) -> Int32 = "cli_chmod_exec"

///|
extern "C" fn cli_os() -> Int32 = "cli_os"

///|
extern "C" fn cli_is_tty_raw() -> Int32 = "cli_is_tty"

///|
extern "C" fn cli_tui_begin() -> Unit = "cli_tui_begin"

///|
extern "C" fn cli_tui_end() -> Unit = "cli_tui_end"

///|
extern "C" fn cli_read_key() -> Int32 = "cli_read_key"

///|
#borrow(path)
extern "C" fn cli_file_exists(path : Bytes) -> Int32 = "cli_file_exists"

///|
#borrow(path)
extern "C" fn cli_dir_exists(path : Bytes) -> Int32 = "cli_dir_exists"

///|
#borrow(path)
extern "C" fn cli_read_file_load(path : Bytes) -> Int32 = "cli_read_file_load"

///|
extern "C" fn cli_read_file_byte(index : Int32) -> Int32 = "cli_read_file_byte"

///|
#borrow(path, data)
extern "C" fn cli_write_file(path : Bytes, data : Bytes, len : Int32) -> Int32 = "cli_write_file"

///|
#borrow(path)
extern "C" fn cli_list_dir_load(path : Bytes) -> Int32 = "cli_list_dir_load"

///|
extern "C" fn cli_list_dir_byte(index : Int32) -> Int32 = "cli_list_dir_byte"

///|
fn cli_cstr(text : String) -> Bytes {
  let arr = @encoding.string_to_utf8(text).to_array()
  arr.push(b'\x00')
  Bytes::from_array(arr)
}

///|
pub fn platform_name() -> String {
  match cli_os() {
    0 => "linux"
    1 => "macos"
    2 => "windows"
    _ => "unknown"
  }
}

///|
pub fn is_tty() -> Bool {
  cli_is_tty_raw() != 0
}

///|
pub fn run_command(command : String) -> Int32 {
  cli_run_command(@encoding.string_to_utf8(command))
}

///|
pub fn run_command_in(dir : String, command : String) -> Int32 {
  cli_run_command_in(
    @encoding.string_to_utf8(dir),
    @encoding.string_to_utf8(command),
  )
}

///|
pub fn ensure_dir(path : String) -> Bool {
  cli_mkdir_p(@encoding.string_to_utf8(path)) == 0
}

///|
pub fn copy_file(src : String, dst : String) -> Bool {
  cli_copy_file(@encoding.string_to_utf8(src), @encoding.string_to_utf8(dst)) ==
  0
}

///|
pub fn chmod_exec(path : String) -> Bool {
  cli_chmod_exec(@encoding.string_to_utf8(path)) == 0
}

///|
pub fn path_join(a : String, b : String) -> String {
  if a == "" {
    b
  } else if a.has_suffix("/") || a.has_suffix("\\") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
pub fn path_basename(path : String) -> String {
  let parts = path.split("/").collect()
  let mut i = parts.length() - 1
  while i >= 0 {
    let part : String = parts[i].to_owned()
    if part != "" {
      return part
    }
    i = i - 1
  }
  path
}

///|
pub fn path_parent(path : String) -> String {
  let mut end = path.length() - 1
  while end >= 0 && path[end].to_int() == 47 {
    end = end - 1
  }
  while end >= 0 && path[end].to_int() != 47 {
    end = end - 1
  }
  if end <= 0 {
    if path.length() > 0 && path[0].to_int() == 47 {
      "/"
    } else {
      ""
    }
  } else {
    path[0:end].to_owned()
  }
}

///|
pub fn shell_quote(s : String) -> String {
  if cli_os() == 2 {
    // cmd.exe: wrap in double quotes and escape embedded quotes.
    "\"" + s.replace_all(old="\"", new="\\\"") + "\""
  } else {
    "'" + s.replace_all(old="'", new="'\\''") + "'"
  }
}

///|
/// Escape text for XML element content (IBus component XML, Info.plist).
pub fn xml_escape(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&apos;")
}

///|
pub fn read_text(path : String) -> String? {
  let len = cli_read_file_load(cli_cstr(path))
  if len < 0 {
    return None
  }
  let arr : Array[Byte] = []
  let mut i = 0
  while i < len {
    arr.push(cli_read_file_byte(i).to_byte())
    i = i + 1
  }
  Some(@encoding.utf8_to_string(Bytes::from_array(arr)))
}

///|
pub fn write_text(path : String, content : String) -> Bool {
  let data = @encoding.string_to_utf8(content)
  cli_write_file(cli_cstr(path), data, data.length()) != 0
}

///|
pub fn file_exists(path : String) -> Bool {
  cli_file_exists(cli_cstr(path)) != 0
}

///|
pub fn dir_exists(path : String) -> Bool {
  cli_dir_exists(cli_cstr(path)) != 0
}

///|
pub fn list_dir(path : String) -> Array[String] {
  let out : Array[String] = []
  let len = cli_list_dir_load(cli_cstr(path))
  if len <= 0 {
    return out
  }
  let arr : Array[Byte] = []
  let mut i = 0
  while i < len {
    arr.push(cli_list_dir_byte(i).to_byte())
    i = i + 1
  }
  let text = @encoding.utf8_to_string(Bytes::from_array(arr))
  for part in text.split("\n") {
    let name : String = part.to_owned()
    if name != "" {
      out.push(name)
    }
  }
  out
}

///|
pub fn home_dir() -> String {
  match @env.get_env_var("HOME") {
    Some(value) => value
    None =>
      match @env.get_env_var("USERPROFILE") {
        Some(value) => value
        None => "."
      }
  }
}

///|
pub fn env_or(name : String, fallback : String) -> String {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fallback
  }
}

///|
fn hex_chars() -> Array[Char] {
  "0123456789abcdef".to_array()
}

///|
fn hex2(value : Int32) -> String {
  let chars = hex_chars()
  let hi = (value >> 4) & 0xF
  let lo = value & 0xF
  String::from_array([chars[hi], chars[lo]])
}

///|
fn ascii_upper(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    out.write_char(c.to_ascii_uppercase())
  }
  out.to_string()
}

///|
fn fallback_bytes(seed : UInt64) -> Array[Byte] {
  let out : Array[Byte] = []
  let mut x = seed
  let mut i = 0
  while i < 16 {
    x = x * 6364136223846793005UL + 1442695040888963407UL
    out.push(((x >> 24).to_uint() & 0xFFU).to_byte())
    i = i + 1
  }
  out
}

///|
/// Generate a RFC 4122 version-4-shaped identifier for manifests and CLSIDs.
pub fn generate_uuid(upper? : Bool, braces? : Bool) -> String {
  let raw : Array[Byte] = match @env.rand(16) {
    Some(bytes) => bytes.to_array()
    None => fallback_bytes(@env.now())
  }
  let arr = raw
  while arr.length() < 16 {
    arr.push(b'\x00')
  }
  arr[6] = ((arr[6].to_int() & 0x0F) | 0x40).to_byte()
  arr[8] = ((arr[8].to_int() & 0x3F) | 0x80).to_byte()
  let hex = StringBuilder()
  let mut i = 0
  while i < 16 {
    if i == 4 || i == 6 || i == 8 || i == 10 {
      hex.write_char('-')
    }
    hex.write_string(hex2(arr[i].to_int()))
    i = i + 1
  }
  let mut out = hex.to_string()
  if upper.unwrap_or(false) {
    out = ascii_upper(out)
  }
  if braces.unwrap_or(false) {
    out = "{" + out + "}"
  }
  out
}

///|
/// Slug used for generated file names and component ids.
pub fn slugify(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    if c.is_ascii_alphabetic() || c.is_ascii_digit() {
      out.write_char(c.to_ascii_lowercase())
    } else if c == '-' || c == '_' {
      out.write_char(c)
    } else if c == ' ' || c == '.' {
      out.write_char('-')
    }
  }
  let result = out.to_string()
  if result == "" {
    "my-ime"
  } else {
    result
  }
}

///|
pub fn escape_moonbit_string(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '\\' => out.write_string("\\\\")
      '"' => out.write_string("\\\"")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}
