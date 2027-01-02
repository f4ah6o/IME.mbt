///|
fn usage() -> String {
  [
    "ime.mbt — cross-platform Input Method Framework for MoonBit", "", "Usage: ime <command> [options]",
    "", "Commands:", "  new <dir> [--name NAME] [--template minimal|mime] [--force]",
    "                                              Generate a new IME project (default template: minimal)",
    "  run [--engine romaji|skk|ai|mime] [--script S]  Interactive TUI inspector (or scripted snapshot)",
    "      [--demo] [--project DIR]", "  test [--project DIR] [--skip-moon-test]     Run moon test and scenarios/*.json",
    "  install [--target auto|fcitx5|ibus|wayland|macos|windows] [--dry-run] [--project DIR]",
    "  package [--target linux|macos|windows|all] [--out dist] [--project DIR] [--dry-run]",
    "  version                                     Print CLI version", "  help                                        Show this help",
    "", "Environment:", "  IME_MBT_HOME   Path to the ime.mbt framework root (used by generated projects)",
    "",
  ].join("\n")
}

///|
fn run_cli(args : Array[String]) -> Int32 {
  if args.length() < 2 {
    println(usage())
    return 0
  }
  let command = args[1]
  let rest : Array[String] = []
  let mut i = 2
  while i < args.length() {
    rest.push(args[i])
    i = i + 1
  }
  match command {
    "new" => cmd_new(rest)
    "run" => cmd_run(rest)
    "test" => cmd_test(rest)
    "install" => cmd_install(rest)
    "package" => cmd_package(rest)
    "version" | "--version" | "-V" => {
      println("ime 0.1.0 (ime.mbt 0.1.0, platform=\{platform_name()})")
      0
    }
    "help" | "--help" | "-h" => {
      println(usage())
      0
    }
    _ => {
      println("error: unknown command '\{command}'")
      println(usage())
      2
    }
  }
}

///|
fn main {
  let args = @env.args()
  let code = run_cli(args)
  if code != 0 {
    @env.exit(code)
  }
}
