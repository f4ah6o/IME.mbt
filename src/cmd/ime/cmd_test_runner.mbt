///|
fn sort_strings(items : Array[String]) -> Array[String] {
  let out = items.copy()
  let mut i = 1
  while i < out.length() {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && out[j] > key {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
    i = i + 1
  }
  out
}

///|
fn scenario_engine(json : String) -> String {
  match (Some(@json.parse(json)) catch { _ => None }) {
    Some(@json.Json::Object(map)) =>
      match map.get("engine") {
        Some(@json.Json::String(name)) => name
        _ => "romaji"
      }
    _ => "romaji"
  }
}

///|
fn run_builtin_scenario(
  json : String,
  engine : String,
) -> @headless.ScenarioReport {
  match engine {
    "romaji" =>
      @headless.run_scenario_json(json, fn() { @romaji.RomajiIME::new() })
    "skk" => @headless.run_scenario_json(json, fn() { @skk.SkkIME::new() })
    "ai" => @headless.run_scenario_json(json, fn() { @ai.AiIME::new() })
    "mime" =>
      @headless.run_scenario_json(json, fn() { @mime.MimeIME::new() })
    _ => {
      let report = @headless.ScenarioReport::failed(
        "unknown engine",
        "unsupported scenario engine '" +
        engine +
        "' (expected romaji, skk, ai, or mime)",
      )
      report
    }
  }
}

///|
fn run_scenarios_in(project_dir : String) -> (Int32, Int32, Int32) {
  let scenarios_dir = path_join(project_dir, "scenarios")
  let names = sort_strings(list_dir(scenarios_dir))
  let mut passed = 0
  let mut failed = 0
  let mut skipped = 0
  let mut count = 0
  for name in names {
    if !name.has_suffix(".json") {
      continue
    }
    count = count + 1
    let path = path_join(scenarios_dir, name)
    match read_text(path) {
      Some(json) => {
        let engine = scenario_engine(json)
        if engine == "project" {
          // The CLI binary cannot dynamically load a project's MoonBit engine;
          // scenarios tagged "project" are executed against it by
          // `moon test` via the generated src/scenarios_wbtest.mbt.
          skipped = skipped + 1
          println(
            "  SKIP  \{name}  (engine=project; verified by moon test src)",
          )
        } else {
          let report = run_builtin_scenario(json, engine)
          if report.passed {
            passed = passed + 1
            println(
              "  PASS  \{name}  (\{report.steps_run} steps, engine=\{engine})",
            )
          } else {
            failed = failed + 1
            println("  FAIL  \{name}  (engine=\{engine})")
            for failure in report.failures {
              println("        - \{failure}")
            }
          }
        }
      }
      None => {
        failed = failed + 1
        println("  FAIL  \{name}  (cannot read file)")
      }
    }
  }
  if count == 0 {
    println("  (no scenarios/*.json found in \{scenarios_dir})")
  }
  (passed, failed, skipped)
}

///|
/// `ime test [--project DIR] [--skip-moon-test]`
pub fn cmd_test(args : Array[String]) -> Int32 {
  let mut project = "."
  let mut skip_moon = false
  let mut i = 0
  while i < args.length() {
    match args[i] {
      "--project" =>
        if i + 1 < args.length() {
          project = args[i + 1]
          i = i + 1
        }
      "--skip-moon-test" => skip_moon = true
      _ => ()
    }
    i = i + 1
  }
  println("ime test — project: \{project}")
  let mut exit_code = 0
  if !skip_moon {
    println("[1/2] moon test --target native")
    let command = if dir_exists(path_join(project, "src")) {
      "moon test --target native src"
    } else {
      "moon test --target native"
    }
    let status = run_command_in(project, command)
    if status == 0 {
      println("  OK  moon test")
    } else {
      println("  FAIL  moon test exited with \{status}")
      exit_code = 1
    }
  } else {
    println("[1/2] moon test skipped")
  }
  println("[2/2] scenarios")
  let (passed, failed, skipped) = run_scenarios_in(project)
  println(
    "Summary: \{passed} passed, \{skipped} skipped (project engine via moon test), \{failed} failed",
  )
  if failed > 0 {
    exit_code = 1
  }
  exit_code
}
