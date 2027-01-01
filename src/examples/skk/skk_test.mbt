///|
test "skk: modal henkan cycles candidates and commits selected kanji" {
  let host = @headless.HeadlessHost::new(@skk.SkkIme::new())
  let scenario =
    #|[
    #|  {"op": "type", "value": "Kanji"},
    #|  {"op": "assert_preedit", "value": "▽kanji"},
    #|  {"op": "key", "value": "Space"},
    #|  {"op": "assert_preedit", "value": "▼漢字"},
    #|  {"op": "key", "value": "Space"},
    #|  {"op": "assert_preedit", "value": "▼感じ"},
    #|  {"op": "key", "value": "Enter"},
    #|  {"op": "assert_text", "value": "感じ"}
    #|]
  let report = @headless.run_scenario_json(host, scenario)
  assert_true(report.is_ok())
  assert_eq(report.passed, 8)
}
