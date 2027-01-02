///|
/// One clause in a conversion. `reading` is the hiragana (or literal) input,
/// `surface` is the currently selected candidate, and `resized_by_user` records
/// that Shift+Left/Right changed this clause's range.
pub(all) struct Bunsetsu {
  mut reading : String
  mut surface : String
  mut candidates : Array[String]
  mut selected : Int32
  mut resized_by_user : Bool
}

///|
fn ja_is_hiragana(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 0x3041 && cp <= 0x309F
}

///|
fn ja_is_katakana(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 0x30A0 && cp <= 0x30FF
}

///|
fn ja_is_kanji(c : Char) -> Bool {
  let cp = c.to_int()
  (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0x3400 && cp <= 0x4DBF)
}

///|
fn ja_is_ascii_visible(c : Char) -> Bool {
  let cp = c.to_int()
  cp >= 0x21 && cp <= 0x7E
}

///|
fn ja_is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c.to_int() == 0x3000
}

///|
fn ja_contains_hiragana(text : String) -> Bool {
  for c in text.to_array() {
    if ja_is_hiragana(c) {
      return true
    }
  }
  false
}

///|
fn ja_push_unique(out : Array[String], text : String) -> Unit {
  if text != "" && !out.contains(text) {
    out.push(text)
  }
}

///|
fn ja_trim(text : String) -> String {
  text.trim().to_owned()
}

///|
fn ja_split_pipe(text : String) -> Array[String] {
  let out : Array[String] = []
  let current : Array[Char] = []
  for c in text.to_array() {
    if c == '|' {
      out.push(String::from_array(current))
      current.clear()
    } else {
      current.push(c)
    }
  }
  out.push(String::from_array(current))
  out
}

///|
/// Build a clause for a reading. Convertible hiragana clauses merge history
/// candidates (first), dictionary candidates, fuzzy dictionary candidates, and
/// finally the raw reading itself. Literal/ASCII/kanji spans keep only their
/// own text as candidate.
fn ja_make_bunsetsu(reading : String, history : HistoryStore) -> Bunsetsu {
  let cands : Array[String] = []
  if ja_contains_hiragana(reading) {
    for item in history.candidates(reading) {
      ja_push_unique(cands, item)
    }
    for item in dictionary_candidates(reading) {
      ja_push_unique(cands, item)
    }
    for item in fuzzy_dictionary_candidates(reading, max_distance=1) {
      ja_push_unique(cands, item)
    }
    ja_push_unique(cands, reading)
  } else if reading != "" {
    cands.push(reading)
  }
  let surface = if cands.length() > 0 { cands[0] } else { reading }
  {
    reading,
    surface,
    candidates: cands,
    selected: 0,
    resized_by_user: false,
  }
}

///|
fn ja_boundary_key(full_reading : String, index : Int32) -> String {
  if index == 0 {
    full_reading
  } else {
    full_reading + "|" + index.to_string()
  }
}

///|
fn ja_natural_take(chars : Array[Char], pos : Int32) -> Int32 {
  let n = chars.length()
  let c = chars[pos]
  if ja_is_space(c) {
    return 1
  }
  if ja_is_ascii_visible(c) {
    let mut end = pos
    while end < n && ja_is_ascii_visible(chars[end]) {
      end = end + 1
    }
    return end - pos
  }
  if ja_is_hiragana(c) {
    let mut run_end = pos
    while run_end < n && ja_is_hiragana(chars[run_end]) {
      run_end = run_end + 1
    }
    match ja_dict_shortest_prefix_len(chars, pos, run_end) {
      Some(len) => return len
      None => ()
    }
    let mut next = pos + 1
    while next < run_end && !ja_dict_has_prefix(chars, next, run_end) {
      next = next + 1
    }
    return next - pos
  }
  if ja_is_katakana(c) {
    let mut end = pos
    while end < n && ja_is_katakana(chars[end]) {
      end = end + 1
    }
    return end - pos
  }
  if ja_is_kanji(c) {
    let mut end = pos
    while end < n && ja_is_kanji(chars[end]) {
      end = end + 1
    }
    return end - pos
  }
  1
}

///|
/// Segment a reading into clauses. Learned boundaries from `history` take
/// priority; otherwise the built-in dictionary (shortest matching prefix),
/// character-class boundaries, and per-character fallback determine clauses.
pub fn segment_reading(
  reading : String,
  history : HistoryStore,
) -> Array[Bunsetsu] {
  let out : Array[Bunsetsu] = []
  let chars = reading.to_array()
  let n = chars.length()
  let mut pos = 0
  let mut boundary = 0
  while pos < n {
    let remaining = n - pos
    let mut take = 0
    let key = ja_boundary_key(reading, boundary)
    match history.preferred_char_len(key) {
      Some(len) => if len > 0 && len <= remaining { take = len }
      None => ()
    }
    if take == 0 {
      take = ja_natural_take(chars, pos)
    }
    if take <= 0 {
      take = 1
    }
    let part = chars_to_string(chars, pos, take)
    out.push(ja_make_bunsetsu(part, history))
    pos = pos + take
    boundary = boundary + 1
  }
  out
}

///|
/// Reusable clause segmenter bound to a history store. Equivalent to calling
/// `segment_reading(reading, history)` directly.
pub(all) struct Segmenter {
  priv history : HistoryStore
}

///|
pub fn Segmenter::new(history : HistoryStore) -> Segmenter {
  { history, }
}

///|
pub fn Segmenter::segment(self : Segmenter, reading : String) -> Array[Bunsetsu] {
  segment_reading(reading, self.history)
}

///|
/// Partial-conversion state machine over an ordered list of clauses.
pub(all) struct ConversionState {
  priv bunsetsu : Array[Bunsetsu]
  priv mut active : Int32
  priv mut full_reading : String
  priv history : HistoryStore
}

///|
pub fn ConversionState::start(
  reading : String,
  history : HistoryStore,
) -> ConversionState {
  let parts = segment_reading(reading, history)
  let mut active = 0
  let mut i = 0
  let mut found = false
  while i < parts.length() {
    if !found && ja_contains_hiragana(parts[i].reading) {
      active = i
      found = true
    }
    i = i + 1
  }
  { bunsetsu: parts, active, full_reading: reading, history }
}

///|
pub fn ConversionState::new(
  reading : String,
  history : HistoryStore,
) -> ConversionState {
  ConversionState::start(reading, history)
}

///|
pub fn ConversionState::segments(self : ConversionState) -> Array[Bunsetsu] {
  let out : Array[Bunsetsu] = []
  for seg in self.bunsetsu {
    out.push({
      reading: seg.reading,
      surface: seg.surface,
      candidates: seg.candidates.copy(),
      selected: seg.selected,
      resized_by_user: seg.resized_by_user,
    })
  }
  out
}

///|
pub fn ConversionState::active_index(self : ConversionState) -> Int32 {
  self.active
}

///|
pub fn ConversionState::reading(self : ConversionState) -> String {
  let out = StringBuilder()
  for seg in self.bunsetsu {
    out.write_string(seg.reading)
  }
  out.to_string()
}

///|
pub fn ConversionState::active_reading(self : ConversionState) -> String {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return ""
  }
  self.bunsetsu[self.active].reading
}

///|
pub fn ConversionState::active_surface(self : ConversionState) -> String {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return ""
  }
  self.bunsetsu[self.active].surface
}

///|
pub fn ConversionState::current_candidates(self : ConversionState) -> Array[String] {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return []
  }
  self.bunsetsu[self.active].candidates.copy()
}

///|
pub fn ConversionState::active_selected(self : ConversionState) -> Int32 {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return 0
  }
  self.bunsetsu[self.active].selected
}

///|
pub fn ConversionState::cycle_candidate(
  self : ConversionState,
  delta : Int32,
) -> Unit {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return
  }
  let seg = self.bunsetsu[self.active]
  let n = seg.candidates.length()
  if n == 0 {
    return
  }
  let next = ((seg.selected + delta) % n + n) % n
  seg.selected = next
  seg.surface = seg.candidates[next]
  self.bunsetsu[self.active] = seg
}

///|
pub fn ConversionState::select_candidate(
  self : ConversionState,
  index : Int32,
) -> Bool {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return false
  }
  let seg = self.bunsetsu[self.active]
  if index < 0 || index >= seg.candidates.length() {
    return false
  }
  seg.selected = index
  seg.surface = seg.candidates[index]
  self.bunsetsu[self.active] = seg
  true
}

///|
pub fn ConversionState::move_focus(
  self : ConversionState,
  delta : Int32,
) -> Bool {
  let n = self.bunsetsu.length()
  if n == 0 {
    return false
  }
  let next = self.active + delta
  if next < 0 || next >= n {
    return false
  }
  if next == self.active {
    return false
  }
  self.active = next
  true
}

///|
fn ja_abs_int(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn resize_once(state : ConversionState, grow : Bool) -> Bool {
  let idx = state.active
  if idx < 0 || idx >= state.bunsetsu.length() {
    return false
  }
  let seg = state.bunsetsu[idx]
  let seg_chars = seg.reading.to_array()
  if grow {
    if idx + 1 >= state.bunsetsu.length() {
      return false
    }
    let next = state.bunsetsu[idx + 1]
    if !ja_contains_hiragana(next.reading) {
      return false
    }
    let next_chars = next.reading.to_array()
    if next_chars.length() == 0 {
      return false
    }
    let head = chars_to_string(next_chars, 0, 1)
    let rest = chars_to_string(next_chars, 1, next_chars.length() - 1)
    let fresh = ja_make_bunsetsu(seg.reading + head, state.history)
    fresh.resized_by_user = true
    state.bunsetsu[idx] = fresh
    if rest == "" {
      let _ = state.bunsetsu.remove(idx + 1)
    } else {
      let fresh_next = ja_make_bunsetsu(rest, state.history)
      fresh_next.resized_by_user = next.resized_by_user
      state.bunsetsu[idx + 1] = fresh_next
    }
    state.full_reading = state.reading()
    true
  } else {
    if seg_chars.length() <= 1 {
      return false
    }
    let keep = seg_chars.length() - 1
    let keep_text = chars_to_string(seg_chars, 0, keep)
    let tail = chars_to_string(seg_chars, keep, 1)
    let fresh = ja_make_bunsetsu(keep_text, state.history)
    fresh.resized_by_user = true
    state.bunsetsu[idx] = fresh
    if idx + 1 < state.bunsetsu.length() {
      let next = state.bunsetsu[idx + 1]
      if ja_contains_hiragana(next.reading) {
        let merged = tail + next.reading
        let fresh_next = ja_make_bunsetsu(merged, state.history)
        fresh_next.resized_by_user = next.resized_by_user
        state.bunsetsu[idx + 1] = fresh_next
      } else {
        state.bunsetsu.insert(idx + 1, ja_make_bunsetsu(tail, state.history))
      }
    } else {
      state.bunsetsu.push(ja_make_bunsetsu(tail, state.history))
    }
    state.full_reading = state.reading()
    true
  }
}

///|
/// Grow (delta > 0) or shrink (delta < 0) the focused clause by reading
/// characters, re-splitting the following clause and marking the changed
/// clause `resized_by_user = true`. Growing takes characters from the right;
/// shrinking returns them to the following clause. Total reading is preserved.
pub fn ConversionState::resize_active(
  self : ConversionState,
  delta : Int32,
) -> Bool {
  if delta == 0 {
    return false
  }
  let grow = delta > 0
  let mut remaining = ja_abs_int(delta)
  let mut changed = false
  while remaining > 0 {
    if resize_once(self, grow) {
      changed = true
    } else {
      break
    }
    remaining = remaining - 1
  }
  changed
}

///|
/// Insert a literal clause (for example a half-width space) right after the
/// focused clause without losing selected candidate surfaces.
pub fn ConversionState::insert_literal(
  self : ConversionState,
  text : String,
) -> Bool {
  if text == "" {
    return false
  }
  let literal : Bunsetsu = {
    reading: text,
    surface: text,
    candidates: [text],
    selected: 0,
    resized_by_user: false,
  }
  if self.bunsetsu.length() == 0 {
    self.bunsetsu.push(literal)
    self.active = 0
  } else {
    self.bunsetsu.insert(self.active + 1, literal)
  }
  self.full_reading = self.reading()
  true
}

///|
/// Merge async candidates (pipe-separated, e.g. a Zenzai worker result) into
/// the focused clause. Learned history keeps priority; without history the
/// async candidates become the leading candidates. Returns the number of newly
/// added candidates.
pub fn ConversionState::merge_async_candidates(
  self : ConversionState,
  payload : String,
) -> Int32 {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return 0
  }
  let incoming : Array[String] = []
  for piece in ja_split_pipe(payload) {
    let item = ja_trim(piece)
    if item != "" && !incoming.contains(item) {
      incoming.push(item)
    }
  }
  if incoming.length() == 0 {
    return 0
  }
  let seg = self.bunsetsu[self.active]
  let existing_candidates = seg.candidates.copy()
  let history_first = self.history.candidates(seg.reading).length() > 0
  let added : Array[String] = []
  for item in incoming {
    if !existing_candidates.contains(item) {
      added.push(item)
    }
  }
  if added.length() == 0 {
    return 0
  }
  if history_first {
    let old_surface = seg.surface
    for item in added {
      existing_candidates.push(item)
    }
    let mut selected = 0
    let mut found = false
    let mut i = 0
    while i < existing_candidates.length() {
      if !found && existing_candidates[i] == old_surface {
        selected = i
        found = true
      }
      i = i + 1
    }
    seg.candidates = existing_candidates
    seg.selected = selected
    seg.surface = existing_candidates[selected]
  } else {
    let merged : Array[String] = []
    for item in added {
      merged.push(item)
    }
    for item in existing_candidates {
      if !merged.contains(item) {
        merged.push(item)
      }
    }
    seg.candidates = merged
    seg.selected = 0
    seg.surface = merged[0]
  }
  self.bunsetsu[self.active] = seg
  added.length()
}

///|
/// Record candidate/bigram learning and, if the user resized clauses, learned
/// boundary lengths keyed by the full reading (first boundary) and
/// `full_reading|index` for later boundaries. The next `ConversionState::start`
/// with the same history reproduces the learned segmentation automatically.
pub fn ConversionState::learn(
  self : ConversionState,
  history : HistoryStore,
  prev_surface : String,
) -> Unit {
  let mut prev = prev_surface
  let mut any_resized = false
  for seg in self.bunsetsu {
    if seg.resized_by_user {
      any_resized = true
    }
    if ja_contains_hiragana(seg.reading) && seg.reading != "" && seg.surface != "" {
      history.record_commit(prev, seg.reading, seg.surface)
    }
    if ja_trim(seg.surface) != "" {
      prev = seg.surface
    }
  }
  if any_resized {
    let full = self.full_reading
    let mut i = 0
    while i < self.bunsetsu.length() {
      let len = self.bunsetsu[i].reading.char_length()
      if len > 0 {
        history.record_range(ja_boundary_key(full, i), len)
      }
      i = i + 1
    }
  }
}

///|
pub fn ConversionState::commit_text(self : ConversionState) -> String {
  let out = StringBuilder()
  for seg in self.bunsetsu {
    out.write_string(seg.surface)
  }
  out.to_string()
}

///|
pub fn ConversionState::to_preedit(self : ConversionState) -> @ime.Preedit {
  let parts : Array[@ime.PreeditSegment] = []
  let mut i = 0
  while i < self.bunsetsu.length() {
    let seg = self.bunsetsu[i]
    let style = if i == self.active {
      @ime.PreeditStyle::Active
    } else {
      @ime.PreeditStyle::Inactive
    }
    parts.push({ text: seg.surface, style })
    i = i + 1
  }
  @ime.Preedit::new(parts)
}

///|
fn ja_payload_clean(text : String) -> String {
  text.replace_all(old="\r", new=" ").replace_all(old="\n", new=" ")
}

///|
/// Build the structured host/worker payload for a focused clause, including
/// the Zenzai prompt `\uEE02<left context>\uEE00<katakana>\uEE01`.
pub fn build_zenz_payload(
  reading : String,
  katakana : String,
  left_context : String,
  hint : String,
) -> String {
  let clean_reading = ja_payload_clean(reading)
  let clean_katakana = ja_payload_clean(katakana)
  let clean_context = ja_payload_clean(left_context)
  let clean_hint = ja_payload_clean(hint)
  let prompt = "\u{EE02}" +
    clean_context +
    "\u{EE00}" +
    clean_katakana +
    "\u{EE01}"
  "reading=" +
  clean_reading +
  "\nkatakana=" +
  clean_katakana +
  "\nleft_context=" +
  clean_context +
  "\nhint=" +
  clean_hint +
  "\nprompt=" +
  prompt
}

///|
/// Structured Zenzai request payload for the focused clause. Left context is
/// the host surrounding text followed by the surfaces of preceding clauses.
pub fn ConversionState::zenz_payload(
  self : ConversionState,
  left_context : String,
) -> String {
  if self.active < 0 || self.active >= self.bunsetsu.length() {
    return build_zenz_payload("", "", left_context, "")
  }
  let seg = self.bunsetsu[self.active]
  let prior = StringBuilder()
  let mut i = 0
  while i < self.active {
    prior.write_string(self.bunsetsu[i].surface)
    i = i + 1
  }
  let context = left_context + prior.to_string()
  let hints : Array[String] = []
  let prev_surface = if self.active > 0 {
    self.bunsetsu[self.active - 1].surface
  } else {
    ""
  }
  match self.history.bigram_candidate(prev_surface, seg.reading) {
    Some(item) => ja_push_unique(hints, item)
    None => ()
  }
  for item in self.history.candidates(seg.reading) {
    ja_push_unique(hints, item)
  }
  let hint = StringBuilder()
  let mut hi = 0
  while hi < hints.length() {
    if hi > 0 {
      hint.write_string("|")
    }
    hint.write_string(hints[hi])
    hi = hi + 1
  }
  build_zenz_payload(
    seg.reading,
    hiragana_to_katakana(seg.reading),
    context,
    hint.to_string(),
  )
}
