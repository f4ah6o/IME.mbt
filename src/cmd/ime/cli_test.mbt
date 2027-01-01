///|
test "cmd/ime: parse_ime_toml round-trips manifest fields and targets" {
  let toml =
    #|[ime]
    #|name = "my-ime"
    #|display_name = "My IME"
    #|version = "0.2.0"
    #|engine = "skk"
    #|
    #|[targets]
    #|wayland = true
    #|ibus = true
    #|fcitx5 = false
    #|
  let cfg = @ime.parse_ime_toml(toml)
  assert_eq(cfg.name, "my-ime")
  assert_eq(cfg.display_name, "My IME")
  assert_eq(cfg.version, "0.2.0")
  assert_eq(cfg.engine, "skk")
  assert_eq(cfg.targets, ["wayland", "ibus"])
}
