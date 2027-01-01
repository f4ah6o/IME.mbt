///|
test "romaji_kana: converts nihongo and sokuon via HeadlessHost JSON scenario" {
  let host = @headless.HeadlessHost::new(@romaji_kana.RomajiKanaIme::new())
  let scenario =
    #|[
    #|  {"op": "type", "value": "nihonngo"},
    #|  {"op": "assert_preedit", "value": "にほんご"},
    #|  {"op": "key", "value": "Enter"},
    #|  {"op": "assert_text", "value": "にほんご"},
    #|  {"op": "type", "value": "kitte"},
    #|  {"op": "key", "value": "Enter"},
    #|  {"op": "assert_text", "value": "にほんごきって"}
    #|]
  let report = @headless.run_scenario_json(host, scenario)
  assert_true(report.is_ok())
  assert_eq(report.passed, 7)
}
