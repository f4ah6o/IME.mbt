///|
test "ai_ime: stale async AI candidates are dropped while fresh generation is applied" {
  let host = @headless.HeadlessHost::new(AiIme::new())
  let p1 = host.send_key(@ime.KeyEvent::char('a'))
  let t1 = p1.pending_ticket.unwrap()
  let p2 = host.send_key(@ime.KeyEvent::char('i'))
  let t2 = p2.pending_ticket.unwrap()
  assert_true(t1.is_stale(t2.generation))

  // Stale suggestion for "a" must not overwrite state
  let stale_cands = @ime.CandidateList::new([@ime.Candidate::new("STALE_A")])
  let stale_res = host.resolve_async(t1, {
    ..@ime.TurnPatch::noop(consumed=true),
    candidates: Some(stale_cands),
  })
  assert_eq(stale_res, @ime.TurnPatch::noop())
  assert_eq(host.field.candidates().items.length(), 0)

  // Fresh suggestion for "ai" is applied
  let fresh_cands = @ime.CandidateList::new([
    @ime.Candidate::new("愛", label="1"),
    @ime.Candidate::new("AI", label="2"),
  ])
  let fresh_res = host.resolve_async(t2, {
    ..@ime.TurnPatch::noop(consumed=true),
    candidates: Some(fresh_cands),
  })
  assert_eq(fresh_res.candidates.unwrap().items.length(), 2)
  assert_eq(host.field.candidates().items[0].text, "愛")
}
