///|
pub(all) enum SkkMode {
  Direct
  PreHenkan
  Henkan
} derive(Show, Eq)

///|
/// Minimal Pure MoonBit SKK-style modal IME.
pub struct SkkIme {
  mut mode : SkkMode
  mut reading : String
  mut candidates : Array[String]
  mut selected : Int
  dict : Map[String, Array[String]]
}

///|
pub fn SkkIme::new() -> SkkIme {
  let dict : Map[String, Array[String]] = {}
  dict["kanji"] = ["漢字", "感じ", "幹事"]
  dict["nihon"] = ["日本", "二本"]
  dict["ime"] = ["入力メソッド", "IME"]
  { mode: SkkMode::Direct, reading: "", candidates: [], selected: 0, dict }
}

///|
fn SkkIme::build_candidate_list(self : SkkIme) -> @ime.CandidateList {
  let items : Array[@ime.Candidate] = []
  for i = 0; i < self.candidates.length(); i = i + 1 {
    items.push(@ime.Candidate::new(self.candidates[i], label=(i + 1).to_string()))
  }
  @ime.CandidateList::new(items, selected_index=self.selected)
}

///|
pub impl @ime.InputMethod for SkkIme with name(_self) {
  "skk"
}

///|
pub impl @ime.InputMethod for SkkIme with on_key(self, event, _ctx) {
  match self.mode {
    SkkMode::Direct =>
      match event.code {
        @ime.KeyCode::Char(c) if c >= 'A' && c <= 'Z' => {
          let lower = (c.to_int() + 32).unsafe_to_char()
          let sb = StringBuilder::new()
          sb.write_char(lower)
          self.mode = SkkMode::PreHenkan
          self.reading = sb.to_string()
          @ime.TurnPatch::set_preedit(@ime.Preedit::plain("▽" + self.reading))
        }
        _ => @ime.TurnPatch::noop()
      }
    SkkMode::PreHenkan =>
      match event.code {
        @ime.KeyCode::Char(c) if c >= 'a' && c <= 'z' => {
          let sb = StringBuilder::new()
          sb.write_string(self.reading)
          sb.write_char(c)
          self.reading = sb.to_string()
          @ime.TurnPatch::set_preedit(@ime.Preedit::plain("▽" + self.reading))
        }
        @ime.KeyCode::Space =>
          match self.dict.get(self.reading) {
            Some(list) if list.length() > 0 => {
              self.mode = SkkMode::Henkan
              self.candidates = list
              self.selected = 0
              {
                ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain("▼" + list[0])),
                candidates: Some(self.build_candidate_list()),
              }
            }
            _ => {
              let out = self.reading
              self.mode = SkkMode::Direct
              self.reading = ""
              @ime.TurnPatch::commit(out)
            }
          }
        @ime.KeyCode::Enter => {
          let out = self.reading
          self.mode = SkkMode::Direct
          self.reading = ""
          @ime.TurnPatch::commit(out)
        }
        @ime.KeyCode::Escape => {
          self.mode = SkkMode::Direct
          self.reading = ""
          @ime.TurnPatch::clear_all()
        }
        _ => @ime.TurnPatch::noop()
      }
    SkkMode::Henkan =>
      match event.code {
        @ime.KeyCode::Space => {
          self.selected = (self.selected + 1) % self.candidates.length()
          let cur = self.candidates[self.selected]
          {
            ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain("▼" + cur)),
            candidates: Some(self.build_candidate_list()),
          }
        }
        @ime.KeyCode::Enter => {
          let out = self.candidates[self.selected]
          self.mode = SkkMode::Direct
          self.reading = ""
          self.candidates = []
          self.selected = 0
          @ime.TurnPatch::commit(out)
        }
        @ime.KeyCode::Escape => {
          self.mode = SkkMode::PreHenkan
          self.candidates = []
          self.selected = 0
          {
            ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain("▽" + self.reading)),
            clear_candidates: true,
          }
        }
        _ => @ime.TurnPatch::noop()
      }
  }
}

///|
pub impl @ime.InputMethod for SkkIme with on_reset(self, _ctx) {
  self.mode = SkkMode::Direct
  self.reading = ""
  self.candidates = []
  self.selected = 0
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for SkkIme with on_focus_in(_self, _ctx) {
  @ime.TurnPatch::noop()
}

///|
pub impl @ime.InputMethod for SkkIme with on_focus_out(self, _ctx) {
  self.mode = SkkMode::Direct
  self.reading = ""
  self.candidates = []
  self.selected = 0
  @ime.TurnPatch::clear_all()
}

///|
pub impl @ime.InputMethod for SkkIme with on_async_response(_self, resp, _ctx) {
  resp.patch
}
