///|
/// Contents of `ime.toml`, the project manifest consumed by every CLI command.
#derive(Eq, Debug)
pub(all) struct Manifest {
  mut id : String
  mut name : String
  mut bundle_id : String
  mut language : String
  mut version : String
  mut tsf_clsid : String
  mut tsf_profile_guid : String
  mut ui : String
  mut description : String
  mut worker_cmd : String
}

///|
pub fn Manifest::default() -> Manifest {
  {
    id: "my-ime",
    name: "My IME",
    bundle_id: "com.example.inputmethod.MyIME",
    language: "ja",
    version: "0.1.0",
    tsf_clsid: "{00000000-0000-4000-8000-000000000001}",
    tsf_profile_guid: "{00000000-0000-4000-8000-000000000002}",
    ui: "native",
    description: "Input method built with ime.mbt",
    worker_cmd: "",
  }
}

///|
fn unquote(value : String) -> String {
  let v : String = value.trim().to_owned()
  let chars = v.to_array()
  let n = chars.length()
  if n >= 2 &&
    (
      (chars[0] == '"' && chars[n - 1] == '"') ||
      (chars[0] == '\'' && chars[n - 1] == '\'')
    ) {
    v[1:n - 1].to_owned()
  } else {
    v
  }
}

///|
fn strip_inline_comment(line : String) -> String {
  let chars = line.to_array()
  let out = StringBuilder()
  let mut in_string = false
  let mut quote : Char = '"'
  for c in chars {
    if in_string {
      out.write_char(c)
      if c == quote {
        in_string = false
      }
    } else if c == '"' || c == '\'' {
      in_string = true
      quote = c
      out.write_char(c)
    } else if c == '#' {
      break
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// Parse the small TOML subset used by `ime.toml`. Unknown keys are ignored,
/// so newer manifests remain readable by older CLIs.
pub fn Manifest::from_toml(text : String) -> Manifest {
  let manifest = Manifest::default()
  for raw_line in text.split("\n") {
    let line : String = strip_inline_comment(raw_line.to_owned())
      .trim()
      .to_owned()
    if line == "" || line.has_prefix("#") || line.has_prefix("[") {
      continue
    }
    match line.split_once("=") {
      Some((key_view, value_view)) => {
        let key : String = key_view.trim().to_owned()
        let value = unquote(value_view.to_owned())
        match key {
          "id" => manifest.id = value
          "name" => manifest.name = value
          "bundle_id" => manifest.bundle_id = value
          "language" => manifest.language = value
          "version" => manifest.version = value
          "tsf_clsid" => manifest.tsf_clsid = value
          "tsf_profile_guid" => manifest.tsf_profile_guid = value
          "ui" => manifest.ui = value
          "description" => manifest.description = value
          "worker_cmd" => manifest.worker_cmd = value
          _ => ()
        }
      }
      None => ()
    }
  }
  manifest
}

///|
pub fn Manifest::from_dir(dir : String) -> Manifest? {
  match read_text(path_join(dir, "ime.toml")) {
    Some(text) => Some(Manifest::from_toml(text))
    None => None
  }
}

///|
fn toml_string(value : String) -> String {
  "\"" +
  value.replace_all(old="\\", new="\\\\").replace_all(old="\"", new="\\\"") +
  "\""
}

///|
pub fn Manifest::to_toml(self : Manifest) -> String {
  let out = StringBuilder()
  out.write_string("# ime.mbt project manifest\n")
  out.write_string("id = " + toml_string(self.id) + "\n")
  out.write_string("name = " + toml_string(self.name) + "\n")
  out.write_string("bundle_id = " + toml_string(self.bundle_id) + "\n")
  out.write_string("language = " + toml_string(self.language) + "\n")
  out.write_string("version = " + toml_string(self.version) + "\n")
  out.write_string("tsf_clsid = " + toml_string(self.tsf_clsid) + "\n")
  out.write_string(
    "tsf_profile_guid = " + toml_string(self.tsf_profile_guid) + "\n",
  )
  out.write_string("ui = " + toml_string(self.ui) + "\n")
  out.write_string("description = " + toml_string(self.description) + "\n")
  out.write_string(
    "# Optional async worker command, e.g. \"python3 scripts/zenz_worker_example.py\" (empty disables async).\n",
  )
  out.write_string("worker_cmd = " + toml_string(self.worker_cmd) + "\n")
  out.to_string()
}

///|
pub fn Manifest::new_project(name : String) -> Manifest {
  let slug = slugify(name)
  let pascal = pascal_case(name)
  let class_name = if pascal == "" { "MyIme" } else { pascal + "IME" }
  {
    id: slug,
    name,
    bundle_id: "com.example.inputmethod." + class_name,
    language: "ja",
    version: "0.1.0",
    tsf_clsid: generate_uuid(upper=true, braces=true),
    tsf_profile_guid: generate_uuid(upper=true, braces=true),
    ui: "native",
    description: name + " — an input method built with ime.mbt",
    worker_cmd: "",
  }
}

///|
pub fn pascal_case(text : String) -> String {
  let slug = slugify(text)
  let builder = StringBuilder()
  for part in slug.split("-") {
    let s : String = part.to_owned()
    if s != "" {
      let chars = s.to_array()
      builder.write_char(chars[0].to_ascii_uppercase())
      if chars.length() > 1 {
        builder.write_string(s[1:].to_owned())
      }
    }
  }
  let result = builder.to_string()
  if result == "" {
    "MyIme"
  } else {
    result
  }
}
