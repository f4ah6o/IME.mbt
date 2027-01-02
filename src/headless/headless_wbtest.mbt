///|
struct HeadlessTestIME {
  mut text : String
}

///|
fn HeadlessTestIME::new() -> HeadlessTestIME {
  { text: "", }
}

///|
impl @ime.InputMethod for HeadlessTestIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      self.text = self.text + String::from_array([c])
      cx.set_preedit(self.text)
      @ime.KeyAction::Consumed
    }
    @ime.Key::Space => {
      if self.text != "" {
        cx.show_candidates(["候補A", "候補B"], selected=0)
        ignore(cx.request_async("test_tag", self.text))
      }
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      cx.commit(self.text)
      self.text = ""
      @ime.KeyAction::Consumed
    }
    @ime.Key::Escape => {
      self.text = ""
      cx.cancel()
      @ime.KeyAction::Consumed
    }
    @ime.Key::Backspace => {
      if self.text != "" {
        let chars = self.text.to_array()
        let _ = chars.pop()
        self.text = String::from_array(chars)
        if self.text == "" {
          cx.clear_preedit()
        } else {
          cx.set_preedit(self.text)
        }
      } else {
        cx.delete_surrounding(1, 0)
      }
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

///|
impl @ime.InputMethod for HeadlessTestIME with fn on_async_result(
  self,
  result,
  cx,
) {
  if result.is_stale {
    return
  }
  if result.payload != "" {
    self.text = result.payload
    cx.set_preedit(result.payload)
    cx.show_candidates([result.payload + "1", result.payload + "2"], selected=1)
  }
}

///|
test "headless host types converts commits and records patches" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  assert_eq(host.patch_log().length(), 1)
  host.type_ascii("ab")
  assert_eq(host.buffer(), "")
  assert_eq(host.cursor_char(), 0)
  assert_eq(host.preedit().unwrap().plain_text(), "ab")
  assert_eq(host.client().preedit().unwrap().plain_text(), "ab")
  host.press_key(@ime.Key::Space)
  assert_eq(host.candidates().unwrap().items.length(), 2)
  assert_eq(host.tickets().length(), 1)
  assert_eq(host.last_patch().unwrap().consumed, true)
  assert_eq(host.last_patch().unwrap().async_requests.length(), 1)
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "ab")
  assert_eq(host.cursor_char(), 2)
  assert_true(host.preedit() is None)
  assert_true(host.candidates() is None)
  let patches = host.patch_log()
  assert_eq(patches.length(), 5)
  assert_eq(patches[4].commit_text, Some("ab"))
}

///|
test "headless host applies delete_surrounding to the virtual field" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  host.set_buffer("abc", cursor=3)
  host.press_key(@ime.Key::Backspace)
  assert_eq(host.buffer(), "ab")
  assert_eq(host.cursor_char(), 2)
  assert_eq(host.last_patch().unwrap().delete_before_chars, 1)
  assert_eq(host.last_patch().unwrap().delete_before_utf8, 1)
  // Emoji deletion must report 4 UTF-8 bytes and 2 UTF-16 units.
  host.set_buffer("x\u{1F600}", cursor=2)
  host.press_key(@ime.Key::Backspace)
  assert_eq(host.buffer(), "x")
  assert_eq(host.last_patch().unwrap().delete_before_utf8, 4)
  assert_eq(host.last_patch().unwrap().delete_before_utf16, 2)
}

///|
test "headless host async delivery and generation staleness" {
  let host = HeadlessHost::new(HeadlessTestIME::new())
  host.type_ascii("x")
  host.press_key(@ime.Key::Space)
  assert_eq(host.tickets().length(), 1)
  let result = host.deliver_async_at(-1, "AI").unwrap()
  assert_false(result.is_stale)
  assert_eq(host.tickets().length(), 0)
  assert_eq(host.preedit().unwrap().plain_text(), "AI")
  assert_eq(host.candidates().unwrap().selected, 1)
  // Request again, then type more input before the response arrives.
  host.press_key(@ime.Key::Space)
  let old_ticket = host.tickets()[0]
  host.type_ascii("y")
  let stale = host.deliver_async(old_ticket, "OLD")
  assert_true(stale.is_stale)
  assert_eq(host.session().generation() > 0UL, true)
  // Stale response must not overwrite the newer preedit.
  assert_eq(host.preedit().unwrap().plain_text(), "AIy")
  assert_eq(host.tickets().length(), 0)
  // Delivering with no pending ticket returns None.
  assert_true(host.deliver_async_at(-1, "x") is None)
  assert_true(host.session().generation() > 0UL)
  assert_true(!host.session().pending_tickets().contains(old_ticket))
}

///|
test "headless scenario JSON passes and fails with readable diffs" {
  let ok = run_scenario_json(
    "{\"name\":\"ok\",\"steps\":[{\"type\":\"ascii\",\"text\":\"ab\"},{\"type\":\"expect\",\"preedit\":\"ab\",\"buffer\":\"\",\"cursor\":0,\"pending\":0},{\"type\":\"key\",\"key\":\"Space\"},{\"type\":\"expect\",\"candidates\":[\"候補A\",\"候補B\"],\"selected\":0,\"pending\":1},{\"type\":\"async\",\"payload\":\"AI\"},{\"type\":\"expect\",\"preedit\":\"AI\",\"candidates\":[\"AI1\",\"AI2\"],\"selected\":1},{\"type\":\"key\",\"key\":\"Enter\"},{\"type\":\"expect\",\"buffer\":\"AI\",\"cursor\":2,\"preedit\":null,\"candidates\":null}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_true(ok.passed)
  assert_eq(ok.steps_run, 8)
  assert_eq(ok.failures.length(), 0)
  let bad = run_scenario_json(
    "{\"name\":\"bad\",\"steps\":[{\"type\":\"ascii\",\"text\":\"ab\"},{\"type\":\"expect\",\"preedit\":\"zz\",\"buffer\":\"nope\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_false(bad.passed)
  assert_eq(bad.failures.length(), 2)
  assert_true(bad.failures[0].contains("buffer"))
  assert_true(bad.failures[1].contains("preedit"))
  let invalid = run_scenario_json("{", fn() { HeadlessTestIME::new() })
  assert_false(invalid.passed)
  let unknown = run_scenario_json(
    "{\"name\":\"u\",\"steps\":[{\"type\":\"key\",\"key\":\"NotAKey\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_false(unknown.passed)
  assert_true(unknown.failures[0].contains("unknown key"))
}

///|
test "headless scenario supports set_buffer reset and cursor_rect" {
  let report = run_scenario_json(
    "{\"name\":\"misc\",\"initial_buffer\":\"hello\",\"initial_cursor\":5,\"steps\":[{\"type\":\"expect\",\"buffer\":\"hello\",\"cursor\":5},{\"type\":\"cursor_rect\",\"x\":5,\"y\":6,\"width\":7,\"height\":8},{\"type\":\"set_buffer\",\"text\":\"ab\",\"cursor\":1},{\"type\":\"ascii\",\"text\":\"x\"},{\"type\":\"expect\",\"preedit\":\"x\"},{\"type\":\"reset\"},{\"type\":\"expect\",\"preedit\":null,\"buffer\":\"ab\"}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_true(report.passed)
  assert_eq(report.failures.join("; "), "")
}

///|
struct StorageTestIME {
  mut value : String
  mut count : Int32
  mut restored : Bool
  loaded : Array[(String, Bytes)]
}

///|
fn StorageTestIME::new() -> StorageTestIME {
  { value: "", count: 0, restored: false, loaded: [] }
}

///|
fn StorageTestIME::with_log(
  loaded : Array[(String, Bytes)],
) -> StorageTestIME {
  { value: "", count: 0, restored: false, loaded }
}

///|
impl @ime.InputMethod for StorageTestIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      self.value = self.value + String::from_array([c])
      cx.set_preedit(self.value)
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      let data : Bytes = if self.count == 0 { b"one" } else { b"two" }
      // Same-key writes dedupe in place: only the last value for `history`
      // survives, keeping its first-seen position ahead of `profile`.
      cx.save_state("history", b"stale")
      cx.save_state("profile", b"p")
      cx.save_state("history", data)
      self.count = self.count + 1
      let text = if self.restored { self.value + "!" } else { self.value }
      self.restored = false
      cx.commit(text)
      self.value = ""
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

///|
impl @ime.InputMethod for StorageTestIME with fn on_load_state(
  self,
  key,
  data,
  cx,
) {
  self.loaded.push((key, data))
  if key == "history" && data == b"one" {
    self.restored = true
  }
  cx.set_preedit("")
}

///|
test "context save_state dedupes in place and session load_state delivers without advancing generation" {
  let loaded : Array[(String, Bytes)] = []
  let session = @ime.Session::new(StorageTestIME::with_log(loaded))
  assert_eq(session.generation(), 0UL)
  ignore(session.handle_key(@ime.KeyEvent::char('a')))
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Enter)))
  let committed = session.last_output().unwrap()
  assert_eq(committed.commit_text, Some("a"))
  assert_eq(committed.storage_writes.length(), 2)
  assert_eq(committed.storage_writes[0].key, "history")
  assert_eq(committed.storage_writes[0].data, b"one")
  assert_eq(committed.storage_writes[1].key, "profile")
  assert_eq(committed.storage_writes[1].data, b"p")
  assert_eq(@ime.EngineTurnOutput::empty().storage_writes.length(), 0)
  assert_eq(@ime.EngineTurnOutput::new(0UL, 1UL, None, None).storage_writes.length(), 0)
  // load_state dispatches on_load_state through a context and finishes the
  // turn output, but restoring state is not user input: the generation stays.
  let generation_before = session.generation()
  session.load_state("history", b"one")
  assert_eq(session.generation(), generation_before)
  assert_eq(loaded.length(), 1)
  assert_eq(loaded[0].0, "history")
  assert_eq(loaded[0].1, b"one")
  let restored_output = session.last_output().unwrap()
  assert_eq(restored_output.generation, generation_before)
  assert_eq(restored_output.commit_text, None)
  assert_true(restored_output.preedit is None)
  assert_eq(restored_output.storage_writes.length(), 0)
  // The restored state influences later input in the same session.
  ignore(session.handle_key(@ime.KeyEvent::char('b')))
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Enter)))
  assert_eq(session.last_output().unwrap().commit_text, Some("b!"))
  let second = session.last_output().unwrap()
  assert_eq(second.storage_writes.length(), 2)
  assert_eq(second.storage_writes[0].key, "history")
  assert_eq(second.storage_writes[0].data, b"two")
}

///|
test "headless host records storage writes and restores persisted state" {
  let host = HeadlessHost::new(StorageTestIME::new())
  assert_eq(host.storage().length(), 0)
  host.type_ascii("a")
  host.press_key(@ime.Key::Enter)
  assert_eq(host.buffer(), "a")
  assert_eq(host.storage().length(), 2)
  assert_eq(host.storage().get("history").unwrap(), b"one")
  assert_eq(host.storage().get("profile").unwrap(), b"p")
  let first_patch = host.last_patch().unwrap()
  assert_eq(first_patch.storage_writes.length(), 2)
  assert_eq(first_patch.storage_writes[0].key, "history")
  assert_eq(first_patch.storage_writes[0].data, b"one")
  // A later turn overwrites the same key: last write wins.
  host.type_ascii("b")
  host.press_key(@ime.Key::Enter)
  assert_eq(host.storage().get("history").unwrap(), b"two")
  // storage() returns a copy that cannot mutate host state.
  let copy = host.storage()
  copy.set("history", b"mutated")
  assert_eq(host.storage().get("history").unwrap(), b"two")
  // Build a fresh host from persisted storage: load_persisted runs in sorted
  // key order and each activation/load turn is recorded as a patch.
  let saved = host.storage()
  let loaded : Array[(String, Bytes)] = []
  let restored = HeadlessHost::new_with_storage(
    StorageTestIME::with_log(loaded),
    saved,
  )
  assert_eq(loaded.length(), 2)
  assert_eq(loaded[0].0, "history")
  assert_eq(loaded[0].1, b"two")
  assert_eq(loaded[1].0, "profile")
  assert_eq(loaded[1].1, b"p")
  assert_eq(restored.buffer(), "")
  assert_true(restored.preedit() is None)
  assert_eq(restored.patch_log().length(), 3)
  assert_eq(restored.patch_log()[0].storage_writes.length(), 0)
  assert_eq(restored.patch_log()[1].storage_writes.length(), 0)
  assert_eq(restored.patch_log()[2].storage_writes.length(), 0)
  assert_eq(restored.storage().get("history").unwrap(), b"two")
  // load_persisted on a live host dispatches every persisted key again.
  let loaded_again : Array[(String, Bytes)] = []
  let live = HeadlessHost::new(StorageTestIME::with_log(loaded_again))
  live.type_ascii("a")
  live.press_key(@ime.Key::Enter)
  let live_saved = live.storage()
  assert_eq(live_saved.get("history").unwrap(), b"one")
  live.load_persisted()
  assert_eq(loaded_again.length(), 2)
  assert_eq(loaded_again[0].0, "history")
  assert_eq(loaded_again[0].1, b"one")
  assert_eq(loaded_again[1].0, "profile")
  assert_eq(loaded_again[1].1, b"p")
  // Restored state changes subsequent behavior on the fresh host.
  let one_key : Map[String, Bytes] = Map([])
  one_key.set("history", b"one")
  let restored_one = HeadlessHost::new_with_storage(
    StorageTestIME::new(),
    one_key,
  )
  restored_one.type_ascii("c")
  restored_one.press_key(@ime.Key::Enter)
  assert_eq(restored_one.buffer(), "c!")
  // Without persisted state a fresh engine commits the plain text.
  let fresh = HeadlessHost::new(StorageTestIME::new())
  fresh.type_ascii("c")
  fresh.press_key(@ime.Key::Enter)
  assert_eq(fresh.buffer(), "c")
}

///|
struct SegmentTestIME {
  mut restored : Bool
  loaded : Array[(String, Bytes)]
}

///|
fn SegmentTestIME::new(loaded : Array[(String, Bytes)]) -> SegmentTestIME {
  { restored: false, loaded }
}

///|
impl @ime.InputMethod for SegmentTestIME with fn on_key(self, event, cx) {
  match event.key {
    @ime.Key::Char(c) => {
      match c {
        'a' =>
          cx.set_preedit_segments([
            { text: "AB", style: @ime.PreeditStyle::Active },
            { text: "C", style: @ime.PreeditStyle::Highlight },
            { text: "D", style: @ime.PreeditStyle::Underline },
          ])
        's' =>
          match cx.surrounding_text() {
            Some(st) => cx.set_preedit(st.text)
            None => ()
          }
        'r' =>
          if self.restored {
            cx.set_preedit("restored")
          } else {
            cx.set_preedit("fresh")
          }
        _ => cx.set_preedit(String::from_array([c]))
      }
      @ime.KeyAction::Consumed
    }
    @ime.Key::Enter => {
      cx.commit("x")
      cx.save_state("history", b"seg")
      @ime.KeyAction::Consumed
    }
    _ => @ime.KeyAction::Forward
  }
}

///|
impl @ime.InputMethod for SegmentTestIME with fn on_load_state(
  self,
  key,
  data,
  _cx,
) {
  self.loaded.push((key, data))
  if key == "history" && data == b"seg" {
    self.restored = true
  }
}

///|
test "scenario restart_session restores state and preserves committed buffer only" {
  let loaded : Array[(String, Bytes)] = []
  let report = run_scenario_json(
    "{\"name\":\"restart\",\"steps\":[" +
    "{\"type\":\"ascii\",\"text\":\"a\"}," +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"AB\",\"style\":\"active\"},{\"text\":\"C\",\"style\":\"highlight\"},{\"text\":\"D\",\"style\":\"underline\"}]}," +
    "{\"type\":\"key\",\"key\":\"Enter\"}," +
    "{\"type\":\"expect\",\"buffer\":\"x\",\"cursor\":1,\"preedit\":null}," +
    "{\"type\":\"restart_session\"}," +
    "{\"type\":\"expect\",\"buffer\":\"x\",\"cursor\":1,\"preedit\":null,\"candidates\":null,\"patches\":2}," +
    "{\"type\":\"key\",\"key\":\"s\"}," +
    "{\"type\":\"expect\",\"preedit\":\"x\"}," +
    "{\"type\":\"reset\"}," +
    "{\"type\":\"key\",\"key\":\"r\"}," +
    "{\"type\":\"expect\",\"preedit\":\"restored\"}]}",
    fn() { SegmentTestIME::new(loaded) },
  )
  assert_eq(report.failures.join("; "), "")
  assert_true(report.passed)
  assert_eq(report.steps_run, 11)
  assert_eq(loaded.length(), 1)
  assert_eq(loaded[0].0, "history")
  assert_eq(loaded[0].1, b"seg")
}

///|
test "expect.segments reports readable missing preedit count text and style failures" {
  let report = run_scenario_json(
    "{\"name\":\"segs\",\"steps\":[" +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"A\",\"style\":\"active\"}]}," +
    "{\"type\":\"ascii\",\"text\":\"a\"}," +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"AB\",\"style\":\"active\"}]}," +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"ZZ\",\"style\":\"active\"},{\"text\":\"C\",\"style\":\"highlight\"},{\"text\":\"D\",\"style\":\"underline\"}]}," +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"AB\",\"style\":\"inactive\"},{\"text\":\"C\",\"style\":\"highlight\"},{\"text\":\"D\",\"style\":\"underline\"}]}," +
    "{\"type\":\"expect\",\"segments\":[{\"style\":\"active\"}]}," +
    "{\"type\":\"expect\",\"segments\":[{\"text\":\"AB\"}]}]}",
    fn() { SegmentTestIME::new([]) },
  )
  assert_false(report.passed)
  assert_eq(report.failures.length(), 6)
  assert_true(report.failures[0].contains("segments expected 1 segment(s), got no preedit"))
  assert_true(report.failures[1].contains("segments count expected 1, got 3"))
  assert_true(report.failures[2].contains("segments[0] text expected \"ZZ\", got \"AB\""))
  assert_true(report.failures[3].contains("segments[0] style expected \"inactive\", got \"active\""))
  assert_true(report.failures[4].contains("segments[0] requires 'text'"))
  assert_true(report.failures[5].contains("segments[0] requires 'style'"))
}

///|
test "parse_scenario_key supports modifier chords" {
  let shift_left = parse_scenario_key("Shift+Left").unwrap()
  assert_eq(shift_left.key, @ime.Key::Left)
  assert_true(shift_left.modifiers.shift)
  assert_false(shift_left.modifiers.ctrl)
  assert_false(shift_left.modifiers.alt)
  assert_false(shift_left.modifiers.super_key)
  let shift_right = parse_scenario_key("shift+right").unwrap()
  assert_eq(shift_right.key, @ime.Key::Right)
  assert_true(shift_right.modifiers.shift)
  let shift_space = parse_scenario_key("Shift+Space").unwrap()
  assert_eq(shift_space.key, @ime.Key::Space)
  assert_true(shift_space.modifiers.shift)
  let shift_tab = parse_scenario_key("Shift+Tab").unwrap()
  assert_eq(shift_tab.key, @ime.Key::Tab)
  assert_true(shift_tab.modifiers.shift)
  let ctrl_j = parse_scenario_key("Ctrl+j").unwrap()
  assert_eq(ctrl_j.key, @ime.Key::Char('j'))
  assert_true(ctrl_j.modifiers.ctrl)
  assert_false(ctrl_j.modifiers.shift)
  let ctrl_shift_z = parse_scenario_key("Ctrl+Shift+Z").unwrap()
  assert_eq(ctrl_shift_z.key, @ime.Key::Char('Z'))
  assert_true(ctrl_shift_z.modifiers.ctrl)
  assert_true(ctrl_shift_z.modifiers.shift)
  assert_false(ctrl_shift_z.modifiers.alt)
  // Aliases and modifier order are accepted case-insensitively.
  let option_control = parse_scenario_key("Option+Control+x").unwrap()
  assert_eq(option_control.key, @ime.Key::Char('x'))
  assert_true(option_control.modifiers.alt)
  assert_true(option_control.modifiers.ctrl)
  assert_false(option_control.modifiers.super_key)
  let cmd_left = parse_scenario_key("cmd+Left").unwrap()
  assert_eq(cmd_left.key, @ime.Key::Left)
  assert_true(cmd_left.modifiers.super_key)
  let meta_f5 = parse_scenario_key("Meta+F5").unwrap()
  assert_eq(meta_f5.key, @ime.Key::F(5))
  assert_true(meta_f5.modifiers.super_key)
  let super_a = parse_scenario_key("Super+Alt+Shift+a").unwrap()
  assert_eq(super_a.key, @ime.Key::Char('a'))
  assert_true(super_a.modifiers.super_key)
  assert_true(super_a.modifiers.alt)
  assert_true(super_a.modifiers.shift)
  // Unmodified names and single characters keep their old behavior.
  let plain_space = parse_scenario_key("Space").unwrap()
  assert_eq(plain_space.key, @ime.Key::Space)
  assert_eq(plain_space.modifiers, @ime.Modifiers::none())
  let plain_char = parse_scenario_key("A").unwrap()
  assert_eq(plain_char.key, @ime.Key::Char('A'))
  assert_eq(plain_char.modifiers, @ime.Modifiers::none())
  let slash = parse_scenario_key("/").unwrap()
  assert_eq(slash.key, @ime.Key::Char('/'))
  // Unknown modifier, base or malformed chords return None.
  assert_true(parse_scenario_key("") is None)
  assert_true(parse_scenario_key("Hyper+Left") is None)
  assert_true(parse_scenario_key("Shift+NotAKey") is None)
  assert_true(parse_scenario_key("Shift+") is None)
  assert_true(parse_scenario_key("Ctrl+Shift") is None)
  assert_true(parse_scenario_key("AB") is None)
  assert_true(parse_scenario_key("+j") is None)
}

///|
test "scenario key steps accept modifier chords" {
  let report = run_scenario_json(
    "{\"name\":\"mods\",\"steps\":[" +
    "{\"type\":\"key\",\"key\":\"Shift+Left\"}," +
    "{\"type\":\"key\",\"key\":\"Ctrl+j\"}," +
    "{\"type\":\"expect\",\"preedit\":\"j\",\"buffer\":\"\"}," +
    "{\"type\":\"key\",\"key\":\"Escape\"}," +
    "{\"type\":\"expect\",\"preedit\":null}]}",
    fn() { HeadlessTestIME::new() },
  )
  assert_eq(report.failures.join("; "), "")
  assert_true(report.passed)
}
