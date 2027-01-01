///|
fn ai_type(session : @ime.Session[AiIME], text : String) -> Unit {
  for c in text {
    ignore(session.handle_key(@ime.KeyEvent::char(c)))
  }
}

///|
test "ai ime shows immediate dictionary candidate and requests async rerank" {
  let session = @ime.Session::new(AiIME::new())
  session.sync_surrounding_text(@ime.SurroundingText::new("今日は晴れ", 5))
  ai_type(session, "kanji")
  assert_eq(session.preedit().unwrap().plain_text(), "kanji")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let out = session.last_output().unwrap()
  assert_eq(out.consumed, true)
  let list = out.candidates.unwrap()
  assert_eq(list.items[0].text, "漢字")
  assert_eq(out.preedit.unwrap().plain_text(), "漢字")
  assert_eq(out.async_requests.length(), 1)
  let request = out.async_requests[0]
  assert_eq(request.tag, "llm_rerank")
  assert_true(request.payload.contains("query=kanji"))
  assert_true(request.payload.contains("context=今日は晴れ"))
  let ticket = request.ticket
  let fresh = session.deliver_async(
    ticket, "漢字変換|漢字|完璧な漢字",
  )
  assert_false(fresh.is_stale)
  let after = session.last_output().unwrap()
  assert_eq(after.preedit.unwrap().plain_text(), "漢字変換")
  let reranked = after.candidates.unwrap()
  assert_eq(reranked.items.length(), 3)
  assert_eq(reranked.items[1].text, "漢字")
  assert_eq(reranked.selected, 0)
}

///|
test "ai ime stale async response is detected and cannot overwrite newer input" {
  let session = @ime.Session::new(AiIME::new())
  ai_type(session, "ai")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let ticket = session.last_output().unwrap().async_requests[0].ticket
  // More input advances the generation before the LLM responds.
  ignore(session.handle_key(@ime.KeyEvent::char('x')))
  assert_eq(session.preedit().unwrap().plain_text(), "aix")
  let stale = session.deliver_async(ticket, "古い結果|古い候補")
  assert_true(stale.is_stale)
  let out = session.last_output().unwrap()
  assert_eq(out.preedit.unwrap().plain_text(), "aix")
  assert_true(out.candidates is None)
  assert_true(out.commit_text is None)
  // A fresh request in the new generation still applies normally.
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Escape)))
  ai_type(session, "ai")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let ticket2 = session.last_output().unwrap().async_requests[0].ticket
  assert_false(ticket2.id == ticket.id)
  let fresh = session.deliver_async(ticket2, "最新結果|次点")
  assert_false(fresh.is_stale)
  assert_eq(
    session.last_output().unwrap().preedit.unwrap().plain_text(),
    "最新結果",
  )
}

///|
test "ai ime candidate selection and commit" {
  let session = @ime.Session::new(AiIME::new())
  ai_type(session, "hello")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Down)))
  assert_eq(session.last_output().unwrap().candidates.unwrap().selected, 1)
  assert_eq(session.preedit().unwrap().plain_text(), "Hello")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Up)))
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Up)))
  // Up wraps around to the last candidate.
  assert_eq(session.last_output().unwrap().candidates.unwrap().selected, 2)
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Enter)))
  let out = session.last_output().unwrap()
  assert_eq(out.commit_text, Some("ハロー"))
  assert_true(out.preedit is None)
  assert_true(out.candidates is None)
}

///|
test "ai ime parses JSON array payloads" {
  let session = @ime.Session::new(AiIME::new())
  ai_type(session, "ai")
  ignore(session.handle_key(@ime.KeyEvent::new(@ime.Key::Space)))
  let ticket = session.last_output().unwrap().async_requests[0].ticket
  ignore(session.deliver_async(ticket, "[\"候補A\", \"候補B\"]"))
  let out = session.last_output().unwrap()
  assert_eq(out.preedit.unwrap().plain_text(), "候補A")
  assert_eq(out.candidates.unwrap().items.length(), 2)
}
