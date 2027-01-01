///|
#derive(Debug, Eq)
pub(all) struct ImeConfig {
  name : String
  display_name : String
  version : String
  engine : String
  targets : Array[String]
}

///|
pub fn ImeConfig::default(name : String) -> ImeConfig {
  {
    name,
    display_name: name,
    version: "0.1.0",
    engine: "romaji",
    targets: ["wayland", "ibus", "fcitx5", "macos_imk", "windows_tsf"],
  }
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut start = 0
  let mut end = chars.length()
  while start < end &&
    (chars[start] == ' ' || chars[start] == '\t' || chars[start] == '\r') {
    start = start + 1
  }
  while end > start &&
    (chars[end - 1] == ' ' || chars[end - 1] == '\t' || chars[end - 1] == '\r') {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn unquote_toml_string(raw : String) -> String {
  let s = trim_ascii(raw)
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  if chars.length() >= 2 && chars[0] == '"' && chars[chars.length() - 1] == '"' {
    let sb = StringBuilder()
    for i = 1; i < chars.length() - 1; i = i + 1 {
      sb.write_char(chars[i])
    }
    sb.to_string()
  } else {
    s
  }
}

///|
fn split_lines(s : String) -> Array[String] {
  let lines : Array[String] = []
  let mut sb = StringBuilder()
  for c in s {
    if c == '\n' {
      lines.push(sb.to_string())
      sb = StringBuilder()
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  lines.push(sb.to_string())
  lines
}

///|
fn split_kv(line : String) -> (String, String)? {
  let chars : Array[Char] = []
  for c in line {
    chars.push(c)
  }
  let mut eq_idx = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '=' {
      eq_idx = i
      break
    }
  }
  if eq_idx <= 0 {
    return None
  }
  let kb = StringBuilder()
  for i = 0; i < eq_idx; i = i + 1 {
    kb.write_char(chars[i])
  }
  let vb = StringBuilder()
  for i = eq_idx + 1; i < chars.length(); i = i + 1 {
    vb.write_char(chars[i])
  }
  Some((trim_ascii(kb.to_string()), trim_ascii(vb.to_string())))
}

///|
/// Parses a minimal `ime.toml` manifest (`[ime]` and `[targets]` sections).
pub fn parse_ime_toml(content : String) -> ImeConfig {
  let mut name = "ime-mbt-app"
  let mut display_name = ""
  let mut version = "0.1.0"
  let mut engine = "romaji"
  let targets : Array[String] = []
  let mut section = ""
  for raw_line in split_lines(content) {
    let line = trim_ascii(raw_line)
    if line.length() == 0 || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") {
      section = line
      continue
    }
    match split_kv(line) {
      Some((k, v)) =>
        if section == "[ime]" || section == "" {
          match k {
            "name" => name = unquote_toml_string(v)
            "display_name" => display_name = unquote_toml_string(v)
            "version" => version = unquote_toml_string(v)
            "engine" => engine = unquote_toml_string(v)
            _ => ()
          }
        } else if section == "[targets]" {
          if v == "true" {
            targets.push(k)
          }
        }
      None => ()
    }
  }
  if display_name.length() == 0 {
    display_name = name
  }
  let resolved_targets = if targets.length() == 0 {
    ["wayland", "ibus", "fcitx5"]
  } else {
    targets
  }
  { name, display_name, version, engine, targets: resolved_targets }
}

///|
pub fn render_ime_toml(cfg : ImeConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("[ime]\n")
  sb.write_string("name = \"" + cfg.name + "\"\n")
  sb.write_string("display_name = \"" + cfg.display_name + "\"\n")
  sb.write_string("version = \"" + cfg.version + "\"\n")
  sb.write_string("engine = \"" + cfg.engine + "\"\n\n")
  sb.write_string("[targets]\n")
  for t in cfg.targets {
    sb.write_string(t + " = true\n")
  }
  sb.to_string()
}
