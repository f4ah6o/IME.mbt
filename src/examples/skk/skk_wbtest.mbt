///|
fn type_skk(session : @ime.Session[SkkIME], text : String) -> Unit {
  for c in text.to_array() {
    ignore(session.handle_key(@ime.KeyEvent::char(c)))
  }
}

///|
fn skk_preedit(session : @ime.Session[SkkIME]) -> String {
  match session.preedit() {
    Some(p) => p.plain_text()
    None => ""
  }
}

///|
fn skk_candidates(session : @ime.Session[SkkIME]) -> String {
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
fn new_skk_session() -> @ime.Session[SkkIME] {
  let session = @ime.Session::new(SkkIME::new())
  session.activate()
  session
}

///|
fn press_skk(session : @ime.Session[SkkIME], key : @ime.Key) -> @ime.KeyAction {
  session.handle_key(@ime.KeyEvent::new(key))
}

///|
test "skk default hiragana heading and kana dictionary" {
  let session = new_skk_session()
  // Typing romaji builds the ▽ heading.
  assert_eq(session.handle_key(@ime.KeyEvent::char('k')), @ime.Consumed)
  assert_eq(skk_preedit(session), "▽k")
  type_skk(session, "a")
  assert_eq(skk_preedit(session), "▽か")
  type_skk(session, "n")
  assert_eq(skk_preedit(session), "▽かん")
  type_skk(session, "a")
  assert_eq(skk_preedit(session), "▽かな")
  // Space moves from ▽ to ▼ candidate selection.
  assert_eq(press_skk(session, @ime.Space), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼かな")
  assert_eq(skk_candidates(session), "かな,仮名")
  assert_eq(session.candidates().unwrap().selected, 0)
  // Space / Down / Up move the selection and wrap around.
  assert_eq(press_skk(session, @ime.Space), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼仮名")
  assert_eq(session.candidates().unwrap().selected, 1)
  assert_eq(press_skk(session, @ime.Space), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼かな")
  assert_eq(session.candidates().unwrap().selected, 0)
  assert_eq(press_skk(session, @ime.Down), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼仮名")
  assert_eq(press_skk(session, @ime.Up), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼かな")
  // Enter commits the selected candidate.
  assert_eq(press_skk(session, @ime.Enter), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("かな"))
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
}

///|
test "skk nihongo candidates and commit selection" {
  let s1 = new_skk_session()
  type_skk(s1, "nihongo")
  assert_eq(skk_preedit(s1), "▽にほんご")
  assert_eq(press_skk(s1, @ime.Space), @ime.Consumed)
  assert_eq(skk_preedit(s1), "▼日本語")
  assert_eq(skk_candidates(s1), "日本語,にほんご")
  assert_eq(press_skk(s1, @ime.Down), @ime.Consumed)
  assert_eq(skk_preedit(s1), "▼にほんご")
  assert_eq(press_skk(s1, @ime.Enter), @ime.Consumed)
  assert_eq(s1.last_output().unwrap().commit_text, Some("にほんご"))
  assert_true(s1.preedit() is None)
  assert_true(s1.candidates() is None)
  let s2 = new_skk_session()
  type_skk(s2, "nihongo")
  ignore(press_skk(s2, @ime.Space))
  ignore(press_skk(s2, @ime.Enter))
  assert_eq(s2.last_output().unwrap().commit_text, Some("日本語"))
  // Uppercase romaji works the same as lowercase.
  let s3 = new_skk_session()
  type_skk(s3, "Kanji")
  assert_eq(skk_preedit(s3), "▽かんじ")
  ignore(press_skk(s3, @ime.Space))
  assert_eq(skk_candidates(s3), "漢字,感じ")
  ignore(press_skk(s3, @ime.Enter))
  assert_eq(s3.last_output().unwrap().commit_text, Some("漢字"))
}

///|
test "skk okurigana boundary with star" {
  let session = new_skk_session()
  type_skk(session, "tabe")
  assert_eq(skk_preedit(session), "▽たべ")
  ignore(session.handle_key(@ime.KeyEvent::char('*')))
  assert_eq(skk_preedit(session), "▽たべ*")
  type_skk(session, "ru")
  assert_eq(skk_preedit(session), "▽たべ*る")
  assert_eq(press_skk(session, @ime.Space), @ime.Consumed)
  assert_eq(skk_preedit(session), "▼食べる")
  assert_eq(skk_candidates(session), "食べる")
  assert_eq(press_skk(session, @ime.Enter), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("食べる"))
  assert_true(session.preedit() is None)
  // Without okurigana the same heading selects the dictionary stem.
  let s2 = new_skk_session()
  type_skk(s2, "tabe")
  ignore(press_skk(s2, @ime.Space))
  assert_eq(skk_preedit(s2), "▼食べ")
  ignore(press_skk(s2, @ime.Enter))
  assert_eq(s2.last_output().unwrap().commit_text, Some("食べ"))
  // Enter on a ▽ heading commits the reading as-is.
  let s3 = new_skk_session()
  type_skk(s3, "tabe*ru")
  assert_eq(skk_preedit(s3), "▽たべ*る")
  assert_eq(press_skk(s3, @ime.Enter), @ime.Consumed)
  assert_eq(s3.last_output().unwrap().commit_text, Some("たべる"))
  // Backspace edits okurigana first, then removes the boundary, then heading.
  let s4 = new_skk_session()
  type_skk(s4, "tabe*ru")
  ignore(press_skk(s4, @ime.Backspace))
  assert_eq(skk_preedit(s4), "▽たべ*")
  ignore(press_skk(s4, @ime.Backspace))
  assert_eq(skk_preedit(s4), "▽たべ")
  ignore(press_skk(s4, @ime.Backspace))
  assert_eq(skk_preedit(s4), "▽た")
  // A second star is ignored.
  let s5 = new_skk_session()
  type_skk(s5, "tabe*")
  ignore(session.handle_key(@ime.KeyEvent::char('*')))
  type_skk(s5, "*")
  assert_eq(skk_preedit(s5), "▽たべ*")
}

///|
test "skk escape cancels heading and candidate selection" {
  let session = new_skk_session()
  type_skk(session, "kanji")
  assert_eq(skk_preedit(session), "▽かんじ")
  assert_eq(press_skk(session, @ime.Escape), @ime.Consumed)
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
  assert_true(session.last_output().unwrap().commit_text is None)
  // Escape in ▼ clears the candidate list too.
  type_skk(session, "kana")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_preedit(session), "▼かな")
  assert_eq(press_skk(session, @ime.Escape), @ime.Consumed)
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
  assert_true(session.last_output().unwrap().commit_text is None)
  // State is clean afterwards.
  type_skk(session, "kana")
  ignore(press_skk(session, @ime.Space))
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("かな"))
  // Escape with nothing composed is forwarded in Hiragana mode.
  assert_eq(press_skk(session, @ime.Escape), @ime.Forward)
}

///|
test "skk backspace edits heading and returns from selection" {
  let session = new_skk_session()
  type_skk(session, "kana")
  assert_eq(skk_preedit(session), "▽かな")
  assert_eq(press_skk(session, @ime.Backspace), @ime.Consumed)
  assert_eq(skk_preedit(session), "▽か")
  type_skk(session, "na")
  assert_eq(skk_preedit(session), "▽かな")
  ignore(press_skk(session, @ime.Backspace))
  ignore(press_skk(session, @ime.Backspace))
  assert_true(session.preedit() is None)
  assert_eq(press_skk(session, @ime.Backspace), @ime.Forward)
  // Backspace in ▼ returns to ▽ editing and removes the last character.
  type_skk(session, "kana")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_preedit(session), "▼かな")
  assert_eq(press_skk(session, @ime.Backspace), @ime.Consumed)
  assert_true(session.candidates() is None)
  assert_eq(skk_preedit(session), "▽か")
  type_skk(session, "na")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_candidates(session), "かな,仮名")
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("かな"))
  // Backspace in ▼ with okurigana edits the okurigana.
  type_skk(session, "tabe*ru")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_preedit(session), "▼食べる")
  ignore(press_skk(session, @ime.Backspace))
  assert_true(session.candidates() is None)
  assert_eq(skk_preedit(session), "▽たべ*")
}

///|
test "skk katakana mode direct input and commits" {
  let session = new_skk_session()
  // Kana cycles Hiragana -> Katakana.
  assert_eq(press_skk(session, @ime.Kana), @ime.Consumed)
  type_skk(session, "kana")
  assert_eq(skk_preedit(session), "カナ")
  assert_eq(press_skk(session, @ime.Enter), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("カナ"))
  assert_true(session.preedit() is None)
  // Space also commits the katakana composition.
  type_skk(session, "kana")
  assert_eq(press_skk(session, @ime.Space), @ime.Consumed)
  assert_eq(session.last_output().unwrap().commit_text, Some("カナ"))
  assert_true(session.preedit() is None)
  // Escape cancels the katakana composition.
  type_skk(session, "kana")
  assert_eq(skk_preedit(session), "カナ")
  assert_eq(press_skk(session, @ime.Escape), @ime.Consumed)
  assert_true(session.preedit() is None)
  assert_true(session.last_output().unwrap().commit_text is None)
  // Backspace edits katakana.
  type_skk(session, "kan")
  assert_eq(skk_preedit(session), "カン")
  ignore(press_skk(session, @ime.Backspace))
  assert_eq(skk_preedit(session), "カ")
  ignore(press_skk(session, @ime.Backspace))
  assert_true(session.preedit() is None)
  assert_eq(press_skk(session, @ime.Backspace), @ime.Forward)
  // Punctuation is appended literally.
  type_skk(session, "ka")
  ignore(session.handle_key(@ime.KeyEvent::char('!')))
  assert_eq(skk_preedit(session), "カ!")
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("カ!"))
}

///|
test "skk mode cycling direct hiragana katakana and ctrl shortcuts" {
  let session = new_skk_session()
  // Hiragana -> Katakana -> Direct -> Hiragana via Key::Kana.
  type_skk(session, "a")
  assert_eq(skk_preedit(session), "▽あ")
  // Switching mode cancels the active composition.
  assert_eq(press_skk(session, @ime.Kana), @ime.Consumed)
  assert_true(session.preedit() is None)
  type_skk(session, "a")
  assert_eq(skk_preedit(session), "ア")
  ignore(press_skk(session, @ime.Kana))
  assert_true(session.preedit() is None)
  // Direct mode forwards character keys untouched.
  assert_eq(session.handle_key(@ime.KeyEvent::char('a')), @ime.Forward)
  assert_eq(session.handle_key(@ime.KeyEvent::char('k')), @ime.Forward)
  assert_true(session.preedit() is None)
  // Direct -> Hiragana.
  assert_eq(press_skk(session, @ime.Kana), @ime.Consumed)
  type_skk(session, "a")
  assert_eq(skk_preedit(session), "▽あ")
  // Eisu forces Direct mode and cancels composition.
  assert_eq(press_skk(session, @ime.Eisu), @ime.Consumed)
  assert_true(session.preedit() is None)
  assert_eq(session.handle_key(@ime.KeyEvent::char('a')), @ime.Forward)
  // Ctrl+K / Ctrl+J / Ctrl+L select Katakana / Hiragana / Direct.
  let s2 = new_skk_session()
  ignore(
    s2.handle_key(@ime.KeyEvent::char('k', modifiers=@ime.Modifiers::ctrl())),
  )
  type_skk(s2, "a")
  assert_eq(skk_preedit(s2), "ア")
  ignore(
    s2.handle_key(@ime.KeyEvent::char('j', modifiers=@ime.Modifiers::ctrl())),
  )
  assert_true(s2.preedit() is None)
  type_skk(s2, "a")
  assert_eq(skk_preedit(s2), "▽あ")
  ignore(
    s2.handle_key(@ime.KeyEvent::char('l', modifiers=@ime.Modifiers::ctrl())),
  )
  assert_eq(s2.handle_key(@ime.KeyEvent::char('a')), @ime.Forward)
  // A Ctrl+letter that is not a mode shortcut is forwarded, not typed.
  ignore(
    s2.handle_key(@ime.KeyEvent::char('j', modifiers=@ime.Modifiers::ctrl())),
  )
  assert_eq(
    s2.handle_key(@ime.KeyEvent::char('x', modifiers=@ime.Modifiers::ctrl())),
    @ime.Forward,
  )
  assert_true(s2.preedit() is None)
}

///|
test "skk unknown heading and candidate select callback" {
  let session = new_skk_session()
  type_skk(session, "xyz")
  assert_eq(skk_preedit(session), "▽xyz")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_candidates(session), "xyz")
  assert_eq(skk_preedit(session), "▼xyz")
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("xyz"))
  // Candidate selection callback updates the ▼ preedit.
  type_skk(session, "kana")
  ignore(press_skk(session, @ime.Space))
  session.select_candidate(1)
  assert_eq(session.candidates().unwrap().selected, 1)
  assert_eq(skk_preedit(session), "▼仮名")
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("仮名"))
  // reset clears an in-progress heading.
  type_skk(session, "kanji")
  session.reset()
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
  type_skk(session, "kana")
  assert_eq(skk_preedit(session), "▽かな")
  // deactivate clears the composition too.
  session.deactivate()
  assert_true(session.preedit() is None)
  assert_true(session.candidates() is None)
}

///|
test "skk punctuation in heading is literal and star alone is forwarded" {
  let session = new_skk_session()
  // In Idle Hiragana mode a star is forwarded.
  assert_eq(session.handle_key(@ime.KeyEvent::char('*')), @ime.Forward)
  assert_true(session.preedit() is None)
  type_skk(session, "ka")
  assert_eq(skk_preedit(session), "▽か")
  ignore(session.handle_key(@ime.KeyEvent::char('-')))
  assert_eq(skk_preedit(session), "▽か-")
  ignore(press_skk(session, @ime.Space))
  assert_eq(skk_candidates(session), "か-")
  ignore(press_skk(session, @ime.Enter))
  assert_eq(session.last_output().unwrap().commit_text, Some("か-"))
}
