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
/// Dictionary candidates for a converted kana reading. Unknown readings fall
/// back to the reading itself.
fn romaji_candidates(kana : String) -> Array[String] {
  match kana {
    "こんにちは" => ["こんにちは", "今日は", "こんにちは。"]
    "にほんご" => ["日本語", "にほんご"]
    "かんじ" => ["漢字", "感じ"]
    "あい" => ["AI", "愛"]
    "かな" => ["かな", "仮名"]
    "にほん" => ["日本", "にほん"]
    "すき" => ["好き"]
    "たべる" => ["食べる"]
    _ => [kana]
  }
}

///|
/// Sample romaji-to-kana IME with dictionary conversion and candidate
/// selection. Typing builds hiragana in the preedit; Space starts conversion
/// (and moves the selection once candidates are shown); Enter commits the
/// selected candidate; Escape cancels; Backspace edits the composition.
pub struct RomajiIME {
  mut buffer : RomajiBuffer
  mut composing : Bool
  mut candidates : Array[String]
  mut selected : Int32
  mut showing : Bool
}

///|
pub fn RomajiIME::new() -> RomajiIME {
  {
    buffer: RomajiBuffer::new(),
    composing: false,
    candidates: [],
    selected: 0,
    showing: false,
  }
}

///|
fn RomajiIME::reset(self : RomajiIME) -> Unit {
  self.buffer = RomajiBuffer::new()
  self.composing = false
  self.candidates = []
  self.selected = 0
  self.showing = false
}

///|
fn RomajiIME::move_selection(
  self : RomajiIME,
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
  cx.set_preedit(self.candidates[next])
}

///|
fn RomajiIME::update_edit_preedit(self : RomajiIME, cx : @ime.Context) -> Unit {
  let text = self.buffer.display()
  if text == "" {
    self.reset()
    cx.clear_preedit()
  } else {
    self.composing = true
    cx.set_preedit(text)
  }
}

///|
fn RomajiIME::handle_key(
  self : RomajiIME,
  event : @ime.KeyEvent,
  cx : @ime.Context,
) -> @ime.KeyAction {
  match event.key {
    @ime.Char(c) =>
      if c.is_ascii_alphabetic() {
        if self.showing {
          self.showing = false
          self.candidates = []
          self.selected = 0
          cx.hide_candidates()
        }
        self.composing = true
        self.buffer.feed_char(c)
        cx.set_preedit(self.buffer.display())
        @ime.Consumed
      } else if self.composing {
        if self.showing {
          self.showing = false
          self.candidates = []
          self.selected = 0
          cx.hide_candidates()
        }
        self.buffer.flush()
        self.buffer.kana = self.buffer.kana + c.to_string()
        cx.set_preedit(self.buffer.display())
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Space =>
      if self.showing {
        self.move_selection(1, cx)
        @ime.Consumed
      } else if self.composing {
        self.buffer.flush()
        let kana = self.buffer.kana
        if kana == "" {
          self.reset()
          cx.clear_preedit()
          @ime.Consumed
        } else {
          self.candidates = romaji_candidates(kana)
          self.selected = 0
          self.showing = true
          cx.show_candidates(self.candidates, selected=0)
          cx.set_preedit(self.candidates[0])
          @ime.Consumed
        }
      } else {
        @ime.Forward
      }
    @ime.Down =>
      if self.showing {
        self.move_selection(1, cx)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Up =>
      if self.showing {
        self.move_selection(-1, cx)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Enter =>
      if self.showing && self.candidates.length() > 0 {
        let text = self.candidates[self.selected]
        self.reset()
        cx.commit(text)
        @ime.Consumed
      } else if self.composing {
        self.buffer.flush()
        let text = self.buffer.kana
        self.reset()
        if text == "" {
          cx.cancel()
        } else {
          cx.commit(text)
        }
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Escape =>
      if self.showing || self.composing {
        self.reset()
        cx.cancel()
        @ime.Consumed
      } else {
        @ime.Forward
      }
    @ime.Backspace =>
      if self.showing {
        self.showing = false
        self.candidates = []
        self.selected = 0
        cx.hide_candidates()
        let _ = self.buffer.backspace()
        self.update_edit_preedit(cx)
        @ime.Consumed
      } else if self.composing {
        let _ = self.buffer.backspace()
        self.update_edit_preedit(cx)
        @ime.Consumed
      } else {
        @ime.Forward
      }
    _ => @ime.Forward
  }
}

///|
pub impl @ime.InputMethod for RomajiIME with fn on_key(self, event, cx) {
  self.handle_key(event, cx)
}

///|
pub impl @ime.InputMethod for RomajiIME with fn on_reset(self, _cx) {
  self.reset()
}

///|
pub impl @ime.InputMethod for RomajiIME with fn on_deactivate(self, _cx) {
  self.reset()
}

///|
pub impl @ime.InputMethod for RomajiIME with fn on_candidate_select(
  self,
  index,
  cx,
) {
  if self.showing && index >= 0 && index < self.candidates.length() {
    self.selected = index
    cx.set_preedit(self.candidates[index])
  }
}
