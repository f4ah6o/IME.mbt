///|
fn type_ascii(session : @ime.Session[RomajiIME], text : String) -> Unit {
  for c in text.to_array() {
    ignore(session.handle_key(@ime.KeyEvent::char(c)))
  }
}

///|
fn preedit_text(session : @ime.Session[RomajiIME]) -> String {
  match session.preedit() {
    Some(p) => p.plain_text()
    None => ""
  }
}

///|
fn candidate_texts(session : @ime.Session[RomajiIME]) -> String {
  match session.candidates() {
    Some(list) => {
      let out : Array[String] = []
      for item in list.items {
        out.push(item.text)
      }
      out.join(",")
    }
    None => ""
  }
}

///|
fn new_romaji_session() -> @ime.Session[RomajiIME] {
  let session = @ime.Session::new(RomajiIME::new())
  session.activate()
  session
}

///|
test "romaji basic syllables convert to hiragana" {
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
    ("si", "し"),
    ("su", "す"),
    ("se", "せ"),
    ("so", "そ"),
    ("ta", "た"),
    ("ti", "ち"),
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
    ("fi", "ふぃ"),
    ("fu", "ふ"),
    ("fe", "ふぇ"),
    ("fo", "ふぉ"),
    ("kya", "きゃ"),
    ("kyu", "きゅ"),
    ("kyo", "きょ"),
    ("sha", "しゃ"),
    ("shi", "し"),
    ("shu", "しゅ"),
    ("sho", "しょ"),
    ("cha", "ちゃ"),
    ("chi", "ち"),
    ("chu", "ちゅ"),
    ("cho", "ちょ"),
    ("nya", "にゃ"),
    ("nyu", "にゅ"),
    ("nyo", "にょ"),
    ("hya", "ひゃ"),
    ("hyu", "ひゅ"),
    ("hyo", "ひょ"),
    ("mya", "みゃ"),
    ("myu", "みゅ"),
    ("myo", "みょ"),
    ("rya", "りゃ"),
    ("ryu", "りゅ"),
    ("ryo", "りょ"),
    ("gya", "ぎゃ"),
    ("gyu", "ぎゅ"),
    ("gyo", "ぎょ"),
    ("ja", "じゃ"),
    ("ju", "じゅ"),
    ("jo", "じょ"),
    ("bya", "びゃ"),
    ("byu", "びゅ"),
    ("byo", "びょ"),
    ("pya", "ぴゃ"),
    ("pyu", "ぴゅ"),
    ("pyo", "ぴょ"),
  ]
  for pair in cases {
    let session = new_romaji_session()
    type_ascii(session, pair.0)
    assert_eq(preedit_text(session), pair.1)
    assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
    assert_eq(preedit_text(session), pair.1)
    assert_eq(candidate_texts(session), pair.1)
  }
}

///|
test "romaji words: konnichiha nihongo kanji ai and skk" {
  let words : Array[(String, String)] = [
    ("konnichiha", "こんにちは"),
    ("nihongo", "にほんご"),
    ("kanji", "かんじ"),
    ("ai", "あい"),
    ("gakkou", "がっこう"),
    ("matcha", "まっちゃ"),
    ("zasshi", "ざっし"),
    ("kitto", "きっと"),
    ("nippon", "にっぽん"),
    ("skk", "sっk"),
  ]
  for pair in words {
    let session = new_romaji_session()
    type_ascii(session, pair.0)
    assert_eq(preedit_text(session), pair.1)
  }
}

///|
test "romaji n handling: lone n, nn, and n before consonants" {
  let cases : Array[(String, String)] = [
    ("nn", "ん"),
    ("nna", "んな"),
    ("nni", "んに"),
    ("nka", "んか"),
    ("nga", "んが"),
    ("nji", "んじ"),
    ("nya", "にゃ"),
    ("nyu", "にゅ"),
    ("nyo", "にょ"),
  ]
  for pair in cases {
    let session = new_romaji_session()
    type_ascii(session, pair.0)
    assert_eq(preedit_text(session), pair.1)
  }
  // A lone pending n is finalized as ん by Space.
  let session = new_romaji_session()
  type_ascii(session, "n")
  assert_eq(preedit_text(session), "ん")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(preedit_text(session), "ん")
  assert_eq(candidate_texts(session), "ん")
  // A lone pending n is also finalized by Enter.
  let s2 = new_romaji_session()
  type_ascii(s2, "kan")
  assert_eq(preedit_text(s2), "かん")
  assert_eq(s2.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(s2.last_output().unwrap().commit_text, Some("かん"))
  assert_true(s2.preedit() is None)
}

///|
test "romaji skk falls back to literal sっk" {
  let session = new_romaji_session()
  type_ascii(session, "skk")
  assert_eq(preedit_text(session), "sっk")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(preedit_text(session), "sっk")
  assert_eq(candidate_texts(session), "sっk")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("sっk"))
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
}

///|
test "romaji konnichiha candidates and selection movement" {
  let session = new_romaji_session()
  type_ascii(session, "konnichiha")
  assert_eq(preedit_text(session), "こんにちは")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(
    candidate_texts(session),
    "こんにちは,今日は,こんにちは。",
  )
  assert_eq(session.candidates().unwrap().selected, 0)
  assert_eq(preedit_text(session), "こんにちは")
  // Space moves forward.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(session.candidates().unwrap().selected, 1)
  assert_eq(preedit_text(session), "今日は")
  // Down moves forward.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Down)), @ime.Consumed)
  assert_eq(session.candidates().unwrap().selected, 2)
  assert_eq(preedit_text(session), "こんにちは。")
  // Down wraps around.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Down)), @ime.Consumed)
  assert_eq(session.candidates().unwrap().selected, 0)
  // Up wraps backward.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Up)), @ime.Consumed)
  assert_eq(session.candidates().unwrap().selected, 2)
  assert_eq(preedit_text(session), "こんにちは。")
  // Enter commits the selected candidate and clears preedit/candidates.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(
    session.last_output().unwrap().commit_text,
    Some("こんにちは。"),
  )
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
}

///|
test "romaji nihongo kanji ai dictionary candidates" {
  // nihongo -> 日本語 / にほんご
  let s1 = new_romaji_session()
  type_ascii(s1, "nihongo")
  assert_eq(s1.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(candidate_texts(s1), "日本語,にほんご")
  assert_eq(preedit_text(s1), "日本語")
  assert_eq(s1.handle_key(@ime.KeyEvent::new(@ime.Down)), @ime.Consumed)
  assert_eq(preedit_text(s1), "にほんご")
  assert_eq(s1.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(s1.last_output().unwrap().commit_text, Some("にほんご"))
  // kanji -> 漢字 / 感じ
  let s2 = new_romaji_session()
  type_ascii(s2, "kanji")
  assert_eq(s2.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(candidate_texts(s2), "漢字,感じ")
  assert_eq(preedit_text(s2), "漢字")
  assert_eq(s2.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(s2.last_output().unwrap().commit_text, Some("漢字"))
  let s3 = new_romaji_session()
  type_ascii(s3, "kanji")
  ignore(s3.handle_key(@ime.KeyEvent::new(@ime.Space)))
  ignore(s3.handle_key(@ime.KeyEvent::new(@ime.Down)))
  assert_eq(preedit_text(s3), "感じ")
  ignore(s3.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(s3.last_output().unwrap().commit_text, Some("感じ"))
  // ai -> AI / 愛
  let s4 = new_romaji_session()
  type_ascii(s4, "ai")
  assert_eq(s4.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Consumed)
  assert_eq(candidate_texts(s4), "AI,愛")
  assert_eq(preedit_text(s4), "AI")
  assert_eq(s4.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(s4.last_output().unwrap().commit_text, Some("AI"))
  let s5 = new_romaji_session()
  type_ascii(s5, "ai")
  ignore(s5.handle_key(@ime.KeyEvent::new(@ime.Space)))
  ignore(s5.handle_key(@ime.KeyEvent::new(@ime.Down)))
  assert_eq(preedit_text(s5), "愛")
  ignore(s5.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(s5.last_output().unwrap().commit_text, Some("愛"))
}

///|
test "romaji escape cancels composition and candidate selection" {
  let session = new_romaji_session()
  type_ascii(session, "kanji")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "漢字,感じ")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Escape)), @ime.Consumed)
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
  assert_true(session.last_output().unwrap().commit_text is None)
  // Escape in plain composition also clears everything.
  type_ascii(session, "kan")
  assert_eq(preedit_text(session), "かん")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Escape)), @ime.Consumed)
  assert_true(session.preedit() is None)
  // State is clean: a fresh word converts normally.
  type_ascii(session, "ai")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "AI,愛")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(session.last_output().unwrap().commit_text, Some("AI"))
  // Escape with nothing composed is forwarded.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Escape)), @ime.Forward)
}

///|
test "romaji backspace edits pending tail and kana" {
  let session = new_romaji_session()
  type_ascii(session, "k")
  assert_eq(preedit_text(session), "k")
  assert_eq(
    session.handle_key(@ime.KeyEvent::new(@ime.Backspace)),
    @ime.Consumed,
  )
  assert_true(session.preedit() is None)
  assert_eq(
    session.handle_key(@ime.KeyEvent::new(@ime.Backspace)),
    @ime.Forward,
  )
  type_ascii(session, "kan")
  assert_eq(preedit_text(session), "かん")
  // Backspace removes the pending n first.
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Backspace)))
  assert_eq(preedit_text(session), "か")
  // Then removes the converted kana.
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Backspace)))
  assert_true(session.preedit() is None)
  // Continue typing after deleting everything.
  type_ascii(session, "nihongo")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Backspace)))
  assert_eq(preedit_text(session), "にほん")
  type_ascii(session, "go")
  assert_eq(preedit_text(session), "にほんご")
}

///|
test "romaji backspace during candidate display returns to editing" {
  let session = new_romaji_session()
  type_ascii(session, "nihongo")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "日本語,にほんご")
  assert_eq(
    session.handle_key(@ime.KeyEvent::new(@ime.Backspace)),
    @ime.Consumed,
  )
  assert_true(session.candidates() is None)
  assert_eq(preedit_text(session), "にほん")
  type_ascii(session, "go")
  assert_eq(preedit_text(session), "にほんご")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "日本語,にほんご")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(session.last_output().unwrap().commit_text, Some("日本語"))
}

///|
test "romaji typing while candidates shown returns to editing" {
  let session = new_romaji_session()
  type_ascii(session, "ai")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "AI,愛")
  type_ascii(session, "u")
  assert_true(session.candidates() is None)
  assert_eq(preedit_text(session), "あいう")
}

///|
test "romaji enter in plain composition commits kana and non-letters append" {
  let session = new_romaji_session()
  type_ascii(session, "ai")
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("あい"))
  assert_true(session.preedit() is None)
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Enter)), @ime.Forward)
  // Non-letter characters append literally while composing.
  type_ascii(session, "ka")
  ignore(session.handle_key(@ime.KeyEvent::char('!')))
  assert_eq(preedit_text(session), "か!")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "か!")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(session.last_output().unwrap().commit_text, Some("か!"))
  // Space with no composition is forwarded.
  assert_eq(session.handle_key(@ime.KeyEvent::new(@ime.Space)), @ime.Forward)
  // Non-letter characters without composition are forwarded.
  assert_eq(session.handle_key(@ime.KeyEvent::char('!')), @ime.Forward)
}

///|
test "romaji uppercase letters and candidate select callback" {
  let session = new_romaji_session()
  type_ascii(session, "KA")
  assert_eq(preedit_text(session), "か")
  type_ascii(session, "nji")
  assert_eq(preedit_text(session), "かんじ")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Space)))
  assert_eq(candidate_texts(session), "漢字,感じ")
  session.select_candidate(1)
  assert_eq(session.candidates().unwrap().selected, 1)
  assert_eq(preedit_text(session), "感じ")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Enter)))
  assert_eq(session.last_output().unwrap().commit_text, Some("感じ"))
  // reset clears an in-progress composition.
  type_ascii(session, "kanji")
  session.reset()
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
  type_ascii(session, "a")
  assert_eq(preedit_text(session), "あ")
  // deactivate clears the composition too.
  session.deactivate()
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
}

///|
test "romaji hiragana output covers yoon and sokuon" {
  let session = new_romaji_session()
  type_ascii(session, "kyou")
  assert_eq(preedit_text(session), "きょう")
  type_ascii(session, "wa")
  assert_eq(preedit_text(session), "きょうわ")
  let s2 = new_romaji_session()
  type_ascii(s2, "shashin")
  assert_eq(preedit_text(s2), "しゃしん")
  let s3 = new_romaji_session()
  type_ascii(s3, "chotto")
  assert_eq(preedit_text(s3), "ちょっと")
  let s4 = new_romaji_session()
  type_ascii(s4, "ryokou")
  assert_eq(preedit_text(s4), "りょこう")
}
