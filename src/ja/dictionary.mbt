///|
/// Built-in compact Japanese dictionary used by the reusable `f4ah6o/ime/ja`
/// conversion kit. Entries are ordered; the first surface is the default.
fn ja_dictionary_table() -> Array[(String, Array[String])] {
  [
    ("きょう", ["今日", "京", "きょう"]),
    ("きょうは", ["今日は", "きょうは"]),
    ("は", ["は", "葉", "歯"]),
    ("もち", ["餅", "持ち", "もち"]),
    ("です", ["です", "デス"]),
    ("にほんご", ["日本語", "にほんご"]),
    ("かんじ", ["漢字", "感じ", "かんじ"]),
    ("わたし", ["私", "わたし"]),
    ("こんにちは", ["こんにちは", "今日は"]),
    ("ありがとう", ["ありがとう", "有難う"]),
    ("おはよう", ["おはよう", "おはようございます"]),
    ("でんわ", ["電話", "でんわ"]),
    ("じかん", ["時間", "じかん"]),
    ("てんき", ["天気", "てんき"]),
    ("いい", ["いい", "良い"]),
    ("いいてんき", ["いい天気", "いいてんき"]),
    ("たべもの", ["食べ物", "たべもの"]),
    ("のみもの", ["飲み物", "のみもの"]),
    ("がっこう", ["学校", "がっこう"]),
    ("せんせい", ["先生", "せんせい"]),
    ("にほん", ["日本", "にほん"]),
    ("とうきょう", ["東京", "とうきょう"]),
    ("おおさか", ["大阪", "おおさか"]),
    ("すき", ["好き", "すき"]),
    ("きらい", ["嫌い", "きらい"]),
    ("たのしい", ["楽しい", "たのしい"]),
    ("うれしい", ["嬉しい", "うれしい"]),
    ("かなしい", ["悲しい", "かなしい"]),
    ("おいしい", ["おいしい", "美味しい"]),
    ("かわいい", ["かわいい", "可愛い"]),
    ("だいすき", ["大好き", "だいすき"]),
    ("げんき", ["元気", "げんき"]),
    ("りょうり", ["料理", "りょうり"]),
    ("ほん", ["本", "ほん"]),
    ("ねこ", ["猫", "ねこ"]),
    ("いぬ", ["犬", "いぬ"]),
    ("みず", ["水", "みず"]),
    ("おちゃ", ["お茶", "おちゃ"]),
    ("ごはん", ["ご飯", "ごはん"]),
    ("あさ", ["朝", "あさ"]),
    ("ひる", ["昼", "ひる"]),
    ("よる", ["夜", "よる"]),
    ("きょういく", ["教育", "きょういく"]),
    ("じょうほう", ["情報", "じょうほう"]),
    ("もんだい", ["問題", "もんだい"]),
    ("ことば", ["言葉", "ことば"]),
    ("へんかん", ["変換", "へんかん"]),
    ("にゅうりょく", ["入力", "にゅうりょく"]),
  ]
}

///|
/// Dictionary candidates for an exact hiragana reading, without the raw
/// reading fallback (use `make_bunsetsu` for the complete candidate list).
pub fn dictionary_candidates(reading : String) -> Array[String] {
  for entry in ja_dictionary_table() {
    if entry.0 == reading {
      return entry.1.copy()
    }
  }
  []
}

///|
/// True when a dictionary key matches `chars[start:start+len]`.
fn ja_dict_matches(chars : Array[Char], start : Int32, end : Int32, key : String) -> Bool {
  let key_chars = key.to_array()
  let klen = key_chars.length()
  if klen == 0 || start + klen > end {
    return false
  }
  let mut i = 0
  while i < klen {
    if chars[start + i] != key_chars[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
/// Whether any dictionary key starts exactly at `start` (within `end`).
fn ja_dict_has_prefix(chars : Array[Char], start : Int32, end : Int32) -> Bool {
  for entry in ja_dictionary_table() {
    if ja_dict_matches(chars, start, end, entry.0) {
      return true
    }
  }
  false
}

///|
/// Length of the shortest dictionary key that matches at `start` (within
/// `end`), or None. Shortest-match segmentation prefers `きょう + は` over a
/// single `きょうは` clause so the user can resize clauses with Shift+arrows.
fn ja_dict_shortest_prefix_len(chars : Array[Char], start : Int32, end : Int32) -> Int32? {
  let mut best : Int32? = None
  for entry in ja_dictionary_table() {
    let klen = entry.0.char_length()
    if klen > 0 && ja_dict_matches(chars, start, end, entry.0) {
      match best {
        None => best = Some(klen)
        Some(current) => if klen < current { best = Some(klen) }
      }
    }
  }
  best
}

///|
fn ja_levenshtein(a : String, b : String, limit : Int32) -> Int32 {
  let ac = a.to_array()
  let bc = b.to_array()
  let n = ac.length()
  let m = bc.length()
  let diff = if n > m { n - m } else { m - n }
  if diff > limit {
    return limit + 1
  }
  if n == 0 {
    return m
  }
  if m == 0 {
    return n
  }
  let mut prev : Array[Int32] = []
  let mut i = 0
  while i <= m {
    prev.push(i)
    i = i + 1
  }
  let mut row = 0
  while row < n {
    let cur : Array[Int32] = []
    cur.push(row + 1)
    let mut j = 1
    while j <= m {
      let cost = if ac[row] == bc[j - 1] { 0 } else { 1 }
      let del = prev[j] + 1
      let ins = cur[j - 1] + 1
      let sub = prev[j - 1] + cost
      let mut best = if del < ins { del } else { ins }
      if sub < best {
        best = sub
      }
      cur.push(best)
      j = j + 1
    }
    prev = cur
    row = row + 1
  }
  prev[m]
}

///|
/// A small editable dictionary that supports exact and edit-distance fuzzy
/// lookup. Used by `ConversionState` and available to custom IMEs.
pub struct FuzzyDict {
  entries : Array[(String, String)]
}

///|
pub fn FuzzyDict::new() -> FuzzyDict {
  { entries: [], }
}

///|
pub fn FuzzyDict::insert(
  self : FuzzyDict,
  reading : String,
  surface : String,
) -> Unit {
  self.entries.push((reading, surface))
}

///|
/// Return surfaces for entries within `max_distance` edits of `reading`.
/// Exact matches come first, followed by closer fuzzy matches. Duplicates are
/// removed while preserving discovery order.
pub fn FuzzyDict::lookup(
  self : FuzzyDict,
  reading : String,
  max_distance? : Int32,
) -> Array[String] {
  let limit = max_distance.unwrap_or(1)
  let out : Array[String] = []
  if reading == "" {
    return out
  }
  let mut distance = 0
  while distance <= limit {
    for entry in self.entries {
      if (ja_levenshtein(entry.0, reading, limit) == distance) {
        if !out.contains(entry.1) {
          out.push(entry.1)
        }
      }
    }
    distance = distance + 1
  }
  out
}

///|
/// Built-in dictionary entries within edit distance `max_distance` (default 1)
/// of `reading`. Exact matches are included first; surfaces are deduplicated.
pub fn fuzzy_dictionary_candidates(
  reading : String,
  max_distance? : Int32,
) -> Array[String] {
  let limit = max_distance.unwrap_or(1)
  let out : Array[String] = []
  if reading == "" {
    return out
  }
  let mut distance = 0
  while distance <= limit {
    for entry in ja_dictionary_table() {
      if ja_levenshtein(entry.0, reading, limit) == distance {
        for surface in entry.1 {
          if !out.contains(surface) {
            out.push(surface)
          }
        }
      }
    }
    distance = distance + 1
  }
  out
}
