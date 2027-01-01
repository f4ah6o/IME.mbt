///|
test "protocol: turn_patch_to_json encodes commit, preedit, candidates, and ticket" {
  let ticket : @ime.AsyncTicket = {
    ticket_id: 7UL,
    session_id: 1UL,
    generation: 3UL,
    payload: "nihon",
  }
  let cands = @ime.CandidateList::new([
    @ime.Candidate::new("日本", label="1", annotation=Some("country")),
    @ime.Candidate::new("二本", label="2"),
  ])
  let patch : @ime.TurnPatch = {
    consumed: true,
    commit_text: Some("あ\"い"),
    preedit: Some(@ime.Preedit::plain("か")),
    clear_preedit: false,
    candidates: Some(cands),
    clear_candidates: false,
    delete_surrounding: Some({ before_utf16: 1, after_utf16: 0 }),
    pending_ticket: Some(ticket),
  }
  let json = @protocol.turn_patch_to_json(patch)
  assert_true(json.contains("\"consumed\":true"))
  assert_true(json.contains("\"commit_text\":\"あ\\\"い\""))
  assert_true(json.contains("\"text\":\"か\""))
  assert_true(json.contains("\"text\":\"日本\""))
  assert_true(json.contains("\"generation\":3"))
  assert_true(json.contains("\"before_utf16\":1"))
}
