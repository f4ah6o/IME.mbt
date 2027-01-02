///|
fn ja_test_contains(list : Array[String], value : String) -> Bool {
  for item in list {
    if item == value {
      return true
    }
  }
  false
}

///|
fn ja_test_unique_count(list : Array[String]) -> Bool {
  let mut i = 0
  while i < list.length() {
    let mut j = i + 1
    while j < list.length() {
      if list[i] == list[j] {
        return false
      }
      j = j + 1
    }
    i = i + 1
  }
  true
}

///|
test "dictionary exact entries match the plan" {
  assert_eq(dictionary_candidates("きょう"), ["今日", "京", "きょう"])
  assert_eq(dictionary_candidates("きょうは"), ["今日は", "きょうは"])
  assert_eq(dictionary_candidates("は"), ["は", "葉", "歯"])
  assert_eq(dictionary_candidates("もち"), ["餅", "持ち", "もち"])
  assert_eq(dictionary_candidates("です"), ["です", "デス"])
  assert_eq(dictionary_candidates("にほんご"), ["日本語", "にほんご"])
  assert_eq(dictionary_candidates("かんじ"), ["漢字", "感じ", "かんじ"])
  assert_eq(dictionary_candidates("わたし"), ["私", "わたし"])
  assert_eq(dictionary_candidates("こんにちは"), ["こんにちは", "今日は"])
}

///|
test "dictionary unknown and empty readings return no candidates" {
  assert_eq(dictionary_candidates(""), [])
  assert_eq(dictionary_candidates("ぞぞぞ"), [])
  assert_eq(dictionary_candidates("きよう"), [])
}

///|
test "dictionary candidates are returned as a fresh copy" {
  let first = dictionary_candidates("きょう")
  first.push("壊れた")
  first[0] = "bad"
  assert_eq(dictionary_candidates("きょう"), ["今日", "京", "きょう"])
}

///|
test "fuzzy dictionary lookup includes exact matches first" {
  let got = fuzzy_dictionary_candidates("きょう")
  assert_eq(got.length() >= 3, true)
  assert_eq(got[0], "今日")
  assert_eq(got[1], "京")
  assert_eq(got[2], "きょう")
  assert_true(ja_test_contains(got, "今日は"))
  assert_true(ja_test_unique_count(got))
}

///|
test "fuzzy dictionary lookup repairs one edit and respects max_distance" {
  let got = fuzzy_dictionary_candidates("きょ")
  assert_true(ja_test_contains(got, "今日"))
  assert_true(ja_test_contains(got, "京"))
  assert_true(ja_test_contains(got, "きょう"))
  assert_false(ja_test_contains(got, "今日は"))
  assert_true(ja_test_unique_count(got))
  assert_eq(fuzzy_dictionary_candidates("きょう", max_distance=0), [
    "今日",
    "京",
    "きょう",
  ])
  let two = fuzzy_dictionary_candidates("きょう", max_distance=2)
  assert_true(ja_test_contains(two, "教育"))
  assert_true(ja_test_contains(two, "今日は"))
  assert_true(ja_test_contains(fuzzy_dictionary_candidates("きょう"), "今日は"))
}

///|
test "fuzzy dictionary lookup handles substitutions, insertions and deletions" {
  assert_true(ja_test_contains(fuzzy_dictionary_candidates("こんにちわ"), "こんにちは"))
  assert_true(ja_test_contains(fuzzy_dictionary_candidates("こんにちは！"), "こんにちは"))
  assert_true(ja_test_contains(fuzzy_dictionary_candidates("こんにち"), "こんにちは"))
  assert_eq(fuzzy_dictionary_candidates(""), [])
  assert_eq(fuzzy_dictionary_candidates("zzzzzz"), [])
}

///|
test "FuzzyDict exact, fuzzy, dedup and max_distance" {
  let dict = FuzzyDict::new()
  assert_eq(dict.lookup("きょう"), [])
  dict.insert("きょう", "今日")
  dict.insert("きょう", "京")
  dict.insert("きょう", "今日")
  dict.insert("きょうは", "今日は")
  assert_eq(dict.lookup("きょう"), ["今日", "京", "今日は"])
  assert_eq(dict.lookup("きょう", max_distance=0), ["今日", "京"])
  assert_eq(dict.lookup("きょうは"), ["今日は", "今日", "京"])
  assert_eq(dict.lookup("きょ"), ["今日", "京"])
  assert_eq(dict.lookup("きょ", max_distance=0), [])
  assert_eq(dict.lookup("きょうい"), ["今日", "京", "今日は"])
  assert_eq(dict.lookup("きょうい", max_distance=0), [])
  assert_eq(dict.lookup("全然違う"), [])
}

///|
test "FuzzyDict edit distance on ASCII and Unicode" {
  let dict = FuzzyDict::new()
  dict.insert("abcd", "X")
  dict.insert("にほんご", "日本語")
  assert_eq(dict.lookup("abcd"), ["X"])
  assert_eq(dict.lookup("abce"), ["X"])
  assert_eq(dict.lookup("abcde"), ["X"])
  assert_eq(dict.lookup("abc"), ["X"])
  assert_eq(dict.lookup("abxy"), [])
  assert_eq(dict.lookup("abxy", max_distance=2), ["X"])
  assert_eq(dict.lookup("にほんこ"), ["日本語"])
  assert_eq(dict.lookup("にほんこ", max_distance=0), [])
  assert_eq(dict.lookup("にほんご"), ["日本語"])
}

///|
fn ja_type_romaji(text : String) -> EditableRomaji {
  let buffer = EditableRomaji::new()
  buffer.insert(text)
  buffer
}

///|
fn ja_editable_text(raw : String) -> String {
  ja_type_romaji(raw).text()
}

///|
test "editable romaji starts empty and boundary edits report false" {
  let buffer = EditableRomaji::new()
  assert_true(buffer.is_empty())
  assert_eq(buffer.raw(), "")
  assert_eq(buffer.text(), "")
  assert_eq(buffer.kana(), "")
  assert_eq(buffer.cursor(), 0)
  assert_eq(buffer.preedit_cursor(), 0)
  assert_false(buffer.backspace())
  assert_false(buffer.move_left())
  assert_false(buffer.move_right())
}

///|
test "editable romaji converts standard syllables and long vowels" {
  let cases : Array[(String, String)] = [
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
    ("shi", "し"),
    ("si", "し"),
    ("su", "す"),
    ("se", "せ"),
    ("so", "そ"),
    ("ta", "た"),
    ("chi", "ち"),
    ("ti", "ち"),
    ("tsu", "つ"),
    ("tu", "つ"),
    ("te", "て"),
    ("to", "と"),
    ("na", "な"),
    ("ni", "に"),
    ("nu", "ぬ"),
    ("ne", "ね"),
    ("no", "の"),
    ("ha", "は"),
    ("hi", "ひ"),
    ("fu", "ふ"),
    ("hu", "ふ"),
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
    ("ra", "ら"),
    ("ri", "り"),
    ("ru", "る"),
    ("re", "れ"),
    ("ro", "ろ"),
    ("wa", "わ"),
    ("wo", "を"),
    ("ga", "が"),
    ("gi", "ぎ"),
    ("gu", "ぐ"),
    ("ge", "げ"),
    ("go", "ご"),
    ("za", "ざ"),
    ("ji", "じ"),
    ("zu", "ず"),
    ("ze", "ぜ"),
    ("zo", "ぞ"),
    ("da", "だ"),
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
    ("vu", "ゔ"),
    ("kou", "こう"),
    ("kyou", "きょう"),
    ("sensei", "せんせい"),
    ("toori", "とおり"),
    ("gakkou", "がっこう"),
    ("toukyou", "とうきょう"),
    ("kanji", "かんじ"),
    ("nihongo", "にほんご"),
    ("shinjuku", "しんじゅく"),
  ]
  for pair in cases {
    assert_eq(ja_editable_text(pair.0), pair.1)
  }
}

///|
test "editable romaji converts small kana and sokuon" {
  let cases : Array[(String, String)] = [
    ("kya", "きゃ"),
    ("kyu", "きゅ"),
    ("kyo", "きょ"),
    ("sha", "しゃ"),
    ("shu", "しゅ"),
    ("sho", "しょ"),
    ("cha", "ちゃ"),
    ("chu", "ちゅ"),
    ("cho", "ちょ"),
    ("nya", "にゃ"),
    ("nyu", "にゅ"),
    ("nyo", "にょ"),
    ("rya", "りゃ"),
    ("ryo", "りょ"),
    ("gyo", "ぎょ"),
    ("ja", "じゃ"),
    ("ju", "じゅ"),
    ("jo", "じょ"),
    ("bya", "びゃ"),
    ("pyo", "ぴょ"),
    ("kka", "っか"),
    ("kkka", "っか"),
    ("matcha", "まっちゃ"),
    ("kocchi", "こっち"),
    ("icchi", "いっち"),
  ]
  for pair in cases {
    assert_eq(ja_editable_text(pair.0), pair.1)
  }
}

///|
test "editable romaji n-run boundaries normalize to konnichiha" {
  assert_eq(ja_editable_text("konnichiha"), "こんにちは")
  assert_eq(ja_editable_text("konnnitiha"), "こんにちは")
  assert_eq(ja_editable_text("konncihiha"), "こんにちは")
  assert_eq(ja_editable_text("n"), "ん")
  assert_eq(ja_editable_text("kan"), "かん")
}

///|
test "editable romaji typo repairs and kyp backspace reconnect" {
  let buffer = EditableRomaji::new()
  buffer.insert_char('k')
  buffer.insert_char('y')
  buffer.insert_char('p')
  assert_eq(buffer.raw(), "kyp")
  assert_eq(buffer.text(), "kyp")
  assert_eq(buffer.kana(), "kyp")
  assert_eq(buffer.cursor(), 3)
  assert_eq(buffer.preedit_cursor(), 3)
  assert_true(buffer.backspace())
  assert_eq(buffer.raw(), "ky")
  assert_eq(buffer.text(), "ky")
  assert_eq(buffer.cursor(), 2)
  buffer.insert_char('o')
  assert_eq(buffer.text(), "きょ")
  buffer.insert_char('u')
  assert_eq(buffer.raw(), "kyou")
  assert_eq(buffer.text(), "きょう")
  assert_eq(buffer.kana(), "きょう")
  assert_eq(buffer.preedit_cursor(), 3)
  buffer.clear()
  assert_true(buffer.is_empty())
  assert_eq(buffer.raw(), "")
  assert_eq(buffer.text(), "")
  assert_eq(buffer.cursor(), 0)
  assert_eq(buffer.preedit_cursor(), 0)
  buffer.insert("shsi")
  assert_eq(buffer.text(), "し")
  assert_eq(buffer.kana(), "し")
}

///|
test "editable romaji keeps incomplete trailing consonants as raw ASCII" {
  assert_eq(ja_editable_text("k"), "k")
  assert_eq(ja_editable_text("ky"), "ky")
  assert_eq(ja_editable_text("kp"), "kp")
  assert_eq(ja_editable_text("kyp"), "kyp")
  let buffer = ja_type_romaji("ka")
  assert_eq(buffer.text(), "か")
  buffer.insert("p")
  assert_eq(buffer.raw(), "kap")
  assert_eq(buffer.text(), "かp")
}

///|
test "editable romaji uppercase english tokens stay literal until a boundary" {
  let buffer = EditableRomaji::new()
  buffer.insert("MIME")
  assert_eq(buffer.raw(), "MIME")
  assert_eq(buffer.text(), "MIME")
  buffer.insert_literal(" ")
  assert_eq(buffer.text(), "MIME ")
  buffer.insert("desu")
  assert_eq(buffer.raw(), "MIME desu")
  assert_eq(buffer.text(), "MIME です")
  assert_eq(buffer.kana(), "MIME です")
  let joined = EditableRomaji::new()
  joined.insert("MIME")
  joined.insert("ka")
  assert_eq(joined.text(), "MIMEka")
  let bounded = EditableRomaji::new()
  bounded.insert("MIME")
  bounded.insert_literal(" ")
  bounded.insert("ka")
  assert_eq(bounded.text(), "MIME か")
  let after_romaji = EditableRomaji::new()
  after_romaji.insert("ka")
  after_romaji.insert("MIME")
  assert_eq(after_romaji.text(), "かMIME")
  let upper = EditableRomaji::new()
  upper.insert("AI")
  upper.insert_literal(" ")
  upper.insert("ka")
  assert_eq(upper.text(), "AI か")
}

///|
test "editable romaji insert_literal resolves a pending n and stays literal" {
  let buffer = EditableRomaji::new()
  buffer.insert("kan")
  assert_eq(buffer.text(), "かん")
  buffer.insert_literal(" ")
  assert_eq(buffer.raw(), "kan ")
  assert_eq(buffer.text(), "かん ")
  assert_eq(buffer.kana(), "かん ")
  let pending = EditableRomaji::new()
  pending.insert("n")
  assert_eq(pending.text(), "ん")
  pending.insert_literal(" ")
  assert_eq(pending.raw(), "n ")
  assert_eq(pending.text(), "ん ")
  assert_eq(pending.kana(), "ん ")
  let literal = EditableRomaji::new()
  literal.insert_literal("kyou")
  assert_false(literal.is_empty())
  assert_eq(literal.raw(), "kyou")
  assert_eq(literal.text(), "kyou")
  literal.insert_literal("です")
  assert_eq(literal.text(), "kyouです")
  assert_eq(literal.raw(), "kyouです")
}

///|
test "editable romaji cursor moves and mid-run insertion rejoins neighbours" {
  let buffer = EditableRomaji::new()
  buffer.insert("ko")
  assert_eq(buffer.text(), "こ")
  assert_eq(buffer.cursor(), 2)
  assert_true(buffer.move_left())
  assert_eq(buffer.cursor(), 1)
  buffer.insert("y")
  assert_eq(buffer.raw(), "kyo")
  assert_eq(buffer.text(), "きょ")
  assert_eq(buffer.cursor(), 2)
  assert_true(buffer.move_right())
  assert_eq(buffer.cursor(), 3)
  buffer.insert("u")
  assert_eq(buffer.raw(), "kyou")
  assert_eq(buffer.text(), "きょう")
  assert_eq(buffer.cursor(), 4)
  assert_eq(buffer.preedit_cursor(), 3)
  assert_false(buffer.move_right())
  let mid = EditableRomaji::new()
  mid.insert("ou")
  assert_eq(mid.text(), "おう")
  assert_true(mid.move_left())
  assert_eq(mid.cursor(), 1)
  assert_true(mid.preedit_cursor() >= 0)
  assert_true(mid.preedit_cursor() <= mid.text().char_length())
  mid.insert("k")
  assert_eq(mid.raw(), "oku")
  assert_eq(mid.text(), "おく")
  assert_eq(mid.cursor(), 2)
}

///|
test "editable romaji middle backspace rejoins the romaji run" {
  let buffer = EditableRomaji::new()
  buffer.insert("kyou")
  assert_eq(buffer.text(), "きょう")
  assert_eq(buffer.cursor(), 4)
  assert_true(buffer.move_left())
  assert_true(buffer.move_left())
  assert_eq(buffer.cursor(), 2)
  assert_true(buffer.backspace())
  assert_eq(buffer.raw(), "kou")
  assert_eq(buffer.text(), "こう")
  assert_eq(buffer.cursor(), 1)
  assert_true(buffer.move_left())
  assert_eq(buffer.cursor(), 0)
  assert_false(buffer.backspace())
  assert_false(buffer.move_left())
}

///|
test "normalize_romaji_typo and romaji_to_kana match the plan examples" {
  assert_eq(normalize_romaji_typo("kkka"), "っか")
  assert_eq(romaji_to_kana("kkka"), "っか")
  assert_eq(normalize_romaji_typo("shsi"), "し")
  assert_eq(romaji_to_kana("shsi"), "し")
  assert_eq(normalize_romaji_typo("konnnitiha"), "こんにちは")
  assert_eq(romaji_to_kana("konnnitiha"), "こんにちは")
  assert_eq(normalize_romaji_typo("konncihiha"), "こんにちは")
  assert_eq(romaji_to_kana("konncihiha"), "こんにちは")
  assert_eq(normalize_romaji_typo("konnichiha"), "こんにちは")
  assert_eq(romaji_to_kana("konnichiha"), "こんにちは")
  assert_eq(normalize_romaji_typo("kyou"), "きょう")
  assert_eq(romaji_to_kana("kyou"), "きょう")
  assert_eq(normalize_romaji_typo("gakkou"), "がっこう")
  assert_eq(romaji_to_kana("gakkou"), "がっこう")
  assert_eq(normalize_romaji_typo("matcha"), "まっちゃ")
  assert_eq(romaji_to_kana("matcha"), "まっちゃ")
  assert_eq(normalize_romaji_typo("kyp"), "kyp")
  assert_eq(romaji_to_kana("kyp"), "kyp")
  assert_eq(normalize_romaji_typo("k"), "k")
  assert_eq(romaji_to_kana("k"), "k")
  assert_eq(normalize_romaji_typo("ky"), "ky")
  assert_eq(romaji_to_kana("ky"), "ky")
  assert_eq(normalize_romaji_typo(""), "")
  assert_eq(romaji_to_kana(""), "")
}

///|
test "typo_candidates returns corrected kana first" {
  let kkka = typo_candidates("kkka")
  assert_true(kkka.length() >= 1)
  assert_eq(kkka[0], "っか")
  assert_true(ja_test_contains(kkka, "っか"))
  let shsi = typo_candidates("shsi")
  assert_true(shsi.length() >= 1)
  assert_eq(shsi[0], "し")
  assert_true(ja_test_contains(shsi, "し"))
  let konn = typo_candidates("konncihiha")
  assert_true(konn.length() >= 1)
  assert_eq(konn[0], "こんにちは")
  assert_true(ja_test_contains(konn, "こんにちは"))
  let kyou = typo_candidates("kyou")
  assert_true(kyou.length() >= 1)
  assert_eq(kyou[0], "きょう")
  assert_true(ja_test_contains(kyou, "きょう"))
  let kyp = typo_candidates("kyp")
  assert_true(kyp.length() >= 1)
  assert_eq(kyp[0], "kyp")
}

///|
test "hiragana_to_katakana converts hiragana and passes others through" {
  assert_eq(hiragana_to_katakana("きょう"), "キョウ")
  assert_eq(hiragana_to_katakana("こんにちは"), "コンニチハ")
  assert_eq(hiragana_to_katakana(""), "")
  assert_eq(hiragana_to_katakana("MIME です"), "MIME デス")
  assert_eq(hiragana_to_katakana("カタカナ"), "カタカナ")
  assert_eq(hiragana_to_katakana("漢字"), "漢字")
  assert_eq(hiragana_to_katakana("きゃっか"), "キャッカ")
  assert_eq(hiragana_to_katakana("ん"), "ン")
  assert_eq(hiragana_to_katakana("ー"), "ー")
}

///|
test "editable romaji candidates come from typo candidates of the raw input" {
  let kyou = ja_type_romaji("kyou")
  assert_eq(kyou.candidates(), ["きょう"])
  let konn = ja_type_romaji("konncihiha")
  let got = konn.candidates()
  assert_eq(got[0], "こんにちは")
  assert_true(ja_test_contains(got, "今日は"))
  assert_eq(ja_type_romaji("kkka").candidates(), ["っか"])
  assert_eq(ja_type_romaji("kyp").candidates(), ["kyp"])
  assert_eq(ja_type_romaji("MIME").candidates(), ["MIME"])
  let mixed = EditableRomaji::new()
  mixed.insert("MIME")
  mixed.insert_literal(" ")
  mixed.insert("desu")
  assert_eq(mixed.candidates(), ["MIME です"])
}

///|
fn ja_copy_history(store : HistoryStore) -> HistoryStore {
  store
}

///|
fn ja_bytes_from_ints(values : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  for v in values {
    out.push(v.to_byte())
  }
  Bytes::from_array(out)
}

///|
fn ja_bytes_equal(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut i = 0
  while i < a.length() {
    if a[i] != b[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn ja_bytes_prefix(data : Bytes, len : Int32) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while i < len && i < data.length() {
    out.push(data[i])
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn ja_bytes_with_tail(data : Bytes, tail : Array[Int32]) -> Bytes {
  let out = data.to_array()
  for v in tail {
    out.push(v.to_byte())
  }
  Bytes::from_array(out)
}

///|
fn ja_bytes_flip(data : Bytes, index : Int32) -> Bytes {
  let arr = data.to_array()
  arr[index] = (arr[index].to_int() ^ 0xFF).to_byte()
  Bytes::from_array(arr)
}

///|
fn ja_history_decode_is_some(data : Bytes) -> Bool {
  match decode_binary(data) {
    Some(_) => true
    None => false
  }
}

///|
fn ja_history_decode_is_none(data : Bytes) -> Bool {
  match decode_binary(data) {
    Some(_) => false
    None => true
  }
}

///|
fn ja_history_decode(store : HistoryStore) -> HistoryStore {
  match decode_binary(store.encode_binary()) {
    Some(decoded) => decoded
    None => HistoryStore::new()
  }
}

///|
test "history candidates order by count then recency and dedup" {
  let h = HistoryStore::new()
  assert_eq(h.candidates("きょう"), [])
  assert_eq(h.entry_count(), 0)
  h.record_candidate("きょう", "今日")
  assert_eq(h.entry_count(), 1)
  h.record_candidate("きょう", "今日")
  assert_eq(h.entry_count(), 1)
  h.record_candidate("きょう", "京")
  assert_eq(h.entry_count(), 2)
  assert_eq(h.candidates("きょう"), ["今日", "京"])
  h.record_candidate("きょう", "京")
  h.record_candidate("きょう", "京")
  assert_eq(h.candidates("きょう"), ["京", "今日"])
  assert_eq(h.entry_count(), 2)
  let tie = HistoryStore::new()
  tie.record_candidate("あ", "亜")
  tie.record_candidate("あ", "阿")
  assert_eq(tie.candidates("あ"), ["阿", "亜"])
  tie.record_candidate("あ", "阿")
  tie.record_candidate("あ", "亜")
  assert_eq(tie.candidates("あ"), ["亜", "阿"])
  let empty = HistoryStore::new()
  empty.record_candidate("", "X")
  empty.record_candidate("X", "")
  assert_eq(empty.entry_count(), 0)
  assert_eq(empty.candidates("X"), [])
}

///|
test "history copies share mutable state like forked sessions" {
  let a = HistoryStore::new()
  let b = ja_copy_history(a)
  a.record_candidate("きょう", "今日")
  assert_eq(b.candidates("きょう"), ["今日"])
  b.record_candidate("きょう", "京")
  assert_eq(a.candidates("きょう"), ["京", "今日"])
  assert_eq(a.entry_count(), 2)
  let c = ja_copy_history(a)
  c.clear()
  assert_eq(a.candidates("きょう"), [])
  assert_eq(b.entry_count(), 0)
  let d = HistoryStore::new()
  let fork = ja_copy_history(d)
  d.record_commit("今日", "は", "葉")
  assert_eq(fork.bigram_candidate("今日", "は"), Some("葉"))
  assert_eq(fork.candidates("は"), ["葉"])
}

///|
test "history load_binary replaces shared contents in place" {
  let base = HistoryStore::new()
  base.record_candidate("きょう", "今日")
  let shared = ja_copy_history(base)
  let other = HistoryStore::new()
  other.record_candidate("は", "葉")
  other.record_range("きょうは", 2)
  let blob = other.encode_binary()
  assert_true(shared.load_binary(blob))
  assert_eq(base.candidates("は"), ["葉"])
  assert_eq(base.candidates("きょう"), [])
  assert_eq(base.preferred_char_len("きょうは"), Some(2))
  assert_eq(shared.candidates("は"), ["葉"])
  assert_eq(other.candidates("は"), ["葉"])
  let before = base.encode_binary()
  assert_false(shared.load_binary(b"MHST"))
  assert_true(ja_bytes_equal(base.encode_binary(), before))
  assert_eq(base.candidates("は"), ["葉"])
}

///|
test "history LRU evicts the oldest candidate stat and clamps capacity" {
  let h = HistoryStore::with_capacity(2)
  h.record_candidate("a", "A")
  h.record_candidate("b", "B")
  assert_eq(h.entry_count(), 2)
  h.record_candidate("c", "C")
  assert_eq(h.entry_count(), 2)
  assert_eq(h.candidates("a"), [])
  assert_eq(h.candidates("b"), ["B"])
  assert_eq(h.candidates("c"), ["C"])
  let g = HistoryStore::with_capacity(1)
  g.record_candidate("あ", "亜")
  g.record_candidate("あ", "阿")
  assert_eq(g.entry_count(), 1)
  assert_eq(g.candidates("あ"), ["阿"])
  let zero = HistoryStore::with_capacity(0)
  zero.record_candidate("a", "A")
  zero.record_candidate("b", "B")
  assert_eq(zero.entry_count(), 1)
  assert_eq(zero.candidates("a"), [])
  assert_eq(zero.candidates("b"), ["B"])
  let negative = HistoryStore::with_capacity(-7)
  negative.record_candidate("a", "A")
  negative.record_candidate("b", "B")
  assert_eq(negative.entry_count(), 1)
  assert_eq(negative.candidates("b"), ["B"])
}

///|
test "history bigram and record_commit behavior" {
  let h = HistoryStore::new()
  assert_eq(h.bigram_candidate("", "は"), None)
  assert_eq(h.bigram_candidate("今日", "は"), None)
  h.record_commit("今日", "は", "葉")
  assert_eq(h.candidates("は"), ["葉"])
  assert_eq(h.entry_count(), 1)
  assert_eq(h.bigram_candidate("今日", "は"), Some("葉"))
  assert_eq(h.bigram_candidate("明日", "は"), None)
  assert_eq(h.bigram_candidate("", "は"), None)
  h.record_bigram("今日", "は", "歯")
  assert_eq(h.bigram_candidate("今日", "は"), Some("歯"))
  h.record_bigram("今日", "は", "葉")
  assert_eq(h.bigram_candidate("今日", "は"), Some("葉"))
  h.record_bigram("今日", "は", "歯")
  assert_eq(h.bigram_candidate("今日", "は"), Some("歯"))
  assert_eq(h.entry_count(), 1)
  h.record_bigram("", "は", "葉")
  h.record_bigram("今日", "", "葉")
  h.record_bigram("今日", "は", "")
  assert_eq(h.bigram_candidate("今日", "は"), Some("歯"))
  assert_eq(h.candidates("は"), ["葉"])
  h.record_commit("今日", "は", "葉")
  assert_eq(h.candidates("は"), ["葉"])
  assert_eq(h.bigram_candidate("今日", "は"), Some("葉"))
}

///|
test "history range learning and preferred_char_len" {
  let h = HistoryStore::new()
  assert_eq(h.preferred_char_len("きょうは"), None)
  assert_eq(h.preferred_char_len(""), None)
  h.record_range("きょうは", 2)
  assert_eq(h.preferred_char_len("きょうは"), Some(2))
  h.record_range("きょうは", 3)
  assert_eq(h.preferred_char_len("きょうは"), Some(3))
  h.record_range("きょうは", 0)
  h.record_range("きょうは", -2)
  assert_eq(h.preferred_char_len("きょうは"), Some(3))
  h.record_range("", 2)
  h.record_range("きょうは|1", 2)
  assert_eq(h.preferred_char_len("きょうは|1"), Some(2))
  assert_eq(h.preferred_char_len("きょうは|2"), None)
  assert_eq(h.preferred_char_len("きょう"), None)
  assert_eq(h.entry_count(), 0)
}

///|
test "history binary roundtrip preserves candidates, bigrams, ranges, non-ASCII and capacity" {
  let h = HistoryStore::with_capacity(8)
  h.record_candidate("きょう", "今日")
  h.record_candidate("きょう", "今日")
  h.record_candidate("きょう", "京")
  h.record_candidate("にほんご", "日本語")
  h.record_commit("今日", "は", "葉")
  h.record_bigram("今日", "は", "歯")
  h.record_range("きょうは", 2)
  h.record_range("きょうは|1", 3)
  let blob = h.encode_binary()
  assert_eq(blob[0].to_int(), 0x4D)
  assert_eq(blob[1].to_int(), 0x48)
  assert_eq(blob[2].to_int(), 0x53)
  assert_eq(blob[3].to_int(), 0x54)
  assert_eq(blob[4].to_int(), 1)
  assert_true(blob.length() > 10)
  assert_true(ja_history_decode_is_some(blob))
  let restored = ja_history_decode(h)
  assert_eq(restored.candidates("きょう"), ["今日", "京"])
  assert_eq(restored.candidates("にほんご"), ["日本語"])
  assert_eq(restored.candidates("は"), ["葉"])
  assert_eq(restored.candidates("つき"), [])
  assert_eq(restored.entry_count(), h.entry_count())
  assert_eq(restored.entry_count(), 4)
  assert_eq(restored.bigram_candidate("今日", "は"), Some("歯"))
  assert_eq(restored.bigram_candidate("明日", "は"), None)
  assert_eq(restored.preferred_char_len("きょうは"), Some(2))
  assert_eq(restored.preferred_char_len("きょうは|1"), Some(3))
  assert_true(ja_bytes_equal(restored.encode_binary(), blob))
  let decoded = HistoryStore::decode_binary(blob)
  let s = match decoded {
    Some(store) => store
    None => HistoryStore::new()
  }
  assert_eq(s.candidates("きょう"), ["今日", "京"])
  assert_eq(s.bigram_candidate("今日", "は"), Some("歯"))
  assert_eq(s.preferred_char_len("きょうは|1"), Some(3))
  // Capacity (8) survives the roundtrip: total candidate stats are capped at 8.
  s.record_candidate("あ", "亜")
  s.record_candidate("い", "伊")
  s.record_candidate("う", "宇")
  assert_eq(s.entry_count(), 7)
  s.record_candidate("え", "江")
  assert_eq(s.entry_count(), 8)
  s.record_candidate("お", "尾")
  assert_eq(s.entry_count(), 8)
  assert_eq(s.candidates("きょう"), ["京"])
  assert_eq(s.candidates("は"), ["葉"])
  assert_eq(s.candidates("お"), ["尾"])
}

///|
test "history empty store roundtrips and can record afterwards" {
  let empty = HistoryStore::new()
  let blob = empty.encode_binary()
  assert_true(ja_history_decode_is_some(blob))
  let back = ja_history_decode(empty)
  assert_eq(back.entry_count(), 0)
  assert_eq(back.candidates("きょう"), [])
  assert_eq(back.preferred_char_len("きょうは"), None)
  assert_eq(back.bigram_candidate("今日", "は"), None)
  back.record_candidate("きょう", "今日")
  back.record_range("きょうは", 2)
  assert_eq(back.candidates("きょう"), ["今日"])
  assert_eq(back.preferred_char_len("きょうは"), Some(2))
}

///|
test "history clear keeps capacity" {
  let h = HistoryStore::with_capacity(2)
  h.record_candidate("a", "A")
  h.record_candidate("b", "B")
  h.record_bigram("A", "b", "B")
  h.record_range("ab", 1)
  h.clear()
  assert_eq(h.entry_count(), 0)
  assert_eq(h.candidates("a"), [])
  assert_eq(h.bigram_candidate("A", "b"), None)
  assert_eq(h.preferred_char_len("ab"), None)
  h.record_candidate("a", "A")
  h.record_candidate("b", "B")
  assert_eq(h.entry_count(), 2)
  h.record_candidate("c", "C")
  assert_eq(h.entry_count(), 2)
  assert_eq(h.candidates("a"), [])
  assert_eq(h.candidates("c"), ["C"])
}

///|
test "history decode rejects corrupt input without crashing" {
  let h = HistoryStore::new()
  h.record_candidate("きょう", "今日")
  h.record_candidate("きょう", "京")
  h.record_commit("今日", "は", "葉")
  h.record_range("きょうは", 2)
  let blob = h.encode_binary()
  assert_true(ja_history_decode_is_some(blob))
  assert_true(ja_history_decode_is_none(b""))
  assert_true(ja_history_decode_is_none(b"M"))
  assert_true(ja_history_decode_is_none(b"MHST"))
  assert_true(ja_history_decode_is_none(b"MHST\x01"))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x58, 0x48, 0x53, 0x54, 1, 0])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 2, 0])))
  let mut cut = 0
  let mut any_prefix_decoded = false
  while cut < blob.length() {
    if ja_history_decode_is_some(ja_bytes_prefix(blob, cut)) {
      any_prefix_decoded = true
    }
    cut = cut + 1
  }
  assert_false(any_prefix_decoded)
  assert_true(ja_history_decode_is_none(ja_bytes_with_tail(blob, [0])))
  assert_true(ja_history_decode_is_none(ja_bytes_with_tail(blob, [0x41, 0x42])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 1, 0, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 1, 0, 1, 0xFF, 0xFF, 0xFF, 0x7F])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 1, 0, 1, 10, 65])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 1, 0, 1, 1, 0x61, 5])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F, 0x7F])))
  assert_true(ja_history_decode_is_none(ja_bytes_from_ints([0x4D, 0x48, 0x53, 0x54, 1, 0, 0, 0])))
  let mut i = 0
  while i < blob.length() {
    let _ = ja_history_decode_is_some(ja_bytes_flip(blob, i))
    i = i + 1
  }
  assert_true(blob.length() > 0)
}

///|
test "segment_reading splits kyouha and mixed literal text" {
  let h = HistoryStore::new()
  let segs = segment_reading("きょうは", h)
  assert_eq(segs.length(), 2)
  assert_eq(segs[0].reading, "きょう")
  assert_eq(segs[0].surface, "今日")
  assert_eq(segs[1].reading, "は")
  assert_eq(segs[1].surface, "は")
  let mixed = segment_reading("MIME です", h)
  assert_eq(mixed.length(), 3)
  assert_eq(mixed[0].reading, "MIME")
  assert_eq(mixed[0].surface, "MIME")
  assert_eq(mixed[1].reading, " ")
  assert_eq(mixed[2].reading, "です")
}

///|
test "conversion start renders active and inactive segments" {
  let conv = ConversionState::start("きょうは", HistoryStore::new())
  assert_eq(conv.active_index(), 0)
  assert_eq(conv.active_reading(), "きょう")
  assert_eq(conv.current_candidates()[0], "今日")
  assert_eq(conv.active_surface(), "今日")
  let preedit = conv.to_preedit()
  assert_eq(preedit.plain_text(), "今日は")
  assert_eq(preedit.segments.length(), 2)
  assert_eq(preedit.segments[0].text, "今日")
  assert_eq(preedit.segments[0].style, @ime.PreeditStyle::Active)
  assert_eq(preedit.segments[1].text, "は")
  assert_eq(preedit.segments[1].style, @ime.PreeditStyle::Inactive)
  assert_eq(conv.commit_text(), "今日は")
}

///|
test "conversion cycles candidates and moves focus and selection" {
  let conv = ConversionState::start("きょうは", HistoryStore::new())
  assert_eq(conv.active_surface(), "今日")
  conv.cycle_candidate(1)
  assert_eq(conv.active_surface(), "京")
  conv.cycle_candidate(-1)
  assert_eq(conv.active_surface(), "今日")
  conv.cycle_candidate(-1)
  assert_eq(conv.active_surface(), conv.current_candidates().last().unwrap())
  assert_true(conv.select_candidate(0))
  assert_eq(conv.active_surface(), "今日")
  assert_false(conv.select_candidate(999))
  let copy = conv.segments()
  copy[0].surface = "変更"
  assert_eq(conv.active_surface(), "今日")
  let segmenter = Segmenter::new(HistoryStore::new())
  let segmented = segmenter.segment("きょうは")
  assert_eq(segmented.length(), 2)
  assert_eq(segmented[0].reading, "きょう")
  assert_true(conv.move_focus(1))
  assert_eq(conv.active_index(), 1)
  assert_eq(conv.active_reading(), "は")
  assert_eq(conv.active_surface(), "は")
  assert_false(conv.move_focus(1))
  conv.cycle_candidate(1)
  assert_eq(conv.active_surface(), "葉")
  assert_true(conv.select_candidate(2))
  assert_eq(conv.active_surface(), "歯")
  assert_true(conv.move_focus(-1))
  assert_eq(conv.active_index(), 0)
  assert_false(conv.move_focus(-1))
}

///|
test "conversion resize preserves reading and marks resized clauses" {
  let conv = ConversionState::start("きょうは", HistoryStore::new())
  assert_true(conv.resize_active(1))
  assert_eq(conv.reading(), "きょうは")
  let grown = conv.segments()
  assert_eq(grown.length(), 1)
  assert_eq(grown[0].reading, "きょうは")
  assert_true(grown[0].resized_by_user)
  assert_false(conv.resize_active(1))
  assert_true(conv.resize_active(-1))
  assert_eq(conv.reading(), "きょうは")
  let shrunk = conv.segments()
  assert_eq(shrunk.length(), 2)
  assert_eq(shrunk[0].reading, "きょう")
  assert_eq(shrunk[1].reading, "は")
  assert_true(shrunk[0].resized_by_user)
  assert_false(shrunk[1].resized_by_user)
  assert_true(conv.resize_active(-2))
  assert_eq(conv.reading(), "きょうは")
  assert_eq(conv.segments()[0].reading, "き")
  assert_eq(conv.segments()[0].resized_by_user, true)
  assert_false(conv.resize_active(-9))
  assert_eq(conv.reading(), "きょうは")
}

///|
test "conversion learn records candidates bigrams and resized boundaries" {
  let h = HistoryStore::new()
  let conv = ConversionState::start("きょうは", h)
  assert_true(conv.resize_active(1))
  conv.learn(h, "前")
  assert_eq(h.preferred_char_len("きょうは"), Some(4))
  assert_eq(h.candidates("きょうは")[0], "今日は")
  let restored = match HistoryStore::decode_binary(h.encode_binary()) {
    Some(decoded) => decoded
    None => HistoryStore::new()
  }
  let again = ConversionState::start("きょうは", restored)
  assert_eq(again.segments().length(), 1)
  assert_eq(again.active_reading(), "きょうは")
  assert_eq(again.active_surface(), "今日は")
  let h2 = HistoryStore::new()
  let c2 = ConversionState::start("きょうは", h2)
  c2.cycle_candidate(1)
  c2.learn(h2, "前")
  assert_eq(h2.candidates("きょう")[0], "京")
  assert_eq(h2.bigram_candidate("前", "きょう"), Some("京"))
  assert_eq(h2.preferred_char_len("きょうは"), None)
  let h3 = HistoryStore::new()
  let c3 = ConversionState::start("きょうは", h3)
  assert_true(c3.resize_active(-1))
  c3.learn(h3, "")
  assert_eq(h3.preferred_char_len("きょうは"), Some(2))
  assert_eq(h3.preferred_char_len("きょうは|1"), Some(2))
  let again3 = ConversionState::start("きょうは", h3)
  assert_eq(again3.segments().length(), 2)
  assert_eq(again3.segments()[0].reading, "きょ")
  assert_eq(again3.segments()[1].reading, "うは")
}

///|
test "conversion insert_literal and async candidate merging" {
  let conv = ConversionState::start("きょう", HistoryStore::new())
  let before = conv.active_surface()
  assert_true(conv.insert_literal(" "))
  assert_eq(conv.reading(), "きょう ")
  let segs = conv.segments()
  assert_eq(segs.length(), 2)
  assert_eq(segs[1].reading, " ")
  assert_eq(segs[1].surface, " ")
  assert_eq(conv.active_surface(), before)
  assert_eq(conv.merge_async_candidates("元気|餅|元気"), 2)
  assert_eq(conv.active_surface(), "元気")
  let merged = conv.current_candidates()
  assert_eq(merged[0], "元気")
  assert_true(merged.contains("餅"))
  assert_eq(conv.active_selected(), 0)
  assert_eq(conv.merge_async_candidates("元気"), 0)
  let h2 = HistoryStore::new()
  h2.record_candidate("きょう", "京")
  let c2 = ConversionState::start("きょう", h2)
  assert_eq(c2.active_surface(), "京")
  assert_eq(c2.merge_async_candidates("元気|京"), 1)
  let cands = c2.current_candidates()
  assert_eq(cands[0], "京")
  assert_true(cands.contains("元気"))
  assert_eq(c2.active_selected(), 0)
  assert_eq(c2.active_surface(), "京")
}

///|
test "conversion zenz payload exposes structured fields and Zenzai markers" {
  let h = HistoryStore::new()
  h.record_candidate("きょう", "今日")
  let conv = ConversionState::start("きょうは", h)
  let payload = conv.zenz_payload("今日は")
  assert_true(payload.contains("reading=きょう\n"))
  assert_true(payload.contains("katakana=キョウ\n"))
  assert_true(payload.contains("left_context=今日は\n"))
  assert_true(payload.contains("hint=今日\n"))
  assert_true(payload.contains("prompt=\u{EE02}今日は\u{EE00}キョウ\u{EE01}"))
  assert_true(conv.move_focus(1))
  let second = conv.zenz_payload("")
  assert_true(second.contains("reading=は\n"))
  assert_true(second.contains("katakana=ハ\n"))
  assert_true(second.contains("left_context=今日\n"))
  assert_true(second.contains("prompt=\u{EE02}今日\u{EE00}ハ\u{EE01}"))
  assert_eq(
    build_zenz_payload("もち", "モチ", "文脈", "餅"),
    "reading=もち\nkatakana=モチ\nleft_context=文脈\nhint=餅\nprompt=\u{EE02}文脈\u{EE00}モチ\u{EE01}",
  )
  assert_true(build_zenz_payload("", "", "a\nb", "c\rd").contains("left_context=a b"))
}

///|
test "empty conversion start stays safe" {
  let conv = ConversionState::start("", HistoryStore::new())
  assert_eq(conv.segments().length(), 0)
  assert_eq(conv.active_index(), 0)
  assert_eq(conv.active_reading(), "")
  assert_eq(conv.active_surface(), "")
  assert_eq(conv.current_candidates(), [])
  assert_eq(conv.active_selected(), 0)
  assert_eq(conv.commit_text(), "")
  assert_eq(conv.to_preedit().plain_text(), "")
  conv.cycle_candidate(1)
  assert_false(conv.move_focus(1))
  assert_false(conv.resize_active(1))
  assert_false(conv.insert_literal(""))
  assert_eq(conv.merge_async_candidates("元気"), 0)
  assert_true(conv.zenz_payload("x").contains("prompt=\u{EE02}x\u{EE00}\u{EE01}"))
}
