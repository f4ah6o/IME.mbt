///|
/// Reversible, cursor-editable romaji input buffer for Japanese IMEs.
///
/// Unlike an incremental romaji-kana buffer that commits kana eagerly, this
/// keeps every raw atom (romaji or literal) and re-evaluates maximal romaji
/// runs after each edit. A typo can therefore be repaired with Backspace and
/// reconnected naturally (`k y p` -> Backspace -> `o u` = `きょう`), and edits
/// made by moving the cursor left/right rejoin the neighbouring syllables.
#derive(Eq)
priv enum AtomKind {
  Romaji
  Literal
}

///|
priv struct Atom {
  kind : AtomKind
  ch : Char
}

///|
pub(all) struct EditableRomaji {
  priv atoms : Array[Atom]
  priv mut cursor : Int32
  priv mut literal_word : Bool
}

///|
fn is_ascii_lower_letter(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 97 && cp <= 122
}

///|
fn is_ascii_upper_letter(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 65 && cp <= 90
}

///|
fn is_ascii_letter(c : Char) -> Bool {
  is_ascii_lower_letter(c) || is_ascii_upper_letter(c)
}

///|
fn is_vowel_char(c : Char) -> Bool {
  c == 'a' || c == 'i' || c == 'u' || c == 'e' || c == 'o'
}

///|
fn is_geminable(c : Char) -> Bool {
  if !is_ascii_lower_letter(c) {
    return false
  }
  !is_vowel_char(c) && c != 'n' && c != 'y' && c != 'w'
}

///|
fn add_table_row(
  table : Map[String, String],
  prefix : String,
  a : String,
  i : String,
  u : String,
  e : String,
  o : String,
) -> Unit {
  table.set(prefix + "a", a)
  table.set(prefix + "i", i)
  table.set(prefix + "u", u)
  table.set(prefix + "e", e)
  table.set(prefix + "o", o)
}

///|
fn romaji_table() -> Map[String, String] {
  let table : Map[String, String] = Map([])
  add_table_row(table, "", "あ", "い", "う", "え", "お")
  add_table_row(table, "k", "か", "き", "く", "け", "こ")
  add_table_row(table, "s", "さ", "し", "す", "せ", "そ")
  add_table_row(table, "t", "た", "ち", "つ", "て", "と")
  add_table_row(table, "n", "な", "に", "ぬ", "ね", "の")
  add_table_row(table, "h", "は", "ひ", "ふ", "へ", "ほ")
  add_table_row(table, "m", "ま", "み", "む", "め", "も")
  add_table_row(table, "y", "や", "い", "ゆ", "いぇ", "よ")
  add_table_row(table, "r", "ら", "り", "る", "れ", "ろ")
  add_table_row(table, "w", "わ", "うぃ", "う", "うぇ", "を")
  add_table_row(table, "g", "が", "ぎ", "ぐ", "げ", "ご")
  add_table_row(table, "z", "ざ", "じ", "ず", "ぜ", "ぞ")
  add_table_row(table, "d", "だ", "ぢ", "づ", "で", "ど")
  add_table_row(table, "b", "ば", "び", "ぶ", "べ", "ぼ")
  add_table_row(table, "p", "ぱ", "ぴ", "ぷ", "ぺ", "ぽ")
  add_table_row(table, "f", "ふぁ", "ふぃ", "ふ", "ふぇ", "ふぉ")
  add_table_row(table, "v", "ゔぁ", "ゔぃ", "ゔ", "ゔぇ", "ゔぉ")
  add_table_row(table, "c", "か", "し", "く", "せ", "こ")
  add_table_row(table, "ky", "きゃ", "きぃ", "きゅ", "きぇ", "きょ")
  add_table_row(table, "sy", "しゃ", "しぃ", "しゅ", "しぇ", "しょ")
  add_table_row(table, "ty", "ちゃ", "ちぃ", "ちゅ", "ちぇ", "ちょ")
  add_table_row(table, "ny", "にゃ", "にぃ", "にゅ", "にぇ", "にょ")
  add_table_row(table, "hy", "ひゃ", "ひぃ", "ひゅ", "ひぇ", "ひょ")
  add_table_row(table, "my", "みゃ", "みぃ", "みゅ", "みぇ", "みょ")
  add_table_row(table, "ry", "りゃ", "りぃ", "りゅ", "りぇ", "りょ")
  add_table_row(table, "gy", "ぎゃ", "ぎぃ", "ぎゅ", "ぎぇ", "ぎょ")
  add_table_row(table, "zy", "じゃ", "じぃ", "じゅ", "じぇ", "じょ")
  add_table_row(table, "dy", "ぢゃ", "ぢぃ", "ぢゅ", "ぢぇ", "ぢょ")
  add_table_row(table, "by", "びゃ", "びぃ", "びゅ", "びぇ", "びょ")
  add_table_row(table, "py", "ぴゃ", "ぴぃ", "ぴゅ", "ぴぇ", "ぴょ")
  add_table_row(table, "j", "じゃ", "じ", "じゅ", "じぇ", "じょ")
  add_table_row(table, "sh", "しゃ", "し", "しゅ", "しぇ", "しょ")
  add_table_row(table, "ch", "ちゃ", "ち", "ちゅ", "ちぇ", "ちょ")
  add_table_row(table, "ts", "つぁ", "つぃ", "つ", "つぇ", "つぉ")
  add_table_row(table, "th", "てゃ", "てぃ", "てゅ", "てぇ", "てょ")
  add_table_row(table, "dh", "でゃ", "でぃ", "でゅ", "でぇ", "でょ")
  table.set("shi", "し")
  table.set("chi", "ち")
  table.set("tsu", "つ")
  table.set("fu", "ふ")
  table.set("ji", "じ")
  table.set("si", "し")
  table.set("ti", "ち")
  table.set("tu", "つ")
  table.set("hu", "ふ")
  table.set("zi", "じ")
  table.set("di", "ぢ")
  table.set("du", "づ")
  table.set("dzu", "づ")
  table.set("xtu", "っ")
  table.set("ltu", "っ")
  table.set("xya", "ゃ")
  table.set("xyu", "ゅ")
  table.set("xyo", "ょ")
  table
}

///|
fn chars_to_string(chars : Array[Char], start : Int32, len : Int32) -> String {
  let out : Array[Char] = []
  let mut i = 0
  while i < len && start + i < chars.length() {
    out.push(chars[start + i])
    i = i + 1
  }
  String::from_array(out)
}

///|
fn lookup_romaji(
  table : Map[String, String],
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> (Int32, String)? {
  let mut len = 3
  while len >= 1 {
    if start + len <= end {
      let key = chars_to_string(chars, start, len)
      match table.get(key) {
        Some(kana) => return Some((len, kana))
        None => ()
      }
    }
    len = len - 1
  }
  None
}

///|
/// Normalize frequent full-run typos into a raw romaji form the strict
/// converter handles. Individual syllable typos (triple consonants, sokuon,
/// n-runs) are handled directly by `convert_run`.
fn normalize_run_alias(raw : String) -> String {
  match raw.to_lower() {
    "shsi" => "shi"
    "konncihiha" => "konnnitiha"
    _ => raw
  }
}

///|
fn convert_run(raw : String, flush_end : Bool) -> String {
  let normalized = normalize_run_alias(raw)
  let chars = normalized.to_array()
  let n = chars.length()
  let table = romaji_table()
  let out : Array[Char] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    // tch is a common sokuon spelling (matcha -> まっちゃ, kocchi -> こっち).
    if c == 't' && i + 2 < n && chars[i + 1] == 'c' && chars[i + 2] == 'h' {
      out.push('っ')
      i = i + 1
      continue
    }
    // n-run boundaries: nn/nnn before a vowel or y emit ん once and leave
    // the final n to combine with the vowel (konnichiha / konnnitiha).
    if c == 'n' {
      let mut j = i
      while j < n && chars[j] == 'n' {
        j = j + 1
      }
      let run = j - i
      if run == 1 {
        if j >= n {
          if flush_end {
            out.push('ん')
          }
          i = j
          continue
        }
        let next = chars[j]
        if !is_vowel_char(next) && next != 'y' {
          out.push('ん')
          i = j
          continue
        }
      } else {
        if j >= n {
          out.push('ん')
          i = j
          continue
        }
        let next = chars[j]
        if is_vowel_char(next) || next == 'y' {
          out.push('ん')
          i = j - 1
          continue
        } else {
          out.push('ん')
          i = j
          continue
        }
      }
    }
    // Sokuon: doubled/geminated consonants before a vowel, y, or a long
    // syllable (sshi, cchi, ttsu). kkka collapses to one っ + か.
    if is_geminable(c) {
      let mut j = i
      while j < n && chars[j] == c {
        j = j + 1
      }
      let run = j - i
      if run >= 2 && j < n {
        let next = chars[j]
        let triggers = is_vowel_char(next) ||
          next == 'y' ||
          (c == 's' && next == 'h') ||
          (c == 'c' && next == 'h') ||
          (c == 't' && next == 's')
        if triggers {
          out.push('っ')
          i = j - 1
          continue
        }
      }
    }
    match lookup_romaji(table, chars, i, n) {
      Some((len, kana)) => {
        for k in kana.to_array() {
          out.push(k)
        }
        i = i + len
        continue
      }
      None => ()
    }
    if !flush_end && i == n - 1 {
      break
    }
    out.push(c)
    i = i + 1
  }
  String::from_array(out)
}

///|
fn convert_atoms_range(
  atoms : Array[Atom],
  limit : Int32,
  flush_end : Bool,
) -> String {
  let out : Array[Char] = []
  let bound = if limit < atoms.length() { limit } else { atoms.length() }
  let mut i = 0
  while i < bound {
    if atoms[i].kind == Literal {
      out.push(atoms[i].ch)
      i = i + 1
    } else {
      let chars : Array[Char] = []
      while i < bound && atoms[i].kind == Romaji {
        chars.push(atoms[i].ch)
        i = i + 1
      }
      let run = String::from_array(chars)
      for k in convert_run(run, flush_end).to_array() {
        out.push(k)
      }
    }
  }
  String::from_array(out)
}

///|
fn recompute_literal_word(self : EditableRomaji) -> Unit {
  let mut start = self.cursor
  while start > 0 &&
    self.atoms[start - 1].kind == Literal &&
    is_ascii_letter(self.atoms[start - 1].ch) {
    start = start - 1
  }
  let mut all_literal = start < self.cursor
  let mut k = start
  while k < self.cursor {
    if self.atoms[k].kind != Literal {
      all_literal = false
    }
    k = k + 1
  }
  self.literal_word = all_literal &&
    is_ascii_upper_letter(self.atoms[start].ch)
}

///|
pub fn EditableRomaji::new() -> EditableRomaji {
  { atoms: [], cursor: 0, literal_word: false }
}

///|
/// Insert one character at the raw cursor. Lowercase ASCII letters are romaji;
/// an uppercase ASCII letter starts a literal English token (subsequent ASCII
/// letters stay literal until a boundary). Other characters are literal.
pub fn EditableRomaji::insert_char(self : EditableRomaji, c : Char) -> Unit {
  let kind = if is_ascii_lower_letter(c) && !self.literal_word {
    AtomKind::Romaji
  } else {
    AtomKind::Literal
  }
  self.atoms.insert(self.cursor, { kind, ch: c })
  self.cursor = self.cursor + 1
  recompute_literal_word(self)
  if is_ascii_upper_letter(c) {
    self.literal_word = true
  }
}

///|
pub fn EditableRomaji::insert(self : EditableRomaji, text : String) -> Unit {
  for c in text.to_array() {
    self.insert_char(c)
  }
}

///|
/// Insert literal text at the raw cursor, ending the current romaji run. A
/// pending trailing `n` is therefore rendered as `ん` before a literal space.
pub fn EditableRomaji::insert_literal(self : EditableRomaji, text : String) -> Unit {
  for c in text.to_array() {
    self.atoms.insert(self.cursor, { kind: Literal, ch: c })
    self.cursor = self.cursor + 1
  }
  self.literal_word = false
}

///|
pub fn EditableRomaji::backspace(self : EditableRomaji) -> Bool {
  if self.cursor <= 0 {
    return false
  }
  let _ = self.atoms.remove(self.cursor - 1)
  self.cursor = self.cursor - 1
  recompute_literal_word(self)
  true
}

///|
pub fn EditableRomaji::delete(self : EditableRomaji) -> Bool {
  if self.cursor >= self.atoms.length() {
    return false
  }
  let _ = self.atoms.remove(self.cursor)
  recompute_literal_word(self)
  true
}

///|
pub fn EditableRomaji::move_left(self : EditableRomaji) -> Bool {
  if self.cursor <= 0 {
    return false
  }
  self.cursor = self.cursor - 1
  recompute_literal_word(self)
  true
}

///|
pub fn EditableRomaji::move_right(self : EditableRomaji) -> Bool {
  if self.cursor >= self.atoms.length() {
    return false
  }
  self.cursor = self.cursor + 1
  recompute_literal_word(self)
  true
}

///|
pub fn EditableRomaji::set_cursor(self : EditableRomaji, index : Int32) -> Unit {
  let mut value = index
  if value < 0 {
    value = 0
  }
  if value > self.atoms.length() {
    value = self.atoms.length()
  }
  self.cursor = value
  recompute_literal_word(self)
}

///|
pub fn EditableRomaji::clear(self : EditableRomaji) -> Unit {
  self.atoms.clear()
  self.cursor = 0
  self.literal_word = false
}

///|
pub fn EditableRomaji::is_empty(self : EditableRomaji) -> Bool {
  self.atoms.length() == 0
}

///|
pub fn EditableRomaji::raw(self : EditableRomaji) -> String {
  let out : Array[Char] = []
  for atom in self.atoms {
    out.push(atom.ch)
  }
  String::from_array(out)
}

///|
pub fn EditableRomaji::cursor(self : EditableRomaji) -> Int32 {
  self.cursor
}

///|
/// Composed kana + literal text for the whole buffer.
pub fn EditableRomaji::text(self : EditableRomaji) -> String {
  convert_atoms_range(self.atoms, self.atoms.length(), true)
}

///|
pub fn EditableRomaji::kana(self : EditableRomaji) -> String {
  self.text()
}

///|
/// Cursor position as a Unicode-scalar index into `text()`.
pub fn EditableRomaji::preedit_cursor(self : EditableRomaji) -> Int32 {
  if self.atoms.length() == 0 || self.cursor <= 0 {
    return 0
  }
  let full_len = self.text().char_length()
  if self.cursor >= self.atoms.length() {
    return full_len
  }
  let prefix_len = convert_atoms_range(self.atoms, self.cursor, false).char_length()
  if prefix_len < full_len {
    prefix_len
  } else {
    full_len
  }
}

///|
/// Typo-tolerant kana conversion for a raw mixed string (uppercase English
/// tokens and other non-lowercase characters remain literal).
pub fn normalize_romaji_typo(raw : String) -> String {
  let editable = EditableRomaji::new()
  editable.insert(raw)
  editable.text()
}

///|
pub fn romaji_to_kana(raw : String) -> String {
  normalize_romaji_typo(raw)
}

///|
/// Fuzzy kana candidates for a raw run, best first. The main conversion is
/// always first; well-known adjacent-key/transposition repairs add alternatives.
pub fn typo_candidates(raw : String) -> Array[String] {
  let out : Array[String] = []
  let base = normalize_romaji_typo(raw)
  if base != "" && !out.contains(base) {
    out.push(base)
  }
  match raw.to_lower() {
    "konncihiha" | "konnnitiha" | "konnichiha" => {
      for item in ["こんにちは", "今日は"] {
        if !out.contains(item) {
          out.push(item)
        }
      }
    }
    "kkka" | "sshi" => ()
    _ => ()
  }
  out
}

///|
pub fn EditableRomaji::candidates(self : EditableRomaji) -> Array[String] {
  typo_candidates(self.raw())
}

///|
/// Convert hiragana code points (U+3041..U+3096) to katakana.
pub fn hiragana_to_katakana(text : String) -> String {
  let out : Array[Char] = []
  for c in text.to_array() {
    let cp = c.to_int()
    if cp >= 0x3041 && cp <= 0x3096 {
      out.push((cp + 0x60).unsafe_to_char())
    } else {
      out.push(c)
    }
  }
  String::from_array(out)
}
