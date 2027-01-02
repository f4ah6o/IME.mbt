///|
/// Runtime engine selector for the CLI. Wrapping the three built-in engines in
/// one enum lets the generic headless host be used without dynamic dispatch.
enum CliEngine {
  Romaji(@romaji.RomajiIME)
  Skk(@skk.SkkIME)
  Ai(@ai.AiIME)
  Mime(@mime.MimeIME)
}

///|
fn CliEngine::from_name(name : String) -> CliEngine {
  match name {
    "skk" => CliEngine::Skk(@skk.SkkIME::new())
    "ai" => CliEngine::Ai(@ai.AiIME::new())
    "mime" => CliEngine::Mime(@mime.MimeIME::new())
    _ => CliEngine::Romaji(@romaji.RomajiIME::new())
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_key(self, event, cx) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_key(im, event, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_key(im, event, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_key(im, event, cx)
    CliEngine::Mime(im) => @core.InputMethod::on_key(im, event, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_activate(self, cx) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_activate(im, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_activate(im, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_activate(im, cx)
    CliEngine::Mime(im) => @core.InputMethod::on_activate(im, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_deactivate(self, cx) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_deactivate(im, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_deactivate(im, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_deactivate(im, cx)
    CliEngine::Mime(im) => @core.InputMethod::on_deactivate(im, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_reset(self, cx) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_reset(im, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_reset(im, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_reset(im, cx)
    CliEngine::Mime(im) => @core.InputMethod::on_reset(im, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_surrounding_text(self, text, cx) {
  match self {
    CliEngine::Romaji(im) =>
      @core.InputMethod::on_surrounding_text(im, text, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_surrounding_text(im, text, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_surrounding_text(im, text, cx)
    CliEngine::Mime(im) => @core.InputMethod::on_surrounding_text(im, text, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_candidate_select(
  self,
  index,
  cx,
) {
  match self {
    CliEngine::Romaji(im) =>
      @core.InputMethod::on_candidate_select(im, index, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_candidate_select(im, index, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_candidate_select(im, index, cx)
    CliEngine::Mime(im) =>
      @core.InputMethod::on_candidate_select(im, index, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_async_result(self, result, cx) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_async_result(im, result, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_async_result(im, result, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_async_result(im, result, cx)
    CliEngine::Mime(im) =>
      @core.InputMethod::on_async_result(im, result, cx)
  }
}

///|
impl @core.InputMethod for CliEngine with fn on_load_state(
  self,
  key,
  data,
  cx,
) {
  match self {
    CliEngine::Romaji(im) => @core.InputMethod::on_load_state(im, key, data, cx)
    CliEngine::Skk(im) => @core.InputMethod::on_load_state(im, key, data, cx)
    CliEngine::Ai(im) => @core.InputMethod::on_load_state(im, key, data, cx)
    CliEngine::Mime(im) =>
      @core.InputMethod::on_load_state(im, key, data, cx)
  }
}

///|
fn key_from_cli_code(code : Int32) -> @core.KeyEvent? {
  match code {
    10001 => Some(@core.KeyEvent::new(@core.Key::Up))
    10002 => Some(@core.KeyEvent::new(@core.Key::Down))
    10003 => Some(@core.KeyEvent::new(@core.Key::Left))
    10004 => Some(@core.KeyEvent::new(@core.Key::Right))
    10005 => Some(@core.KeyEvent::new(@core.Key::Home))
    10006 => Some(@core.KeyEvent::new(@core.Key::End))
    10007 => Some(@core.KeyEvent::new(@core.Key::PageUp))
    10008 => Some(@core.KeyEvent::new(@core.Key::PageDown))
    10009 => Some(@core.KeyEvent::new(@core.Key::Delete))
    10010 => Some(@core.KeyEvent::new(@core.Key::Backspace))
    10011 => Some(@core.KeyEvent::new(@core.Key::Enter))
    10012 => Some(@core.KeyEvent::new(@core.Key::Escape))
    10013 => Some(@core.KeyEvent::new(@core.Key::Tab))
    _ =>
      if code < 0 || code > 0x10FFFF {
        None
      } else if code == 32 {
        Some(@core.KeyEvent::new(@core.Key::Space))
      } else {
        Some(@core.KeyEvent::char(code.unsafe_to_char()))
      }
  }
}

///|
fn key_from_name(name : String) -> @core.KeyEvent? {
  // Share the scenario parser so `<Shift+Left>`, `<Shift+Right>`,
  // `<Shift+Space>`, `<Shift+Tab>`, `<Ctrl+j>`, and named keys behave the same
  // in `--script` as in declarative scenarios.
  @headless.parse_scenario_key(name)
}

///|
fn execute_script(
  host : @headless.HeadlessHost[CliEngine],
  script : String,
) -> Unit {
  let chars = script.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '<' {
      let mut j = i + 1
      while j < chars.length() && chars[j] != '>' {
        j = j + 1
      }
      if j < chars.length() {
        let token_chars : Array[Char] = []
        let mut ti = i + 1
        while ti < j {
          token_chars.push(chars[ti])
          ti = ti + 1
        }
        let token = String::from_array(token_chars)
        if token.to_lower().has_prefix("async") {
          let payload = match token.find(":") {
            Some(idx) => {
              let token_chars2 = token.to_array()
              let out_chars : Array[Char] = []
              let mut pi = idx + 1
              while pi < token_chars2.length() {
                out_chars.push(token_chars2[pi])
                pi = pi + 1
              }
              String::from_array(out_chars)
            }
            None => "AI候補A|AI候補B|AI候補C"
          }
          ignore(host.deliver_async_at(-1, payload))
        } else {
          match key_from_name(token) {
            Some(event) => host.press_key_event(event)
            None => ()
          }
        }
        i = j + 1
        continue
      }
    }
    if c == '\n' || c == '\r' {
      host.press_key(@core.Key::Enter)
    } else if c == ' ' {
      host.press_key(@core.Key::Space)
    } else {
      host.press_key_event(@core.KeyEvent::char(c))
    }
    i = i + 1
  }
}

///|
fn render_state(
  host : @headless.HeadlessHost[CliEngine],
  renderer : @gpui.AsciiPopupRenderer,
  engine : String,
  frame : Int32,
  live : Bool,
) -> String {
  let out = StringBuilder()
  if live {
    out.write_string("\u{001b}[2J\u{001b}[H")
  }
  out.write_string("ime.mbt live inspector — engine=\{engine}\n")
  out.write_string(
    "buffer : \"\{host.buffer()}\"  cursor=\{host.cursor_char()}\n",
  )
  let preedit_text = match host.preedit() {
    Some(p) => {
      // Bracket the active conversion segment, e.g. "[餅]です". Non-active
      // segments (including plain single-segment preedits) render as-is.
      let text = StringBuilder()
      for segment in p.segments {
        if segment.style == @core.PreeditStyle::Active {
          text.write_string("[" + segment.text + "]")
        } else {
          text.write_string(segment.text)
        }
      }
      text.to_string()
    }
    None => ""
  }
  out.write_string("preedit: \"\{preedit_text}\"\n")
  let candidate_text = match host.candidates() {
    Some(list) => {
      let texts : Array[String] = []
      for item in list.items {
        texts.push(item.text)
      }
      texts.join(" | ")
    }
    None => ""
  }
  out.write_string("candidates: \{candidate_text}\n")
  let preedit = host.preedit()
  let candidates = host.candidates()
  let view : @gpui.CandidatePopupView = {
    preedit,
    candidates,
    theme: @gpui.PopupTheme::default(),
    inferring: host.tickets().length() > 0,
    spinner_frame: frame,
  }
  out.write_string("--- popup ---\n")
  out.write_string(renderer.render(view))
  out.write_string("\n--- async ---\n")
  out.write_string("pending jobs: \{host.tickets().length()}\n")
  out.write_string("patches: \{host.patch_log().length()}\n")
  match host.last_patch() {
    Some(patch) => out.write_string("last patch: \{patch.to_json_string()}\n")
    None => out.write_string("last patch: (none)\n")
  }
  if live {
    out.write_string(
      "\nType to compose. Space: convert, Enter: commit, Esc: cancel, arrows: select, Ctrl-C: quit.\n",
    )
  }
  out.to_string()
}

///|
fn demo_script(engine : String) -> String {
  match engine {
    "skk" => "kana<Space><Enter>"
    "ai" => "ai<Space><Async>"
    "mime" => "MIME<Shift+Space>desu<Space><Tab><Enter>"
    _ => "konnichiha<Space><Enter>"
  }
}

///|
fn run_tui(host : @headless.HeadlessHost[CliEngine], engine : String) -> Int32 {
  let renderer = @gpui.AsciiPopupRenderer::new()
  cli_tui_begin()
  let mut frame = 0
  let mut running = true
  while running {
    println(render_state(host, renderer, engine, frame, true))
    let code = cli_read_key()
    if code == -1 || code == -2 {
      running = false
    } else {
      match key_from_cli_code(code) {
        Some(event) => host.press_key_event(event)
        None => ()
      }
      // The TUI has no worker thread; simulate the LLM completion after the
      // next input so the async state can be inspected interactively.
      if host.tickets().length() > 0 {
        ignore(host.deliver_async_at(-1, "AI候補A|AI候補B|AI候補C"))
      }
      frame = frame + 1
    }
  }
  cli_tui_end()
  println(render_state(host, renderer, engine, frame, false))
  0
}

///|
/// `ime run [--backend tui|wayland|ibus] [--engine romaji|skk|ai|mime] [--script TEXT] [--demo] [--project DIR]`
pub fn cmd_run(args : Array[String]) -> Int32 {
  let mut backend = "tui"
  let mut engine = "romaji"
  let mut script = ""
  let mut demo = false
  let mut project = ""
  let mut i = 0
  while i < args.length() {
    match args[i] {
      "--backend" =>
        if i + 1 < args.length() {
          backend = args[i + 1]
          i = i + 1
        }
      "--engine" =>
        if i + 1 < args.length() {
          engine = args[i + 1]
          i = i + 1
        }
      "--script" =>
        if i + 1 < args.length() {
          script = args[i + 1]
          i = i + 1
        }
      "--demo" => demo = true
      "--project" =>
        if i + 1 < args.length() {
          project = args[i + 1]
          i = i + 1
        }
      _ => ()
    }
    i = i + 1
  }
  if project != "" {
    let status = run_command_in(project, "moon run src/daemon --target native")
    return status
  }
  if backend != "tui" {
    println(
      "ime run: backend '" +
      backend +
      "' is a native protocol daemon, not the TUI.",
    )
    println(
      "Build and run the corresponding package under src/platform/" +
      backend +
      ", or install it with `ime install --target " +
      backend +
      "`.",
    )
    return 2
  }
  let host = @headless.HeadlessHost::new(CliEngine::from_name(engine))
  let renderer = @gpui.AsciiPopupRenderer::new()
  if script != "" || demo || !is_tty() {
    let text = if script != "" { script } else { demo_script(engine) }
    execute_script(host, text)
    println(render_state(host, renderer, engine, 0, false))
    return 0
  }
  run_tui(host, engine)
}
