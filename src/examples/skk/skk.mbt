///|
/// Romaji-to-kana syllable table. Keys are lowercase ASCII romaji and values
/// are the kana each syllable produces. Entries that are prefixes of longer
/// entries (for example "k" -> "ka", "ky") are recognized as incomplete input.
fn romaji_table() -> Array[(String, String)] {
  [
    ("a", "あ"),
    ("i", "い"),
    ("u", "う"),
    ("e", "え"),
    ("o", "お"),
    ("ka", "か"),
    ("ki", "き"),
    ("ku", "く"),
    ("ke", "け"),
    ("ko", "こ"),
    ("sa", "さ"),
    ("si", "し"),
    ("shi", "し"),
    ("su", "す"),
    ("se", "せ"),
    ("so", "そ"),
    ("ta", "た"),
    ("ti", "ち"),
    ("chi", "ち"),
    ("tu", "つ"),
    ("tsu", "つ"),
    ("te", "て"),
    ("to", "と"),
    ("na", "な"),
    ("ni", "に"),
    ("nu", "ぬ"),
    ("ne", "ね"),
    ("no", "の"),
    ("ha", "は"),
    ("hi", "ひ"),
    ("hu", "ふ"),
    ("fu", "ふ"),
    ("he", "へ"),
    ("ho", "ほ"),
    ("ma", "ま"),
    ("mi", "み"),
    ("mu", "む"),
    ("me", "め"),
    ("mo", "も"),
    ("ya", "や"),
    ("yu", "ゆ"),
    ("yo", "よ"),
    ("ye", "いぇ"),
    ("ra", "ら"),
    ("ri", "り"),
    ("ru", "る"),
    ("re", "れ"),
    ("ro", "ろ"),
    ("wa", "わ"),
    ("wi", "ゐ"),
    ("we", "ゑ"),
    ("wo", "を"),
    ("ga", "が"),
    ("gi", "ぎ"),
    ("gu", "ぐ"),
    ("ge", "げ"),
    ("go", "ご"),
    ("za", "ざ"),
    ("zi", "じ"),
    ("ji", "じ"),
    ("zu", "ず"),
    ("ze", "ぜ"),
    ("zo", "ぞ"),
    ("da", "だ"),
    ("di", "ぢ"),
    ("du", "づ"),
    ("de", "で"),
    ("do", "ど"),
    ("ba", "ば"),
    ("bi", "び"),
    ("bu", "ぶ"),
    ("be", "べ"),
    ("bo", "ぼ"),
    ("pa", "ぱ"),
    ("pi", "ぴ"),
    ("pu", "ぷ"),
    ("pe", "ぺ"),
    ("po", "ぽ"),
    ("fa", "ふぁ"),
    ("fi", "ふぃ"),
    ("fe", "ふぇ"),
    ("fo", "ふぉ"),
    ("va", "ゔぁ"),
    ("vi", "ゔぃ"),
    ("vu", "ゔ"),
    ("ve", "ゔぇ"),
    ("vo", "ゔぉ"),
    ("ca", "か"),
    ("ci", "し"),
    ("cu", "く"),
    ("ce", "せ"),
    ("co", "こ"),
    ("kya", "きゃ"),
    ("kyi", "きぃ"),
    ("kyu", "きゅ"),
    ("kye", "きぇ"),
    ("kyo", "きょ"),
    ("sya", "しゃ"),
    ("syi", "しぃ"),
    ("syu", "しゅ"),
    ("sye", "しぇ"),
    ("syo", "しょ"),
    ("sha", "しゃ"),
    ("shu", "しゅ"),
    ("she", "しぇ"),
    ("sho", "しょ"),
    ("tya", "ちゃ"),
    ("tyi", "ちぃ"),
    ("tyu", "ちゅ"),
    ("tye", "ちぇ"),
    ("tyo", "ちょ"),
    ("cha", "ちゃ"),
    ("chu", "ちゅ"),
    ("che", "ちぇ"),
    ("cho", "ちょ"),
    ("nya", "にゃ"),
    ("nyi", "にぃ"),
    ("nyu", "にゅ"),
    ("nye", "にぇ"),
    ("nyo", "にょ"),
    ("hya", "ひゃ"),
    ("hyi", "ひぃ"),
    ("hyu", "ひゅ"),
    ("hye", "ひぇ"),
    ("hyo", "ひょ"),
    ("mya", "みゃ"),
    ("myi", "みぃ"),
    ("myu", "みゅ"),
    ("mye", "みぇ"),
    ("myo", "みょ"),
    ("rya", "りゃ"),
    ("ryi", "りぃ"),
    ("ryu", "りゅ"),
    ("rye", "りぇ"),
    ("ryo", "りょ"),
    ("gya", "ぎゃ"),
    ("gyi", "ぎぃ"),
    ("gyu", "ぎゅ"),
    ("gye", "ぎぇ"),
    ("gyo", "ぎょ"),
    ("zya", "じゃ"),
    ("zyi", "じぃ"),
    ("zyu", "じゅ"),
    ("zye", "じぇ"),
    ("zyo", "じょ"),
    ("ja", "じゃ"),
    ("ju", "じゅ"),
    ("je", "じぇ"),
    ("jo", "じょ"),
    ("dya", "ぢゃ"),
    ("dyi", "ぢぃ"),
    ("dyu", "ぢゅ"),
    ("dye", "ぢぇ"),
    ("dyo", "ぢょ"),
    ("bya", "びゃ"),
    ("byi", "びぃ"),
    ("byu", "びゅ"),
    ("bye", "びぇ"),
    ("byo", "びょ"),
    ("pya", "ぴゃ"),
    ("pyi", "ぴぃ"),
    ("pyu", "ぴゅ"),
    ("pye", "ぴぇ"),
    ("pyo", "ぴょ"),
    ("tsa", "つぁ"),
    ("tsi", "つぃ"),
    ("tse", "つぇ"),
    ("tso", "つぉ"),
    ("tha", "てゃ"),
    ("thi", "てぃ"),
    ("thu", "てゅ"),
    ("the", "てぇ"),
    ("tho", "てょ"),
  ]
}

///|
fn lookup_romaji(key : String) -> String? {
  for pair in romaji_table() {
    if pair.0 == key {
      return Some(pair.1)
    }
  }
  None
}

///|
fn is_romaji_prefix(key : String) -> Bool {
  for pair in romaji_table() {
    if pair.0.has_prefix(key) {
      return true
    }
  }
  false
}

///|
fn is_vowel(c : Char) -> Bool {
  c == 'a' || c == 'i' || c == 'u' || c == 'e' || c == 'o'
}

///|
fn is_geminable(c : Char) -> Bool {
  c == 'k' || c == 's' || c == 't' || c == 'p' || c == 'c'
}

///|
/// Incremental romaji-to-kana buffer. `kana` holds converted hiragana and
/// `pending` holds the romaji tail that may still become a longer syllable.
struct RomajiBuffer {
  mut kana : String
  mut pending : String
}

///|
fn RomajiBuffer::new() -> RomajiBuffer {
  { kana: "", pending: "", }
}

///|
fn RomajiBuffer::display(self : RomajiBuffer) -> String {
  // A pending "n" (or "nn", which is one ん unless a vowel/y follows) is shown
  // as ん so trailing n input looks converted while typing.
  let tail = match self.pending {
    "n" => "ん"
    "nn" => "ん"
    _ => self.pending
  }
  self.kana + tail
}

///|
fn RomajiBuffer::feed_char(self : RomajiBuffer, c : Char) -> Unit {
  let ch = if c.is_ascii_uppercase() { c.to_ascii_lowercase() } else { c }
  let buf : Array[Char] = self.pending.to_array()
  buf.push(ch)
  while buf.length() > 0 {
    let s = String::from_array(buf)
    match lookup_romaji(s) {
      Some(kana) => {
        self.kana = self.kana + kana
        buf.clear()
        continue
      }
      None => ()
    }
    if is_romaji_prefix(s) {
      break
    }
    // "nn" is ambiguous: the first n is ん and the second n starts the next
    // syllable when a vowel or y follows (konnichiha -> こんにちは is wrong, so
    // keep the second n pending for "ni"); otherwise the pair is a single ん.
    if buf.length() >= 2 && buf[0] == 'n' && buf[1] == 'n' {
      if buf.length() == 2 {
        break
      }
      let following = buf[2]
      self.kana = self.kana + "ん"
      let _ = buf.remove(0)
      if !is_vowel(following) && following != 'y' {
        let _ = buf.remove(0)
      }
      continue
    }
    // "n" followed by a consonant other than y/n becomes ん; the consonant
    // stays pending as the start of the next syllable.
    if buf[0] == 'n' &&
      buf.length() >= 2 &&
      !is_vowel(buf[1]) &&
      buf[1] != 'y' &&
      buf[1] != 'n' {
      self.kana = self.kana + "ん"
      let _ = buf.remove(0)
      continue
    }
    // Doubled consonants produce the sokuon っ and keep one consonant pending.
    if buf.length() >= 2 && buf[0] == buf[1] && is_geminable(buf[0]) {
      self.kana = self.kana + "っ"
      let _ = buf.remove(0)
      continue
    }
    // "tch" (as in matcha) also produces っ; the "ch" stays pending.
    if buf.length() >= 2 && buf[0] == 't' && buf[1] == 'c' {
      self.kana = self.kana + "っ"
      let _ = buf.remove(0)
      continue
    }
    // Unconvertible character: emit it literally and keep reducing the tail.
    self.kana = self.kana + buf[0].to_string()
    let _ = buf.remove(0)
  }
  self.pending = String::from_array(buf)
}

///|
/// Finalize the pending tail before conversion or commit: a lone "n" becomes
/// ん, other leftovers are emitted literally.
fn RomajiBuffer::flush(self : RomajiBuffer) -> Unit {
  if self.pending == "" {
    return
  }
  let buf : Array[Char] = self.pending.to_array()
  while buf.length() > 0 {
    let s = String::from_array(buf)
    match lookup_romaji(s) {
      Some(kana) => {
        self.kana = self.kana + kana
        buf.clear()
        continue
      }
      None => ()
    }
    if buf.length() == 1 && buf[0] == 'n' {
      self.kana = self.kana + "ん"
      buf.clear()
      continue
    }
    if buf.length() == 2 && buf[0] == 'n' && buf[1] == 'n' {
      self.kana = self.kana + "ん"
      buf.clear()
      continue
    }
    self.kana = self.kana + buf[0].to_string()
    let _ = buf.remove(0)
  }
  self.pending = ""
}

///|
/// Remove the last pending romaji character, or else the last kana character.
fn RomajiBuffer::backspace(self : RomajiBuffer) -> Bool {
  if self.pending == "nn" {
    self.pending = ""
    return true
  }
  if self.pending != "" {
    let buf = self.pending.to_array()
    let _ = buf.pop()
    self.pending = String::from_array(buf)
    return true
  }
  let chars = self.kana.to_array()
  if chars.length() == 0 {
    return false
  }
  let _ = chars.pop()
  self.kana = String::from_array(chars)
  true
}

///|
/// Convert hiragana scalars in `text` to katakana; other scalars pass through.
fn to_katakana(text : String) -> String {
  let out : Array[Char] = []
  for c in text.to_array() {
    let code = c.to_int()
    if code >= 0x3041 && code <= 0x3093 {
      out.push((code + 0x60).unsafe_to_char())
    } else {
      out.push(c)
    }
  }
  String::from_array(out)
}

///|
#derive(Eq, Debug)
enum SkkMode {
  Direct
  Hiragana
  Katakana
}

///|
#derive(Eq, Debug)
enum SkkState {
  Idle
  Heading
  Selecting
}

///|
/// Dictionary for the sample SKK IME. Keys are hiragana headings; okurigana
/// typed after `*` is appended to each candidate.
fn skk_dictionary(key : String) -> Array[String] {
  match key {
    "かな" => ["かな", "仮名"]
    "にほんご" => ["日本語", "にほんご"]
    "かんじ" => ["漢字", "感じ"]
    "こんにちは" => ["こんにちは", "今日は", "こんにちは。"]
    "にほん" => ["日本", "にほん"]
    "たべ" => ["食べ"]
    "あい" => ["愛", "AI"]
    "すき" => ["好き"]
    "てすと" => ["テスト"]
    _ => [key]
  }
}

///|
/// Sample SKK-style IME.
///
/// Modes:
/// - Direct: keys pass through to the application.
/// - Hiragana (default): typing romaji builds a ▽ heading in the preedit.
/// - Katakana: typing romaji builds a direct katakana preedit.
///
/// In Hiragana mode Space turns the ▽ heading into ▼ candidate selection,
/// `*` separates the dictionary heading from okurigana (tabe*ru -> 食べる),
/// Enter commits, Escape cancels and Backspace edits. `Key::Kana` cycles the
/// mode (Hiragana -> Katakana -> Direct -> Hiragana), `Key::Eisu` selects
/// Direct, and Ctrl+J / Ctrl+K / Ctrl+L select Hiragana / Katakana / Direct.
pub struct SkkIME {
  mut mode : SkkMode
  mut state : SkkState
  mut heading : RomajiBuffer
  mut in_okuri : Bool
  mut okuri : RomajiBuffer
  mut candidates : Array[String]
  mut selected : Int32
}

///|
pub fn SkkIME::new() -> SkkIME {
  {
    mode: Hiragana,
    state: Idle,
    heading: RomajiBuffer::new(),
    in_okuri: false,
    okuri: RomajiBuffer::new(),
    candidates: [],
    selected: 0,
  }
}

///|
fn SkkIME::reset_composition(self : SkkIME) -> Unit {
  self.state = Idle
  self.heading = RomajiBuffer::new()
  self.in_okuri = false
  self.okuri = RomajiBuffer::new()
  self.candidates = []
  self.selected = 0
}

///|
fn SkkIME::is_composing(self : SkkIME) -> Bool {
  self.state != Idle ||
  self.heading.display() != "" ||
  self.okuri.display() != ""
}

///|
fn SkkIME::cancel_active(self : SkkIME, cx : @ime.Context) -> Unit {
  if self.is_composing() {
    self.reset_composition()
    cx.cancel()
  }
}

///|
fn SkkIME::heading_preedit(self : SkkIME) -> String {
  let mut text = "▽" + self.heading.display()
  if self.in_okuri {
    text = text + "*" + self.okuri.display()
  }
  text
}

///|
fn SkkIME::katakana_preedit(self : SkkIME) -> String {
  to_katakana(self.heading.display())
}

///|
fn SkkIME::move_selection(
  self : SkkIME,
  delta : Int32,
  cx : @ime.Context,
) -> Unit {
  let n = self.candidates.length()
  if n == 0 {
    return
  }
  let next = ((self.selected + delta) % n + n) % n
  self.selected = next
  cx.select_candidate(next)
  cx.set_preedit("▼" + self.candidates[next])
}

///|
/// ▽ heading -> ▼ candidate selection.
fn SkkIME::convert(self : SkkIME, cx : @ime.Context) -> Unit {
  self.heading.flush()
  let key = self.heading.kana
  let mut okuri = ""
  if self.in_okuri {
    self.okuri.flush()
    okuri = self.okuri.kana
  }
  let base = skk_dictionary(key)
  let items : Array[String] = []
  for cand in base {
    items.push(cand + okuri)
  }
  if items.length() == 0 {
    items.push(key + okuri)
  }
  self.candidates = items
  self.selected = 0
  self.state = Selecting
  cx.show_candidates(items, selected=0)
  cx.set_preedit("▼" + items[0])
}

///|
fn SkkIME::commit_heading(self : SkkIME, cx : @ime.Context) -> Unit {
  self.heading.flush()
  let mut text = self.heading.kana
  if self.in_okuri {
    self.okuri.flush()
    text = text + self.okuri.kana
  }
  self.reset_composition()
  cx.commit(text)
}

///|
fn SkkIME::commit_katakana(self : SkkIME, cx : @ime.Context) -> Unit {
  self.heading.flush()
  let text = to_katakana(self.heading.kana)
  self.reset_composition()
  cx.commit(text)
}

///|
fn SkkIME::heading_backspace(self : SkkIME, cx : @ime.Context) -> Unit {
  if self.in_okuri {
    if self.okuri.backspace() {
      cx.set_preedit(self.heading_preedit())
      return
    }
    // The okurigana is empty: remove the `*` boundary instead.
    self.in_okuri = false
    self.okuri = RomajiBuffer::new()
    cx.set_preedit(self.heading_preedit())
    return
  }
  let _ = self.heading.backspace()
  if self.heading.display() == "" {
    self.reset_composition()
    cx.clear_preedit()
  } else {
    self.state = Heading
    cx.set_preedit(self.heading_preedit())
  }
}

///|
fn SkkIME::on_key_idle(
  self : SkkIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  if event.modifiers.ctrl {
    return @ime.Forward
  }
  match self.mode {
    Direct => @ime.Forward
    Hiragana =>
      match event.key {
        @ime.Char(c) =>
          if c.is_ascii_alphabetic() {
            self.reset_composition()
            self.state = Heading
            self.heading.feed_char(c)
            cx.set_preedit(self.heading_preedit())
            @ime.Consumed
          } else {
            @ime.Forward
          }
        _ => @ime.Forward
      }
    Katakana =>
      match event.key {
        @ime.Char(c) =>
          if c.is_ascii_alphabetic() {
            self.heading.feed_char(c)
            cx.set_preedit(self.katakana_preedit())
            @ime.Consumed
          } else if self.heading.display() != "" {
            // Append literal punctuation to the katakana composition.
            self.heading.flush()
            self.heading.kana = self.heading.kana + c.to_string()
            cx.set_preedit(self.katakana_preedit())
            @ime.Consumed
          } else {
            @ime.Forward
          }
        @ime.Space =>
          if self.heading.display() != "" {
            self.commit_katakana(cx)
            @ime.Consumed
          } else {
            @ime.Forward
          }
        @ime.Enter =>
          if self.heading.display() != "" {
            self.commit_katakana(cx)
            @ime.Consumed
          } else {
            @ime.Forward
          }
        @ime.Escape =>
          if self.heading.display() != "" {
            self.reset_composition()
            cx.cancel()
            @ime.Consumed
          } else {
            @ime.Forward
          }
        @ime.Backspace =>
          if self.heading.display() != "" {
            let _ = self.heading.backspace()
            if self.heading.display() == "" {
              self.reset_composition()
              cx.clear_preedit()
            } else {
              cx.set_preedit(self.katakana_preedit())
            }
            @ime.Consumed
          } else {
            @ime.Forward
          }
        _ => @ime.Forward
      }
  }
}

///|
fn SkkIME::on_key_heading(
  self : SkkIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  if event.modifiers.ctrl {
    return @ime.Consumed
  }
  match event.key {
    @ime.Char(c) =>
      if c == '*' {
        if !self.in_okuri && self.heading.display() != "" {
          self.heading.flush()
          self.in_okuri = true
          self.okuri = RomajiBuffer::new()
          cx.set_preedit(self.heading_preedit())
        }
        @ime.Consumed
      } else if c.is_ascii_alphabetic() {
        if self.in_okuri {
          self.okuri.feed_char(c)
        } else {
          self.heading.feed_char(c)
        }
        cx.set_preedit(self.heading_preedit())
        @ime.Consumed
      } else {
        if self.in_okuri {
          self.okuri.flush()
          self.okuri.kana = self.okuri.kana + c.to_string()
        } else {
          self.heading.flush()
          self.heading.kana = self.heading.kana + c.to_string()
        }
        cx.set_preedit(self.heading_preedit())
        @ime.Consumed
      }
    @ime.Space => {
      self.convert(cx)
      @ime.Consumed
    }
    @ime.Enter => {
      self.commit_heading(cx)
      @ime.Consumed
    }
    @ime.Escape => {
      self.reset_composition()
      cx.cancel()
      @ime.Consumed
    }
    @ime.Backspace => {
      self.heading_backspace(cx)
      @ime.Consumed
    }
    _ => @ime.Consumed
  }
}

///|
fn SkkIME::on_key_selecting(
  self : SkkIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  if event.modifiers.ctrl {
    return @ime.Consumed
  }
  match event.key {
    @ime.Space => {
      self.move_selection(1, cx)
      @ime.Consumed
    }
    @ime.Down => {
      self.move_selection(1, cx)
      @ime.Consumed
    }
    @ime.Up => {
      self.move_selection(-1, cx)
      @ime.Consumed
    }
    @ime.Enter => {
      let text = self.candidates[self.selected]
      self.reset_composition()
      cx.commit(text)
      @ime.Consumed
    }
    @ime.Escape => {
      self.reset_composition()
      cx.cancel()
      @ime.Consumed
    }
    @ime.Backspace => {
      // Go back from ▼ to ▽ editing and delete the last character.
      self.state = Heading
      self.candidates = []
      self.selected = 0
      cx.hide_candidates()
      self.heading_backspace(cx)
      @ime.Consumed
    }
    _ => @ime.Consumed
  }
}

///|
fn SkkIME::handle_key(
  self : SkkIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match event.key {
    @ime.Kana => {
      self.cancel_active(cx)
      self.mode = match self.mode {
        Hiragana => Katakana
        Katakana => Direct
        Direct => Hiragana
      }
      return @ime.Consumed
    }
    @ime.Eisu => {
      self.cancel_active(cx)
      self.mode = Direct
      return @ime.Consumed
    }
    @ime.Char(c) =>
      if event.modifiers.ctrl {
        if c == 'j' || c == 'J' {
          self.cancel_active(cx)
          self.mode = Hiragana
          return @ime.Consumed
        }
        if c == 'k' || c == 'K' {
          self.cancel_active(cx)
          self.mode = Katakana
          return @ime.Consumed
        }
        if c == 'l' || c == 'L' {
          self.cancel_active(cx)
          self.mode = Direct
          return @ime.Consumed
        }
      }
    _ => ()
  }
  match self.state {
    Idle => self.on_key_idle(event, cx)
    Heading => self.on_key_heading(event, cx)
    Selecting => self.on_key_selecting(event, cx)
  }
}

///|
pub impl @ime.InputMethod for SkkIME with fn on_key(self, event, cx) {
  self.handle_key(event, cx)
}

///|
pub impl @ime.InputMethod for SkkIME with fn on_reset(self, _cx) {
  self.reset_composition()
}

///|
pub impl @ime.InputMethod for SkkIME with fn on_deactivate(self, _cx) {
  self.reset_composition()
}

///|
pub impl @ime.InputMethod for SkkIME with fn on_candidate_select(
  self,
  index,
  cx,
) {
  if self.state == Selecting && index >= 0 && index < self.candidates.length() {
    self.selected = index
    cx.set_preedit("▼" + self.candidates[index])
  }
}
