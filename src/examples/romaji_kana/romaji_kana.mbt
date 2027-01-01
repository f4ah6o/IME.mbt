///|
/// Pure MoonBit Romaji-to-Hiragana IME.
pub struct RomajiKanaIme {
  mut kana_buf : String
  mut romaji_buf : String
}

///|
pub fn RomajiKanaIme::new() -> RomajiKanaIme {
  { kana_buf: "", romaji_buf: "" }
}

///|
fn lookup_romaji(r : String) -> String? {
  match r {
    "a" => Some("あ")
    "i" => Some("い")
    "u" => Some("う")
    "e" => Some("え")
    "o" => Some("お")
    "ka" => Some("か")
    "ki" => Some("き")
    "ku" => Some("く")
    "ke" => Some("け")
    "ko" => Some("こ")
    "sa" => Some("さ")
    "si" | "shi" => Some("し")
    "su" => Some("す")
    "se" => Some("せ")
    "so" => Some("そ")
    "ta" => Some("た")
    "ti" | "chi" => Some("ち")
    "tu" | "tsu" => Some("つ")
    "te" => Some("て")
    "to" => Some("と")
    "na" => Some("な")
    "ni" => Some("に")
    "nu" => Some("ぬ")
    "ne" => Some("ね")
    "no" => Some("の")
    "ha" => Some("は")
    "hi" => Some("ひ")
    "hu" | "fu" => Some("ふ")
    "he" => Some("へ")
    "ho" => Some("ほ")
    "ma" => Some("ま")
    "mi" => Some("み")
    "mu" => Some("む")
    "me" => Some("め")
    "mo" => Some("も")
    "ya" => Some("や")
    "yu" => Some("ゆ")
    "yo" => Some("よ")
    "ra" => Some("ら")
    "ri" => Some("り")
    "ru" => Some("る")
    "re" => Some("れ")
    "ro" => Some("ろ")
    "wa" => Some("わ")
    "wo" => Some("を")
    "nn" => Some("ん")
    "ga" => Some("が")
    "gi" => Some("ぎ")
    "gu" => Some("ぐ")
    "ge" => Some("げ")
    "go" => Some("ご")
    "za" => Some("ざ")
    "zi" | "ji" => Some("じ")
    "zu" => Some("ず")
    "ze" => Some("ぜ")
    "zo" => Some("ぞ")
    "da" => Some("だ")
    "di" => Some("ぢ")
    "du" => Some("づ")
    "de" => Some("で")
    "do" => Some("ど")
    "ba" => Some("ば")
    "bi" => Some("び")
    "bu" => Some("ぶ")
    "be" => Some("べ")
    "bo" => Some("ぼ")
    "pa" => Some("ぱ")
    "pi" => Some("ぴ")
    "pu" => Some("ぷ")
    "pe" => Some("ぺ")
    "po" => Some("ぽ")
    "kya" => Some("きゃ")
    "kyu" => Some("きゅ")
    "kyo" => Some("きょ")
    "sha" | "sya" => Some("しゃ")
    "shu" | "syu" => Some("しゅ")
    "sho" | "syo" => Some("しょ")
    "cha" | "tya" => Some("ちゃ")
    "chu" | "tyu" => Some("ちゅ")
    "cho" | "tyo" => Some("ちょ")
    _ => None
  }
}

///|
fn is_romaji_prefix(r : String) -> Bool {
  match r {
    "k" | "s" | "sh" | "t" | "ch" | "ts" | "n" | "h" | "f" | "m" | "y" | "r" |
    "w" | "g" | "z" | "j" | "d" | "b" | "p" | "ky" | "sy" | "ty" => true
    _ => false
  }
}

///|
fn is_consonant_sokuon(c : Char) -> Bool {
  match c {
    'k' | 's' | 't' | 'p' | 'g' | 'z' | 'd' | 'b' | 'r' | 'm' | 'h' | 'c' =>
      true
    _ => false
  }
}

///|
fn drop_last_scalar(s : String) -> String {
  let count = @encoding.scalar_len(s)
  if count <= 1 {
    return ""
  }
  let end_u16 = @encoding.scalar_to_utf16_offset(s, count - 1)
  @encoding.slice_utf16_safe(s, 0, end_u16)
}

///|
fn RomajiKanaIme::current_preedit(self : RomajiKanaIme) -> @ime.Preedit {
  let text = self.kana_buf + self.romaji_buf
  if text.length() == 0 {
    @ime.Preedit::empty()
  } else {
    @ime.Preedit::plain(text)
  }
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with name(_self) {
  "romaji-kana"
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with on_key(self, event, _ctx) {
  match event.code {
    @ime.KeyCode::Char(c) if c >= 'a' && c <= 'z' => {
      let cs = StringBuilder::new()
      cs.write_char(c)
      let ch_str = cs.to_string()
      // Handle 'n' followed by non-vowel/non-y/non-n consonant -> emit 'ん'
      if self.romaji_buf == "n" &&
        c != 'a' &&
        c != 'i' &&
        c != 'u' &&
        c != 'e' &&
        c != 'o' &&
        c != 'y' &&
        c != 'n' {
        self.kana_buf = self.kana_buf + "ん"
        self.romaji_buf = ""
      }
      // Handle sokuon (doubled consonant like 'tt' -> 'っ' + 't')
      if self.romaji_buf == ch_str && is_consonant_sokuon(c) {
        self.kana_buf = self.kana_buf + "っ"
        return @ime.TurnPatch::set_preedit(self.current_preedit())
      }
      let next = self.romaji_buf + ch_str
      match lookup_romaji(next) {
        Some(kana) => {
          self.kana_buf = self.kana_buf + kana
          self.romaji_buf = ""
        }
        None =>
          if is_romaji_prefix(next) {
            self.romaji_buf = next
          } else {
            self.kana_buf = self.kana_buf + self.romaji_buf
            self.romaji_buf = if is_romaji_prefix(ch_str) { ch_str } else { "" }
            match lookup_romaji(ch_str) {
              Some(kana) => {
                self.kana_buf = self.kana_buf + kana
                self.romaji_buf = ""
              }
              None =>
                if !is_romaji_prefix(ch_str) {
                  self.kana_buf = self.kana_buf + ch_str
                }
            }
          }
      }
      @ime.TurnPatch::set_preedit(self.current_preedit())
    }
    @ime.KeyCode::Backspace =>
      if self.romaji_buf.length() > 0 {
        self.romaji_buf = drop_last_scalar(self.romaji_buf)
        @ime.TurnPatch::set_preedit(self.current_preedit())
      } else if self.kana_buf.length() > 0 {
        self.kana_buf = drop_last_scalar(self.kana_buf)
        let p = self.current_preedit()
        if p.text.length() == 0 {
          @ime.TurnPatch::clear_all()
        } else {
          @ime.TurnPatch::set_preedit(p)
        }
      } else {
        @ime.TurnPatch::noop()
      }
    @ime.KeyCode::Enter => {
      let mut out = self.kana_buf
      if self.romaji_buf == "n" {
        out = out + "ん"
      } else {
        out = out + self.romaji_buf
      }
      self.kana_buf = ""
      self.romaji_buf = ""
      if out.length() > 0 {
        @ime.TurnPatch::commit(out)
      } else {
        @ime.TurnPatch::noop()
      }
    }
    @ime.KeyCode::Escape =>
      if self.kana_buf.length() > 0 || self.romaji_buf.length() > 0 {
        self.kana_buf = ""
        self.romaji_buf = ""
        @ime.TurnPatch::clear_all()
      } else {
        @ime.TurnPatch::noop()
      }
    _ => @ime.TurnPatch::noop()
  }
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with on_reset(self, _ctx) {
  self.kana_buf = ""
  self.romaji_buf = ""
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with on_focus_in(_self, _ctx) {
  @ime.TurnPatch::noop()
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with on_focus_out(self, _ctx) {
  self.kana_buf = ""
  self.romaji_buf = ""
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for RomajiKanaIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}
