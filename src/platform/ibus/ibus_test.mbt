///|
test "ibus: translates TurnPatch to IBusActions and renders component XML" {
  let cands = @ime.CandidateList::new([
    @ime.Candidate::new("漢字"),
    @ime.Candidate::new("感じ"),
  ])
  let patch : @ime.TurnPatch = {
    ..@ime.TurnPatch::set_preedit(@ime.Preedit::plain("かんじ")),
    candidates: Some(cands),
  }
  let actions = @ibus.turn_patch_to_ibus_actions(patch)
  assert_eq(actions.length(), 2)
  assert_eq(actions[0], @ibus.IBusAction::UpdatePreeditText("かんじ", 3, true))
  assert_eq(actions[1], @ibus.IBusAction::UpdateLookupTable(["漢字", "感じ"], 0))

  let xml = @ibus.generate_ibus_component_xml(
    "ime-mbt",
    "/usr/libexec/ibus-engine-ime-mbt",
    "IME.mbt",
    "0.1.0",
  )
  assert_true(xml.contains("<name>org.freedesktop.IBus.ime-mbt</name>"))
  assert_true(xml.contains("<exec>/usr/libexec/ibus-engine-ime-mbt</exec>"))
}
